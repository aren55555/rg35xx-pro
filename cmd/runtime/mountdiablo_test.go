package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestMountDiabloWasmGameBootsAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "mount-diablo", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Mount Diablo WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  1,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(mount-diablo): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("expected Mount Diablo to register sprite sheet on boot")
	}
	rend.BakeSprites(sheet)
	if rend.SpriteCount() < 160 {
		t.Fatalf("expected >= 160 baked sprites (169 total), got %d", rend.SpriteCount())
	}

	hasText := func(frame elmhost.Frame, needle string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(d.Str, needle) {
				return true
			}
		}
		return false
	}

	previewDir := os.Getenv("RG_MOUNTDIABLO_PREVIEW_DIR")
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
		t.Helper()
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

	advance := func(frames int) elmhost.Frame {
		t.Helper()
		var f elmhost.Frame
		var err error
		for range frames {
			f, err = host.Step(16.666)
			if err != nil {
				t.Fatal(err)
			}
		}
		return f
	}

	// 1. Title screen renders with MOUNT DIABLO, title music, and 4 player slots.
	titleFrame := advance(10)
	if !hasText(titleFrame, "MOUNT") || !hasText(titleFrame, "DIABLO") {
		t.Fatal("expected MOUNT DIABLO title screen text")
	}
	if host.MusicTrack() != "title" {
		t.Fatalf("expected title music, got %q", host.MusicTrack())
	}
	rend.Render(titleFrame.Draws)
	if px := rend.Canvas.NonBlackPixels(); px < 30000 {
		t.Fatalf("expected rich Mount Diablo title frame, got %d non-black pixels", px)
	}
	savePreview("diablo-title.png", rend.Canvas)

	// 2. Press A to join P1, then START -> Options screen.
	joinedFrame, _ := pulse(elmhost.PadState{A: true})
	if !hasText(joinedFrame, "READY!") {
		t.Fatal("expected P1 READY! after pressing A on title screen")
	}
	optFrame, _ := pulse(elmhost.PadState{Start: true})
	if !hasText(optFrame, "GAME SETTINGS") {
		t.Fatal("expected GAME SETTINGS options screen")
	}
	rend.Render(optFrame.Draws)
	savePreview("diablo-options.png", rend.Canvas)

	// Wait >0.3s, press START -> Character Select screen.
	_ = advance(24)
	selFrame, _ := pulse(elmhost.PadState{Start: true})
	if !hasText(selFrame, "CHOOSE YOUR CHARACTER!") {
		t.Fatal("expected CHOOSE YOUR CHARACTER! select screen")
	}
	// Browse character with Right and lock in with B.
	selFrame, _ = pulse(elmhost.PadState{Right: true})
	rend.Render(selFrame.Draws)
	savePreview("diablo-select.png", rend.Canvas)

	// Wait >0.3s, press START -> Story screen.
	_ = advance(24)
	storyFrame, _ := pulse(elmhost.PadState{Start: true})
	if !hasText(storyFrame, "EVIL KING") {
		t.Fatal("expected Story screen with EVIL KING")
	}
	rend.Render(storyFrame.Draws)
	savePreview("diablo-story.png", rend.Canvas)

	// Wait >0.5s, press START -> Level 1 gameplay!
	_ = advance(36)
	playFrame, _ := pulse(elmhost.PadState{Start: true})
	if !hasText(playFrame, "FOOTHILL MEADOW") {
		t.Fatal("expected Level 1 FOOTHILL MEADOW gameplay banner/HUD")
	}
	if host.MusicTrack() != "climb" {
		t.Fatalf("expected climb music in Level 1, got %q", host.MusicTrack())
	}

	// Move right, jump, attack for a couple seconds and capture live gameplay!
	if err := host.SendGamepads([4]elmhost.PadState{{Right: true, A: true}}); err != nil {
		t.Fatal(err)
	}
	_ = advance(12)
	if err := host.SendGamepads([4]elmhost.PadState{{Right: true, B: true}}); err != nil {
		t.Fatal(err)
	}
	playFrame = advance(20)
	if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
		t.Fatal(err)
	}
	playFrame = advance(30)
	rend.Render(playFrame.Draws)
	savePreview("diablo-play.png", rend.Canvas)

	// Pause with START and resume.
	pauseFrame, _ := pulse(elmhost.PadState{Start: true})
	if !hasText(pauseFrame, "PAUSED") {
		t.Fatal("expected PAUSED overlay on START")
	}
	rend.Render(pauseFrame.Draws)
	savePreview("diablo-pause.png", rend.Canvas)
	_, _ = pulse(elmhost.PadState{Start: true})

	// 300-frame zero-leak memory soak check during active gameplay.
	_, _, memBefore := host.AllocStats()
	for range 300 {
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step: %v", err)
		}
	}
	_, _, memAfter := host.AllocStats()
	if memAfter > memBefore+512*1024 {
		t.Fatalf("Mount Diablo WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}
}
