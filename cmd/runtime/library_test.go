package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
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
