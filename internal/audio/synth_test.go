package audio

import (
	"math"
	"testing"

	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

func TestSynthMusicAndAllSFX(t *testing.T) {
	s := New(44100)

	// Idle silence when track is none.
	idle := s.RenderFrame(735)
	if hasSignal(idle) {
		t.Fatal("expected silence when track is none and no SFX played")
	}

	// Background music produces signal for every built-in track (Mount Diablo + Freight).
	for _, track := range []string{"title", "climb", "boss", "win", "cruise", "pass", "hub"} {
		s.SetTrack(track)
		gotSignal := false
		for range 10 {
			if hasSignal(s.RenderFrame(735)) {
				gotSignal = true
			}
		}
		if !gotSignal {
			t.Errorf("expected non-zero PCM for music track %q", track)
		}
	}

	// Muting silences output.
	s.SetMuted(true)
	if hasSignal(s.RenderFrame(735)) {
		t.Fatal("expected silence when muted")
	}
	s.SetMuted(false)
	s.SetTrack("none")

	// Exercise all built-in SFX and character voices cleanly without panic or silence.
	cues := []string{
		// Mount Diablo cues
		"jump", "djump", "punch", "swish", "sword", "gun", "rocket", "boom",
		"fart", "laser", "hurt", "coin", "diamond", "heart", "pickup",
		"enemyDie", "ko", "roar", "clear", "breath", "freeze", "zap", "stomp",
		"select", "shoot", "crumble", "cash", "jet", "win",
		"voice_goblin", "voice_fairy", "voice_popstar", "voice_dino",
		"voice_tree", "voice_pie", "voice_dog", "voice_block",
		"voice_poopy", "voice_ghost", "voice_beer", "voice_spider",
		// Freight Company highway game cues
		"horn", "lane", "boost", "hub", "crash", "takeover", "autopilot", "click",
	}
	for _, cue := range cues {
		s2 := New(44100)
		s2.Play(cue)
		pcm := s2.RenderFrame(4410) // 100ms
		if !hasSignal(pcm) {
			t.Errorf("expected non-zero PCM for cue %q", cue)
		}
	}
}

func TestSynthCustomAudioBankRegistration(t *testing.T) {
	s := New(44100)

	// Unknown track and SFX produce silence before registration.
	s.SetTrack("hyperdrive")
	if hasSignal(s.RenderFrame(2205)) {
		t.Fatal("expected silence for unregistered track")
	}
	s.SetTrack("none")
	s.Play("warp")
	if hasSignal(s.RenderFrame(2205)) {
		t.Fatal("expected silence for unregistered SFX")
	}

	bankJSON := []byte(`{
		"songs": {
			"hyperdrive": {
				"bpm": 135,
				"bass": [36, 0, 43, 0],
				"lead": [72, 76, 79, 84],
				"hihat_step": 2
			},
			"nebula": {
				"bpm": 118,
				"style": "space",
				"bass": [41, 0, 53, 0],
				"lead": [76, 0, 83, 0],
				"pad": [57, 0, 0, 0],
				"arp": [65, 69, 72, 76],
				"hihat_step": 4
			}
		},
		"sfx": {
			"warp": [
				{ "wave": "sawtooth", "freq0": 200, "freq1": 900, "dur": 0.15, "vol": 0.18 },
				{ "wave": "noise", "freq0": 2400, "freq1": 600, "dur": 0.10, "vol": 0.15, "delay": 0.02 }
			],
			"arpeggio": [
				{ "wave": "triangle", "notes": [60, 64, 67, 72], "dur": 0.08, "vol": 0.14, "gap": 0.03 }
			]
		}
	}`)
	if err := s.RegisterBankJSON(bankJSON); err != nil {
		t.Fatalf("RegisterBankJSON: %v", err)
	}

	for _, trk := range []string{"hyperdrive", "nebula"} {
		s.SetTrack(trk)
		gotMusic := false
		for range 12 {
			if hasSignal(s.RenderFrame(735)) {
				gotMusic = true
			}
		}
		if !gotMusic {
			t.Fatalf("expected non-zero PCM for custom registered track %q", trk)
		}
	}

	for _, cue := range []string{"warp", "arpeggio"} {
		s2 := New(44100)
		if err := s2.RegisterBankJSON(bankJSON); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
		}
		s2.Play(cue)
		if !hasSignal(s2.RenderFrame(4410)) {
			t.Errorf("expected non-zero PCM for custom SFX %q", cue)
		}
	}

	if err := s.RegisterBankJSON([]byte(`{invalid`)); err == nil {
		t.Fatal("expected error for invalid JSON audio bank")
	}
}

func TestAudioProfilesProduceDistinctSignal(t *testing.T) {
	profiles := AllProfiles()
	if len(profiles) != 4 {
		t.Fatalf("expected 4 audio profiles, got %d", len(profiles))
	}

	var firstSamples [][]int16
	for _, spec := range profiles {
		s := New(44100)
		s.SetProfile(spec.ID)
		if s.Profile() != spec.ID {
			t.Fatalf("Profile() = %v, want %v", s.Profile(), spec.ID)
		}
		s.SetTrack("climb")
		var buf []int16
		for range 12 {
			buf = append(buf, s.RenderFrame(735)...)
		}
		if !hasSignal(buf) {
			t.Fatalf("profile %s produced silence", spec.Code)
		}
		firstSamples = append(firstSamples, buf)
	}

	// Ensure ProfileRaw and ProfileNES25 actually produce distinct waveforms.
	diff := 0
	for i := range firstSamples[0] {
		if firstSamples[0][i] != firstSamples[2][i] {
			diff++
		}
	}
	if diff < 1000 {
		t.Fatalf("expected ProfileRaw and ProfileNES25 to differ substantially, only %d differing samples", diff)
	}
}

func TestSynthLabInterferenceAndWaveforms(t *testing.T) {
	rms := func(pcm []int16) float64 {
		if len(pcm) == 0 {
			return 0
		}
		var sum float64
		for _, v := range pcm {
			f := float64(v)
			sum += f * f
		}
		return math.Sqrt(sum / float64(len(pcm)))
	}

	// 1. Constructive interference: 220Hz sine + 220Hz sine (ADD, 0 deg) -> strong clean signal.
	s := New(44100)
	if err := s.RegisterBankJSON([]byte(`{
		"synth_lab": {
			"enabled": true,
			"wave1": "sine", "freq1": 220,
			"wave2": "sine", "freq2": 220,
			"phase2": 0, "op": "add", "gain": 0.34
		}
	}`)); err != nil {
		t.Fatalf("RegisterBankJSON constructive: %v", err)
	}
	// Warm past 6ms click-free ramp.
	_ = s.RenderFrame(1000)
	constructiveRMS := rms(s.RenderFrame(4410))
	if constructiveRMS < 3000 {
		t.Fatalf("expected strong constructive RMS >= 3000, got %.1f", constructiveRMS)
	}

	// 2. Quadrature interference (90 deg phase): ~0.707x constructive RMS!
	if err := s.RegisterBankJSON([]byte(`{
		"synth_lab": {
			"enabled": true,
			"wave1": "sine", "freq1": 220,
			"wave2": "sine", "freq2": 220,
			"phase2": 90, "op": "add", "gain": 0.34
		}
	}`)); err != nil {
		t.Fatal(err)
	}
	quadRMS := rms(s.RenderFrame(4410))
	ratio := quadRMS / constructiveRMS
	if ratio < 0.65 || ratio > 0.78 {
		t.Fatalf("expected quadrature/constructive ratio ~0.707, got %.3f (quad=%.1f, const=%.1f)", ratio, quadRMS, constructiveRMS)
	}

	// 3. Destructive interference via 180 deg phase shift (ADD) -> exact cancellation!
	if err := s.RegisterBankJSON([]byte(`{
		"synth_lab": {
			"enabled": true,
			"wave1": "sine", "freq1": 220,
			"wave2": "sine", "freq2": 220,
			"phase2": 180, "op": "add", "gain": 0.34
		}
	}`)); err != nil {
		t.Fatal(err)
	}
	destPhaseRMS := rms(s.RenderFrame(4410))
	if destPhaseRMS > 1.0 {
		t.Fatalf("expected near-zero destructive 180deg cancellation, got RMS=%.3f", destPhaseRMS)
	}

	// 4. Destructive interference via SUB operator (0 deg) works for ALL waveforms including saw!
	for _, wf := range []string{"sine", "triangle", "square", "saw"} {
		sSub := New(44100)
		sSub.SetSynthLab(SynthLabSpec{
			Enabled: true, Wave1: wf, Freq1: 330, Wave2: wf, Freq2: 330, Phase2: 0, Op: "sub", Gain: 0.34,
		})
		_ = sSub.RenderFrame(1000)
		if got := rms(sSub.RenderFrame(4410)); got != 0 {
			t.Fatalf("expected exact 0 RMS for %s - %s (SUB), got %.3f", wf, wf, got)
		}
	}

	// 5. Acoustic beating: 220Hz + 224Hz (4 Hz beat) produces alternating loud and quiet 50ms windows!
	sBeat := New(44100)
	sBeat.SetSynthLab(SynthLabSpec{
		Enabled: true, Wave1: "sine", Freq1: 220, Wave2: "sine", Freq2: 224, Phase2: 0, Op: "add", Gain: 0.34,
	})
	_ = sBeat.RenderFrame(1000)
	minWin, maxWin := 1e9, 0.0
	for range 12 { // 12 * 25ms = 300ms (> 1 full 250ms beat period)
		r := rms(sBeat.RenderFrame(1102))
		if r < minWin {
			minWin = r
		}
		if r > maxWin {
			maxWin = r
		}
	}
	if maxWin < 3*minWin {
		t.Fatalf("expected strong acoustic beat modulation (max >= 3*min), got min=%.1f max=%.1f", minWin, maxWin)
	}

	// 6. Disabling SynthLab ramps smoothly down to exact silence.
	sBeat.SetSynthLab(SynthLabSpec{Enabled: false})
	_ = sBeat.RenderFrame(1000)
	if hasSignal(sBeat.RenderFrame(2205)) {
		t.Fatal("expected exact silence after disabling SynthLab")
	}
}

func hasSignal(pcm []int16) bool {
	for _, v := range pcm {
		if v != 0 {
			return true
		}
	}
	return false
}

func TestSynthProtobufAudioBankRegistration(t *testing.T) {
	raw, err := proto.Marshal(&settingspb.AudioBank{
		Songs: []*settingspb.SongDef{
			{
				Name:      "nebula_pb",
				Bpm:       118,
				Bass:      []uint32{41, 0, 53, 0},
				Lead:      []uint32{76, 0, 83, 0},
				Pad:       []uint32{57, 0, 64, 0},
				Arp:       []uint32{65, 69, 72, 76},
				Style:     "space",
				HihatStep: 4,
			},
		},
		Sfx: []*settingspb.SfxDef{
			{
				Name: "warp_pb",
				Steps: []*settingspb.SfxStep{
					{Wave: "sawtooth", Freq0: 220, Freq1: 880, Dur: 0.12, Vol: 0.18},
				},
			},
		},
		EngineSynth: &settingspb.EngineSynthSpec{
			Enabled:  true,
			Engine:   "f1",
			Rpm:      12500,
			Throttle: 0.9,
			Boost:    0.8,
			Gain:     0.5,
		},
	})
	if err != nil {
		t.Fatalf("proto.Marshal AudioBank: %v", err)
	}

	s := New(44100)
	if err := s.RegisterBankPB(raw); err != nil {
		t.Fatalf("RegisterBankPB: %v", err)
	}
	_ = s.RenderFrame(1200)
	if !hasSignal(s.RenderFrame(2205)) {
		t.Fatal("expected audible signal from protobuf-registered F1 EngineSynth")
	}

	// Disable engine synth via empty proto3 submessage (presence preserved) and verify song + SFX play.
	offRaw, err := proto.Marshal(&settingspb.AudioBank{
		EngineSynth: &settingspb.EngineSynthSpec{Enabled: false},
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := s.RegisterBankJSON(offRaw); err != nil {
		t.Fatalf("RegisterBankJSON auto-dispatch PB: %v", err)
	}
	_ = s.RenderFrame(1200)
	if hasSignal(s.RenderFrame(2205)) {
		t.Fatal("expected silence after disabling EngineSynth via protobuf")
	}

	s.SetTrack("nebula_pb")
	gotSpace := false
	for range 12 {
		if hasSignal(s.RenderFrame(735)) {
			gotSpace = true
		}
	}
	if !gotSpace {
		t.Fatal("expected audible space music from protobuf-registered nebula_pb track")
	}
	s.SetTrack("none")
	s.Play("warp_pb")
	if !hasSignal(s.RenderFrame(4410)) {
		t.Fatal("expected audible custom SFX from protobuf-registered warp_pb")
	}
}
