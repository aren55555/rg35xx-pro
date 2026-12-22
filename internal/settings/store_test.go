package settings

import (
	"path/filepath"
	"testing"

	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

func TestBinaryAndProtoJSONRoundTrip(t *testing.T) {
	orig := Default()
	orig.Display.Theme = settingspb.ColorTheme_COLOR_THEME_TEAL
	orig.Display.BrightnessPct = 90
	orig.Audio.VolumePct = 65
	orig.Audio.Muted = true
	orig.Clock.Timezone = "America/Los_Angeles"
	orig.Clock.TzOffsetMinutes = 480
	orig.Clock.LastSyncedUnixSec = 1797800000
	orig.PlayTime.DailyLimitWeekdayMinutes = 45
	orig.PlayTime.DailyLimitWeekendMinutes = 90
	orig.PlayTime.Bedtime.Enabled = true
	orig.PlayTime.Bedtime.StartMinuteOfDay = 20*60 + 30
	orig.PlayTime.Bedtime.EndMinuteOfDay = 7 * 60
	orig.PlayTime.ActiveSession.ExpiresUnixSec = 1797803600
	orig.Network.Mode = settingspb.NetworkMode_NETWORK_MODE_LAN_COOP
	orig.Network.BluetoothControllersEnabled = true
	orig.Network.HomeWifi.Ssid = "HomeNet"
	orig.Network.HomeWifi.Psk = "super-secret"
	orig.Network.UpdatePolicy.CatalogUrl = "https://example.com/catalog.json"
	orig.Titles = []*settingspb.TitlePolicy{
		{Id: "mount-diablo", Title: "Mt. Diablo", Enabled: true, DailyLimitMinutes: 45},
		{Id: "times-table", Title: "Times Table", Enabled: true, ExemptFromDailyLimit: true, EarnBonusRatioPct: 50},
	}

	// Binary protobuf round-trip.
	bin, err := MarshalBinary(orig)
	if err != nil {
		t.Fatalf("MarshalBinary: %v", err)
	}
	fromBin, err := UnmarshalBinary(bin)
	if err != nil {
		t.Fatalf("UnmarshalBinary: %v", err)
	}
	if !proto.Equal(Normalize(orig), fromBin) {
		t.Fatalf("binary round-trip mismatch:\ngot:  %v\nwant: %v", fromBin, orig)
	}

	// Canonical ProtoJSON round-trip.
	js, err := MarshalJSON(orig)
	if err != nil {
		t.Fatalf("MarshalJSON: %v", err)
	}
	fromJSON, err := UnmarshalJSON(js)
	if err != nil {
		t.Fatalf("UnmarshalJSON: %v", err)
	}
	if !proto.Equal(Normalize(orig), fromJSON) {
		t.Fatalf("protojson round-trip mismatch:\ngot:  %v\nwant: %v", fromJSON, orig)
	}
}

func TestStorePersistenceRedactionAndSecretPreservation(t *testing.T) {
	pbPath := filepath.Join(t.TempDir(), "gaymboiii-settings.pb")
	st := Open(pbPath)

	// Save initial settings with a Wi-Fi PSK and title list.
	_, err := st.Update(func(ds *settingspb.DeviceSettings) {
		ds.Display.Theme = settingspb.ColorTheme_COLOR_THEME_RUBY
		ds.Network.HomeWifi.Ssid = "FamilyWiFi"
		ds.Network.HomeWifi.Psk = "my-secret-pass"
		ds.ParentSecurity.PinEnabled = true
		ds.ParentSecurity.PinHash = "argon2id$hash"
	})
	if err != nil {
		t.Fatalf("Update: %v", err)
	}

	// Re-open from disk and confirm binary persistence survived.
	reopened := Open(pbPath)
	snap := reopened.Snapshot()
	if snap.Display.Theme != settingspb.ColorTheme_COLOR_THEME_RUBY {
		t.Fatalf("theme = %v, want RUBY", snap.Display.Theme)
	}
	if snap.Network.HomeWifi.Psk != "my-secret-pass" || !snap.Network.HomeWifi.HasPsk {
		t.Fatalf("wifi psk lost across disk reload: %+v", snap.Network.HomeWifi)
	}

	// RedactedSnapshot must clear secrets while preserving HasPsk.
	redacted := reopened.RedactedSnapshot()
	if redacted.Network.HomeWifi.Psk != "" || !redacted.Network.HomeWifi.HasPsk {
		t.Fatalf("expected redacted psk='' with has_psk=true, got %+v", redacted.Network.HomeWifi)
	}
	if redacted.ParentSecurity.PinHash != "" || !redacted.ParentSecurity.PinEnabled {
		t.Fatalf("expected redacted pin_hash='' with pin_enabled=true, got %+v", redacted.ParentSecurity)
	}

	// Submitting the redacted payload back via Replace must preserve the stored PSK & PinHash!
	redacted.PlayTime.DailyLimitWeekdayMinutes = 60
	updated, err := reopened.Replace(redacted)
	if err != nil {
		t.Fatalf("Replace: %v", err)
	}
	if updated.Network.HomeWifi.Psk != "my-secret-pass" {
		t.Fatalf("expected stored PSK preserved when client sends redacted payload, got %q", updated.Network.HomeWifi.Psk)
	}
	if updated.ParentSecurity.PinHash != "argon2id$hash" {
		t.Fatalf("expected stored PinHash preserved, got %q", updated.ParentSecurity.PinHash)
	}
	if updated.PlayTime.DailyLimitWeekdayMinutes != 60 || updated.Revision != 2 {
		t.Fatalf("unexpected updated state: weekday=%d rev=%d", updated.PlayTime.DailyLimitWeekdayMinutes, updated.Revision)
	}
}

func TestSyncTitlesAndThemeHelpers(t *testing.T) {
	st := Open("")
	st.SyncTitles([]TitleSummary{
		{ID: "mount-diablo", Title: "Mt. Diablo"},
		{ID: "times-table", Title: "Times Table"},
	})
	_, _ = st.Update(func(ds *settingspb.DeviceSettings) {
		ds.Titles[1].ExemptFromDailyLimit = true
	})
	// Re-sync with a new 3rd title; existing exempt rule must remain intact.
	st.SyncTitles([]TitleSummary{
		{ID: "mount-diablo", Title: "Mt. Diablo"},
		{ID: "times-table", Title: "Times Table"},
		{ID: "flag-quiz", Title: "Flag Quiz"},
	})
	snap := st.Snapshot()
	if len(snap.Titles) != 3 {
		t.Fatalf("len(Titles) = %d, want 3", len(snap.Titles))
	}
	if !snap.Titles[1].ExemptFromDailyLimit {
		t.Fatal("expected existing ExemptFromDailyLimit preserved after SyncTitles")
	}

	if ThemeIDFromProto(ThemeProtoFromID(artwork.ThemeStealth)) != artwork.ThemeStealth {
		t.Fatal("theme proto helper round-trip failed")
	}
}
