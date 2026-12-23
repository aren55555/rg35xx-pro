package main

import (
	"slices"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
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

	// Render QR card in every official system colorway and verify themed quiet-zone, modules, and finder eyes.
	mat, err := qr.Encode("WIFI:T:WPA;S:GAYMBOIII-4F9A;P:4829-7163;;")
	if err != nil {
		t.Fatalf("qr.Encode: %v", err)
	}
	for _, pal := range artwork.AllThemes() {
		drawQRCard(c, 28, 45, 148, mat, pal)

		bgPx, modPx, eyePx := 0, 0, 0
		for y := 45; y < 45+148; y++ {
			for x := 28; x < 28+148; x++ {
				off := (y*c.Width + x) * 4
				col := fb.RGB(c.Pix[off], c.Pix[off+1], c.Pix[off+2])
				switch col {
				case pal.QRBg:
					bgPx++
				case pal.QRModule:
					modPx++
				case pal.QRFinder:
					eyePx++
				}
			}
		}
		if bgPx < 5000 || modPx < 1800 || eyePx < 100 {
			t.Fatalf("theme %s: expected themed high-contrast QR card, got bg=%d mod=%d eye=%d", pal.ID, bgPx, modPx, eyePx)
		}
	}

	// Open System Menu in Library mode and verify PARENT CONNECT item is reachable.
	now := time.Date(2026, 12, 20, 13, 0, 0, 0, time.UTC)
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now)
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(60*time.Millisecond))
	if !menu.Open() {
		t.Fatal("expected system menu to open")
	}
	found := slices.Contains(menu.visibleItems(), menuParentConnect)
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

	// Verify Step 2 styled QR card draws a green bezel highlight outside the quiet zone.
	drawQRCardStyled(c, 28, 45, 144, mat, artwork.ThemeByID(artwork.ThemePurple), true, false)
	if got := c.At(27, 44); got != fb.RGB(92, 240, 148) {
		t.Fatalf("expected green Step 2 bezel at (27,44), got %+v", got)
	}
}
