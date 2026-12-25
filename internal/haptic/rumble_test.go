package haptic

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestParseCue(t *testing.T) {
	cases := []struct {
		cue  string
		want time.Duration
		ok   bool
	}{
		{"rumble:120", 120 * time.Millisecond, true},
		{"rumble:10", MinDuration, true},
		{"rumble:999", MaxDuration, true},
		{"rumble:0", 0, false},
		{"rumble:-20", 0, false},
		{"rumble:abc", 0, false},
		{"body_check", 0, false},
	}
	for _, tc := range cases {
		got, ok := ParseCue(tc.cue)
		if ok != tc.ok || got != tc.want {
			t.Fatalf("ParseCue(%q) = (%v, %t), want (%v, %t)", tc.cue, got, ok, tc.want, tc.ok)
		}
	}
}

func TestControllerPulseAndStop(t *testing.T) {
	dir := t.TempDir()
	moto := filepath.Join(dir, "moto")
	if err := os.WriteFile(moto, []byte("0\n"), 0o600); err != nil {
		t.Fatal(err)
	}

	c := New(moto)
	if !c.Enabled() {
		t.Fatal("expected controller to be enabled for writable mock moto file")
	}
	defer c.Close()

	c.Pulse(40 * time.Millisecond)

	// Wait briefly for worker to turn motor on.
	deadline := time.Now().Add(200 * time.Millisecond)
	sawOn := false
	for time.Now().Before(deadline) {
		b, err := os.ReadFile(moto)
		if err == nil && strings.TrimSpace(string(b)) == "1" {
			sawOn = true
			break
		}
		time.Sleep(3 * time.Millisecond)
	}
	if !sawOn {
		t.Fatal("expected mock moto node to receive '1' during pulse")
	}

	// Wait for motor to turn back off automatically.
	deadline = time.Now().Add(300 * time.Millisecond)
	sawOff := false
	for time.Now().Before(deadline) {
		b, err := os.ReadFile(moto)
		if err == nil && strings.TrimSpace(string(b)) == "0" {
			sawOff = true
			break
		}
		time.Sleep(5 * time.Millisecond)
	}
	if !sawOff {
		t.Fatal("expected mock moto node to return to '0' after pulse duration")
	}
}

func TestControllerMissingPathIsSafeNoop(t *testing.T) {
	c := New(filepath.Join(t.TempDir(), "does-not-exist"))
	if c.Enabled() {
		t.Fatal("expected disabled controller for non-existent path")
	}
	c.Pulse(100 * time.Millisecond)
	c.Close()
}
