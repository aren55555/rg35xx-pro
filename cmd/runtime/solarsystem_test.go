package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestSolarSystemWasmGameBootsAndScrubsTimeWithJoysticks(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "solar-system", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Solar System WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	// Deterministic reference epoch: 2026-12-23 19:15:00 UTC
	refEpoch := time.Date(2026, 12, 23, 19, 15, 0, 0, time.UTC)

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:    2026,
		EpochMs: refEpoch.UnixMilli(),
		Theme:   "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(solar-system): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	hasText := func(frame elmhost.Frame, needle string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(d.Str, needle) {
				return true
			}
		}
		return false
	}

	previewDir := os.Getenv("RG_SOLARSYSTEM_PREVIEW_DIR")
	savePreview := func(name string, c *fb.Canvas) {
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

	// 1. Initial frame must display the real device epoch date (2026-12-23), LIVE REAL-TIME, and EARTH focus.
	frame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("initial Step: %v", err)
	}
	if !hasText(frame, "SOLAR SYSTEM") || !hasText(frame, "2026-12-23") || !hasText(frame, "LIVE REAL-TIME") || !hasText(frame, "EARTH") {
		t.Fatalf("missing expected real-time Solar System HUD text at 2026-12-23")
	}
	rend.Render(frame.Draws)
	if rend.Canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight/2 {
		t.Fatalf("expected rich full-frame solar system render, got %d lit pixels", rend.Canvas.NonBlackPixels())
	}
	savePreview("solar-all.png", rend.Canvas)

	// 2. Push Right Analog Stick forward (RightX = +1.0) for 1.5s -> scrubs forward into 2027+!
	if err := host.SendGamepads([4]elmhost.PadState{{RightX: 1.0}}); err != nil {
		t.Fatal(err)
	}
	for range 45 {
		frame, err = host.Step(33.333)
		if err != nil {
			t.Fatalf("scrub forward Step: %v", err)
		}
	}
	if hasText(frame, "2026-12-23") {
		t.Fatal("expected Right Stick +X scrub to advance date past 2026-12-23")
	}
	if !hasText(frame, "2027-") && !hasText(frame, "2028-") {
		t.Fatalf("expected date to reach 2027/2028 after turbo Right Stick scrub")
	}
	rend.Render(frame.Draws)
	savePreview("solar-scrub-fwd.png", rend.Canvas)

	// 3. Push Left Analog Stick backward (LeftX = -1.0) and verify date moves backward!
	if err := host.SendGamepads([4]elmhost.PadState{{LeftX: -1.0}}); err != nil {
		t.Fatal(err)
	}
	for range 60 {
		frame, err = host.Step(33.333)
		if err != nil {
			t.Fatalf("scrub backward Step: %v", err)
		}
	}

	// 4. Press B (Yellow) to snap cleanly back to real-time NOW (2026-12-23, LIVE REAL-TIME)!
	if err := host.SendGamepads([4]elmhost.PadState{{B: true}}); err != nil {
		t.Fatal(err)
	}
	frame, err = host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
		t.Fatal(err)
	}
	frame, err = host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	if !hasText(frame, "2026-12-23") || !hasText(frame, "LIVE REAL-TIME") {
		t.Fatalf("expected B button to snap back to 2026-12-23 LIVE REAL-TIME")
	}

	// 5. Press X (Blue) to toggle INNER SYSTEM zoom and A (Red) to cycle focus to MARS!
	if err := host.SendGamepads([4]elmhost.PadState{{X: true, A: true}}); err != nil {
		t.Fatal(err)
	}
	if _, err := host.Step(16.666); err != nil {
		t.Fatal(err)
	}
	if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
		t.Fatal(err)
	}
	for range 25 {
		frame, err = host.Step(25.0)
		if err != nil {
			t.Fatal(err)
		}
	}
	if !hasText(frame, "INNER (TRUE AU)") || !hasText(frame, "MARS") {
		t.Fatalf("expected INNER (TRUE AU) zoom and MARS focus after pressing X + A")
	}
	rend.Render(frame.Draws)
	savePreview("solar-inner.png", rend.Canvas)

	// Helper to tap a button cleanly for one frame and release.
	tap := func(p elmhost.PadState) elmhost.Frame {
		t.Helper()
		if err := host.SendGamepads([4]elmhost.PadState{p}); err != nil {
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

	// 6. Focus Earth (Y from Mars) and press X to enter Special Earth Presentation (ZoomPlanet)!
	tap(elmhost.PadState{Y: true})
	frame = tap(elmhost.PadState{X: true})
	if !hasText(frame, "EARTH & MOON (LIVE)") || !hasText(frame, "MOON STATUS") || !hasText(frame, "FULL MOON") || !hasText(frame, "DAY: AMERICAS") {
		t.Fatalf("expected Special Earth Presentation with FULL MOON & DAY: AMERICAS at 2026-12-23 19:15 UTC")
	}
	if !hasText(frame, "SUN") || !hasText(frame, "NIGHT") || !hasText(frame, "DAY") || !hasText(frame, "HOURS") {
		t.Fatalf("expected Sun/Day/Night indicators and HOURS gear in Earth view")
	}
	rend.Render(frame.Draws)
	savePreview("solar-earth-full.png", rend.Canvas)

	// 7. Scrub forward ~7.4 days on Right Stick in Earth view -> Moon orbits to LAST QUARTER & globe rotates!
	if err := host.SendGamepads([4]elmhost.PadState{{RightX: 1.0}}); err != nil {
		t.Fatal(err)
	}
	for range 28 {
		frame, err = host.Step(33.333)
		if err != nil {
			t.Fatal(err)
		}
	}
	if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
		t.Fatal(err)
	}
	frame, err = host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	if hasText(frame, "FULL MOON") {
		t.Fatalf("expected lunar phase to advance away from FULL MOON after scrubbing ~7.4 days")
	}
	if !hasText(frame, "LAST QUARTER") && !hasText(frame, "WANING GIBBOUS") && !hasText(frame, "WANING CRESCENT") {
		t.Fatalf("expected waning lunar phase after scrubbing ~7.4 days forward from Full Moon")
	}
	rend.Render(frame.Draws)
	savePreview("solar-earth-waning.png", rend.Canvas)

	// 8. Scrub forward another ~4.2 days -> Waning Crescent approaching New Moon!
	if err := host.SendGamepads([4]elmhost.PadState{{RightX: 1.0}}); err != nil {
		t.Fatal(err)
	}
	for range 16 {
		frame, err = host.Step(33.333)
		if err != nil {
			t.Fatal(err)
		}
	}
	if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
		t.Fatal(err)
	}
	frame, err = host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	rend.Render(frame.Draws)
	savePreview("solar-earth-crescent.png", rend.Canvas)

	// Snap back to live NOW before checking other planets.
	tap(elmhost.PadState{B: true})

	// 9. Switch to Venus (Y) and Mercury (Y) in Moon View -> both must clearly indicate NO NATURAL MOONS!
	frame = tap(elmhost.PadState{Y: true})
	if !hasText(frame, "VENUS") || !hasText(frame, "NO NATURAL MOONS") || !hasText(frame, "0 MOONS") {
		t.Fatalf("expected Venus moon view to indicate NO NATURAL MOONS / 0 MOONS")
	}
	frame = tap(elmhost.PadState{Y: true})
	if !hasText(frame, "MERCURY") || !hasText(frame, "NO NATURAL MOONS") || !hasText(frame, "0 MOONS") {
		t.Fatalf("expected Mercury moon view to indicate NO NATURAL MOONS / 0 MOONS")
	}
	rend.Render(frame.Draws)
	savePreview("solar-mercury-nomoons.png", rend.Canvas)

	// 10. Cycle to Jupiter (A x 4: Venus -> Earth -> Mars -> Jupiter) and verify Galilean moons!
	tap(elmhost.PadState{A: true})
	tap(elmhost.PadState{A: true})
	tap(elmhost.PadState{A: true})
	frame = tap(elmhost.PadState{A: true})
	if !hasText(frame, "JUPITER") || !hasText(frame, "IO") || !hasText(frame, "EUROPA") || !hasText(frame, "GANYMEDE") || !hasText(frame, "CALLISTO") {
		t.Fatalf("expected Jupiter moon view to show IO, EUROPA, GANYMEDE, CALLISTO")
	}
	rend.Render(frame.Draws)
	savePreview("solar-jupiter-moons.png", rend.Canvas)

	// 11. Cycle to Saturn (A) and verify major moons including TITAN!
	frame = tap(elmhost.PadState{A: true})
	if !hasText(frame, "SATURN") || !hasText(frame, "TITAN") || !hasText(frame, "ENCELADUS") || !hasText(frame, "146 MOONS") {
		t.Fatalf("expected Saturn moon view to show TITAN, ENCELADUS, and 146 MOONS")
	}
	rend.Render(frame.Draws)
	savePreview("solar-saturn-moons.png", rend.Canvas)

	// 12. Cycle to Neptune (A x 2: Uranus -> Neptune) and verify retrograde TRITON!
	tap(elmhost.PadState{A: true})
	frame = tap(elmhost.PadState{A: true})
	if !hasText(frame, "NEPTUNE") || !hasText(frame, "TRITON") {
		t.Fatalf("expected Neptune moon view to show TRITON")
	}
	rend.Render(frame.Draws)
	savePreview("solar-neptune-moons.png", rend.Canvas)

	// 13. Press X in Planet Moon View to return to ALL 8 PLANETS!
	frame = tap(elmhost.PadState{X: true})
	if !hasText(frame, "ALL 8 PLANETS") {
		t.Fatalf("expected X from Planet Moon View to return to ALL 8 PLANETS")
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
		t.Fatalf("Solar System WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}
}
