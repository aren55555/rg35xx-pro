// Package config parses and validates device, OS, game, and safety TOML configurations.
package config

import (
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/BurntSushi/toml"
)

const (
	// MaxAllowedDiskSizeGB caps safety.max_disk_size_gb to prevent accidentally
	// widening the flash guard to multi-terabyte external backup drives.
	MaxAllowedDiskSizeGB = 512

	bytesPerGiB = int64(1 << 30)
)

var (
	gameIDPattern = regexp.MustCompile(`^[a-z0-9][a-z0-9-]*$`)
	sha256Pattern = regexp.MustCompile(`^[0-9a-f]{64}$`)

	supportedRuntimes = map[string]struct{}{
		"elm-canvas-v1":  {},
		"native-arm64":   {},
		"wasm-canvas-v1": {},
	}
)

// DeviceConfig mirrors config/device.toml.
type DeviceConfig struct {
	Device  DeviceSpec  `toml:"device"`
	OS      OSSpec      `toml:"os"`
	Network NetworkSpec `toml:"network"`
	Safety  SafetySpec  `toml:"safety"`
}

// DeviceSpec describes the target handheld hardware.
type DeviceSpec struct {
	Name         string `toml:"name"`
	Arch         string `toml:"arch"`
	ScreenWidth  int    `toml:"screen_width"`
	ScreenHeight int    `toml:"screen_height"`
}

// OSSpec pins the base OS image flashed onto spare microSD cards.
type OSSpec struct {
	Name          string `toml:"name"`
	Version       string `toml:"version"`
	ImageFilename string `toml:"image_filename"`
	ImageURL      string `toml:"image_url"`
	ImageSHA256   string `toml:"image_sha256"`
}

// IsPinned reports whether both image_url and image_sha256 are populated.
func (o OSSpec) IsPinned() bool {
	return strings.TrimSpace(o.ImageURL) != "" && strings.TrimSpace(o.ImageSHA256) != ""
}

// NetworkSpec controls offline radio lockdown settings.
type NetworkSpec struct {
	WifiEnabled      bool `toml:"wifi_enabled"`
	BluetoothEnabled bool `toml:"bluetooth_enabled"`
}

// SafetySpec defines mandatory disk-safety guards enforced before any write.
type SafetySpec struct {
	MaxDiskSizeGB    int  `toml:"max_disk_size_gb"`
	RequireRemovable bool `toml:"require_removable"`
	RequireExternal  bool `toml:"require_external"`
}

// MaxDiskSizeBytes returns the maximum allowed disk capacity in bytes (GiB).
func (s SafetySpec) MaxDiskSizeBytes() int64 {
	return int64(s.MaxDiskSizeGB) * bytesPerGiB
}

// GamesConfig mirrors config/games.toml.
type GamesConfig struct {
	Games []GameSpec `toml:"games"`
}

// GameSpec declares a single game source (remote git repo or local in-repo path) and runtime entrypoint.
type GameSpec struct {
	ID         string `toml:"id"`
	Title      string `toml:"title"`
	Path       string `toml:"path"`
	Repo       string `toml:"repo"`
	Ref        string `toml:"ref"`
	Runtime    string `toml:"runtime"`
	Entrypoint string `toml:"entrypoint"`
	Enabled    bool   `toml:"enabled"`
}

// EnabledGames returns only games with enabled = true.
func (g GamesConfig) EnabledGames() []GameSpec {
	out := make([]GameSpec, 0, len(g.Games))
	for _, game := range g.Games {
		if game.Enabled {
			out = append(out, game)
		}
	}
	return out
}

// LoadAll loads and strictly validates device.toml and games.toml from configDir.
func LoadAll(configDir string) (DeviceConfig, GamesConfig, error) {
	dev, err := LoadDevice(filepath.Join(configDir, "device.toml"))
	if err != nil {
		return DeviceConfig{}, GamesConfig{}, err
	}
	games, err := LoadGames(filepath.Join(configDir, "games.toml"))
	if err != nil {
		return DeviceConfig{}, GamesConfig{}, err
	}
	return dev, games, nil
}

// LoadDevice reads and strictly validates a device.toml file.
func LoadDevice(path string) (DeviceConfig, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return DeviceConfig{}, fmt.Errorf("read device config %s: %w", path, err)
	}
	cfg, err := ParseDevice(data)
	if err != nil {
		return DeviceConfig{}, fmt.Errorf("invalid device config %s: %w", path, err)
	}
	return cfg, nil
}

// LoadGames reads and strictly validates a games.toml file.
func LoadGames(path string) (GamesConfig, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return GamesConfig{}, fmt.Errorf("read games config %s: %w", path, err)
	}
	cfg, err := ParseGames(data)
	if err != nil {
		return GamesConfig{}, fmt.Errorf("invalid games config %s: %w", path, err)
	}
	return cfg, nil
}

// ParseDevice strictly decodes and validates device.toml bytes.
func ParseDevice(data []byte) (DeviceConfig, error) {
	var cfg DeviceConfig
	md, err := toml.Decode(string(data), &cfg)
	if err != nil {
		return DeviceConfig{}, fmt.Errorf("parse TOML: %w", err)
	}
	if err := checkUndecoded(md); err != nil {
		return DeviceConfig{}, err
	}
	if err := cfg.Validate(); err != nil {
		return DeviceConfig{}, err
	}
	return cfg, nil
}

// ParseGames strictly decodes and validates games.toml bytes.
func ParseGames(data []byte) (GamesConfig, error) {
	var cfg GamesConfig
	md, err := toml.Decode(string(data), &cfg)
	if err != nil {
		return GamesConfig{}, fmt.Errorf("parse TOML: %w", err)
	}
	if err := checkUndecoded(md); err != nil {
		return GamesConfig{}, err
	}
	if err := cfg.Validate(); err != nil {
		return GamesConfig{}, err
	}
	return cfg, nil
}

// Validate checks all invariants on DeviceConfig.
func (c DeviceConfig) Validate() error {
	var errs []error

	if strings.TrimSpace(c.Device.Name) == "" {
		errs = append(errs, errors.New("device.name is required"))
	}
	if !isValidArch(c.Device.Arch) {
		errs = append(errs, fmt.Errorf("device.arch %q must be in <os>/<arch> form (e.g. linux/arm64)", c.Device.Arch))
	}
	if c.Device.ScreenWidth <= 0 {
		errs = append(errs, fmt.Errorf("device.screen_width must be > 0 (got %d)", c.Device.ScreenWidth))
	}
	if c.Device.ScreenHeight <= 0 {
		errs = append(errs, fmt.Errorf("device.screen_height must be > 0 (got %d)", c.Device.ScreenHeight))
	}

	if strings.TrimSpace(c.OS.Name) == "" {
		errs = append(errs, errors.New("os.name is required"))
	}
	hasURL := strings.TrimSpace(c.OS.ImageURL) != ""
	hasSHA := strings.TrimSpace(c.OS.ImageSHA256) != ""
	if hasURL != hasSHA {
		errs = append(errs, errors.New("os.image_url and os.image_sha256 must either both be empty or both be set"))
	}
	if hasURL {
		if err := validateHTTPSURL(c.OS.ImageURL); err != nil {
			errs = append(errs, fmt.Errorf("os.image_url: %w", err))
		}
	}
	if hasSHA && !sha256Pattern.MatchString(c.OS.ImageSHA256) {
		errs = append(errs, fmt.Errorf("os.image_sha256 must be 64 lowercase hex characters (got %q)", c.OS.ImageSHA256))
	}

	if c.Safety.MaxDiskSizeGB <= 0 || c.Safety.MaxDiskSizeGB > MaxAllowedDiskSizeGB {
		errs = append(errs, fmt.Errorf("safety.max_disk_size_gb must be between 1 and %d (got %d)", MaxAllowedDiskSizeGB, c.Safety.MaxDiskSizeGB))
	}
	if !c.Safety.RequireRemovable {
		errs = append(errs, errors.New("safety.require_removable must be true"))
	}
	if !c.Safety.RequireExternal {
		errs = append(errs, errors.New("safety.require_external must be true"))
	}

	return errors.Join(errs...)
}

// Validate checks all invariants on GamesConfig.
func (g GamesConfig) Validate() error {
	if len(g.Games) == 0 {
		return errors.New("at least one [[games]] entry is required")
	}

	var errs []error
	seenIDs := make(map[string]struct{}, len(g.Games))
	enabledCount := 0

	for i, game := range g.Games {
		prefix := fmt.Sprintf("games[%d]", i)
		if !gameIDPattern.MatchString(game.ID) {
			errs = append(errs, fmt.Errorf("%s.id %q must match %s", prefix, game.ID, gameIDPattern.String()))
		} else {
			if _, dup := seenIDs[game.ID]; dup {
				errs = append(errs, fmt.Errorf("%s.id %q is duplicated", prefix, game.ID))
			}
			seenIDs[game.ID] = struct{}{}
		}

		if strings.TrimSpace(game.Title) == "" {
			errs = append(errs, fmt.Errorf("%s.title is required", prefix))
		}
		hasPath := strings.TrimSpace(game.Path) != ""
		hasRepo := strings.TrimSpace(game.Repo) != ""
		switch {
		case hasPath && hasRepo:
			errs = append(errs, fmt.Errorf("%s: set either path or repo, not both", prefix))
		case hasPath:
			if err := validateRelativeEntrypoint(game.Path); err != nil {
				errs = append(errs, fmt.Errorf("%s.path: %w", prefix, err))
			}
		default:
			if err := validateGitRepo(game.Repo); err != nil {
				errs = append(errs, fmt.Errorf("%s.repo: %w", prefix, err))
			}
			if strings.TrimSpace(game.Ref) == "" || strings.ContainsAny(game.Ref, " \t\r\n") {
				errs = append(errs, fmt.Errorf("%s.ref %q must be a non-empty Git ref without whitespace", prefix, game.Ref))
			}
		}
		if _, ok := supportedRuntimes[game.Runtime]; !ok {
			errs = append(errs, fmt.Errorf("%s.runtime %q is unsupported", prefix, game.Runtime))
		}
		if err := validateRelativeEntrypoint(game.Entrypoint); err != nil {
			errs = append(errs, fmt.Errorf("%s.entrypoint: %w", prefix, err))
		}
		if game.Enabled {
			enabledCount++
		}
	}

	if enabledCount == 0 {
		errs = append(errs, errors.New("at least one game must have enabled = true"))
	}

	return errors.Join(errs...)
}

func checkUndecoded(md toml.MetaData) error {
	undecoded := md.Undecoded()
	if len(undecoded) == 0 {
		return nil
	}
	keys := make([]string, len(undecoded))
	for i, k := range undecoded {
		keys[i] = k.String()
	}
	return fmt.Errorf("unknown TOML keys: %s", strings.Join(keys, ", "))
}

func isValidArch(arch string) bool {
	parts := strings.Split(arch, "/")
	return len(parts) == 2 && strings.TrimSpace(parts[0]) != "" && strings.TrimSpace(parts[1]) != ""
}

func validateHTTPSURL(raw string) error {
	u, err := url.Parse(raw)
	if err != nil {
		return fmt.Errorf("invalid URL: %w", err)
	}
	if u.Scheme != "https" || u.Host == "" {
		return fmt.Errorf("must be a valid https:// URL (got %q)", raw)
	}
	return nil
}

func validateGitRepo(raw string) error {
	if strings.TrimSpace(raw) == "" {
		return errors.New("is required")
	}
	if strings.HasPrefix(raw, "git@") {
		if !strings.Contains(raw, ":") {
			return fmt.Errorf("invalid SSH repo URL %q", raw)
		}
		return nil
	}
	return validateHTTPSURL(raw)
}

func validateRelativeEntrypoint(ep string) error {
	if strings.TrimSpace(ep) == "" {
		return errors.New("is required")
	}
	if filepath.IsAbs(ep) || strings.HasPrefix(ep, "/") || strings.HasPrefix(ep, `\`) {
		return fmt.Errorf("must be a relative path (got %q)", ep)
	}
	cleaned := filepath.Clean(ep)
	if cleaned == "." || cleaned == ".." || strings.HasPrefix(cleaned, ".."+string(filepath.Separator)) {
		return fmt.Errorf("must not escape game directory (got %q)", ep)
	}
	return nil
}
