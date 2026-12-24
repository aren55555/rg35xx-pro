package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestMoreCowbellWasmGameSpinsReaperAndRingsOnAnyButton(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "more-cowbell", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled More Cowbell WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  1976,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(more-cowbell): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("expected More Cowbell to emit startup sprite sheet")
	}
	rend.BakeSprites(sheet)
	if rend.SpriteCount() < 1 {
		t.Fatalf("expected baked cowbell sprite, got %d", rend.SpriteCount())
	}

	synth := audio.New(44100)
	synth.SetAssetDir(filepath.Dir(bundle))
	banks := host.DrainAudioBanks()
	if len(banks) == 0 {
		t.Fatal("expected More Cowbell to register custom audio bank via Ports.audio")
	}
	for _, raw := range banks {
		if err := synth.RegisterBankJSON(raw); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
		}
	}

	// Verify quantized "(Don't Fear) The Reaper" seamless WAV loop and all 4 cowbell samples render loud PCM.
	synth.Play("reaper_loop")
	musicPCM := synth.RenderFrame(11025)
	musicPeak := int16(0)
	for _, s := range musicPCM {
		if s < 0 {
			s = -s
		}
		if s > musicPeak {
			musicPeak = s
		}
	}
	if musicPeak < 1500 {
		t.Fatalf("expected audible reaper_loop WAV backing track, got peak %d", musicPeak)
	}

	for _, cue := range []string{"cowbell_0", "cowbell_1", "cowbell_2", "cowbell_3"} {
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
		if peak < 3000 {
			t.Fatalf("expected punchy cowbell sample %s (peak >= 3000), got %d", cue, peak)
		}
	}

	hasText := func(frame elmhost.Frame, needle string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(d.Str, needle) {
				return true
			}
		}
		return false
	}

	previewDir := os.Getenv("RG_COWBELL_PREVIEW_DIR")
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

	frame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("initial Step: %v", err)
	}
	startedLoop := false
	for _, s := range frame.SFX {
		if s == "reaper_loop" {
			startedLoop = true
		}
	}
	if !startedLoop {
		t.Fatalf("expected frame 1 to trigger 'reaper_loop', got %v", frame.SFX)
	}
	if !hasText(frame, "MORE COWBELL!") || !hasText(frame, "THE REAPER") {
		t.Fatal("missing expected More Cowbell UI text")
	}
	rend.Render(frame.Draws)
	savePreview("cowbell-spin.png", rend.Canvas)

	// Verify EVERY single button on the handheld triggers a cowbell hit!
	allButtons := []struct {
		name string
		pad  elmhost.PadState
	}{
		{"A", elmhost.PadState{A: true}},
		{"B", elmhost.PadState{B: true}},
		{"X", elmhost.PadState{X: true}},
		{"Y", elmhost.PadState{Y: true}},
		{"Up", elmhost.PadState{Up: true}},
		{"Down", elmhost.PadState{Down: true}},
		{"Left", elmhost.PadState{Left: true}},
		{"Right", elmhost.PadState{Right: true}},
		{"L", elmhost.PadState{L: true}},
		{"R", elmhost.PadState{R: true}},
		{"Start", elmhost.PadState{Start: true}},
		{"Select", elmhost.PadState{Select: true}},
	}

	for _, tc := range allButtons {
		if err := host.SendGamepads([4]elmhost.PadState{tc.pad}); err != nil {
			t.Fatal(err)
		}
		f1, err := host.Step(33.333)
		if err != nil {
			t.Fatalf("button %s press Step: %v", tc.name, err)
		}
		gotBell := false
		for _, s := range f1.SFX {
			if strings.HasPrefix(s, "cowbell_") {
				gotBell = true
			}
		}
		if !gotBell {
			t.Fatalf("expected button %s to trigger cowbell_* SFX, got %v", tc.name, f1.SFX)
		}
		frame = f1
		if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
			t.Fatal(err)
		}
		if _, err := host.Step(33.333); err != nil {
			t.Fatal(err)
		}
	}

	if !hasText(frame, "12") {
		t.Fatal("expected hit counter to show 12 after pressing all 12 buttons")
	}
	rend.Render(frame.Draws)
	savePreview("cowbell-hit.png", rend.Canvas)

	// Memory soak check (300 frames)
	_, _, memBefore := host.AllocStats()
	for range 300 {
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step: %v", err)
		}
	}
	_, _, memAfter := host.AllocStats()
	if memAfter > memBefore+256*1024 {
		t.Fatalf("More Cowbell WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}
}
