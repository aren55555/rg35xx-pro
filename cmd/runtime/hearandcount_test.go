package main

import (
	"fmt"
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestHearAndCountWasmGameBootsSpeaksAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "hear-and-count", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Hear & Count WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  4500,
		Theme: "teal",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(hear-and-count): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("expected Hear & Count to emit startup sprite sheet")
	}
	rend.BakeSprites(sheet)
	if rend.SpriteCount() < 3 {
		t.Fatalf("expected >= 3 baked sprites, got %d", rend.SpriteCount())
	}

	// Register the 0..100 spoken number WAV atlas into audio.Synth and verify EVERY number 0..100 speaks audibly!
	synth := audio.New(44100)
	synth.SetAssetDir(filepath.Dir(bundle))
	banks := host.DrainAudioBanks()
	if len(banks) == 0 {
		t.Fatal("expected Hear & Count to register audio bank via Ports.audio")
	}
	for _, raw := range banks {
		if err := synth.RegisterBankJSON(raw); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
		}
	}

	for n := 0; n <= 100; n++ {
		cue := fmt.Sprintf("num_%d", n)
		synth.Play(cue)
		pcm := synth.RenderFrame(11025) // 250ms sample check
		peak := int16(0)
		for _, s := range pcm {
			if s < 0 {
				s = -s
			}
			if s > peak {
				peak = s
			}
		}
		if peak < 1500 {
			t.Fatalf("expected clear audible speech for %s (peak >= 1500), got %d", cue, peak)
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

	previewDir := os.Getenv("RG_HEARANDCOUNT_PREVIEW_DIR")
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

	pulse := func(pad elmhost.PadState) (elmhost.Frame, []string) {
		var sfx []string
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		f1, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		sfx = append(sfx, f1.SFX...)
		if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
			t.Fatal(err)
		}
		f2, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		sfx = append(sfx, f2.SFX...)
		return f2, sfx
	}

	findNumCue := func(sfx []string) (int, bool) {
		for _, s := range sfx {
			if numStr, ok := strings.CutPrefix(s, "num_"); ok {
				if n, err := strconv.Atoi(numStr); err == nil {
					return n, true
				}
			}
		}
		return 0, false
	}

	extractCardNumbers := func(frame elmhost.Frame) []int {
		var nums []int
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && d.Scale >= 3.0 {
				if n, err := strconv.Atoi(d.Str); err == nil {
					nums = append(nums, n)
				}
			}
		}
		return nums
	}

	// 1. Verify Setup Screen defaults: 3 OPTIONS, 0 - 100
	setupFrame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("setup Step: %v", err)
	}
	if !hasText(setupFrame, "HEAR & COUNT") || !hasText(setupFrame, "3 OPTIONS") || !hasText(setupFrame, "0 - 100") {
		t.Fatalf("missing expected Setup screen text")
	}
	rend.Render(setupFrame.Draws)
	savePreview("count-setup.png", rend.Canvas)

	// Test X (Blue) voice sample preview on Setup ("num_45")
	_, previewSFX := pulse(elmhost.PadState{X: true})
	if n, ok := findNumCue(previewSFX); !ok || n != 45 {
		t.Fatalf("expected X on setup to play num_45, got %v", previewSFX)
	}

	// 2. Start with 3 OPTIONS (X Top, Y Left, A Right)
	frame, startSFX := pulse(elmhost.PadState{A: true})
	target, ok := findNumCue(startSFX)
	if !ok || target < 0 || target > 100 {
		t.Fatalf("expected spoken num_0..100 cue on start, got %v", startSFX)
	}
	cards3 := extractCardNumbers(frame)
	if len(cards3) != 3 {
		t.Fatalf("expected 3 option cards, got %v", cards3)
	}
	rend.Render(frame.Draws)
	savePreview("count-3opt.png", rend.Canvas)

	// Press L shoulder to replay spoken number
	_, replaySFX := pulse(elmhost.PadState{L: true})
	if rn, ok := findNumCue(replaySFX); !ok || rn != target {
		t.Fatalf("expected L replay to speak num_%d, got %v", target, replaySFX)
	}

	// Press the exact physical ABXY button for the target slot in 3-option mode (0=X, 1=Y, 2=A)
	btnFor3 := []elmhost.PadState{{X: true}, {Y: true}, {A: true}}
	correctIdx := -1
	for i, v := range cards3 {
		if v == target {
			correctIdx = i
			break
		}
	}
	if correctIdx < 0 {
		t.Fatalf("spoken target %d missing from rendered option cards %v", target, cards3)
	}
	var pickSFX []string
	frame, pickSFX = pulse(btnFor3[correctIdx])
	gotChime := false
	for _, s := range pickSFX {
		if s == "correct_chime" {
			gotChime = true
		}
	}
	if !gotChime || !hasText(frame, "NICE JOB!") {
		t.Fatalf("expected correct_chime + NICE JOB! on pressing slot %d (%d), sfx=%v", correctIdx, target, pickSFX)
	}
	rend.Render(frame.Draws)
	savePreview("count-correct.png", rend.Canvas)

	// 3. Return to Setup with START, configure 4 OPTIONS (ABXY diamond: X, Y, A, B), start & verify 4 cards!
	_, _ = pulse(elmhost.PadState{Start: true})
	_, _ = pulse(elmhost.PadState{Down: true}) // setupCursor 3 -> 0 (CHOICES)
	frame, _ = pulse(elmhost.PadState{Right: true})
	if !hasText(frame, "4 OPTIONS") {
		t.Fatalf("expected 4 OPTIONS after pressing Right on CHOICES row")
	}
	frame, start4SFX := pulse(elmhost.PadState{Start: true})
	if _, ok := findNumCue(start4SFX); !ok {
		t.Fatalf("expected spoken num cue when starting 4-option mode, got %v", start4SFX)
	}
	cards4 := extractCardNumbers(frame)
	if len(cards4) != 4 {
		t.Fatalf("expected 4 option cards in ABXY diamond mode, got %v", cards4)
	}
	rend.Render(frame.Draws)
	savePreview("count-4opt.png", rend.Canvas)

	// 4. Return to Setup with START, configure 2 OPTIONS (Y Left, A Right), start & verify 2 cards!
	_, _ = pulse(elmhost.PadState{Start: true})
	frame, _ = pulse(elmhost.PadState{Right: true})
	if !hasText(frame, "2 OPTIONS") {
		t.Fatalf("expected 2 OPTIONS after wrapping 4 -> 2")
	}
	frame, start2SFX := pulse(elmhost.PadState{Start: true})
	if _, ok := findNumCue(start2SFX); !ok {
		t.Fatalf("expected spoken num cue when starting 2-option mode, got %v", start2SFX)
	}
	cards2 := extractCardNumbers(frame)
	if len(cards2) != 2 {
		t.Fatalf("expected 2 option cards (Y/A), got %v", cards2)
	}
	rend.Render(frame.Draws)
	savePreview("count-2opt.png", rend.Canvas)

	// Memory soak check (300 frames)
	_, _, memBefore := host.AllocStats()
	for range 300 {
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step: %v", err)
		}
	}
	_, _, memAfter := host.AllocStats()
	if memAfter > memBefore+256*1024 {
		t.Fatalf("Hear & Count WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}
}
