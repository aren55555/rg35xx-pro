package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestTimesTableElmGameBootsAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "times-table", "elm.js")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Times Table bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := elmhost.NewFromFile(bundle, elmhost.Config{
		Seed:       42,
		ExtraFlags: map[string]any{"theme": "teal"},
	})
	if err != nil {
		t.Fatalf("NewFromFile(times-table): %v", err)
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

	// Spin digit wheel Up x2, move Right, spin Up x3 -> confirm ui_move/ui_tick SFX fire cleanly.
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
	for i := 0; i < 4; i++ {
		sfx := pulse(elmhost.PadState{Up: true})
		if i == 0 {
			gotMove := false
			for _, s := range sfx {
				if s == "ui_move" {
					gotMove = true
				}
			}
			if !gotMove {
				t.Errorf("expected ui_move SFX when spinning digit wheel Up")
			}
		}
	}
	submitSFX := pulse(elmhost.PadState{A: true, Up: true})
	gotCoin := false
	for _, s := range submitSFX {
		if s == "coin" {
			gotCoin = true
		}
	}
	if !gotCoin {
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

	rend.Render(frame.Draws)
	if rend.Canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight*3/4 {
		t.Fatalf("expected full rendered frame, got %d lit pixels", rend.Canvas.NonBlackPixels())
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

	// Also render the 2-cartridge GAYMBOIII Library shelf showing both Mt. Diablo & Times Table!
	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir, "")
	if len(entries) < 3 || !strings.Contains(strings.ToLower(entries[1].Title), "times") {
		t.Fatalf("expected Times Table in slot 1 of library, got %+v", entries)
	}
	lib := newLibraryUI(entries)
	lib.selected = 1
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
