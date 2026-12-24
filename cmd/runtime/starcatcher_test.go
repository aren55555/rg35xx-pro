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

func TestStarCatcherRocWasmGamePlaysAndRenders(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "star-catcher", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Star Catcher WASM bundle not found at %s", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  314159,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(star-catcher): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("expected Star Catcher to register typed Roc Sprite.Sheet")
	}
	rend.BakeSprites(sheet)
	if rend.SpriteCount() < 4 {
		t.Fatalf("expected >= 4 baked sprites (ship, star, gem, rock), got %d", rend.SpriteCount())
	}

	// Verify custom chiptune song bank ("cosmic") registers cleanly into audio.Synth.
	synth := audio.New(44100)
	banks := host.DrainAudioBanks()
	if len(banks) == 0 {
		t.Fatal("expected Star Catcher to register custom Audio.Bank")
	}
	for _, raw := range banks {
		if err := synth.RegisterBankJSON(raw); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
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

	// Fly right & up toward the initial golden star at (288, 88) and trigger a hyper-dash with A!
	var (
		frame  elmhost.Frame
		allSFX []string
	)
	for i := range 36 {
		pad := elmhost.PadState{
			Right: true,
			Up:    i < 16,
			A:     i == 4,
		}
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		frame, err = host.Step(16.666)
		if err != nil {
			t.Fatalf("Step %d: %v", i, err)
		}
		allSFX = append(allSFX, frame.SFX...)
	}

	if host.MusicTrack() != "cosmic" {
		t.Fatalf("expected custom music track 'cosmic', got %q", host.MusicTrack())
	}
	if !slices.Contains(allSFX, "boost") {
		t.Fatalf("expected 'boost' SFX when dashing with A, got %v", allSFX)
	}
	if !hasText(frame, "STAR CATCHER") || !hasText(frame, "WASM") {
		t.Fatalf("missing expected Star Catcher HUD text")
	}

	// Verify custom cosmic track produces audible PCM.
	synth.SetTrack(host.MusicTrack())
	pcm := synth.RenderFrame(8820)
	peak := int16(0)
	for _, s := range pcm {
		if s < 0 {
			s = -s
		}
		if s > peak {
			peak = s
		}
	}
	if peak < 500 {
		t.Fatalf("expected audible PCM for custom 'cosmic' track, got peak=%d", peak)
	}

	if dir := os.Getenv("RG_STARCATCHER_PREVIEW_DIR"); dir != "" {
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
		rend.Render(frame.Draws)
		c := rend.Canvas
		img := image.NewRGBA(image.Rect(0, 0, c.Width, c.Height))
		copy(img.Pix, c.Pix)
		f, err := os.Create(filepath.Join(dir, "star-catcher.png"))
		if err != nil {
			t.Fatal(err)
		}
		if err := png.Encode(f, img); err != nil {
			_ = f.Close()
			t.Fatal(err)
		}
		_ = f.Close()
	}

	// 600-frame soak: verify zero unbounded memory growth.
	_, _, memBefore := host.AllocStats()
	for i := range 600 {
		pad := elmhost.PadState{Right: i%40 < 20, Left: i%40 >= 20, A: i%25 == 0}
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step %d: %v", i, err)
		}
	}
	_, _, memAfter := host.AllocStats()
	if memAfter > memBefore+256*1024 {
		t.Fatalf("Star Catcher linear memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}
}
