package main

import (
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/qr"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestParentConnectModalRenderAndLifecycle(t *testing.T) {
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 91, Brightness: 204, VolumePct: 55}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.runCmd = func(string, ...string) {}
	menu.SetLibraryMode(true, true)

	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	c.Clear(fb.RGB(18, 12, 34))

	// Render QR card directly and verify both pure-white quiet zone and pure-black modules exist.
	mat, err := qr.Encode("WIFI:T:WPA;S:GAYMBOIII-4F9A;P:4829-7163;;")
	if err != nil {
		t.Fatalf("qr.Encode: %v", err)
	}
	drawQRCard(c, 28, 45, 148, mat)

	whitePx, blackPx := 0, 0
	for y := 45; y < 45+148; y++ {
		for x := 28; x < 28+148; x++ {
			off := (y*c.Width + x) * 4
			r, g, b := c.Pix[off], c.Pix[off+1], c.Pix[off+2]
			if r == 255 && g == 255 && b == 255 {
				whitePx++
			} else if r == 0 && g == 0 && b == 0 {
				blackPx++
			}
		}
	}
	if whitePx < 5000 || blackPx < 2000 {
		t.Fatalf("expected crisp high-contrast QR card, got white=%d black=%d", whitePx, blackPx)
	}

	// Open System Menu in Library mode and verify PARENT CONNECT item is reachable.
	now := time.Date(2026, 12, 20, 13, 0, 0, 0, time.UTC)
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now)
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(60*time.Millisecond))
	if !menu.Open() {
		t.Fatal("expected system menu to open")
	}
	found := false
	for _, it := range menu.visibleItems() {
		if it == menuParentConnect {
			found = true
			break
		}
	}
	if !found {
		t.Fatal("expected menuParentConnect in Library visibleItems")
	}

	// Activate modal in synthetic state without spawning real OS sockets (works in any sandbox).
	menu.parentConn.mu.Lock()
	menu.parentConn.active = true
	menu.parentConn.mu.Unlock()
	menu.Draw(c)
	if c.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight/2 {
		t.Fatalf("expected full Parent Connect modal frame, got %d lit pixels", c.NonBlackPixels())
	}

	// Press A to toggle QR mode, then B to close Parent Connect back to System Menu.
	menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(120*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(160*time.Millisecond))
	if !menu.parentConn.Active() {
		t.Fatal("expected A to keep Parent Connect active while toggling QR")
	}
	menu.HandleInput(sdl.InputState{B: true}, c.Pix, now.Add(220*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(260*time.Millisecond))
	if menu.parentConn.Active() {
		t.Fatal("expected B to close Parent Connect modal")
	}
	if !menu.Open() {
		t.Fatal("expected closing Parent Connect with B to return to System Menu")
	}
}
