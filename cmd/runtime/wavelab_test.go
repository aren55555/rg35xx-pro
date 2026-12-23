package main

import (
	"image"
	"image/png"
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestWaveLabElmGameEndToEndAudioAndCharts(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "wave-lab", "elm.js")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled Wave Lab bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := elmhost.NewFromFile(bundle, elmhost.Config{
		Seed:       2026,
		ExtraFlags: map[string]any{"theme": "purple"},
	})
	if err != nil {
		t.Fatalf("NewFromFile(wave-lab): %v", err)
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

	stepPress := func(pad elmhost.PadState) elmhost.Frame {
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		if _, err := host.Step(16.666); err != nil {
			t.Fatal(err)
		}
		if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
			t.Fatal(err)
		}
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		return f
	}

	previewDir := os.Getenv("RG_WAVELAB_PREVIEW_DIR")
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

	// 1. Initial state: CONSTRUCTIVE (Sine 220 Hz + Sine 220 Hz, ADD, live audio ON).
	if n := drainAudio(); n == 0 {
		t.Fatal("expected initial Ports.audio SynthLab payload on boot")
	}
	f0, err := host.Step(16.666)
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"WAVE LAB", "CONSTRUCTIVE", "WAVE 1", "WAVE 2", "W3 = W1 + W2", "LIVE AUDIO"} {
		if !hasText(f0, want) {
			t.Fatalf("missing expected Wave Lab UI text %q on initial frame", want)
		}
	}
	rend.Render(f0.Draws)
	saveCanvas("wavelab-constructive.png", rend.Canvas)

	_ = synth.RenderFrame(1000) // warm click-free gain ramp
	constRMS := rmsPCM(synth.RenderFrame(4410))
	if constRMS < 3000 {
		t.Fatalf("expected loud constructive audio output (>=3000 RMS), got %.1f", constRMS)
	}

	// 2. Press Blue X -> DESTRUCTIVE (180 deg phase cancellation -> exact audio silence!).
	fDest := stepPress(elmhost.PadState{X: true})
	if n := drainAudio(); n == 0 {
		t.Fatal("expected Ports.audio update when switching to DESTRUCTIVE preset")
	}
	if !hasText(fDest, "DESTRUCTIVE!") || !hasText(fDest, "CANCELLED (0%)") { //nolint:misspell // matches Wave Lab Elm UI text
		t.Fatal("expected DESTRUCTIVE! badge and CANCELLED (0%) indicator on preset 2") //nolint:misspell // matches Wave Lab Elm UI text
	}
	rend.Render(fDest.Draws)
	saveCanvas("wavelab-destructive.png", rend.Canvas)

	destRMS := rmsPCM(synth.RenderFrame(4410))
	if destRMS > 1.0 {
		t.Fatalf("expected destructive phase cancellation (<1.0 RMS), got %.3f", destRMS)
	}

	// 3. Press X -> BEATS 3HZ, then X -> SUBTRACTOR (Square - Sine).
	fBeats := stepPress(elmhost.PadState{X: true})
	_ = drainAudio()
	if !hasText(fBeats, "BEATS 3 HZ") {
		t.Fatal("expected BEATS 3 HZ badge on preset 3")
	}
	fSub := stepPress(elmhost.PadState{X: true})
	_ = drainAudio()
	if !hasText(fSub, "W3 = W1 - W2") {
		t.Fatal("expected W3 = W1 - W2 header on SUBTRACTOR preset 4")
	}
	rend.Render(fSub.Draws)
	saveCanvas("wavelab-subtractor.png", rend.Canvas)
	subRMS := rmsPCM(synth.RenderFrame(4410))
	if subRMS < 1500 {
		t.Fatalf("expected audible harmonic difference for Square - Sine, got %.1f", subRMS)
	}

	// 4. Press Red A -> MUTE silences SynthLab cleanly.
	fMute := stepPress(elmhost.PadState{A: true})
	_ = drainAudio()
	if !hasText(fMute, "MUTED") {
		t.Fatal("expected MUTED indicator after pressing A")
	}
	_ = synth.RenderFrame(1000) // ramp down
	if rmsPCM(synth.RenderFrame(2205)) != 0 {
		t.Fatal("expected exact silence after muting Wave Lab")
	}

	// 5. Verify Game Library discovers all 4 playable games + 1 trailing COMING SOON slot.
	gamesDir := filepath.Join("..", "..", ".build", "games")
	entries := discoverLibraryEntries(gamesDir)
	if len(entries) != 5 {
		t.Fatalf("expected 4 playable games + 1 trailing COMING SOON (5 total), got %d: %+v", len(entries), entries)
	}
	foundWave := false
	for i := range 4 {
		if entries[i].ComingSoon {
			t.Fatalf("slot %d unexpectedly ComingSoon: %+v", i, entries[i])
		}
		if entries[i].ID == "wave-lab" {
			foundWave = true
		}
	}
	if !foundWave || !entries[4].ComingSoon {
		t.Fatalf("expected wave-lab in first 4 entries and trailing COMING SOON at index 4: %+v", entries)
	}

	if previewDir != "" {
		lib := newLibraryUI(entries)
		lib.selected = 3     // highlight Wave Lab cartridge!
		lib.scrollOffset = 2 // show Times Table, Wave Lab (selected), and trailing COMING SOON!
		hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 92, Brightness: 204, VolumePct: 60}}
		volHUD := newVolumeHUD(hwHost)
		defer volHUD.Close()
		themes := newThemeStore()
		defer themes.Close()
		themes.Set(artwork.ThemePurple)
		menu := newSysMenu(hwHost, volHUD)
		defer menu.Close()
		menu.SetThemeStore(themes)
		menu.refreshHardwareStatus()
		libCanvas := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
		lib.Draw(libCanvas, menu, time.Date(2026, 12, 20, 1, 0, 0, 0, time.UTC))
		saveCanvas("library-4games-wavelab.png", libCanvas)
	}
}
