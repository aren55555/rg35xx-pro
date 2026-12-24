package cartridge

import (
	"errors"
	"fmt"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/BurntSushi/toml"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

var (
	idPattern     = regexp.MustCompile(`^[a-z0-9][a-z0-9-]*$`)
	sha256Pattern = regexp.MustCompile(`^[0-9a-f]{64}$`)
)

// Spec mirrors a self-describing cartridge.toml inside a game repository or override directory.
type Spec struct {
	ID                 string             `toml:"id"`
	Title              string             `toml:"title"`
	Version            string             `toml:"version"`
	VersionCode        uint32             `toml:"version_code"`
	Summary            string             `toml:"summary"`
	Author             string             `toml:"author"`
	Category           string             `toml:"category"`
	ESRBRating         string             `toml:"esrb_rating"`
	ContentDescriptors []string           `toml:"content_descriptors"`
	Tags               []string           `toml:"tags"`
	Runtime            string             `toml:"runtime"`
	MinOSAPI           uint32             `toml:"min_os_api"`
	Entrypoint         string             `toml:"entrypoint"`
	Cover              string             `toml:"cover"`
	SortWeight         int32              `toml:"sort_weight"`
	PolicyDefaults     PolicyDefaultsSpec `toml:"policy_defaults"`
	Build              BuildSpec          `toml:"build"`
}

// PolicyDefaultsSpec declares optional suggested parental controls applied on first install.
type PolicyDefaultsSpec struct {
	ExemptFromDailyLimit bool   `toml:"exempt_from_daily_limit"`
	EarnBonusRatioPct    uint32 `toml:"earn_bonus_ratio_pct"`
	DailyLimitMinutes    uint32 `toml:"daily_limit_minutes"`
}

// BuildSpec declares optional extra assets to bundle inside the cartridge archive.
type BuildSpec struct {
	// Relative paths or globs (relative to the game source dir) copied into the cartridge.
	Assets []string `toml:"assets"`
}

// LoadSpec reads and strictly validates a cartridge.toml file.
func LoadSpec(specPath string) (Spec, error) {
	raw, err := os.ReadFile(specPath)
	if err != nil {
		return Spec{}, fmt.Errorf("read cartridge spec %s: %w", specPath, err)
	}
	spec, err := ParseSpec(raw)
	if err != nil {
		return Spec{}, fmt.Errorf("invalid cartridge spec %s: %w", specPath, err)
	}
	return spec, nil
}

// ParseSpec decodes and validates cartridge.toml bytes.
func ParseSpec(data []byte) (Spec, error) {
	var spec Spec
	md, err := toml.Decode(string(data), &spec)
	if err != nil {
		return Spec{}, fmt.Errorf("parse TOML: %w", err)
	}
	if undecoded := md.Undecoded(); len(undecoded) > 0 {
		keys := make([]string, len(undecoded))
		for i, k := range undecoded {
			keys[i] = k.String()
		}
		return Spec{}, fmt.Errorf("unknown cartridge.toml keys: %s", strings.Join(keys, ", "))
	}
	if spec.Cover == "" {
		spec.Cover = DefaultCoverPath
	}
	if spec.MinOSAPI == 0 {
		spec.MinOSAPI = CurrentOSAPI
	}
	if err := spec.Validate(); err != nil {
		return Spec{}, err
	}
	return spec, nil
}

// Validate enforces all schema invariants on a Cartridge Spec.
func (s Spec) Validate() error {
	var errs []error
	if !IsValidID(s.ID) {
		errs = append(errs, fmt.Errorf("id %q must match %s", s.ID, idPattern.String()))
	}
	if strings.TrimSpace(s.Title) == "" {
		errs = append(errs, errors.New("title is required"))
	}
	if strings.TrimSpace(s.Version) == "" {
		errs = append(errs, errors.New("version is required"))
	}
	if s.VersionCode == 0 {
		errs = append(errs, errors.New("version_code must be >= 1"))
	}
	if _, err := ParseRuntime(s.Runtime); err != nil {
		errs = append(errs, err)
	}
	if s.Category != "" {
		if _, err := ParseCategory(s.Category); err != nil {
			errs = append(errs, err)
		}
	}
	if _, err := ParseESRBRating(s.ESRBRating); err != nil {
		errs = append(errs, err)
	}
	if _, err := CleanPayloadPath(s.Entrypoint); err != nil {
		errs = append(errs, fmt.Errorf("entrypoint: %w", err))
	}
	cover := s.Cover
	if cover == "" {
		cover = DefaultCoverPath
	}
	if _, err := CleanPayloadPath(cover); err != nil {
		errs = append(errs, fmt.Errorf("cover: %w", err))
	}
	if s.PolicyDefaults.DailyLimitMinutes > 1440 {
		errs = append(errs, fmt.Errorf("policy_defaults.daily_limit_minutes must be <= 1440 (got %d)", s.PolicyDefaults.DailyLimitMinutes))
	}
	if s.PolicyDefaults.EarnBonusRatioPct > 500 {
		errs = append(errs, fmt.Errorf("policy_defaults.earn_bonus_ratio_pct must be <= 500 (got %d)", s.PolicyDefaults.EarnBonusRatioPct))
	}
	return errors.Join(errs...)
}

// IsValidID reports whether id is a valid lowercase cartridge slug.
func IsValidID(id string) bool {
	return idPattern.MatchString(id)
}

// ParseRuntime maps a TOML/CLI runtime string to CartridgeRuntime.
func ParseRuntime(s string) (settingspb.CartridgeRuntime, error) {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "elm-canvas-v1":
		return settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_ELM_CANVAS_V1, nil
	case "native-arm64":
		return settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_NATIVE_ARM64, nil
	case "wasm-canvas-v1":
		return settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_WASM_CANVAS_V1, nil
	default:
		return settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_UNSPECIFIED, fmt.Errorf("unsupported runtime %q", s)
	}
}

// RuntimeString returns the canonical slug for a CartridgeRuntime enum.
func RuntimeString(r settingspb.CartridgeRuntime) string {
	switch r {
	case settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_ELM_CANVAS_V1:
		return "elm-canvas-v1"
	case settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_NATIVE_ARM64:
		return "native-arm64"
	case settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_WASM_CANVAS_V1:
		return "wasm-canvas-v1"
	default:
		return "unspecified"
	}
}

// ParseCategory maps a TOML/CLI category string to CartridgeCategory.
func ParseCategory(s string) (settingspb.CartridgeCategory, error) {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "", "unspecified":
		return settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_UNSPECIFIED, nil
	case "arcade":
		return settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_ARCADE, nil
	case "educational":
		return settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_EDUCATIONAL, nil
	case "puzzle":
		return settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_PUZZLE, nil
	case "creative":
		return settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_CREATIVE, nil
	default:
		return settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_UNSPECIFIED, fmt.Errorf("unsupported category %q", s)
	}
}

// CategoryString returns a lowercase label for a CartridgeCategory enum.
func CategoryString(c settingspb.CartridgeCategory) string {
	switch c {
	case settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_ARCADE:
		return "arcade"
	case settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_EDUCATIONAL:
		return "educational"
	case settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_PUZZLE:
		return "puzzle"
	case settingspb.CartridgeCategory_CARTRIDGE_CATEGORY_CREATIVE:
		return "creative"
	default:
		return "arcade"
	}
}

// ParseESRBRating maps an ESRB rating string ("E", "E10+", "T", "M", "RP") to AgeRating.
func ParseESRBRating(s string) (settingspb.AgeRating, error) {
	switch strings.ToUpper(strings.TrimSpace(s)) {
	case "E", "AGE_RATING_E":
		return settingspb.AgeRating_AGE_RATING_E, nil
	case "E10+", "E10", "AGE_RATING_E10":
		return settingspb.AgeRating_AGE_RATING_E10, nil
	case "T", "AGE_RATING_T":
		return settingspb.AgeRating_AGE_RATING_T, nil
	case "M", "AGE_RATING_M":
		return settingspb.AgeRating_AGE_RATING_M, nil
	case "RP", "AGE_RATING_RP":
		return settingspb.AgeRating_AGE_RATING_RP, nil
	default:
		return settingspb.AgeRating_AGE_RATING_UNSPECIFIED, fmt.Errorf("esrb_rating %q is required and must be one of E, E10+, T, M, RP", s)
	}
}

// ESRBRatingString returns the canonical short ESRB badge label ("E", "E10+", "T", "M", "RP").
func ESRBRatingString(r settingspb.AgeRating) string {
	switch r {
	case settingspb.AgeRating_AGE_RATING_E:
		return "E"
	case settingspb.AgeRating_AGE_RATING_E10:
		return "E10+"
	case settingspb.AgeRating_AGE_RATING_T:
		return "T"
	case settingspb.AgeRating_AGE_RATING_M:
		return "M"
	case settingspb.AgeRating_AGE_RATING_RP:
		return "RP"
	default:
		return "RP"
	}
}

// CleanPayloadPath validates and normalizes a relative slash-separated payload path
// inside a cartridge, rejecting absolute paths, backslashes, traversal, or reserved metadata names.
func CleanPayloadPath(raw string) (string, error) {
	if strings.TrimSpace(raw) == "" {
		return "", errors.New("path is empty")
	}
	if strings.Contains(raw, `\`) {
		return "", fmt.Errorf("path %q must use forward slashes", raw)
	}
	if strings.HasPrefix(raw, "/") || filepath.IsAbs(raw) {
		return "", fmt.Errorf("path %q must be relative", raw)
	}
	clean := path.Clean(raw)
	if clean == "." || clean == ".." || strings.HasPrefix(clean, "../") || strings.HasPrefix(clean, "/") {
		return "", fmt.Errorf("path %q escapes cartridge root", raw)
	}
	if clean == ManifestFilename || clean == SignatureFilename {
		return "", fmt.Errorf("path %q is reserved for cartridge metadata", clean)
	}
	return clean, nil
}
