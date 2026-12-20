package main

import (
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestParseWpctlOutput(t *testing.T) {
	cases := []struct {
		in      string
		maxVol  int
		wantPct int
		wantMut bool
		wantOK  bool
	}{
		{"Volume: 0.80\n", 100, 80, false, true},
		{"Volume: 1.00\n", 100, 100, false, true},
		{"Volume: 0.00\n", 100, 0, true, true},
		{"Volume: 0.50 [MUTED]\n", 100, 50, true, true},
		{"Volume: 1.50\n", 200, 75, false, true},
		{"invalid output", 100, 0, false, false},
	}
	for _, tc := range cases {
		pct, mut, ok := parseWpctlOutput(tc.in, tc.maxVol)
		if ok != tc.wantOK || pct != tc.wantPct || mut != tc.wantMut {
			t.Errorf("parseWpctlOutput(%q, %d) = (%d, %v, %v), want (%d, %v, %v)",
				tc.in, tc.maxVol, pct, mut, ok, tc.wantPct, tc.wantMut, tc.wantOK)
		}
	}
}

type fakeHWHost struct {
	hw simproto.HardwareState
}

func (f *fakeHWHost) SampleRate() int                       { return 44100 }
func (f *fakeHWHost) AudioReady() bool                      { return false }
func (f *fakeHWHost) PollInput() sdl.InputState             { return sdl.InputState{} }
func (f *fakeHWHost) Present([]byte) error                  { return nil }
func (f *fakeHWHost) QueueAudio([]int16) error              { return nil }
func (f *fakeHWHost) QueuedAudioBytes() uint32              { return 0 }
func (f *fakeHWHost) Close()                                {}
func (f *fakeHWHost) HardwareState() simproto.HardwareState { return f.hw }

func TestVolumeHUDLifecycleAndRendering(t *testing.T) {
	hwHost := &fakeHWHost{hw: simproto.HardwareState{VolumePct: 60}}
	hud := newVolumeHUD(hwHost)
	defer hud.Close()

	base := time.Date(2026, 12, 19, 16, 0, 0, 0, time.UTC)
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)

	// Hidden initially (startup volume doesn't flash the HUD).
	hud.Update(sdl.InputState{}, base)
	hud.Draw(c, base)
	if c.NonBlackPixels() != 0 {
		t.Fatalf("expected HUD hidden initially, got %d lit pixels", c.NonBlackPixels())
	}

	// Changing volume to 100% (MAX) makes the HUD visible.
	hwHost.hw.VolumePct = 100
	hud.Update(sdl.InputState{}, base.Add(50*time.Millisecond))
	hud.Draw(c, base.Add(100*time.Millisecond))
	if c.NonBlackPixels() < 1500 {
		t.Fatalf("expected rich volume HUD pill pixels, got %d", c.NonBlackPixels())
	}

	// Changing volume to 0% (MUTE) keeps HUD visible and renders muted state.
	c.Clear(fb.RGB(0, 0, 0))
	hwHost.hw.VolumePct = 0
	hud.Update(sdl.InputState{}, base.Add(200*time.Millisecond))
	hud.Draw(c, base.Add(250*time.Millisecond))
	if c.NonBlackPixels() < 1500 {
		t.Fatalf("expected muted volume HUD pill pixels, got %d", c.NonBlackPixels())
	}

	// After 2 seconds of inactivity, HUD auto-hides completely.
	c.Clear(fb.RGB(0, 0, 0))
	hud.Draw(c, base.Add(2200*time.Millisecond))
	if c.NonBlackPixels() != 0 {
		t.Fatalf("expected HUD auto-hidden after timeout, got %d lit pixels", c.NonBlackPixels())
	}
}

func TestVolumeHUDReadsMuOSVolumeFile(t *testing.T) {
	tmp := t.TempDir()
	volFile := filepath.Join(tmp, "volume")
	maxFile := filepath.Join(tmp, "max")
	if err := os.WriteFile(volFile, []byte("75\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(maxFile, []byte("100\n"), 0o644); err != nil {
		t.Fatal(err)
	}

	h := &volumeHUD{
		volPath: volFile,
		maxPath: maxFile,
	}
	s := h.readFileVolume()
	if !s.valid || s.pct != 75 || s.muted {
		t.Fatalf("readFileVolume = %+v, want {pct:75 muted:false valid:true}", s)
	}
}
