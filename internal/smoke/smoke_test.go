package smoke

import (
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

func TestSmokeAppRendersAndSynthesizesAudio(t *testing.T) {
	app := New(44100)

	// Frame 1 triggers startup chime and draws full diagnostic screen.
	pcm1 := app.Step(sdl.InputState{ControllersOpen: 1}, 60.0)
	if len(pcm1) != 44100/60 {
		t.Fatalf("got %d PCM samples, want %d", len(pcm1), 44100/60)
	}
	if !hasNonZeroPCM(pcm1) {
		t.Fatal("expected non-zero PCM audio during startup chime")
	}
	if px := app.Canvas.NonBlackPixels(); px < 5000 {
		t.Fatalf("expected rich non-black render output, got only %d pixels", px)
	}

	// Run past startup chime so audio settles to silence.
	for i := 0; i < 40; i++ {
		app.Step(sdl.InputState{}, 60.0)
	}
	silent := app.Step(sdl.InputState{}, 60.0)
	if hasNonZeroPCM(silent) {
		t.Fatal("expected silent PCM after chime completes")
	}

	// Pressing A triggers a fresh tone.
	pressA := app.Step(sdl.InputState{A: true}, 60.0)
	if !hasNonZeroPCM(pressA) {
		t.Fatal("expected non-zero PCM audio when pressing A")
	}
}

func hasNonZeroPCM(pcm []int16) bool {
	for _, s := range pcm {
		if s != 0 {
			return true
		}
	}
	return false
}
