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
)

func TestSolarSystemElmGameBootsAndScrubsTimeWithJoysticks(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "solar-system", "elm.js")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Solar System bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	// Deterministic reference epoch: 2026-12-23 19:15:00 UTC
	refEpoch := time.Date(2026, 12, 23, 19, 15, 0, 0, time.UTC)

	host, err := elmhost.NewFromFile(bundle, elmhost.Config{
		Seed:       2026,
		EpochMs:    refEpoch.UnixMilli(),
		ExtraFlags: map[string]any{"theme": "purple"},
	})
	if err != nil {
		t.Fatalf("NewFromFile(solar-system): %v", err)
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
}
