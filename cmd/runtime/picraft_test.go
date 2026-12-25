package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestPiCraftWasmGameFullQuest(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "pi-craft", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled PI-CRAFT WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  314159,
		Theme: "forest",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(pi-craft): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("expected PI-CRAFT to emit startup sprite sheet")
	}
	rend.BakeSprites(sheet)
	if rend.SpriteCount() < 20 {
		t.Fatalf("expected >= 20 baked sprites, got %d", rend.SpriteCount())
	}

	// Register custom chiptune songs & SFX bank and verify key SFX cues synthesize audibly.
	synth := audio.New(44100)
	banks := host.DrainAudioBanks()
	if len(banks) == 0 {
		t.Fatal("expected PI-CRAFT to register custom audio bank via Ports.audio")
	}
	for _, raw := range banks {
		if err := synth.RegisterBankJSON(raw); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
		}
	}
	for _, cue := range []string{"stamp", "tick", "thunk", "boing", "ding", "slice", "smudge", "fanfare"} {
		synth.Play(cue)
		pcm := synth.RenderFrame(4410)
		peak := int16(0)
		for _, s := range pcm {
			if s < 0 {
				s = -s
			}
			if s > peak {
				peak = s
			}
		}
		if peak < 400 {
			t.Fatalf("expected audible PCM for SFX cue %q (peak >= 400), got %d", cue, peak)
		}
	}

	previewDir := os.Getenv("RG_PICRAFT_PREVIEW_DIR")
	savePreview := func(name string, frame elmhost.Frame) {
		if previewDir == "" {
			return
		}
		if err := os.MkdirAll(previewDir, 0o755); err != nil {
			t.Fatal(err)
		}
		rend.Render(frame.Draws)
		c := rend.Canvas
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

	hasText := func(frame elmhost.Frame, needle string) bool {
		upper := strings.ToUpper(needle)
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(strings.ToUpper(d.Str), upper) {
				return true
			}
		}
		return false
	}

	hasSFX := slices.Contains[[]string, string]

	stepHold := func(pad elmhost.PadState, frames int) (elmhost.Frame, []string) {
		var (
			last elmhost.Frame
			sfx  []string
		)
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		for range frames {
			f, err := host.Step(16.666)
			if err != nil {
				t.Fatal(err)
			}
			last = f
			sfx = append(sfx, f.SFX...)
		}
		return last, sfx
	}

	pulse := func(pad elmhost.PadState) (elmhost.Frame, []string) {
		_, s1 := stepHold(pad, 1)
		f2, s2 := stepHold(elmhost.PadState{}, 2)
		return f2, append(s1, s2...)
	}

	// 1. Title screen (with live mini rolling-circle demo!)
	frame, _ := stepHold(elmhost.PadState{}, 55)
	if !hasText(frame, "PI-CRAFT") || !hasText(frame, "3 WIDTHS + A TINY BIT") {
		t.Fatalf("expected title screen text PI-CRAFT and 3 WIDTHS + A TINY BIT")
	}
	savePreview("01-title.png", frame)

	// 2. Workshop Hub: check locked door boing, then enter Ch 1
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "PI-CRAFT WORKSHOP") || !hasText(frame, "STARS: 0/3") {
		t.Fatalf("expected Workshop Hub with STARS: 0/3")
	}
	savePreview("02-hub.png", frame)

	// Move right to locked Door 2 and confirm friendly boing
	_, _ = pulse(elmhost.PadState{Right: true})
	_, lockSFX := pulse(elmhost.PadState{A: true})
	if !hasSFX(lockSFX, "boing") {
		t.Fatalf("expected boing SFX on locked Door 2, got %v", lockSFX)
	}
	// Move back left to Door 1 and enter Chapter 1: Roll & Measure
	_, _ = pulse(elmhost.PadState{Left: true})
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "CH 1: ROLL & MEASURE") || !hasText(frame, "TINY COOKIE") {
		t.Fatalf("expected Chapter 1 Roll & Measure with TINY COOKIE")
	}
	savePreview("03-ch1-measure.png", frame)

	// 3. Complete all 3 circles in Chapter 1 (Tiny Cookie, Bike Wheel, Giant Pizza)
	for roundIdx, wantName := range []string{"TINY COOKIE", "BIKE WHEEL", "GIANT PIZZA"} {
		if !hasText(frame, wantName) {
			t.Fatalf("round %d: expected %q", roundIdx, wantName)
		}
		// Press A to stamp 1..4 widths onto the floor track
		_, stampSFX := pulse(elmhost.PadState{A: true})
		if !hasSFX(stampSFX, "stamp") {
			t.Fatalf("round %d: expected stamp SFX, got %v", roundIdx, stampSFX)
		}
		stepHold(elmhost.PadState{}, 28) // finish stamping animation
		// Roll halfway for Bike Wheel screenshot, then finish 1 full turn!
		if roundIdx == 1 {
			midFrame, _ := stepHold(elmhost.PadState{Right: true}, 36)
			savePreview("04-ch1-rolling.png", midFrame)
		}
		landFrame, rollSFX := stepHold(elmhost.PadState{Right: true}, 85)
		if !hasSFX(rollSFX, "ding") || !hasSFX(rollSFX, "smudge") {
			t.Fatalf("round %d: expected ding + smudge during full turn roll, got %v", roundIdx, rollSFX)
		}
		if !hasText(landFrame, "3.14") {
			t.Fatalf("round %d: expected 3.14 landing readout", roundIdx)
		}
		if roundIdx == 2 {
			savePreview("05-ch1-pizza-landed.png", landFrame)
		}
		// Advance to next circle (or summary screen after round 2)
		frame, _ = pulse(elmhost.PadState{A: true})
	}
	if !hasText(frame, "BIG OR SMALL = SAME PI!") {
		t.Fatalf("expected Chapter 1 side-by-side summary screen")
	}
	savePreview("06-ch1-summary.png", frame)

	// Finish Chapter 1 -> Hub auto-selects Door 2 with STARS: 1/3
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "STARS: 1/3") {
		t.Fatalf("expected Hub with STARS: 1/3 after Chapter 1")
	}

	// 4. Enter Chapter 2: Chop the Box (Archimedes' Pie)
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "CH 2: CHOP THE BOX") || !hasText(frame, "4.00") {
		t.Fatalf("expected Chapter 2 starting at 4.00 widths square")
	}
	savePreview("07-ch2-square.png", frame)

	// Chop 4 -> 8 -> 16 -> 32 -> 64 sides and verify live perimeter shrinks to 3.14!
	for _, wantSides := range []string{"8 SIDES", "16 SIDES", "32 SIDES", "64 SIDES"} {
		_, sliceSFX := pulse(elmhost.PadState{A: true})
		if !hasSFX(sliceSFX, "slice") {
			t.Fatalf("expected slice SFX chopping to %s, got %v", wantSides, sliceSFX)
		}
		frame, _ = stepHold(elmhost.PadState{}, 25)
		if !hasText(frame, wantSides) {
			t.Fatalf("expected %q after chopping corners", wantSides)
		}
	}
	if !hasText(frame, "3.14") {
		t.Fatalf("expected 64-gon perimeter to settle at 3.14 widths")
	}
	savePreview("08-ch2-64gon.png", frame)

	// Finish Chapter 2 -> Hub auto-selects Door 3 with STARS: 2/3
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "STARS: 2/3") {
		t.Fatalf("expected Hub with STARS: 2/3 after Chapter 2")
	}

	// 5. Enter Chapter 3: Ribbon Shop!
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "CH 3: RIBBON SHOP") || !hasText(frame, "BIRTHDAY CAKE") {
		t.Fatalf("expected Chapter 3 Order 1 BIRTHDAY CAKE")
	}

	// Order 1 (Cake): first test "3 WIDTHS" (index 1) -> verify GAP + boing!
	_, _ = pulse(elmhost.PadState{Down: true})
	_, _ = pulse(elmhost.PadState{A: true})
	gapFrame, gapSFX := stepHold(elmhost.PadState{}, 30)
	if !hasSFX(gapSFX, "boing") || !hasText(gapFrame, "GAP!") {
		t.Fatalf("expected GAP! + boing when testing 3 WIDTHS on cake, sfx=%v", gapSFX)
	}
	savePreview("09-ch3-cake-gap.png", gapFrame)

	// Now pick "3 + A BIT (PI)" (index 2) -> perfect fit!
	_, _ = pulse(elmhost.PadState{Down: true})
	_, _ = pulse(elmhost.PadState{A: true})
	fitFrame, fitSFX := stepHold(elmhost.PadState{}, 35)
	if !hasSFX(fitSFX, "smudge") || !hasText(fitFrame, "PERFECT FIT!") {
		t.Fatalf("expected PERFECT FIT! + smudge for PI ribbon on cake, sfx=%v", fitSFX)
	}
	savePreview("10-ch3-cake-fit.png", fitFrame)

	// Order 2 (Koi Pond): "3 + A BIT (PI)" is at index 3 (press Down 3x)
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "KOI POND") {
		t.Fatalf("expected Order 2 KOI POND")
	}
	for range 3 {
		_, _ = pulse(elmhost.PadState{Down: true})
	}
	_, _ = pulse(elmhost.PadState{A: true})
	_, pondSFX := stepHold(elmhost.PadState{}, 35)
	if !hasSFX(pondSFX, "smudge") {
		t.Fatalf("expected smudge SFX on Koi Pond PI ribbon, got %v", pondSFX)
	}

	// Order 3 (Giant Ferris Wheel): stretch custom rope from 2.00 -> ~3.14 (33 frames * 0.035 = +1.155 -> 3.155!)
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "FERRIS WHEEL") {
		t.Fatalf("expected Order 3 FERRIS WHEEL")
	}
	stepHold(elmhost.PadState{Right: true}, 33)
	_, _ = pulse(elmhost.PadState{A: true})
	ferrisFrame, ferrisSFX := stepHold(elmhost.PadState{}, 35)
	if !hasSFX(ferrisSFX, "smudge") || !hasText(ferrisFrame, "YOU NAILED IT!") {
		t.Fatalf("expected YOU NAILED IT! + smudge on Ferris Wheel custom rope, sfx=%v", ferrisSFX)
	}
	savePreview("11-ch3-ferris-win.png", ferrisFrame)

	// 6. Finale: Circle Master Badge!
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "BADGE UNLOCKED: CIRCLE MASTER!") || !hasText(frame, "3.14") {
		t.Fatalf("expected Finale Circle Master Badge screen")
	}
	savePreview("12-finale.png", frame)

	// Play Again resets to Hub with STARS: 0/3
	frame, _ = pulse(elmhost.PadState{A: true})
	if !hasText(frame, "PI-CRAFT WORKSHOP") || !hasText(frame, "STARS: 0/3") {
		t.Fatalf("expected PLAY AGAIN to reset to Workshop Hub with STARS: 0/3")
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
		t.Fatalf("PI-CRAFT WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}
}
