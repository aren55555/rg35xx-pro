package audio

import "testing"

func TestSynthMusicAndAllSFX(t *testing.T) {
	s := New(44100)

	// Idle silence when track is none.
	idle := s.RenderFrame(735)
	if hasSignal(idle) {
		t.Fatal("expected silence when track is none and no SFX played")
	}

	// Background music produces signal for every track.
	for _, track := range []string{"title", "climb", "boss", "win"} {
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

	// Exercise all SFX and character voices cleanly without panic or silence.
	cues := []string{
		"jump", "djump", "punch", "swish", "sword", "gun", "rocket", "boom",
		"fart", "laser", "hurt", "coin", "diamond", "heart", "pickup",
		"enemyDie", "ko", "roar", "clear", "breath", "freeze", "zap", "stomp",
		"select", "shoot", "crumble", "cash", "jet", "win",
		"voice_goblin", "voice_fairy", "voice_popstar", "voice_dino",
		"voice_tree", "voice_pie", "voice_dog", "voice_block",
		"voice_poopy", "voice_ghost", "voice_beer", "voice_spider",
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

func hasSignal(pcm []int16) bool {
	for _, v := range pcm {
		if v != 0 {
			return true
		}
	}
	return false
}
