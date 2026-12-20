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

	// Initial screen must be the Start Screen ("WORLD FLAG QUIZ" + "START QUIZ") before timer starts.
	titleFrame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("initial title Step: %v", err)
	}
	foundStartTitle, foundStartCTA := false, false
	for _, d := range titleFrame.Draws {
		if d.Kind == elmhost.CmdText {
			if d.Str == "WORLD FLAG QUIZ" {
				foundStartTitle = true
			}
			if d.Str == "START QUIZ" {
				foundStartCTA = true
			}
		}
	}
	if !foundStartTitle || !foundStartCTA {
		t.Fatalf("missing expected Flag Quiz start screen text: title=%v cta=%v", foundStartTitle, foundStartCTA)
	}
	if previewDir := os.Getenv("RG_FLAGQUIZ_PREVIEW_DIR"); previewDir != "" {
		if err := os.MkdirAll(previewDir, 0o755); err != nil {
			t.Fatal(err)
		}
		rend.Render(titleFrame.Draws)
		img := image.NewRGBA(image.Rect(0, 0, rend.Canvas.Width, rend.Canvas.Height))
		copy(img.Pix, rend.Canvas.Pix)
		f, err := os.Create(filepath.Join(previewDir, "flagquiz-title.png"))
		if err != nil {
			t.Fatal(err)
		}
		_ = png.Encode(f, img)
		_ = f.Close()
	}

	// Press A on Start Screen -> begins Level 1!
	if err := host.SendGamepads([4]elmhost.PadState{{A: true}}); err != nil {
		t.Fatal(err)
	}
	if _, err := host.Step(16.666); err != nil {
		t.Fatal(err)
	}
	if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
		t.Fatal(err)
	}
	frame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("post-start Step: %v", err)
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

	// Play through all 40 flags across Levels 1..4 and verify NO flag ever bleeds a single pixel
	// outside the centered 156x104 flag frame ([111..273) x [25..135)) into the dark background margin!
	bgColor := fb.RGB(4, 22, 17) // teal theme bg (#041611)
	assertNoFrameBleed := func(tag string, c *fb.Canvas) {
		t.Helper()
		// Check 4px ring immediately outside the outer frame (x=111..272, y=25..134) -> left=107..110, right=273..276, top=21..24.
		for y := 21; y <= 135; y++ {
			for _, x := range []int{107, 108, 109, 110, 273, 274, 275, 276} {
				if got := c.At(x, y); got != bgColor {
					t.Fatalf("flag bleed detected (%s) at (%d,%d): got %+v, want bg %+v", tag, x, y, got, bgColor)
				}
			}
		}
		for x := 107; x <= 276; x++ {
			for y := 21; y <= 24; y++ {
				if got := c.At(x, y); got != bgColor {
					t.Fatalf("flag top bleed detected (%s) at (%d,%d): got %+v, want bg %+v", tag, x, y, got, bgColor)
				}
			}
		}
	}
	assertNoFrameBleed("initial", rend.Canvas)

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

	// Step through all 40 flags (Levels 1..4) verifying zero pixel bleed on every single flag!
	stepBtn := func(pad elmhost.PadState) elmhost.Frame {
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		if _, err := host.Step(16.666); err != nil {
			t.Fatal(err)
		}
		if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
			t.Fatal(err)
		}
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		return f
	}
	// Skip initial reveal, then sweep remaining 40 flags (41 total including Moldova!) + 3 level intermissions.
	_ = stepBtn(elmhost.PadState{Start: true})
	for q := 1; q < 41; q++ {
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		rend.Render(f.Draws)
		// Only check bleed on Quiz frames (when Level Complete / Victory modal isn't covering the top band).
		isModal := false
		for _, d := range f.Draws {
			if d.Kind == elmhost.CmdText && (d.Str == "NEXT LEVEL" || d.Str == "PLAY AGAIN") {
				isModal = true
				break
			}
		}
		if isModal {
			_ = stepBtn(elmhost.PadState{A: true})
			q-- // re-check first question of next level
			continue
		}
		assertNoFrameBleed("q", rend.Canvas)
		_ = stepBtn(elmhost.PadState{A: true})     // answer
		_ = stepBtn(elmhost.PadState{Start: true}) // skip reveal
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

	// Render the full GAYMBOIII Library shelf (all built playable cartridges + 1 trailing COMING SOON slot).
	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir, "")
	if len(entries) < 4 || entries[0].ComingSoon || entries[1].ComingSoon || entries[2].ComingSoon || !entries[len(entries)-1].ComingSoon {
		t.Fatalf("expected >=3 playable cartridges + 1 trailing COMING SOON slot, got %+v", entries)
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
