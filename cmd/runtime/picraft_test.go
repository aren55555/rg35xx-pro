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
)

func TestPiCraftElmGameFullQuest(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "pi-craft", "elm.js")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled PI-CRAFT bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := elmhost.NewFromFile(bundle, elmhost.Config{
		Seed:       314159,
		ExtraFlags: map[string]any{"theme": "forest"},
	})
	if err != nil {
		t.Fatalf("NewFromFile(pi-craft): %v", err)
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
	for _, cue := range []string{"blip", "thunk", "boing", "ding", "slice", "smudge", "fanfare"} {
		synth.Play(cue)
		pcm := synth.RenderFrame(4410) // 100ms check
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
			t.Fatalf("expected audible PCM for SFX cue %q (peak >= 500), got %d", cue, peak)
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

	// Helper: advance through active RPG dialog boxes until cleared (capped to avoid infinite loops).
	advanceDialog := func(maxPresses int) elmhost.Frame {
		var f elmhost.Frame
		for range maxPresses {
			f, _ = pulse(elmhost.PadState{A: true})
			if !hasText(f, "NEXT") && !hasText(f, "...") {
				return f
			}
		}
		return f
	}

	// 1. Title screen
	frame, _ := stepHold(elmhost.PadState{}, 10)
	if !hasText(frame, "PI-CRAFT") || !hasText(frame, "THE 3-AND-A-BIT QUEST") {
		t.Fatalf("expected title screen text PI-CRAFT / THE 3-AND-A-BIT QUEST")
	}
	savePreview("01-title.png", frame)

	// 2. Enter Workshop Hub & verify PIP intro dialog
	_, _ = pulse(elmhost.PadState{A: true})
	frame, _ = stepHold(elmhost.PadState{}, 45) // let typewriter reveal
	if !hasText(frame, "PIP") || !hasText(frame, "SECRET RULE") {
		t.Fatalf("expected PIP intro dialog in Workshop Hub")
	}
	savePreview("02-hub-intro.png", frame)
	frame = advanceDialog(6)
	if !hasText(frame, "WORKSHOP HUB") || !hasText(frame, "STARS: 0/3") {
		t.Fatalf("expected active Workshop Hub with STARS: 0/3")
	}
	savePreview("03-hub.png", frame)

	// 3. Walk straight up to locked Door 2 (PIE) and verify funny boing + locked message
	// Walk left slightly around PIP, up to y=68, right to door2X=192
	stepHold(elmhost.PadState{Left: true}, 15)
	stepHold(elmhost.PadState{Up: true}, 40)
	stepHold(elmhost.PadState{Right: true}, 15)
	_, lockSFX := pulse(elmhost.PadState{A: true})
	if !hasSFX(lockSFX, "boing") {
		t.Fatalf("expected boing SFX when trying locked Door 2, got %v", lockSFX)
	}
	_ = advanceDialog(4)

	// 4. Walk left to Door 1 (WHEELS at x=76) and enter Chapter 1!
	stepHold(elmhost.PadState{Left: true}, 55)
	_, _ = pulse(elmhost.PadState{A: true})
	frame, _ = stepHold(elmhost.PadState{}, 45)
	if !hasText(frame, "CH 1: CHARIOT WHEEL") || !hasText(frame, "BUILDER") {
		t.Fatalf("expected Chapter 1 Chariot Wheel intro dialog")
	}
	frame = advanceDialog(6)
	savePreview("04-ch1-wheel.png", frame)

	// Helper to complete one Wheel Maker round (3 across-sticks + 1 glowing smudge)
	completeWheelRound := func(roundIdx int, saveSmudgeShot bool) {
		// Align vertically with rack & wheel center (y = 104)
		stepHold(elmhost.PadState{Up: true}, 20)
		for stick := 1; stick <= 3; stick++ {
			// Walk to left Stick Rack (x <= 90)
			stepHold(elmhost.PadState{Left: true}, 68)
			_, grabSFX := pulse(elmhost.PadState{A: true})
			if !hasSFX(grabSFX, "thunk") {
				t.Fatalf("round %d stick %d: expected thunk on grab, got %v", roundIdx, stick, grabSFX)
			}
			// Walk right all the way to the Wheel Workbench rim
			stepHold(elmhost.PadState{Right: true}, 68)
			_, placeSFX := pulse(elmhost.PadState{A: true})
			if !hasSFX(placeSFX, "thunk") {
				t.Fatalf("round %d stick %d: expected thunk on wrap, got %v", roundIdx, stick, placeSFX)
			}
			if roundIdx == 0 && stick == 3 {
				fPlace, _ := stepHold(elmhost.PadState{}, 50)
				if !hasText(fPlace, "SMUDGE") {
					t.Fatalf("expected Builder smudge dialog after 3rd stick")
				}
				if saveSmudgeShot {
					savePreview("05-ch1-smudge.png", fPlace)
				}
				advanceDialog(4)
			}
		}

		// Grab glowing Smudge from left pedestal & snap into the gap!
		stepHold(elmhost.PadState{Left: true}, 68)
		_, smGrab := pulse(elmhost.PadState{A: true})
		if !hasSFX(smGrab, "sparkle") {
			t.Fatalf("round %d: expected sparkle when grabbing smudge, got %v", roundIdx, smGrab)
		}
		stepHold(elmhost.PadState{Right: true}, 68)
		fSnap, snapSFX := pulse(elmhost.PadState{A: true})
		if !hasSFX(snapSFX, "smudge") || !hasSFX(snapSFX, "fanfare") {
			t.Fatalf("round %d: expected smudge+fanfare on snapping smudge, got %v", roundIdx, snapSFX)
		}
		if saveSmudgeShot {
			savePreview("06-ch1-done.png", fSnap)
		}
		// Wait out celebrateTimer (78 frames) and advance transition dialog
		stepHold(elmhost.PadState{}, 85)
		frame = advanceDialog(6)
	}

	completeWheelRound(0, true) // Chariot Wheel
	if !hasText(frame, "GIANT WAGON WHEEL") {
		t.Fatalf("expected Round 2 GIANT WAGON WHEEL")
	}
	completeWheelRound(1, false) // Giant Wagon Wheel
	if !hasText(frame, "TINY COOKIE") {
		t.Fatalf("expected Round 3 TINY COOKIE")
	}
	completeWheelRound(2, false) // Tiny Cookie -> unlocks Door 2 & returns to Hub

	if !hasText(frame, "WORKSHOP HUB") || !hasText(frame, "STARS: 1/3") {
		t.Fatalf("expected return to Workshop Hub with STARS: 1/3")
	}

	// 5. Enter Door 2: Archimedes' Pie (walk around PIP to x=192, y=68)
	stepHold(elmhost.PadState{Left: true}, 15)
	stepHold(elmhost.PadState{Up: true}, 45)
	stepHold(elmhost.PadState{Right: true}, 15)
	frame, _ = pulse(elmhost.PadState{A: true})
	frame = advanceDialog(8)
	if !hasText(frame, "CH 2: ARCHIMEDES' PIE") || !hasText(frame, "HIGH!") {
		t.Fatalf("expected Chapter 2 Archimedes' Pie with HIGH! wobble")
	}
	savePreview("07-ch2-pie-4.png", frame)

	// Slice corners: 4 -> 8 -> 16 -> 32!
	for _, want := range []string{"8 STRAIGHT SIDES", "16 STRAIGHT SIDES", "32 STRAIGHT SIDES"} {
		fSlice, sfx := pulse(elmhost.PadState{A: true})
		if !hasSFX(sfx, "slice") {
			t.Fatalf("expected slice SFX when chopping to %s, got %v", want, sfx)
		}
		if !hasText(fSlice, want) {
			t.Fatalf("expected %q after chopping corners", want)
		}
		frame = fSlice
	}
	// Let wobble meter animate down to empty
	frame, _ = stepHold(elmhost.PadState{}, 30)
	if !hasText(frame, "SMOOTH!") {
		t.Fatalf("expected SMOOTH! wobble meter at 32 sides")
	}
	savePreview("08-ch2-pie-32.png", frame)
	stepHold(elmhost.PadState{}, 50)
	frame = advanceDialog(6)
	if !hasText(frame, "WORKSHOP HUB") || !hasText(frame, "STARS: 2/3") {
		t.Fatalf("expected return to Workshop Hub with STARS: 2/3")
	}

	// 6. Enter Door 3: Buffon's Parlor (walk right to door3X=308, up to y=68)
	stepHold(elmhost.PadState{Right: true}, 55)
	stepHold(elmhost.PadState{Up: true}, 45)
	frame, _ = pulse(elmhost.PadState{A: true})
	frame = advanceDialog(6)
	if !hasText(frame, "CH 3: CRAZY STICK TOSS") {
		t.Fatalf("expected Chapter 3 Crazy Stick Toss")
	}

	gotDing := false
	for i := range 22 {
		// Move aiming hand smoothly across the striped floor
		var dir elmhost.PadState
		switch i % 3 {
		case 1:
			dir = elmhost.PadState{Left: true, Down: true}
		case 2:
			dir = elmhost.PadState{Up: true}
		default:
			dir = elmhost.PadState{Right: true}
		}
		stepHold(dir, 5)
		fToss, tossSFX := pulse(elmhost.PadState{A: true})
		if hasSFX(tossSFX, "ding") {
			gotDing = true
		}
		frame = fToss
		stepHold(elmhost.PadState{}, 8) // cooldown
	}
	if !gotDing {
		t.Fatalf("expected at least one crack-hit ding SFX during 22 toothpick tosses")
	}
	frame, _ = stepHold(elmhost.PadState{}, 25)
	if !hasText(frame, "STICKS: 22/22") || !hasText(frame, "3.14") {
		t.Fatalf("expected STICKS: 22/22 and MAGIC GUESS settled at 3.14")
	}
	savePreview("09-ch3-parlor.png", frame)

	// Wait celebrateTimer -> Tinkerer clear dialog -> auto-enters Finale Ceremony!
	stepHold(elmhost.PadState{}, 60)
	frame = advanceDialog(6)
	// Let PIP's first ceremony line reveal, then advance to Pi reveal line!
	stepHold(elmhost.PadState{}, 45)
	pulse(elmhost.PadState{A: true}) // line 2: reveals big golden pixel Pi!
	frame, _ = stepHold(elmhost.PadState{}, 50)
	if !hasText(frame, "FUNNY NAME: PI!") {
		t.Fatalf("expected PIP finale reveal mentioning PI!")
	}
	savePreview("10-finale-ceremony.png", frame)

	// Advance to Trophy Card!
	frame = advanceDialog(6)
	if !hasText(frame, "BADGE UNLOCKED: CIRCLE MASTER") || !hasText(frame, "3.14") || !hasText(frame, "PLAY AGAIN") {
		t.Fatalf("expected Finale Trophy Card with BADGE UNLOCKED: CIRCLE MASTER, 3.14, and PLAY AGAIN")
	}
	savePreview("11-finale-trophy.png", frame)

	// Press A (PLAY AGAIN) and verify fresh quest starts cleanly in Hub!
	frame, _ = pulse(elmhost.PadState{A: true})
	frame = advanceDialog(6)
	if !hasText(frame, "WORKSHOP HUB") || !hasText(frame, "STARS: 0/3") {
		t.Fatalf("expected PLAY AGAIN to reset quest to Workshop Hub with STARS: 0/3")
	}
}
