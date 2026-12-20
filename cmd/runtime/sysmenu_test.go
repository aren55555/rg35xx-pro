package main

import (
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestSysMenuTapToggleAndComboSuppression(t *testing.T) {
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 84, Brightness: 204, VolumePct: 60}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.runCmd = func(string, ...string) {}

	now := time.Date(2026, 12, 19, 18, 0, 0, 0, time.UTC)
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	c.Clear(fb.RGB(20, 40, 80))

	// Pressing M + VolumeUp (muOS brightness combo) must NOT open the pause menu.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now)
	menu.HandleInput(sdl.InputState{Menu: true, VolumeUp: true}, c.Pix, now.Add(40*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(100*time.Millisecond))
	if menu.Open() {
		t.Fatal("expected M+VolumeUp combo to NOT open system menu")
	}

	// Clean quick tap of M opens the system menu.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now.Add(200*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(280*time.Millisecond))
	if !menu.Open() {
		t.Fatal("expected clean M tap to open system menu")
	}
	if menu.batteryPct != 84 {
		t.Fatalf("expected batteryPct=84 from hwHost, got %d", menu.batteryPct)
	}

	// Render the menu modal onto the 384x240 canvas and verify crisp non-black output.
	menu.Draw(c)
	if c.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight/2 {
		t.Fatalf("expected full dimmed backdrop + system menu modal, got %d lit pixels", c.NonBlackPixels())
	}

	// Navigate down to Volume (index 2) and adjust left/right.
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(320*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(340*time.Millisecond))
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(360*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(380*time.Millisecond))
	if menu.selected != menuVolume {
		t.Fatalf("expected selected=menuVolume, got %v", menu.selected)
	}
	menu.HandleInput(sdl.InputState{Right: true}, c.Pix, now.Add(400*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(420*time.Millisecond))
	if gotPct, _ := volHUD.Level(); gotPct != 65 {
		t.Fatalf("expected volume incremented to 65%%, got %d%%", gotPct)
	}

	// Navigate down to Brightness (index 3) and clamp safely above 10%.
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(440*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(460*time.Millisecond))
	if menu.selected != menuBrightness {
		t.Fatalf("expected selected=menuBrightness, got %v", menu.selected)
	}
	menu.brightnessPct = 10
	menu.HandleInput(sdl.InputState{Left: true}, c.Pix, now.Add(480*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(500*time.Millisecond))
	if menu.brightnessPct != 10 {
		t.Fatalf("expected brightness clamped at >=10%%, got %d%%", menu.brightnessPct)
	}

	// Navigate to Power Off (2 steps down), press A -> enters confirmation, press B -> cancels.
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(520*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(540*time.Millisecond))
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(560*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(580*time.Millisecond))
	if menu.selected != menuPowerOff {
		t.Fatalf("expected selected=menuPowerOff, got %v", menu.selected)
	}
	act := menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(600*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(620*time.Millisecond))
	if act != sysActionNone || menu.confirming != menuPowerOff {
		t.Fatalf("expected confirmation prompt for Power Off, got act=%v confirming=%v", act, menu.confirming)
	}
	menu.HandleInput(sdl.InputState{B: true}, c.Pix, now.Add(640*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(660*time.Millisecond))
	if menu.confirming != 0 || !menu.Open() {
		t.Fatal("expected B to cancel confirmation while keeping menu open")
	}

	// Confirm Power Off with A -> A returns sysActionPowerOff and closes menu.
	menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(680*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(700*time.Millisecond))
	act = menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(720*time.Millisecond))
	if act != sysActionPowerOff || menu.Open() {
		t.Fatalf("expected sysActionPowerOff and closed menu, got act=%v open=%v", act, menu.Open())
	}

	// DrawPoweringOff renders the steady OS modal with SHUTTING DOWN... footer without re-opening menu.
	menu.DrawPoweringOff(c)
	if menu.Open() || c.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight/2 {
		t.Fatalf("expected DrawPoweringOff to render full frame and preserve closed state")
	}
}
