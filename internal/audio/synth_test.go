package audio

import "testing"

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
		for i := 0; i < 10; i++ {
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

	s.SetTrack("hyperdrive")
	gotMusic := false
	for i := 0; i < 10; i++ {
		if hasSignal(s.RenderFrame(735)) {
			gotMusic = true
		}
	}
	if !gotMusic {
		t.Fatal("expected non-zero PCM for custom registered track 'hyperdrive'")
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
		for i := 0; i < 12; i++ {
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

func hasSignal(pcm []int16) bool {
	for _, v := range pcm {
		if v != 0 {
			return true
		}
	}
	return false
}
