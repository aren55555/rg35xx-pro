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
	for _, want := range []string{"ENGINE LAB", "2.0L DOHC I4", "I4", "BOXER+T", "V6", "V8", "F1 V6T", "LIVE"} {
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

	// 4b. Switch Right -> 2026 F1 Spec 1.6L V6T + 350kW MGU-K Hybrid (15,000 RPM, 8-speed gearbox!).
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
	// Step back left to V8 so reboot save-state check below remains on V8 (or test F1 directly!).
	_ = stepTap(elmhost.PadState{Left: true})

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
