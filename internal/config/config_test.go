package config

import (
	"path/filepath"
	"strings"
	"testing"
)

func TestLoadRepoConfigs(t *testing.T) {
	dev, games, err := LoadAll(filepath.Join("..", "..", "config"))
	if err != nil {
		t.Fatalf("LoadAll repo configs failed: %v", err)
	}
	if dev.Device.Name != "rg35xx-pro" {
		t.Errorf("got device.name = %q, want rg35xx-pro", dev.Device.Name)
	}
	if dev.Network.WifiEnabled || dev.Network.BluetoothEnabled {
		t.Errorf("expected both Wi-Fi and Bluetooth disabled in V1 config, got wifi=%v bt=%v",
			dev.Network.WifiEnabled, dev.Network.BluetoothEnabled)
	}
	if dev.OS.IsPinned() {
		t.Logf("OS image is pinned: %s", dev.OS.ImageURL)
	}
	if len(games.EnabledGames()) == 0 {
		t.Fatal("expected at least one enabled game in repo config/games.toml")
	}
	if games.Games[0].ID != "mount-diablo" {
		t.Errorf("got first game id = %q, want mount-diablo", games.Games[0].ID)
	}
}

func TestParseDeviceValidPinned(t *testing.T) {
	raw := `
[device]
name = "rg35xx-pro"
arch = "linux/arm64"
screen_width = 640
screen_height = 480

[os]
name = "muos"
image_url = "https://releases.example.com/muOS-RG35XXPRO.img.gz"
image_sha256 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

[network]
wifi_enabled = false
bluetooth_enabled = true

[safety]
max_disk_size_gb = 128
require_removable = true
require_external = true
`
	cfg, err := ParseDevice([]byte(raw))
	if err != nil {
		t.Fatalf("ParseDevice failed: %v", err)
	}
	if !cfg.OS.IsPinned() {
		t.Fatal("expected OS.IsPinned() to be true")
	}
	if want := int64(128) << 30; cfg.Safety.MaxDiskSizeBytes() != want {
		t.Errorf("got MaxDiskSizeBytes = %d, want %d", cfg.Safety.MaxDiskSizeBytes(), want)
	}
}

func TestParseDeviceInvalid(t *testing.T) {
	base := `
[device]
name = "rg35xx-pro"
arch = "linux/arm64"
screen_width = 640
screen_height = 480

[os]
name = "muos"
image_url = ""
image_sha256 = ""

[network]
wifi_enabled = false
bluetooth_enabled = false

[safety]
max_disk_size_gb = 128
require_removable = true
require_external = true
`
	tests := []struct {
		name    string
		mutate  func(string) string
		wantErr string
	}{
		{
			name:    "unknown key rejected",
			mutate:  func(s string) string { return s + "\nextra_key = true\n" },
			wantErr: "unknown TOML keys",
		},
		{
			name: "missing sha256 when url set",
			mutate: func(s string) string {
				return strings.Replace(s, `image_url = ""`, `image_url = "https://example.com/muos.img.gz"`, 1)
			},
			wantErr: "both be empty or both be set",
		},
		{
			name: "http url rejected",
			mutate: func(s string) string {
				s = strings.Replace(s, `image_url = ""`, `image_url = "http://example.com/muos.img.gz"`, 1)
				return strings.Replace(s, `image_sha256 = ""`, `image_sha256 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"`, 1)
			},
			wantErr: "valid https:// URL",
		},
		{
			name: "short sha256 rejected",
			mutate: func(s string) string {
				s = strings.Replace(s, `image_url = ""`, `image_url = "https://example.com/muos.img.gz"`, 1)
				return strings.Replace(s, `image_sha256 = ""`, `image_sha256 = "deadbeef"`, 1)
			},
			wantErr: "64 lowercase hex",
		},
		{
			name: "oversized safety cap rejected",
			mutate: func(s string) string {
				return strings.Replace(s, `max_disk_size_gb = 128`, `max_disk_size_gb = 2048`, 1)
			},
			wantErr: "safety.max_disk_size_gb",
		},
		{
			name: "require_removable false rejected",
			mutate: func(s string) string {
				return strings.Replace(s, `require_removable = true`, `require_removable = false`, 1)
			},
			wantErr: "safety.require_removable must be true",
		},
		{
			name: "require_external false rejected",
			mutate: func(s string) string {
				return strings.Replace(s, `require_external = true`, `require_external = false`, 1)
			},
			wantErr: "safety.require_external must be true",
		},
		{
			name: "invalid arch rejected",
			mutate: func(s string) string {
				return strings.Replace(s, `arch = "linux/arm64"`, `arch = "arm64"`, 1)
			},
			wantErr: "device.arch",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := ParseDevice([]byte(tc.mutate(base)))
			if err == nil {
				t.Fatalf("expected error containing %q, got nil", tc.wantErr)
			}
			if !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("got error %q, want substring %q", err.Error(), tc.wantErr)
			}
		})
	}
}

func TestParseGamesInvalid(t *testing.T) {
	tests := []struct {
		name    string
		toml    string
		wantErr string
	}{
		{
			name:    "empty games list",
			toml:    ``,
			wantErr: "at least one [[games]] entry",
		},
		{
			name: "unknown key",
			toml: `
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"
entrypoint = "elm.js"
enabled = true
bogus = 1
`,
			wantErr: "unknown TOML keys",
		},
		{
			name: "duplicate game id",
			toml: `
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"
entrypoint = "elm.js"
enabled = true

[[games]]
id = "mount-diablo"
title = "Mount Diablo 2"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"
entrypoint = "elm.js"
enabled = false
`,
			wantErr: "duplicated",
		},
		{
			name: "path traversal in entrypoint",
			toml: `
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"
entrypoint = "../etc/passwd"
enabled = true
`,
			wantErr: "must not escape",
		},
		{
			name: "unsupported runtime",
			toml: `
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "electron"
entrypoint = "index.js"
enabled = true
`,
			wantErr: "unsupported",
		},
		{
			name: "no enabled games",
			toml: `
[[games]]
id = "mount-diablo"
title = "Mount Diablo"
repo = "https://github.com/aren55555/diablo-game.git"
ref = "main"
runtime = "elm-canvas-v1"
entrypoint = "elm.js"
enabled = false
`,
			wantErr: "at least one game must have enabled = true",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := ParseGames([]byte(tc.toml))
			if err == nil {
				t.Fatalf("expected error containing %q, got nil", tc.wantErr)
			}
			if !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("got error %q, want substring %q", err.Error(), tc.wantErr)
			}
		})
	}
}

func TestDefaultCatalogAndLoadRepoCatalog(t *testing.T) {
	fromDisk, err := LoadCatalog(filepath.Join("..", "..", "config", "catalog.toml"))
	if err != nil {
		t.Fatalf("LoadCatalog repo config failed: %v", err)
	}
	embedded := DefaultCatalog()
	if embedded.Domain != fromDisk.Catalog.Domain {
		t.Fatalf("embedded domain %q != disk domain %q", embedded.Domain, fromDisk.Catalog.Domain)
	}
	if embedded.Domain == "" {
		t.Fatal("expected non-empty catalog domain")
	}
	wantSite := "https://" + embedded.Domain + "/"
	wantFeed := "https://" + embedded.Domain + "/feed.xml"
	wantNS := "https://" + embedded.Domain + "/ns/cartridge/1.0"
	if got := embedded.SiteURL(); got != wantSite {
		t.Errorf("SiteURL() = %q, want %q", got, wantSite)
	}
	if got := embedded.FeedURL(); got != wantFeed {
		t.Errorf("FeedURL() = %q, want %q", got, wantFeed)
	}
	if got := embedded.RSSNamespace(); got != wantNS {
		t.Errorf("RSSNamespace() = %q, want %q", got, wantNS)
	}
	if embedded.IsLegacyURL(wantFeed) {
		t.Errorf("current feed URL %q should not be treated as legacy", wantFeed)
	}
	for _, legacy := range embedded.LegacyDomains {
		if !embedded.IsLegacyURL("https://" + legacy + "/feed.xml") {
			t.Errorf("expected legacy domain %q to match IsLegacyURL", legacy)
		}
	}
}

func TestParseCatalogInvalid(t *testing.T) {
	tests := []struct {
		name    string
		toml    string
		wantErr string
	}{
		{
			name:    "empty domain",
			toml:    "[catalog]\ndomain = \"\"\n",
			wantErr: "catalog.domain is required",
		},
		{
			name:    "scheme prefix rejected",
			toml:    "[catalog]\ndomain = \"https://games.example.com\"\n",
			wantErr: "bare hostname",
		},
		{
			name:    "path rejected",
			toml:    "[catalog]\ndomain = \"games.example.com/feed\"\n",
			wantErr: "bare hostname",
		},
		{
			name:    "single label rejected",
			toml:    "[catalog]\ndomain = \"localhost\"\n",
			wantErr: "valid hostname",
		},
		{
			name:    "unknown key rejected",
			toml:    "[catalog]\ndomain = \"games.example.com\"\nextra = true\n",
			wantErr: "unknown catalog.toml keys",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := ParseCatalog([]byte(tc.toml))
			if err == nil {
				t.Fatalf("expected error containing %q, got nil", tc.wantErr)
			}
			if !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("got error %q, want substring %q", err.Error(), tc.wantErr)
			}
		})
	}
}
