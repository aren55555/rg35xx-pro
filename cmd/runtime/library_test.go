package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestDiscoverLibraryEntriesAndShelfNavigation(t *testing.T) {
	tmp := t.TempDir()
	diabloDir := filepath.Join(tmp, "mount-diablo")
	if err := os.MkdirAll(diabloDir, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(diabloDir, "manifest.json"), []byte(`{"id":"mount-diablo","title":"Mt. Diablo","entrypoint":"elm.js"}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(diabloDir, "elm.js"), []byte("// bundle"), 0o644); err != nil {
		t.Fatal(err)
	}

	entries := discoverLibraryEntries(tmp, "")
	if len(entries) != 3 {
		t.Fatalf("expected 3 shelf slots (1 game + 2 coming-soon), got %d", len(entries))
	}
	if entries[0].Title != "Mt. Diablo" || entries[0].ComingSoon || entries[0].Cover == nil {
		t.Fatalf("unexpected first entry: %+v", entries[0])
	}
	if !entries[1].ComingSoon || !entries[2].ComingSoon {
		t.Fatalf("expected slots 1 and 2 to be coming-soon, got %+v %+v", entries[1], entries[2])
	}

	lib := newLibraryUI(entries)
	synth := audio.New(44100)
	now := time.Date(2026, 12, 19, 23, 30, 0, 0, time.UTC)

	// Move right to Coming Soon slot and press A -> shows toast, does not launch.
	if got := lib.HandleInput(sdl.InputState{Right: true}, synth, now); got != nil {
		t.Fatalf("expected nil launch on Right, got %+v", got)
	}
	lib.HandleInput(sdl.InputState{}, synth, now.Add(20*time.Millisecond))
	if lib.selected != 1 {
		t.Fatalf("expected selected=1, got %d", lib.selected)
	}
	if got := lib.HandleInput(sdl.InputState{A: true}, synth, now.Add(40*time.Millisecond)); got != nil {
		t.Fatalf("expected nil launch on Coming Soon slot, got %+v", got)
	}
	if lib.toastText == "" {
		t.Fatal("expected toast message when selecting Coming Soon slot")
	}
	lib.HandleInput(sdl.InputState{}, synth, now.Add(60*time.Millisecond))

	// Move back left to Mt. Diablo and press A -> launches Mt. Diablo!
	lib.HandleInput(sdl.InputState{Left: true}, synth, now.Add(80*time.Millisecond))
	lib.HandleInput(sdl.InputState{}, synth, now.Add(100*time.Millisecond))
	launched := lib.HandleInput(sdl.InputState{A: true}, synth, now.Add(120*time.Millisecond))
	if launched == nil || launched.Title != "Mt. Diablo" {
		t.Fatalf("expected launched Mt. Diablo, got %+v", launched)
	}

	// Render full 384x240 library screen with battery badge and confirm rich pixel coverage.
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 92, Brightness: 204, VolumePct: 60}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.refreshHardwareStatus()

	canvas := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	lib.Draw(canvas, menu, now.Add(150*time.Millisecond))
	if canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight*3/4 {
		t.Fatalf("expected rich full-frame library rendering, got %d non-black pixels", canvas.NonBlackPixels())
	}

	if previewPath := os.Getenv("RG_LIBRARY_PREVIEW_PNG"); previewPath != "" {
		img := image.NewRGBA(image.Rect(0, 0, canvas.Width, canvas.Height))
		copy(img.Pix, canvas.Pix)
		if err := os.MkdirAll(filepath.Dir(previewPath), 0o755); err != nil {
			t.Fatal(err)
		}
		f, err := os.Create(previewPath)
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = f.Close() }()
		if err := png.Encode(f, img); err != nil {
			t.Fatal(err)
		}
	}
}

func TestDiscoverCartridgeEntriesPolicyFilteringAndHotReload(t *testing.T) {
	pub, priv, err := cartridge.GenerateKeypair()
	if err != nil {
		t.Fatal(err)
	}
	kr := cartridge.Keyring{
		Publishers: []*settingspb.TrustedPublisher{
			{Id: "test", Name: "Test", Ed25519PubkeyHex: cartridge.PublicKeyHex(pub), Enabled: true},
		},
	}

	dataDir := filepath.Join(t.TempDir(), "gaymboiii")
	store := cartridge.OpenStore(dataDir)
	st := settings.NewStoreForDataDir(dataDir)

	installGame := func(id, title string, weight int32, exempt bool) {
		t.Helper()
		src := t.TempDir()
		ep := filepath.Join(src, "elm.js")
		cov := filepath.Join(src, "cover.png")
		_ = os.WriteFile(ep, []byte("// "+id), 0o644)
		_ = os.WriteFile(cov, []byte("not-a-png-triggers-monogram"), 0o644)
		arc := filepath.Join(t.TempDir(), id+".gbcart.tar.gz")
		if _, _, err := cartridge.Pack(cartridge.PackOptions{
			Spec: cartridge.Spec{
				ID:             id,
				Title:          title,
				Version:        "1.0.0",
				VersionCode:    1,
				ESRBRating:     "E",
				Runtime:        "elm-canvas-v1",
				Entrypoint:     "elm.js",
				Cover:          "cover.png",
				SortWeight:     weight,
				PolicyDefaults: cartridge.PolicyDefaultsSpec{ExemptFromDailyLimit: exempt},
			},
			Files: []cartridge.PayloadFile{
				{RelPath: "elm.js", DiskPath: ep},
				{RelPath: "cover.png", DiskPath: cov},
			},
			PublisherID: "test",
			PrivateKey:  priv,
		}, arc); err != nil {
			t.Fatalf("Pack %s: %v", id, err)
		}
		if _, _, err := store.InstallArchiveFile(arc, kr, cartridge.VerifyOptions{}); err != nil {
			t.Fatalf("Install %s: %v", id, err)
		}
	}

	installGame("alpha", "Alpha Quest", 0, false)
	installGame("flagship", "Flagship Hero", -100, false)
	installGame("math", "Math Drills", 0, true)

	_, summaries := discoverCartridgeEntries(store, nil, "", "")
	st.SyncTitles(summaries)
	entries, _ := discoverCartridgeEntries(store, st.Snapshot(), "", "")

	// SortWeight -100 comes first, then alphabetical (Alpha Quest, Math Drills), plus 1 Coming Soon slot.
	if len(entries) != 4 || entries[0].ID != "flagship" || entries[1].ID != "alpha" || entries[2].ID != "math" || !entries[3].ComingSoon {
		t.Fatalf("unexpected sorted shelf: %+v", entries)
	}

	// Highlight "math" (index 2), then disable "alpha" via settings -> hot-reload must keep "math" selected!
	lib := newLibraryUI(entries)
	lib.selected = 2
	_, _ = st.Update(func(ds *settingspb.DeviceSettings) {
		for _, tp := range ds.Titles {
			if tp.Id == "alpha" {
				tp.Enabled = false
			}
		}
	})
	filtered, _ := discoverCartridgeEntries(store, st.Snapshot(), "", "")
	lib.SetEntries(filtered)
	if len(lib.entries) != 3 || lib.entries[lib.selected].ID != "math" {
		t.Fatalf("hot-reload failed to filter or preserve selection: len=%d sel=%d id=%q",
			len(lib.entries), lib.selected, lib.entries[lib.selected].ID)
	}
}
