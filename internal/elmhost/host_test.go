package elmhost

import (
	"encoding/json"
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

func TestPadStateJSONAndPortRoundTrip(t *testing.T) {
	pad := PadState{
		Left:   true,
		Right:  false,
		Up:     true,
		Down:   false,
		A:      true,
		B:      true,
		X:      false,
		Y:      true,
		L:      true,
		R:      false,
		Start:  true,
		Select: true,
	}

	raw, err := json.Marshal(pad)
	if err != nil {
		t.Fatalf("json.Marshal(PadState): %v", err)
	}
	var got map[string]bool
	if err := json.Unmarshal(raw, &got); err != nil {
		t.Fatalf("json.Unmarshal(PadState): %v", err)
	}

	want := map[string]bool{
		"left":   true,
		"right":  false,
		"up":     true,
		"down":   false,
		"a":      true,
		"b":      true,
		"x":      false,
		"y":      true,
		"l":      true,
		"r":      false,
		"start":  true,
		"select": true,
	}
	if len(got) != len(want) {
		t.Fatalf("PadState JSON keys mismatch: got %v want %v", got, want)
	}
	for k, wv := range want {
		if gv, ok := got[k]; !ok || gv != wv {
			t.Errorf("PadState JSON[%q] = %v (present=%v), want %v", k, gv, ok, wv)
		}
	}

	// Verify full 4-pad delivery, custom flags, and startup Ports.audio through QuickJS.
	mockBundle := []byte(`
		globalThis.Elm = {
			Main: {
				init: function(opts) {
					var frameSub = null;
					var musicSub = null;
					var audioSub = null;
					var lastPads = null;
					var initFlags = opts.flags;
					requestAnimationFrame(function() {
						if (audioSub) {
							audioSub({
								songs: { neon: { bpm: 120, bass: [48, 0], lead: [72, 0] } },
								sfx: { chime: [{ wave: "sine", freq0: 880, dur: 0.08, vol: 0.1 }] }
							});
						}
						if (musicSub) musicSub("neon");
						if (frameSub) frameSub({ draws: [["t", JSON.stringify(initFlags), 0, 0, "#fff", 0, 1]], sfx: ["chime"], muted: false });
					});
					return {
						ports: {
							frame: { subscribe: function(fn) { frameSub = fn; } },
							music: { subscribe: function(fn) { musicSub = fn; } },
							audio: { subscribe: function(fn) { audioSub = fn; } },
							gamepads: {
								send: function(pads) {
									lastPads = pads;
									requestAnimationFrame(function() {
										if (frameSub) frameSub({ draws: [["t", JSON.stringify(lastPads), 0, 0, "#fff", 0, 1]], sfx: [], muted: false });
									});
								}
							}
						}
					};
				}
			}
		};
	`)

	extra, err := ParseFlagsJSON(`{"artOnly":true,"customTag":"freight"}`)
	if err != nil {
		t.Fatalf("ParseFlagsJSON: %v", err)
	}
	host, err := New(mockBundle, Config{
		Debug:      true,
		TitleBoss:  5,
		Seed:       1337,
		ExtraFlags: extra,
	})
	if err != nil {
		t.Fatalf("New(mockBundle): %v", err)
	}
	defer host.Close()

	if host.MusicTrack() != "neon" {
		t.Fatalf("expected music track 'neon', got %q", host.MusicTrack())
	}
	banks := host.DrainAudioBanks()
	if len(banks) != 1 {
		t.Fatalf("expected 1 startup audio bank, got %d", len(banks))
	}

	// Send pads and inspect what Elm received on Ports.gamepads.
	if err := host.SendGamepads([4]PadState{pad, {R: true, X: true}}); err != nil {
		t.Fatalf("SendGamepads: %v", err)
	}
	frame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("Step: %v", err)
	}
	if len(frame.Draws) != 1 {
		t.Fatalf("expected 1 draw cmd carrying pad JSON, got %d", len(frame.Draws))
	}
	var gotPads [4]PadState
	if err := json.Unmarshal([]byte(frame.Draws[0].Str), &gotPads); err != nil {
		t.Fatalf("unmarshal received pads JSON %q: %v", frame.Draws[0].Str, err)
	}
	if gotPads[0] != pad {
		t.Fatalf("pad[0] round-trip mismatch:\n got: %+v\nwant: %+v", gotPads[0], pad)
	}
	if !gotPads[1].R || !gotPads[1].X || gotPads[1].A {
		t.Fatalf("pad[1] round-trip mismatch: %+v", gotPads[1])
	}

	// Verify BuildFlags keeps debug + titleBoss alongside seed and ExtraFlags.
	flags := BuildFlags(Config{Debug: true, TitleBoss: 3, Seed: 99, ExtraFlags: extra})
	if flags["debug"] != true || flags["titleBoss"] != 3 || flags["seed"] != 99 || flags["artOnly"] != true || flags["customTag"] != "freight" {
		t.Fatalf("unexpected BuildFlags result: %+v", flags)
	}
	if _, err := ParseFlagsJSON(`[1,2,3]`); err == nil {
		t.Fatal("expected error for non-object JSON in ParseFlagsJSON")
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
