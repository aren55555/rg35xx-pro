package elmhost

import (
	"os"
	"path/filepath"
	"testing"
)

func mountDiabloBundlePath(t testing.TB) string {
	t.Helper()
	p := filepath.Join("..", "..", ".build", "games", "mount-diablo", "elm.js")
	if _, err := os.Stat(p); err != nil {
		t.Skipf("compiled Mount Diablo bundle not found at %s (run `just build-games`)", p)
	}
	return p
}

func advanceToGameplay(tb testing.TB, host *Host) {
	tb.Helper()
	pulse := func(pad PadState, holdFrames, waitFrames int) {
		if err := host.SendGamepads([4]PadState{pad}); err != nil {
			tb.Fatal(err)
		}
		for i := 0; i < holdFrames; i++ {
			if _, err := host.Step(16.666); err != nil {
				tb.Fatal(err)
			}
		}
		if err := host.SendGamepads([4]PadState{}); err != nil {
			tb.Fatal(err)
		}
		for i := 0; i < waitFrames; i++ {
			if _, err := host.Step(16.666); err != nil {
				tb.Fatal(err)
			}
		}
	}

	// Title: settle, press Up to join Player 1, then Start -> Options -> Select -> Story -> Playing.
	for i := 0; i < 25; i++ {
		if _, err := host.Step(16.666); err != nil {
			tb.Fatal(err)
		}
	}
	pulse(PadState{Up: true}, 2, 10)    // Join P1 on Title
	pulse(PadState{Start: true}, 2, 40) // Title -> Options (>0.5s)
	pulse(PadState{Start: true}, 2, 40) // Options -> Select (>0.5s)
	pulse(PadState{Start: true}, 2, 40) // Select -> Story (>0.5s)
	pulse(PadState{Start: true}, 2, 40) // Story -> Playing (>0.5s)
}

func TestMountDiabloBootsAndPlaysFrames(t *testing.T) {
	host, err := NewFromFile(mountDiabloBundlePath(t), Config{TitleBoss: 1})
	if err != nil {
		t.Fatalf("NewFromFile failed: %v", err)
	}
	defer host.Close()

	sheet, ok := host.SpriteSheet()
	if !ok || len(sheet.Sprites) < 20 || len(sheet.Palette) < 5 {
		t.Fatalf("expected rich startup sprite sheet, got ok=%v sprites=%d palette=%d",
			ok, len(sheet.Sprites), len(sheet.Palette))
	}

	// Step Title screen.
	var frame Frame
	for i := 0; i < 15; i++ {
		frame, err = host.Step(16.666)
		if err != nil {
			t.Fatalf("Step title %d failed: %v", i, err)
		}
	}
	if len(frame.Draws) < 10 {
		t.Fatalf("expected title draws, got %d", len(frame.Draws))
	}
	if host.MusicTrack() != "title" {
		t.Errorf("expected music track 'title' on title screen, got %q", host.MusicTrack())
	}

	advanceToGameplay(t, host)

	// Simulate active movement + jumping + attacking in gameplay.
	sawClimbMusic := false
	maxDraws := 0
	for i := 0; i < 60; i++ {
		pad := PadState{Right: true, Up: i%12 < 3, Down: i%15 == 0}
		if err := host.SendGamepads([4]PadState{pad}); err != nil {
			t.Fatal(err)
		}
		f, err := host.Step(16.666)
		if err != nil {
			t.Fatalf("gameplay step %d failed: %v", i, err)
		}
		if len(f.Draws) > maxDraws {
			maxDraws = len(f.Draws)
		}
		if host.MusicTrack() == "climb" {
			sawClimbMusic = true
		}
	}

	t.Logf("sprites=%d max_gameplay_draws=%d final_music=%q saw_climb=%v",
		len(sheet.Sprites), maxDraws, host.MusicTrack(), sawClimbMusic)
	if !sawClimbMusic {
		t.Errorf("expected to reach active Playing gameplay ('climb' music), got %q", host.MusicTrack())
	}
	if maxDraws < 20 {
		t.Errorf("expected rich gameplay draw list, got max %d draws", maxDraws)
	}
}

func BenchmarkMountDiabloGameplayFrame(b *testing.B) {
	host, err := NewFromFile(mountDiabloBundlePath(b), Config{TitleBoss: 1})
	if err != nil {
		b.Fatalf("NewFromFile failed: %v", err)
	}
	defer host.Close()

	advanceToGameplay(b, host)

	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		_ = host.SendGamepads([4]PadState{{Right: true, Up: i%10 < 2, Down: i%15 == 0}})
		if _, err := host.Step(16.666); err != nil {
			b.Fatal(err)
		}
	}
}
