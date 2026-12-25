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
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestFlagQuizWasmGameBootsAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "flag-quiz", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Flag Quiz WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  2026,
		Theme: "teal",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(flag-quiz): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	if sheet, ok := host.SpriteSheet(); ok {
		rend.BakeSprites(sheet)
	}
	// Expect both flag emblem sprites (10) AND all 41 Natural Earth country outline sprites (>=50 total).
	if rend.SpriteCount() < 50 {
		t.Fatalf("expected baked flag emblem + 41 country outline sprites (>=50), got %d", rend.SpriteCount())
	}

	hasText := func(frame elmhost.Frame, needle string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(d.Str, needle) {
				return true
			}
		}
		return false
	}

	previewDir := os.Getenv("RG_FLAGQUIZ_PREVIEW_DIR")
	saveCanvas := func(name string, c *fb.Canvas) {
		if previewDir == "" {
			return
		}
		if err := os.MkdirAll(previewDir, 0o755); err != nil {
			t.Fatal(err)
		}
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

	stepBtn := func(pad elmhost.PadState) elmhost.Frame {
		t.Helper()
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

	// 1. Initial screen must be the WORLDLE Start Screen in FLAG MODE before timer starts.
	titleFrame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("initial title Step: %v", err)
	}
	if !hasText(titleFrame, "WORLDLE") || !hasText(titleFrame, "FLAG MODE") || !hasText(titleFrame, "START QUIZ") {
		t.Fatalf("missing expected Worldle start screen text (WORLDLE / FLAG MODE / START QUIZ)")
	}
	rend.Render(titleFrame.Draws)
	saveCanvas("worldle-title-flags.png", rend.Canvas)

	// 2. Toggle to COUNTRY OUTLINE mode right on the Title Screen menu via D-Pad Right!
	outlineTitle := stepBtn(elmhost.PadState{Right: true})
	if !hasText(outlineTitle, "WORLDLE") || !hasText(outlineTitle, "COUNTRY OUTLINE") {
		t.Fatalf("expected D-Pad Right on Title Screen to toggle into COUNTRY OUTLINE mode")
	}
	rend.Render(outlineTitle.Draws)
	saveCanvas("worldle-title-outline.png", rend.Canvas)

	// 3. Press A on Start Screen -> begins Level 1 in Country Outline Mode!
	frame := stepBtn(elmhost.PadState{A: true})
	if !hasText(frame, "WORLDLE") || !hasText(frame, "LV 1") || !hasText(frame, "1/10") || !hasText(frame, "MAP") {
		t.Fatalf("missing expected Worldle Country Outline HUD text (WORLDLE / LV 1 / 1/10 / MAP)")
	}

	rend.Render(frame.Draws)
	if rend.Canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight*3/4 {
		t.Fatalf("expected rich full-frame Worldle render, got %d lit pixels", rend.Canvas.NonBlackPixels())
	}
	saveCanvas("worldle-outline-question.png", rend.Canvas)

	// Verify NO flag or country outline ever bleeds a single pixel outside the centered 156x104 showcase frame!
	bgColor := fb.RGB(4, 22, 17) // teal theme bg (#041611)
	assertNoFrameBleed := func(tag string, c *fb.Canvas) {
		t.Helper()
		for y := 21; y <= 135; y++ {
			for _, x := range []int{107, 108, 109, 110, 273, 274, 275, 276} {
				if got := c.At(x, y); got != bgColor {
					t.Fatalf("frame bleed detected (%s) at (%d,%d): got %+v, want bg %+v", tag, x, y, got, bgColor)
				}
			}
		}
		for x := 107; x <= 276; x++ {
			for y := 21; y <= 24; y++ {
				if got := c.At(x, y); got != bgColor {
					t.Fatalf("frame top bleed detected (%s) at (%d,%d): got %+v, want bg %+v", tag, x, y, got, bgColor)
				}
			}
		}
	}
	assertNoFrameBleed("outline-initial", rend.Canvas)

	// 4. Sweep ALL 41 countries in Country Outline Mode verifying zero pixel bleed on every outline!
	for q := 0; q < 41; q++ {
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		rend.Render(f.Draws)
		if hasText(f, "NEXT LEVEL") || hasText(f, "PLAY AGAIN") {
			_ = stepBtn(elmhost.PadState{A: true})
			q--
			continue
		}
		assertNoFrameBleed("outline", rend.Canvas)
		_ = stepBtn(elmhost.PadState{A: true})     // answer
		_ = stepBtn(elmhost.PadState{Start: true}) // skip reveal
	}

	// Start new run from Grand Victory (still in Country Outline Mode), then open the In-Game Menu with START!
	_ = stepBtn(elmhost.PadState{A: true})
	menuFrame := stepBtn(elmhost.PadState{Start: true})
	if !hasText(menuFrame, "WORLDLE MENU") || !hasText(menuFrame, "< COUNTRY OUTLINE >") {
		t.Fatalf("expected START during Question to open WORLDLE MENU showing < COUNTRY OUTLINE >")
	}
	rend.Render(menuFrame.Draws)
	saveCanvas("worldle-ingame-menu.png", rend.Canvas)

	// 5. Move cursor Down to GAME MODE row and press Right to switch to FLAG MODE, then press START to apply!
	_ = stepBtn(elmhost.PadState{Down: true})
	switchedMenu := stepBtn(elmhost.PadState{Right: true})
	if !hasText(switchedMenu, "< FLAG MODE >") || !hasText(switchedMenu, "START IN NEW MODE") {
		t.Fatalf("expected in-game menu to toggle to < FLAG MODE > and prompt START IN NEW MODE")
	}
	flagFrame := stepBtn(elmhost.PadState{Start: true})
	if !hasText(flagFrame, "WORLDLE") || !hasText(flagFrame, "FLAGS") || !hasText(flagFrame, "1/10") {
		t.Fatalf("expected applying FLAG MODE from in-game menu to launch fresh Level 1 in FLAGS mode")
	}
	rend.Render(flagFrame.Draws)
	assertNoFrameBleed("flag-initial", rend.Canvas)
	saveCanvas("worldle-flag-question.png", rend.Canvas)

	// Press X (Top choice) -> must transition into Reveal and emit either coin or ui_locked SFX.
	if err := host.SendGamepads([4]elmhost.PadState{{X: true}}); err != nil {
		t.Fatal(err)
	}
	revFrame, err := host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	if len(revFrame.SFX) == 0 {
		t.Fatalf("expected immediate audio feedback SFX on answering Worldle question")
	}
	rend.Render(revFrame.Draws)
	saveCanvas("worldle-flag-reveal.png", rend.Canvas)

	// 6. Sweep all remaining 40 flags across Levels 1..4 verifying zero pixel bleed on every single flag!
	_ = stepBtn(elmhost.PadState{Start: true})
	for q := 1; q < 41; q++ {
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		rend.Render(f.Draws)
		if hasText(f, "NEXT LEVEL") || hasText(f, "PLAY AGAIN") {
			_ = stepBtn(elmhost.PadState{A: true})
			q--
			continue
		}
		assertNoFrameBleed("flag", rend.Canvas)
		_ = stepBtn(elmhost.PadState{A: true})     // answer
		_ = stepBtn(elmhost.PadState{Start: true}) // skip reveal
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
		t.Fatalf("Worldle WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}

	if previewDir == "" {
		return
	}

	// Render the full GAYMBOIII Library shelf (all built playable cartridges + 1 trailing COMING SOON slot).
	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir)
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
