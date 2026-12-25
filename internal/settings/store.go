// Package settings manages persistent protobuf DeviceSettings storage and parent passcode hashing.
package settings

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"

	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/config"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// CurrentSchemaVersion is written to DeviceSettings.SchemaVersion.
	CurrentSchemaVersion uint32 = 1
	// DefaultDevicePath is the canonical binary protobuf location on RG35XX Pro SD storage.
	DefaultDevicePath = "/mnt/mmc/MUOS/gaymboiii/config/settings.pb"
	// LegacyDevicePath is the pre-cartridge settings path automatically migrated on first boot.
	LegacyDevicePath = "/mnt/mmc/MUOS/config/gaymboiii-settings.pb"
)

// TitleSummary describes a discovered game cartridge so the settings store can
// ensure every installed game has a TitlePolicy entry.
type TitleSummary struct {
	ID             string
	Title          string
	PolicyDefaults *settingspb.TitlePolicyDefaults
}

// Store owns the in-memory DeviceSettings protobuf and persists every update
// atomically to disk as binary protobuf.
type Store struct {
	mu   sync.RWMutex
	path string
	cur  *settingspb.DeviceSettings
}

// NewDefaultStore opens the canonical on-device protobuf settings store on Linux
// RG35XX Pro hardware (or an in-memory store on macOS/containers without /mnt/mmc/MUOS).
func NewDefaultStore() *Store {
	if runtime.GOOS == "linux" {
		if _, err := os.Stat("/mnt/mmc/MUOS"); err == nil {
			migrateLegacyFile(LegacyDevicePath, DefaultDevicePath)
			return Open(DefaultDevicePath)
		}
	}
	return Open("")
}

// NewStoreForDataDir opens <dataDir>/config/settings.pb (migrating from LegacyDevicePath
// when using the on-device /mnt/mmc/MUOS/gaymboiii root).
func NewStoreForDataDir(dataDir string) *Store {
	if strings.TrimSpace(dataDir) == "" {
		return NewDefaultStore()
	}
	target := filepath.Join(dataDir, "config", "settings.pb")
	if target == DefaultDevicePath {
		migrateLegacyFile(LegacyDevicePath, target)
	}
	return Open(target)
}

func migrateLegacyFile(legacyPath, targetPath string) {
	if _, err := os.Stat(targetPath); err == nil {
		return
	}
	raw, err := os.ReadFile(legacyPath)
	if err != nil || len(raw) == 0 {
		return
	}
	if err := os.MkdirAll(filepath.Dir(targetPath), 0o755); err != nil {
		return
	}
	tmp := targetPath + ".migrate.tmp"
	if err := os.WriteFile(tmp, raw, 0o600); err == nil {
		_ = os.Rename(tmp, targetPath)
	}
}

// Open loads binary protobuf settings from path (if non-empty and present) or
// initializes normalized defaults.
func Open(path string) *Store {
	cur := Default()
	if path != "" {
		if raw, err := os.ReadFile(path); err == nil && len(raw) > 0 {
			if loaded, err := UnmarshalBinary(raw); err == nil {
				cur = loaded
			}
		}
	}
	return &Store{
		path: path,
		cur:  cur,
	}
}

// Default returns a fresh normalized DeviceSettings protobuf with safe offline defaults.
func Default() *settingspb.DeviceSettings {
	return Normalize(&settingspb.DeviceSettings{
		SchemaVersion: CurrentSchemaVersion,
		Display: &settingspb.DisplaySettings{
			Theme:         settingspb.ColorTheme_COLOR_THEME_PURPLE,
			BrightnessPct: 80,
		},
		Audio: &settingspb.AudioSettings{
			VolumePct: 50,
			Muted:     false,
		},
		Clock: &settingspb.ClockSettings{},
		PlayTime: &settingspb.PlayTimePolicy{
			Bedtime: &settingspb.BedtimeWindow{
				Enabled:          false,
				StartMinuteOfDay: 20 * 60, // 20:00
				EndMinuteOfDay:   7 * 60,  // 07:00
			},
			ActiveSession: &settingspb.ActiveSession{},
		},
		Network: &settingspb.NetworkPolicy{
			Mode:                        settingspb.NetworkMode_NETWORK_MODE_OFFLINE_ONLY,
			BluetoothControllersEnabled: false,
			HomeWifi:                    &settingspb.WifiProfile{},
			UpdatePolicy:                &settingspb.UpdatePolicy{},
		},
		ParentSecurity: &settingspb.ParentSecurity{},
	})
}

// Normalize returns a deep clone with all sub-messages populated and values clamped.
func Normalize(in *settingspb.DeviceSettings) *settingspb.DeviceSettings {
	var out *settingspb.DeviceSettings
	if in == nil {
		out = &settingspb.DeviceSettings{}
	} else {
		cloned, _ := proto.Clone(in).(*settingspb.DeviceSettings)
		if cloned == nil {
			cloned = &settingspb.DeviceSettings{}
		}
		out = cloned
	}

	if out.SchemaVersion == 0 {
		out.SchemaVersion = CurrentSchemaVersion
	}

	if out.Display == nil {
		out.Display = &settingspb.DisplaySettings{}
	}
	if out.Display.Theme == settingspb.ColorTheme_COLOR_THEME_UNSPECIFIED {
		out.Display.Theme = settingspb.ColorTheme_COLOR_THEME_PURPLE
	}
	switch {
	case out.Display.BrightnessPct == 0:
		out.Display.BrightnessPct = 80
	case out.Display.BrightnessPct < 10:
		out.Display.BrightnessPct = 10
	case out.Display.BrightnessPct > 100:
		out.Display.BrightnessPct = 100
	}

	if out.Audio == nil {
		out.Audio = &settingspb.AudioSettings{}
	}
	if out.Audio.VolumePct > 100 {
		out.Audio.VolumePct = 100
	}

	if out.Clock == nil {
		out.Clock = &settingspb.ClockSettings{}
	}
	out.Clock.Timezone = strings.TrimSpace(out.Clock.Timezone)
	if out.Clock.TzOffsetMinutes < -840 {
		out.Clock.TzOffsetMinutes = -840
	} else if out.Clock.TzOffsetMinutes > 840 {
		out.Clock.TzOffsetMinutes = 840
	}

	if out.PlayTime == nil {
		out.PlayTime = &settingspb.PlayTimePolicy{}
	}
	if out.PlayTime.DailyLimitWeekdayMinutes > 1440 {
		out.PlayTime.DailyLimitWeekdayMinutes = 1440
	}
	if out.PlayTime.DailyLimitWeekendMinutes > 1440 {
		out.PlayTime.DailyLimitWeekendMinutes = 1440
	}
	if out.PlayTime.Bedtime == nil {
		out.PlayTime.Bedtime = &settingspb.BedtimeWindow{
			StartMinuteOfDay: 20 * 60,
			EndMinuteOfDay:   7 * 60,
		}
	}
	if out.PlayTime.Bedtime.StartMinuteOfDay > 1439 {
		out.PlayTime.Bedtime.StartMinuteOfDay = 1439
	}
	if out.PlayTime.Bedtime.EndMinuteOfDay > 1439 {
		out.PlayTime.Bedtime.EndMinuteOfDay = 1439
	}
	if out.PlayTime.ActiveSession == nil {
		out.PlayTime.ActiveSession = &settingspb.ActiveSession{}
	}

	if out.Network == nil {
		out.Network = &settingspb.NetworkPolicy{}
	}
	if out.Network.Mode == settingspb.NetworkMode_NETWORK_MODE_UNSPECIFIED {
		out.Network.Mode = settingspb.NetworkMode_NETWORK_MODE_OFFLINE_ONLY
	}
	if out.Network.HomeWifi == nil {
		out.Network.HomeWifi = &settingspb.WifiProfile{}
	}
	out.Network.HomeWifi.Ssid = strings.TrimSpace(out.Network.HomeWifi.Ssid)
	if out.Network.HomeWifi.Psk != "" {
		out.Network.HomeWifi.HasPsk = true
	}
	if out.Network.UpdatePolicy == nil {
		out.Network.UpdatePolicy = &settingspb.UpdatePolicy{}
	}
	out.Network.UpdatePolicy.CatalogUrl = strings.TrimSpace(out.Network.UpdatePolicy.CatalogUrl)
	out.Network.UpdatePolicy.PinnedPubkeyHex = strings.ToLower(strings.TrimSpace(out.Network.UpdatePolicy.PinnedPubkeyHex))

	if len(out.Network.UpdatePolicy.Publishers) > 0 {
		seenPub := make(map[string]struct{}, len(out.Network.UpdatePolicy.Publishers))
		dedupPub := make([]*settingspb.TrustedPublisher, 0, len(out.Network.UpdatePolicy.Publishers))
		for _, p := range out.Network.UpdatePolicy.Publishers {
			if p == nil {
				continue
			}
			id := strings.ToLower(strings.TrimSpace(p.Id))
			pubHex := strings.ToLower(strings.TrimSpace(p.Ed25519PubkeyHex))
			if id == "" || pubHex == "" {
				continue
			}
			if _, dup := seenPub[id]; dup {
				continue
			}
			seenPub[id] = struct{}{}
			p.Id = id
			p.Name = strings.TrimSpace(p.Name)
			if p.Name == "" {
				p.Name = id
			}
			p.Ed25519PubkeyHex = pubHex
			p.CatalogUrl = strings.TrimSpace(p.CatalogUrl)
			dedupPub = append(dedupPub, p)
		}
		out.Network.UpdatePolicy.Publishers = dedupPub
	}

	if out.ParentSecurity == nil {
		out.ParentSecurity = &settingspb.ParentSecurity{}
	}

	// Normalize & deduplicate per-title entries preserving order.
	if len(out.Titles) > 0 {
		seen := make(map[string]struct{}, len(out.Titles))
		dedup := make([]*settingspb.TitlePolicy, 0, len(out.Titles))
		for _, tp := range out.Titles {
			if tp == nil {
				continue
			}
			id := strings.TrimSpace(tp.Id)
			if id == "" {
				continue
			}
			if _, ok := seen[id]; ok {
				continue
			}
			seen[id] = struct{}{}
			tp.Id = id
			tp.Title = strings.TrimSpace(tp.Title)
			if tp.DailyLimitMinutes > 1440 {
				tp.DailyLimitMinutes = 1440
			}
			if tp.EarnBonusRatioPct > 500 {
				tp.EarnBonusRatioPct = 500
			}
			dedup = append(dedup, tp)
		}
		out.Titles = dedup
	}

	return out
}

// Redacted returns a deep clone safe to serve over HTTP (strips Wi-Fi PSK and PIN hash).
func Redacted(in *settingspb.DeviceSettings) *settingspb.DeviceSettings {
	out := Normalize(in)
	if out.Network.HomeWifi.Psk != "" {
		out.Network.HomeWifi.HasPsk = true
		out.Network.HomeWifi.Psk = ""
	}
	out.ParentSecurity.PinHash = ""
	return out
}

// Snapshot returns an immutable deep clone of the current settings.
func (s *Store) Snapshot() *settingspb.DeviceSettings {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return Normalize(s.cur)
}

// RedactedSnapshot returns a deep clone with secret fields redacted for API reads.
func (s *Store) RedactedSnapshot() *settingspb.DeviceSettings {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return Redacted(s.cur)
}

// Update applies mut to a cloned DeviceSettings, increments Revision, persists
// binary protobuf to disk, and returns the updated clone.
func (s *Store) Update(mut func(*settingspb.DeviceSettings)) (*settingspb.DeviceSettings, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	next := Normalize(s.cur)
	if mut != nil {
		mut(next)
	}
	next = Normalize(next)
	next.Revision = s.cur.Revision + 1
	next.UpdatedAtUnixSec = time.Now().Unix()

	if err := s.persistLocked(next); err != nil {
		return nil, err
	}
	s.cur = next
	return Normalize(next), nil
}

// Replace overwrites settings from an externally submitted protobuf (e.g. from the
// Parent Web UI or a .pb upload), preserving redacted secrets when omitted.
func (s *Store) Replace(incoming *settingspb.DeviceSettings) (*settingspb.DeviceSettings, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	next := Normalize(incoming)

	// Preserve stored Wi-Fi passphrase when client sends redacted {has_psk: true, psk: ""}.
	if next.Network.HomeWifi.Psk == "" && next.Network.HomeWifi.HasPsk &&
		next.Network.HomeWifi.Ssid == s.cur.Network.HomeWifi.Ssid {
		next.Network.HomeWifi.Psk = s.cur.Network.HomeWifi.Psk
	}
	if next.Network.HomeWifi.Ssid == "" {
		next.Network.HomeWifi.Psk = ""
		next.Network.HomeWifi.HasPsk = false
	}

	// Never overwrite ParentSecurity via generic Replace; passcodes are managed exclusively
	// through dedicated authenticated RPCs (SetParentPasscode).
	next.ParentSecurity.PinEnabled = s.cur.ParentSecurity.PinEnabled
	next.ParentSecurity.PinHash = s.cur.ParentSecurity.PinHash

	// Preserve any built-in publisher's immutable pubkey/builtin flag if present in current state.
	for _, curPub := range s.cur.Network.UpdatePolicy.Publishers {
		if !curPub.Builtin {
			continue
		}
		found := false
		for _, np := range next.Network.UpdatePolicy.Publishers {
			if np.Id == curPub.Id {
				np.Ed25519PubkeyHex = curPub.Ed25519PubkeyHex
				np.Builtin = true
				found = true
				break
			}
		}
		if !found {
			cp, _ := proto.Clone(curPub).(*settingspb.TrustedPublisher)
			next.Network.UpdatePolicy.Publishers = append([]*settingspb.TrustedPublisher{cp}, next.Network.UpdatePolicy.Publishers...)
		}
	}

	next.SchemaVersion = CurrentSchemaVersion
	next.Revision = s.cur.Revision + 1
	next.UpdatedAtUnixSec = time.Now().Unix()

	if err := s.persistLocked(next); err != nil {
		return nil, err
	}
	s.cur = next
	return Normalize(next), nil
}

// SyncTitles ensures every discovered installed game has an entry in DeviceSettings.Titles
// while preserving any existing parent overrides (enabled, daily limit, exempt).
func (s *Store) SyncTitles(discovered []TitleSummary) {
	if len(discovered) == 0 {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	existing := make(map[string]*settingspb.TitlePolicy, len(s.cur.Titles))
	for _, tp := range s.cur.Titles {
		existing[tp.Id] = tp
	}

	changed := false
	merged := make([]*settingspb.TitlePolicy, 0, len(discovered)+len(s.cur.Titles))
	seen := make(map[string]struct{}, len(discovered))

	for _, d := range discovered {
		id := strings.TrimSpace(d.ID)
		if id == "" {
			continue
		}
		seen[id] = struct{}{}
		if prev, ok := existing[id]; ok {
			cp, _ := proto.Clone(prev).(*settingspb.TitlePolicy)
			if cp.Title == "" && d.Title != "" {
				cp.Title = d.Title
				changed = true
			}
			merged = append(merged, cp)
		} else {
			tp := &settingspb.TitlePolicy{
				Id:      id,
				Title:   d.Title,
				Enabled: true,
			}
			if d.PolicyDefaults != nil {
				tp.ExemptFromDailyLimit = d.PolicyDefaults.ExemptFromDailyLimit
				tp.EarnBonusRatioPct = d.PolicyDefaults.EarnBonusRatioPct
				tp.DailyLimitMinutes = d.PolicyDefaults.DailyLimitMinutes
			}
			merged = append(merged, tp)
			changed = true
		}
	}
	// Keep any policies for titles not currently discovered so uninstalling/swapping doesn't wipe rules.
	for _, tp := range s.cur.Titles {
		if _, ok := seen[tp.Id]; !ok {
			cp, _ := proto.Clone(tp).(*settingspb.TitlePolicy)
			merged = append(merged, cp)
		}
	}
	if !changed {
		return
	}
	next := Normalize(s.cur)
	next.Titles = merged
	next.Revision = s.cur.Revision + 1
	next.UpdatedAtUnixSec = time.Now().Unix()
	if err := s.persistLocked(next); err == nil {
		s.cur = next
	}
}

// IsTitleEnabled reports whether cartridge id is enabled in DeviceSettings.Titles
// (defaults to true if no explicit TitlePolicy exists yet).
func IsTitleEnabled(ds *settingspb.DeviceSettings, id string) bool {
	if ds == nil {
		return true
	}
	for _, tp := range ds.Titles {
		if tp != nil && tp.Id == id {
			return tp.Enabled
		}
	}
	return true
}

// EnsurePublishers ensures built-in default publishers exist in DeviceSettings.Network.UpdatePolicy.Publishers
// without overwriting parent edits or additional third-party publishers.
func (s *Store) EnsurePublishers(builtins []*settingspb.TrustedPublisher) {
	if len(builtins) == 0 {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	existing := make(map[string]int, len(s.cur.Network.UpdatePolicy.Publishers))
	for i, p := range s.cur.Network.UpdatePolicy.Publishers {
		existing[p.Id] = i
	}
	next := Normalize(s.cur)
	changed := false
	for _, b := range builtins {
		if b == nil || strings.TrimSpace(b.Id) == "" || strings.TrimSpace(b.Ed25519PubkeyHex) == "" {
			continue
		}
		if idx, ok := existing[b.Id]; ok {
			p := next.Network.UpdatePolicy.Publishers[idx]
			if !p.Builtin || p.Ed25519PubkeyHex != strings.ToLower(strings.TrimSpace(b.Ed25519PubkeyHex)) {
				p.Builtin = true
				p.Ed25519PubkeyHex = strings.ToLower(strings.TrimSpace(b.Ed25519PubkeyHex))
				changed = true
			}
			curURL := strings.TrimSpace(p.CatalogUrl)
			if (curURL == "" || config.DefaultCatalog().IsLegacyURL(curURL)) && strings.TrimSpace(b.CatalogUrl) != "" {
				p.CatalogUrl = strings.TrimSpace(b.CatalogUrl)
				changed = true
			}
			continue
		}
		cp, _ := proto.Clone(b).(*settingspb.TrustedPublisher)
		next.Network.UpdatePolicy.Publishers = append([]*settingspb.TrustedPublisher{cp}, next.Network.UpdatePolicy.Publishers...)
		changed = true
	}
	if !changed {
		return
	}
	next = Normalize(next)
	next.Revision = s.cur.Revision + 1
	next.UpdatedAtUnixSec = time.Now().Unix()
	if err := s.persistLocked(next); err == nil {
		s.cur = next
	}
}

func (s *Store) persistLocked(val *settingspb.DeviceSettings) error {
	if s.path == "" {
		return nil
	}
	raw, err := MarshalBinary(val)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(s.path), 0o755); err != nil {
		return fmt.Errorf("create settings dir: %w", err)
	}
	tmp := s.path + ".tmp"
	if err := os.WriteFile(tmp, raw, 0o600); err != nil {
		return fmt.Errorf("write temp settings pb: %w", err)
	}
	if err := os.Rename(tmp, s.path); err != nil {
		_ = os.Remove(tmp)
		return fmt.Errorf("rename settings pb: %w", err)
	}
	return nil
}

// MarshalBinary serializes DeviceSettings into deterministic binary protobuf wire format.
func MarshalBinary(in *settingspb.DeviceSettings) ([]byte, error) {
	return proto.MarshalOptions{Deterministic: true}.Marshal(Normalize(in))
}

// UnmarshalBinary decodes binary protobuf wire bytes into a normalized DeviceSettings.
func UnmarshalBinary(raw []byte) (*settingspb.DeviceSettings, error) {
	msg := &settingspb.DeviceSettings{}
	if err := proto.Unmarshal(raw, msg); err != nil {
		return nil, fmt.Errorf("unmarshal settings protobuf: %w", err)
	}
	return Normalize(msg), nil
}

// MarshalJSON serializes DeviceSettings into canonical ProtoJSON (camelCase fields,
// all fields emitted so Web UIs see the full schema immediately).
func MarshalJSON(in *settingspb.DeviceSettings) ([]byte, error) {
	return protojson.MarshalOptions{
		EmitUnpopulated: true,
		UseProtoNames:   false,
	}.Marshal(Normalize(in))
}

// UnmarshalJSON parses canonical ProtoJSON into a normalized DeviceSettings.
func UnmarshalJSON(raw []byte) (*settingspb.DeviceSettings, error) {
	msg := &settingspb.DeviceSettings{}
	if err := (protojson.UnmarshalOptions{DiscardUnknown: true}).Unmarshal(raw, msg); err != nil {
		return nil, fmt.Errorf("unmarshal settings protojson: %w", err)
	}
	return Normalize(msg), nil
}

// ThemeIDFromProto converts a ColorTheme enum into artwork.ThemeID.
func ThemeIDFromProto(t settingspb.ColorTheme) artwork.ThemeID {
	switch t {
	case settingspb.ColorTheme_COLOR_THEME_RUBY:
		return artwork.ThemeRuby
	case settingspb.ColorTheme_COLOR_THEME_TEAL:
		return artwork.ThemeTeal
	case settingspb.ColorTheme_COLOR_THEME_STEALTH:
		return artwork.ThemeStealth
	case settingspb.ColorTheme_COLOR_THEME_FOREST:
		return artwork.ThemeForest
	default:
		return artwork.ThemePurple
	}
}

// ThemeProtoFromID converts an artwork.ThemeID or string into ColorTheme.
func ThemeProtoFromID(id artwork.ThemeID) settingspb.ColorTheme {
	switch strings.ToLower(strings.TrimSpace(string(id))) {
	case string(artwork.ThemeRuby), "color_theme_ruby":
		return settingspb.ColorTheme_COLOR_THEME_RUBY
	case string(artwork.ThemeTeal), "color_theme_teal":
		return settingspb.ColorTheme_COLOR_THEME_TEAL
	case string(artwork.ThemeStealth), "color_theme_stealth":
		return settingspb.ColorTheme_COLOR_THEME_STEALTH
	case string(artwork.ThemeForest), "color_theme_forest":
		return settingspb.ColorTheme_COLOR_THEME_FOREST
	default:
		return settingspb.ColorTheme_COLOR_THEME_PURPLE
	}
}
