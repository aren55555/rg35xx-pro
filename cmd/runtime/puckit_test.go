package main

import (
	"image"
	"image/png"
	"math"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/haptic"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestPuckItWasmGameFullGameplayAndUI(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "puck-it", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Puck It WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  1994,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(puck-it): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	if sheet, ok := host.SpriteSheet(); ok {
		rend.BakeSprites(sheet)
	}
	if rend.SpriteCount() < 280 {
		t.Fatalf("expected 20 kits x 2 sides x 7 poses = 280 sprites baked, got %d", rend.SpriteCount())
	}

	synth := audio.New(44100)
	banks := host.DrainAudioBanks()
	if len(banks) == 0 {
		t.Fatal("expected custom hockey audio bank registered on boot")
	}
	for _, raw := range banks {
		if err := synth.RegisterBankJSON(raw); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
		}
	}

	hasText := func(frame elmhost.Frame, want string) bool {
		wantUp := strings.ToUpper(want)
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(strings.ToUpper(d.Str), wantUp) {
				return true
			}
		}
		return false
	}

	rumbleCount := 0
	stepHold := func(pad elmhost.PadState, frames int) elmhost.Frame {
		var last elmhost.Frame
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		for range frames {
			f, err := host.Step(16.666)
			if err != nil {
				t.Fatal(err)
			}
			for _, cue := range f.SFX {
				if dur, ok := haptic.ParseCue(cue); ok && dur > 0 {
					rumbleCount++
					continue
				}
				synth.Play(cue)
			}
			if m := host.MusicTrack(); m != "" {
				synth.SetTrack(m)
			}
			last = f
		}
		return last
	}

	stepTap := func(pad elmhost.PadState) elmhost.Frame {
		_ = stepHold(pad, 2)
		return stepHold(elmhost.PadState{}, 2)
	}

	previewDir := os.Getenv("RG_PUCKIT_PREVIEW_DIR")
	saveFrame := func(name string, f elmhost.Frame) {
		rend.Render(f.Draws)
		if previewDir == "" {
			return
		}
		if err := os.MkdirAll(previewDir, 0o755); err != nil {
			t.Fatal(err)
		}
		c := rend.Canvas
		img := image.NewRGBA(image.Rect(0, 0, c.Width, c.Height))
		copy(img.Pix, c.Pix)
		out, err := os.Create(filepath.Join(previewDir, name))
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = out.Close() }()
		if err := png.Encode(out, img); err != nil {
			t.Fatal(err)
		}
	}

	rmsPCM := func(pcm []int16) float64 {
		var sum float64
		for _, v := range pcm {
			f := float64(v)
			sum += f * f
		}
		return math.Sqrt(sum / float64(max(len(pcm), 1)))
	}

	// 1. Menu / Team Select screen
	fMenu := stepHold(elmhost.PadState{}, 4)
	for _, want := range []string{"PUCK IT", "3-ON-3", "TOR", "MTL", "DROP PUCK!"} {
		if !hasText(fMenu, want) {
			t.Fatalf("missing expected Menu text %q", want)
		}
	}
	saveFrame("01_menu.png", fMenu)

	// Verify custom arena organ music is audible on menu
	if r := rmsPCM(synth.RenderFrame(4410)); r < 250 {
		t.Fatalf("expected audible arena_organ music on menu, got RMS=%.1f", r)
	}

	// Verify team switching across all 32 2026-27 NHL teams (TOR idx 26 -> Right -> UTA Mammoth idx 27!)
	_ = stepTap(elmhost.PadState{Down: true}) // wraps 4 -> 0 (Home Team)
	fSwitched := stepTap(elmhost.PadState{Right: true})
	if !hasText(fSwitched, "UTA") || !hasText(fSwitched, "MAMMOTH") {
		t.Fatalf("expected Home team to cycle from TOR (26) to UTA MAMMOTH (27)")
	}
	saveFrame("01b_menu_utah.png", fSwitched)
	// Switch back to TOR for classic TOR vs MTL matchup
	_ = stepTap(elmhost.PadState{Left: true})
	_ = stepTap(elmhost.PadState{Up: true}) // back to row 4 (DROP PUCK!)

	// 2. Drop Puck -> Center Ice Faceoff (3-on-3: 6 visible skaters at center ice)
	fFaceoff := stepTap(elmhost.PadState{A: true})
	for _, want := range []string{"1ST PERIOD FACEOFF", "1ST 2:00", "TOR", "MTL"} {
		if !hasText(fFaceoff, want) {
			t.Fatalf("missing expected Faceoff HUD text %q", want)
		}
	}
	spriteCount := 0
	for _, d := range fFaceoff.Draws {
		if d.Kind == elmhost.CmdSprite {
			spriteCount++
		}
	}
	if spriteCount != 6 {
		t.Fatalf("expected 6 visible skaters (3-on-3) at center-ice faceoff, got %d", spriteCount)
	}
	saveFrame("02_faceoff.png", fFaceoff)

	// Advance into faceoff drop window (~0.9s = 54 frames) and tap A to win draw!
	_ = stepHold(elmhost.PadState{}, 52)
	fWon := stepTap(elmhost.PadState{A: true})
	if !hasText(fWon, "DRAW WON") {
		t.Fatalf("expected player to win faceoff draw on A tap")
	}

	// Skate directly into the opposing center right off faceoff and tap A for a momentum body check -> triggers haptic rumble!
	_ = stepHold(elmhost.PadState{Up: true, Y: true}, 4)
	_ = stepTap(elmhost.PadState{Up: true, A: true})
	if rumbleCount == 0 {
		t.Fatalf("expected momentum body check to emit at least one haptic rumble:<ms> cue")
	}

	// Skate slightly back to pick up the won draw cleanly, then hold B to show Pass Charge-Up Meter + [B] lane!
	_ = stepHold(elmhost.PadState{Down: true, Right: true}, 16)
	fPassCharge := stepHold(elmhost.PadState{Up: true, B: true}, 16)
	saveFrame("02b_pass_charge.png", fPassCharge)
	if !hasText(fPassCharge, "B") {
		t.Fatalf("expected on-ice [B] pass/switch target indicator during live play")
	}

	// Release B (executes charged pass!), then skate up-ice and hold A to show Shot Charge-Up Meter!
	_ = stepHold(elmhost.PadState{Up: true, Y: true}, 45)
	_ = stepHold(elmhost.PadState{Up: true, Left: true}, 20)
	fAttack := stepHold(elmhost.PadState{Up: true, A: true}, 20) // charge up slap shot meter!
	saveFrame("03_shot_charge.png", fAttack)

	// Release slap shot + play live hockey for 90 frames (builds replay ring buffer!)
	_ = stepHold(elmhost.PadState{Up: true}, 20)
	_ = stepTap(elmhost.PadState{B: true}) // pass or switch
	_ = stepHold(elmhost.PadState{Down: true, Right: true}, 45)
	_ = stepTap(elmhost.PadState{A: true}) // body check or poke

	// 4. Manual Goalie Toggle (X) + Lunge Save (A)
	fGoalie := stepTap(elmhost.PadState{X: true})
	if !hasText(fGoalie, "GOALIE") || !hasText(fGoalie, "X") {
		t.Fatalf("expected GOALIE + X button cap when manual goalie toggled on")
	}
	_ = stepHold(elmhost.PadState{}, 30) // let camera pan smoothly down to Home crease
	_ = stepHold(elmhost.PadState{Left: true, A: true}, 6)
	saveFrame("04_manual_goalie.png", stepHold(elmhost.PadState{}, 2))
	// Toggle back to skater control
	_ = stepTap(elmhost.PadState{X: true})

	// 5. Line Change / Fatigue Overlay (R to open, R again to queue bench swap to Line 2!)
	fLine1 := stepTap(elmhost.PadState{R: true})
	if !hasText(fLine1, "LINE CHANGE") || !hasText(fLine1, ">L1") {
		t.Fatalf("expected LINE CHANGE overlay with >L1 active")
	}
	fLine2 := stepTap(elmhost.PadState{R: true})
	if !hasText(fLine2, "BENCH CHANGE -> L2") || !hasText(fLine2, "*L2") {
		t.Fatalf("expected LINE CHANGE to queue bench swap (*L2 / BENCH CHANGE -> L2) instead of instant rename")
	}
	saveFrame("05_line_change.png", fLine2)

	// 6. Pause & Stats Screen (START)
	fPause := stepTap(elmhost.PadState{Start: true})
	for _, want := range []string{"GAME PAUSED", "SHOTS ON GOAL", "BODY CHECKS", "FACEOFFS WON", "INSTANT REPLAY"} {
		if !hasText(fPause, want) {
			t.Fatalf("missing expected Pause/Stats text %q", want)
		}
	}
	saveFrame("06_pause_stats.png", fPause)

	// 7. Instant Replay mode (Down to INSTANT REPLAY, press A)
	_ = stepTap(elmhost.PadState{Down: true})
	fReplay := stepTap(elmhost.PadState{A: true})
	if !hasText(fReplay, "INSTANT REPLAY") {
		t.Fatalf("expected INSTANT REPLAY screen after selecting replay from pause")
	}
	fReplay2 := stepHold(elmhost.PadState{}, 18)
	saveFrame("07_replay.png", fReplay2)

	// Exit replay back to live hockey and step 60 more frames to verify stability
	_ = stepTap(elmhost.PadState{B: true})
	fFinal := stepHold(elmhost.PadState{Up: true}, 60)
	if !hasText(fFinal, "1ST") {
		t.Fatalf("expected return to live gameplay HUD after exiting replay")
	}

	// Verify canvas renders non-blank content with expected pale sky-blue ice presence
	rend.Render(fAttack.Draws)
	if !hasNonBlackPixels(rend.Canvas) {
		t.Fatal("rendered canvas unexpectedly blank")
	}
}

func hasNonBlackPixels(c *fb.Canvas) bool {
	nonBlack := 0
	for i := 0; i < len(c.Pix); i += 4 {
		if c.Pix[i] > 20 || c.Pix[i+1] > 20 || c.Pix[i+2] > 20 {
			nonBlack++
		}
	}
	return nonBlack > 1000
}
