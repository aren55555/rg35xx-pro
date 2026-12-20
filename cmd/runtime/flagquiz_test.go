package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestFlagQuizElmGameBootsAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "flag-quiz", "elm.js")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Flag Quiz bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := elmhost.NewFromFile(bundle, elmhost.Config{
		Seed:       2026,
		ExtraFlags: map[string]any{"theme": "teal"},
	})
	if err != nil {
		t.Fatalf("NewFromFile(flag-quiz): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	if sheet, ok := host.SpriteSheet(); ok {
		rend.BakeSprites(sheet)
	}
	if rend.SpriteCount() < 5 {
		t.Fatalf("expected baked pixel-art flag emblem sprites (>=5), got %d", rend.SpriteCount())
	}

	frame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("initial Step: %v", err)
	}
	foundTitle, foundLv1, foundProg := false, false, false
	for _, d := range frame.Draws {
		if d.Kind == elmhost.CmdText {
			if d.Str == "FLAG QUIZ" {
				foundTitle = true
			}
			if d.Str == "LV 1" {
				foundLv1 = true
			}
			if d.Str == "1/10" {
				foundProg = true
			}
		}
	}
	if !foundTitle || !foundLv1 || !foundProg {
		t.Fatalf("missing expected Flag Quiz UI text: title=%v lv1=%v prog=%v", foundTitle, foundLv1, foundProg)
	}

	rend.Render(frame.Draws)
	if rend.Canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight*3/4 {
		t.Fatalf("expected rich full-frame flag quiz render, got %d lit pixels", rend.Canvas.NonBlackPixels())
	}

	// Press X (Top choice) -> must transition into Reveal and emit either coin or ui_locked SFX.
	if err := host.SendGamepads([4]elmhost.PadState{{X: true}}); err != nil {
		t.Fatal(err)
	}
	revFrame, err := host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	if len(revFrame.SFX) == 0 {
		t.Fatalf("expected immediate audio feedback SFX on answering Flag Quiz question")
	}

	previewDir := os.Getenv("RG_FLAGQUIZ_PREVIEW_DIR")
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
	saveCanvas("flagquiz-question.png", rend.Canvas)

	// Render reveal screen too!
	rend.Render(revFrame.Draws)
	saveCanvas("flagquiz-reveal.png", rend.Canvas)

	// Render the full 3-cartridge GAYMBOIII Library shelf (Mt. Diablo, Flag Quiz, Times Table)!
	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir, "")
	if len(entries) != 3 || entries[0].ComingSoon || entries[1].ComingSoon || entries[2].ComingSoon {
		t.Fatalf("expected 3 real playable cartridges on shelf, got %+v", entries)
	}
	lib := newLibraryUI(entries)
	lib.selected = 1
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 94, Brightness: 204, VolumePct: 60}}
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
	lib.Draw(libCanvas, menu, time.Date(2026, 12, 20, 1, 0, 0, 0, time.UTC))
	saveCanvas("library-3games-teal.png", libCanvas)
}
