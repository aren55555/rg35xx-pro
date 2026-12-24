package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestTimesTableWasmGameBootsAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "times-table", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Times Table WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  42,
		Theme: "teal",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(times-table): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	frame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("initial Step: %v", err)
	}
	if len(frame.Draws) < 120 {
		t.Fatalf("expected rich 10x10 table + wheel draw commands (>= 120), got %d", len(frame.Draws))
	}

	// Verify top bar shows "TIMES TABLE" and "0/81", and header cells show "10".
	foundTitle, foundProg, foundTen := false, false, false
	for _, d := range frame.Draws {
		if d.Kind == elmhost.CmdText {
			if d.Str == "TIMES TABLE" {
				foundTitle = true
			}
			if d.Str == "0/81" {
				foundProg = true
			}
			if d.Str == "10" {
				foundTen = true
			}
		}
	}
	if !foundTitle || !foundProg || !foundTen {
		t.Fatalf("missing expected UI text draws: title=%v prog=%v ten=%v", foundTitle, foundProg, foundTen)
	}

	pulse := func(pad elmhost.PadState) []string {
		var sfx []string
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		sfx = append(sfx, f.SFX...)
		if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
			t.Fatal(err)
		}
		f, err = host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		sfx = append(sfx, f.SFX...)
		frame = f
		return sfx
	}

	// Seed 42's first prompt is 8 X 5 = 40. Spin tens wheel to 4, then press A (even with Up aliased)
	// and verify the wheel does NOT increment before checking and progress advances to 1/81 with coin SFX.
	for i := range 4 {
		sfx := pulse(elmhost.PadState{Up: true})
		if i == 0 && !slices.Contains(sfx, "ui_move") {
			t.Errorf("expected ui_move SFX when spinning digit wheel Up, got %v", sfx)
		}
	}
	submitSFX := pulse(elmhost.PadState{A: true, Up: true})
	if !slices.Contains(submitSFX, "coin") {
		t.Fatalf("expected 'coin' SFX on correct answer 40 (8 X 5), got %v", submitSFX)
	}
	foundSolvedOne := false
	for _, d := range frame.Draws {
		if d.Kind == elmhost.CmdText && d.Str == "1/81" {
			foundSolvedOne = true
		}
	}
	if !foundSolvedOne {
		t.Fatalf("expected progress to advance to 1/81 after submitting correct answer 40")
	}

	// Test X music toggle -> "hub", then X again -> "none".
	_ = pulse(elmhost.PadState{X: true})
	if host.MusicTrack() != "hub" {
		t.Fatalf("expected X to enable 'hub' music, got %q", host.MusicTrack())
	}
	_ = pulse(elmhost.PadState{X: true})
	if host.MusicTrack() != "none" {
		t.Fatalf("expected second X to mute music to 'none', got %q", host.MusicTrack())
	}

	rend.Render(frame.Draws)
	if rend.Canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight*3/4 {
		t.Fatalf("expected full rendered frame, got %d lit pixels", rend.Canvas.NonBlackPixels())
	}

	// Memory soak check (300 frames)
	_, _, memBefore := host.AllocStats()
	for range 300 {
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step: %v", err)
		}
	}
	_, _, memAfter := host.AllocStats()
	if memAfter > memBefore+256*1024 {
		t.Fatalf("Times Table WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}

	previewDir := os.Getenv("RG_TIMESTABLE_PREVIEW_DIR")
	if previewDir == "" {
		return
	}
	if err := os.MkdirAll(previewDir, 0o755); err != nil {
		t.Fatal(err)
	}
	saveCanvas := func(name string, c *fb.Canvas) {
		img := image.NewRGBA(image.Rect(0, 0, c.Width, c.Height))
		copy(img.Pix, c.Pix)
		f, err := os.Create(filepath.Join(previewDir, name))
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = f.Close() }()
		if err := png.Encode(f, img); err != nil {
			t.Fatal(err)
		}
	}
	saveCanvas("timestable-teal.png", rend.Canvas)

	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir)
	ttIdx := -1
	for i, e := range entries {
		if e.ID == "times-table" {
			ttIdx = i
			break
		}
	}
	if ttIdx < 0 {
		t.Fatalf("expected times-table in library, got %+v", entries)
	}
	if entries[ttIdx].Runtime != settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_WASM_CANVAS_V1 {
		t.Fatalf("expected times-table runtime wasm-canvas-v1, got %v", entries[ttIdx].Runtime)
	}
	lib := newLibraryUI(entries)
	lib.selected = ttIdx
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 91, Brightness: 204, VolumePct: 60}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	themes := newThemeStore()
	defer themes.Close()
	themes.Set(artwork.ThemeTeal)
	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.SetThemeStore(themes)
	menu.refreshHardwareStatus()
	libCanvas := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	lib.Draw(libCanvas, menu, time.Date(2026, 12, 20, 0, 25, 0, 0, time.UTC))
	saveCanvas("library-2games-teal.png", libCanvas)
}
