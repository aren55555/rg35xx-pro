package main

import (
	"image"
	"image/png"
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/haptic"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestEngineLabWasmGameAllFourEnginesAndAudio(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "engine-lab", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Engine Lab WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  2026,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(engine-lab): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	synth := audio.New(44100)

	drainAudio := func() int {
		banks := host.DrainAudioBanks()
		for _, raw := range banks {
			if err := synth.RegisterBankJSON(raw); err != nil {
				t.Fatalf("RegisterBankJSON: %v", err)
			}
		}
		return len(banks)
	}

	rmsPCM := func(pcm []int16) float64 {
		var sum float64
		for _, v := range pcm {
			f := float64(v)
			sum += f * f
		}
		return math.Sqrt(sum / float64(max(len(pcm), 1)))
	}

	hasText := func(frame elmhost.Frame, want string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && d.Str == want {
				return true
			}
		}
		return false
	}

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
			_ = drainAudio()
			last = f
		}
		return last
	}

	stepTap := func(pad elmhost.PadState) elmhost.Frame {
		_ = stepHold(pad, 1)
		return stepHold(elmhost.PadState{}, 2)
	}

	previewDir := os.Getenv("RG_ENGINELAB_PREVIEW_DIR")
	saveCanvas := func(name string, c *fb.Canvas) {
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

	// 1. Initial boot: 2.0L DOHC I4 idling with live engine synth audio.
	if n := drainAudio(); n == 0 {
		t.Fatal("expected initial engine_synth audio payload on boot")
	}
	f0 := stepHold(elmhost.PadState{}, 2)
	for _, want := range []string{"ENGINE LAB", "2.0L DOHC I4", "I4", "BOXER+T", "V6", "V8", "V10+SC", "W12 TT", "F1 V6T", "LIVE"} {
		if !hasText(f0, want) {
			t.Fatalf("missing expected Engine Lab UI text %q on initial frame", want)
		}
	}
	_ = synth.RenderFrame(1500)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 800 {
		t.Fatalf("expected audible I4 idle engine audio, got RMS=%.1f", r)
	}

	// Rev I4 into High-Cam zone (> 5400 RPM) and snapshot.
	fI4Rev := stepHold(elmhost.PadState{A: true}, 75)
	if !hasText(fI4Rev, "HIGH CAM!") {
		t.Fatal("expected HIGH CAM! indicator when revving I4 past 5400 RPM")
	}
	rend.Render(fI4Rev.Draws)
	saveCanvas("enginelab-i4.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 2000 {
		t.Fatalf("expected strong high-RPM I4 sound, got RMS=%.1f", r)
	}
	_ = stepHold(elmhost.PadState{}, 5)

	// 2. Switch Right -> 2.5L WRX Boxer + Turbo, spool up boost, then lift for BOV!
	fBoxer := stepTap(elmhost.PadState{Right: true})
	if !hasText(fBoxer, "2.5L WRX BOXER+T") || !hasText(fBoxer, "UEL HEADER") {
		t.Fatal("expected WRX Boxer+Turbo cutaway and UEL HEADER label")
	}
	fBoxerBoost := stepHold(elmhost.PadState{A: true}, 85)
	rend.Render(fBoxerBoost.Draws)
	saveCanvas("enginelab-boxer-boost.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 2000 {
		t.Fatalf("expected strong Boxer+Turbo boosted sound, got RMS=%.1f", r)
	}
	// Lift off throttle to vent Blow-Off Valve (BOV)!
	fBoxerBOV := stepHold(elmhost.PadState{}, 9)
	if !hasText(fBoxerBOV, "BOV VENT!") {
		t.Fatal("expected BOV VENT! indicator on throttle lift from high boost")
	}
	rend.Render(fBoxerBOV.Draws)
	saveCanvas("enginelab-boxer-bov.png", rend.Canvas)

	// 3. Switch Right -> 3.5L 60D DOHC V6, rev up, and snapshot.
	fV6 := stepTap(elmhost.PadState{Right: true})
	if !hasText(fV6, "3.5L 60D DOHC V6") {
		t.Fatal("expected 3.5L 60D DOHC V6 cutaway")
	}
	fV6Rev := stepHold(elmhost.PadState{A: true}, 60)
	rend.Render(fV6Rev.Draws)
	saveCanvas("enginelab-v6.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 2000 {
		t.Fatalf("expected strong V6 howl sound, got RMS=%.1f", r)
	}
	_ = stepHold(elmhost.PadState{}, 5)

	// 4. Switch Right -> 5.0L 90D Muscle V8, shift to Gear 1, rev hard, and snapshot.
	fV8 := stepTap(elmhost.PadState{Right: true})
	if !hasText(fV8, "5.0L 90D MUSCLE V8") {
		t.Fatal("expected 5.0L 90D MUSCLE V8 cutaway")
	}
	_ = stepTap(elmhost.PadState{Up: true}) // Gear 1
	fV8Rev := stepHold(elmhost.PadState{A: true}, 75)
	if !hasText(fV8Rev, "GEAR 1/6") {
		t.Fatal("expected GEAR 1/6 indicator after shifting up")
	}
	rend.Render(fV8Rev.Draws)
	saveCanvas("enginelab-v8.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 2000 {
		t.Fatalf("expected strong V8 cross-plane roar, got RMS=%.1f", r)
	}

	// 4a. Switch Right -> 5.2L 90D V10 + Twin-Screw Supercharger (7-speed gearbox, zero-lag blower!).
	fV10 := stepTap(elmhost.PadState{Right: true})
	if !hasText(fV10, "5.2L V10 + S/C") || !hasText(fV10, "S/C BLOWER") || !hasText(fV10, "S/C BOOST") {
		t.Fatal("expected 5.2L V10 + S/C cutaway, S/C BLOWER, and S/C BOOST gauge")
	}
	fV10Rev := stepHold(elmhost.PadState{A: true}, 75)
	rend.Render(fV10Rev.Draws)
	saveCanvas("enginelab-v10sc.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 2000 {
		t.Fatalf("expected strong V10 + Supercharger scream, got RMS=%.1f", r)
	}
	_ = stepHold(elmhost.PadState{}, 5)

	// 4b. Switch Right -> 6.0L Bugatti Veyron W12 Twin-Turbo (4-bank W-block, twin turbos, BOV!).
	fW12 := stepTap(elmhost.PadState{Right: true})
	if !hasText(fW12, "6.0L VEYRON W12 TT") || !hasText(fW12, "VEYRON W12") || !hasText(fW12, "TWIN TURBO") {
		t.Fatal("expected 6.0L VEYRON W12 TT cutaway, VEYRON W12 plenum, and TWIN TURBO gauge")
	}
	fW12Boost := stepHold(elmhost.PadState{A: true}, 85)
	rend.Render(fW12Boost.Draws)
	saveCanvas("enginelab-w12.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 2000 {
		t.Fatalf("expected strong Veyron W12 Twin-Turbo roar, got RMS=%.1f", r)
	}
	fW12BOV := stepHold(elmhost.PadState{}, 9)
	if !hasText(fW12BOV, "BOV VENT!") {
		t.Fatal("expected BOV VENT! indicator on W12 Twin-Turbo throttle lift")
	}

	// 4c. Switch Right -> 2026 F1 Spec 1.6L V6T + 350kW MGU-K Hybrid (15,000 RPM, 8-speed gearbox!).
	fF1 := stepTap(elmhost.PadState{Right: true})
	if !hasText(fF1, "1.6L F1 V6T+MGU-K") || !hasText(fF1, "F1 2026") {
		t.Fatal("expected 2026 F1 V6T+MGU-K cutaway")
	}
	for range 8 {
		_ = stepTap(elmhost.PadState{Y: true})
	}
	fF1Rev := stepHold(elmhost.PadState{A: true}, 95)
	if !hasText(fF1Rev, "GEAR 8/8") || !hasText(fF1Rev, "DEPLOY 350KW") {
		t.Fatal("expected GEAR 8/8 and DEPLOY 350KW when pulling F1 V6T")
	}
	rend.Render(fF1Rev.Draws)
	saveCanvas("enginelab-f1.png", rend.Canvas)
	if r := rmsPCM(synth.RenderFrame(4410)); r < 1800 {
		t.Fatalf("expected strong F1 V6T+MGU-K sound, got RMS=%.1f", r)
	}
	// Step back left 3 times (F1 -> W12 -> V10SC -> V8) so reboot save-state check below restores V8.
	for range 3 {
		_ = stepTap(elmhost.PadState{Left: true})
	}

	// 5. Verify Slow-Mo (L), Auto Dyno (X), and Mute (SELECT -> exact silence).
	fSlow := stepTap(elmhost.PadState{L: true})
	if !hasText(fSlow, "0.2X SLOW") {
		t.Fatal("expected 0.2X SLOW badge after pressing L")
	}
	fDyno := stepTap(elmhost.PadState{X: true})
	if !hasText(fDyno, "DYNO ON") {
		t.Fatal("expected DYNO ON status after pressing X")
	}
	fMute := stepTap(elmhost.PadState{Select: true})
	if !hasText(fMute, "MUTED") {
		t.Fatal("expected MUTED status after pressing SELECT")
	}
	_ = synth.RenderFrame(1200)
	if rmsPCM(synth.RenderFrame(2205)) != 0 {
		t.Fatal("expected exact silence after muting Engine Lab")
	}

	// 6. Verify persistent save state recalls last selected engine (V8) + slow-mo flag.
	saved := host.SavedState()
	if saved == "" {
		t.Fatal("expected non-empty saved state after switching engines")
	}
	host2, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:         2026,
		Theme:        "purple",
		InitialState: saved,
	})
	if err != nil {
		t.Fatalf("reboot with saved state: %v", err)
	}
	defer host2.Close()
	fReboot, err := host2.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	if !hasText(fReboot, "5.0L 90D MUSCLE V8") || !hasText(fReboot, "0.2X SLOW") {
		t.Fatalf("expected rebooted Engine Lab to restore V8 + 0.2X SLOW from saved=%q", saved)
	}

	// 7. Verify Game Library discovers engine-lab.
	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir)
	found := false
	for _, e := range entries {
		if e.ID == "engine-lab" && !e.ComingSoon && e.Runtime == settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_WASM_CANVAS_V1 {
			found = true
			break
		}
	}
	if !found {
		t.Fatalf("expected engine-lab wasm-canvas-v1 entry in library discovery, got %+v", entries)
	}

	// 8. 3000-frame multi-button soak check (exercise ALL buttons including START/crank, B/blip, Y/gear, X/dyno, sticks, no leaks/timeouts).
	_, _, memBefore := host.AllocStats()
	for i := range 3000 {
		pad := elmhost.PadState{}
		switch i % 300 {
		case 10:
			pad.Right = true
		case 40:
			pad.Start = true // ignition off
		case 65:
			pad.Start = true // starter crank!
		case 120:
			pad.B = true // blip / downshift
		case 150:
			pad.Y = true // gear up
		case 180:
			pad.X = true // dyno pull
		case 240:
			pad.Down = true // gear down
		case 270:
			pad.Left = true
		}
		if i%60 < 25 {
			pad.A = true
		}
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step %d: %v", i, err)
		}
		_ = host.DrainAudioBanks()
	}
	allocs, deallocs, memAfter := host.AllocStats()
	t.Logf("3000-frame soak: allocs=%d deallocs=%d diff=%d memBefore=%d memAfter=%d", allocs, deallocs, int64(allocs)-int64(deallocs), memBefore, memAfter)
	if memAfter > memBefore+256*1024 {
		t.Fatalf("unexpected WASM memory growth during 3000-frame soak: before=%d after=%d", memBefore, memAfter)
	}
}

func TestEngineLabIdleSubnormalRepro(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "engine-lab", "game.wasm")
	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{Seed: 2026, Theme: "purple"})
	if err != nil {
		t.Fatal(err)
	}
	defer host.Close()
	// Switch to Boxer, rev for 60 frames, then sit idle for 5000 frames!
	_ = host.SendGamepads([4]elmhost.PadState{{Right: true}})
	_, _ = host.Step(16.666)
	_ = host.SendGamepads([4]elmhost.PadState{{A: true}})
	for range 60 {
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("rev step: %v", err)
		}
		_ = host.DrainAudioBanks()
	}
	_ = host.SendGamepads([4]elmhost.PadState{})
	var maxStep time.Duration
	var maxFrame int
	var maxJSON string
	for i := range 5000 {
		t0 := time.Now()
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("IDLE CRASH REPRODUCED at frame %d (%.1fs): %v", i, float64(i)/60.0, err)
		}
		dt := time.Since(t0)
		banks := host.DrainAudioBanks()
		if dt > maxStep {
			maxStep = dt
			maxFrame = i
			if len(banks) > 0 {
				maxJSON = string(banks[0])
			}
		}
		if i == 0 || i == 300 || i == 1000 || i == 4999 {
			a, d, m := host.AllocStats()
			var js string
			if len(banks) > 0 {
				js = string(banks[0])
			}
			t.Logf("i=%d dt=%v alloc=%d dealloc=%d mem=%d json=%s", i, dt, a, d, m, js)
		}
	}
	t.Logf("MAX STEP: frame=%d dt=%v json=%s", maxFrame, maxStep, maxJSON)
}

func TestEngineLabHapticFeedbackRPMInline(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "engine-lab", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Engine Lab WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  2026,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(engine-lab): %v", err)
	}
	defer host.Close()

	hasText := func(frame elmhost.Frame, want string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && d.Str == want {
				return true
			}
		}
		return false
	}

	// collectRumbles runs `frames` steps with `pad` held and returns all valid haptic durations emitted.
	collectRumbles := func(pad elmhost.PadState, frames int) (elmhost.Frame, []time.Duration) {
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		var (
			last    elmhost.Frame
			rumbles []time.Duration
		)
		for range frames {
			f, err := host.Step(16.666)
			if err != nil {
				t.Fatal(err)
			}
			_ = host.DrainAudioBanks()
			for _, cue := range f.SFX {
				if dur, ok := haptic.ParseCue(cue); ok {
					rumbles = append(rumbles, dur)
				}
			}
			last = f
		}
		return last, rumbles
	}

	stepTap := func(pad elmhost.PadState) elmhost.Frame {
		_, _ = collectRumbles(pad, 1)
		f, _ := collectRumbles(elmhost.PadState{}, 2)
		return f
	}

	// 1. I4 at idle (850 RPM): must emit zero rumble cues.
	if _, idleRumbles := collectRumbles(elmhost.PadState{}, 60); len(idleRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues on I4 idle, got %d (%v)", len(idleRumbles), idleRumbles)
	}

	// 2. I4 low-cam rev (below 5,400 RPM in Gear 2): must emit zero rumble cues until HI-CAM.
	for range 2 {
		_ = stepTap(elmhost.PadState{Y: true}) // Gear 2 (moderate climb through 5,400 RPM)
	}
	fLowCam, lowCamRumbles := collectRumbles(elmhost.PadState{A: true}, 40)
	if hasText(fLowCam, "HIGH CAM!") {
		t.Fatal("expected I4 to still be below 5,400 RPM after 40 frames in Gear 2")
	}
	if len(lowCamRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues below HI-CAM threshold, got %d", len(lowCamRumbles))
	}

	// 3. Continue pulling in Gear 2 into HI-CAM (5,400..~7,600 RPM, still below redline) and verify pulses fire.
	var (
		hiCamEarlyRumbles []time.Duration
		sawHiCam          bool
	)
	if err := host.SendGamepads([4]elmhost.PadState{{A: true}}); err != nil {
		t.Fatal(err)
	}
	for range 120 {
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		_ = host.DrainAudioBanks()
		if hasText(f, "HIGH CAM!") {
			sawHiCam = true
		}
		if sawHiCam {
			for _, cue := range f.SFX {
				if dur, ok := haptic.ParseCue(cue); ok {
					hiCamEarlyRumbles = append(hiCamEarlyRumbles, dur)
				}
			}
			if len(hiCamEarlyRumbles) >= 6 {
				break
			}
		}
	}
	if !sawHiCam || len(hiCamEarlyRumbles) == 0 {
		t.Fatalf("expected I4 HI-CAM (>5400 RPM) to trigger haptic rumble pulses (sawHiCam=%t pulses=%d)", sawHiCam, len(hiCamEarlyRumbles))
	}

	// Shift back to Neutral and wind I4 all the way to redline (8,500 RPM): pulses must intensify & speed up!
	for range 2 {
		_ = stepTap(elmhost.PadState{Down: true})
	}
	_, _ = collectRumbles(elmhost.PadState{A: true}, 90) // reach 8,500 RPM redline
	_, i4RedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(i4RedlineRumbles) < 16 {
		t.Fatalf("expected rapid RPM-inline redline rumble pulses on I4 (8,500 RPM), got %d in 2s", len(i4RedlineRumbles))
	}

	// Coast down below 5,400 RPM -> rumble must stop cleanly.
	_, _ = collectRumbles(elmhost.PadState{}, 120)
	if _, settledRumbles := collectRumbles(elmhost.PadState{}, 45); len(settledRumbles) != 0 {
		t.Fatalf("expected rumble to stop once I4 drops below HI-CAM, got %d cues", len(settledRumbles))
	}

	// 4. Switch to Boxer+T (1 right) -> redline emits rumble; low RPM does not.
	_ = stepTap(elmhost.PadState{Right: true})
	if _, midRumbles := collectRumbles(elmhost.PadState{A: true}, 15); len(midRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues on Boxer+T well below redline, got %d", len(midRumbles))
	}
	_, _ = collectRumbles(elmhost.PadState{A: true}, 95)
	_, boxerRedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(boxerRedlineRumbles) < 12 {
		t.Fatalf("expected Boxer+T redline haptic pulses, got %d in 2s", len(boxerRedlineRumbles))
	}

	// 5. Switch to V6 (1 right) -> redline emits rumble.
	_ = stepTap(elmhost.PadState{Right: true})
	_, _ = collectRumbles(elmhost.PadState{A: true}, 110)
	_, v6RedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(v6RedlineRumbles) < 14 {
		t.Fatalf("expected V6 redline haptic pulses, got %d in 2s", len(v6RedlineRumbles))
	}

	// 6. Switch to V8 (1 right, 6,800 RPM redline) -> measure 2.0s redline pulse count.
	_ = stepTap(elmhost.PadState{Right: true})
	if _, v8LowRumbles := collectRumbles(elmhost.PadState{A: true}, 15); len(v8LowRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues on V8 below redline, got %d", len(v8LowRumbles))
	}
	_, _ = collectRumbles(elmhost.PadState{A: true}, 115)
	_, v8RedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(v8RedlineRumbles) < 12 {
		t.Fatalf("expected V8 redline haptic pulses, got %d in 2s", len(v8RedlineRumbles))
	}

	// 6b. Switch to V10+SC (1 right, 8,800 RPM redline) -> measure 2.0s redline pulse count.
	_ = stepTap(elmhost.PadState{Right: true})
	if _, v10LowRumbles := collectRumbles(elmhost.PadState{A: true}, 12); len(v10LowRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues on V10+SC below redline, got %d", len(v10LowRumbles))
	}
	_, _ = collectRumbles(elmhost.PadState{A: true}, 95)
	_, v10RedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(v10RedlineRumbles) < 16 {
		t.Fatalf("expected V10+SC redline haptic pulses, got %d in 2s", len(v10RedlineRumbles))
	}

	// 6c. Switch to Veyron W12 TT (1 right, 6,600 RPM redline) -> measure 2.0s redline pulse count.
	_ = stepTap(elmhost.PadState{Right: true})
	if _, w12LowRumbles := collectRumbles(elmhost.PadState{A: true}, 12); len(w12LowRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues on W12 TT below redline, got %d", len(w12LowRumbles))
	}
	_, _ = collectRumbles(elmhost.PadState{A: true}, 95)
	_, w12RedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(w12RedlineRumbles) < 12 {
		t.Fatalf("expected Veyron W12 TT redline haptic pulses, got %d in 2s", len(w12RedlineRumbles))
	}
	if len(v10RedlineRumbles) <= len(w12RedlineRumbles) {
		t.Fatalf("expected V10+SC 8,800 RPM redline cadence (%d/2s) to be faster than W12 6,600 RPM (%d/2s)",
			len(v10RedlineRumbles), len(w12RedlineRumbles))
	}

	// 7. Switch to F1 V6T (1 right, 15,000 RPM redline) -> measure 2.0s redline pulse count.
	// At 15,000 RPM vs V8's 6,800 RPM, F1 haptic pulse cadence must be significantly faster!
	_ = stepTap(elmhost.PadState{Right: true})
	if _, f1LowRumbles := collectRumbles(elmhost.PadState{A: true}, 10); len(f1LowRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues on F1 V6T below redline, got %d", len(f1LowRumbles))
	}
	_, _ = collectRumbles(elmhost.PadState{A: true}, 105)
	_, f1RedlineRumbles := collectRumbles(elmhost.PadState{A: true}, 120)
	if len(f1RedlineRumbles) <= len(v8RedlineRumbles)+10 {
		t.Fatalf("expected F1 15,000 RPM redline cadence (%d pulses/2s) to be significantly faster than V8 6,800 RPM (%d pulses/2s)",
			len(f1RedlineRumbles), len(v8RedlineRumbles))
	}

	// 8. Turning ignition OFF must immediately halt haptic pulses.
	_ = stepTap(elmhost.PadState{Start: true})
	if _, offRumbles := collectRumbles(elmhost.PadState{A: true}, 60); len(offRumbles) != 0 {
		t.Fatalf("expected 0 rumble cues with ignition OFF, got %d", len(offRumbles))
	}

	t.Logf("Haptic pulse rates (per 2s window): W12@6600=%d, V8@6800=%d, Boxer@7000=%d, V6@7500=%d, I4@8500=%d, V10SC@8800=%d, F1@15000=%d",
		len(w12RedlineRumbles), len(v8RedlineRumbles), len(boxerRedlineRumbles), len(v6RedlineRumbles), len(i4RedlineRumbles), len(v10RedlineRumbles), len(f1RedlineRumbles))
}
