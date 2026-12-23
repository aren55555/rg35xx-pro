package main

import (
	"slices"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestInGameMenuFocusedOptionsAndResume(t *testing.T) {
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 84, Brightness: 204, VolumePct: 60}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.runCmd = func(string, ...string) {}
	menu.SetLibraryMode(true, false)

	wantItems := []sysMenuItem{menuVolume, menuBrightness, menuRestart, menuLibrary}
	if got := menu.visibleItems(); !slices.Equal(got, wantItems) {
		t.Fatalf("in-game visibleItems = %v, want %v", got, wantItems)
	}

	now := time.Date(2026, 12, 23, 11, 10, 0, 0, time.UTC)
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	c.Clear(fb.RGB(20, 40, 80))

	// Pressing M + VolumeUp (muOS brightness combo) must NOT open the pause menu.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now)
	menu.HandleInput(sdl.InputState{Menu: true, VolumeUp: true}, c.Pix, now.Add(40*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(100*time.Millisecond))
	if menu.Open() {
		t.Fatal("expected M+VolumeUp combo to NOT open in-game menu")
	}

	// Clean quick tap of M opens the in-game menu with Volume selected first.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now.Add(200*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(280*time.Millisecond))
	if !menu.Open() || menu.selected != menuVolume {
		t.Fatalf("expected open in-game menu starting at menuVolume, got open=%t selected=%v", menu.Open(), menu.selected)
	}
	if menu.batteryPct != 84 {
		t.Fatalf("expected batteryPct=84 from hwHost, got %d", menu.batteryPct)
	}

	// Render the menu modal onto the 384x240 canvas and verify crisp non-black output.
	menu.Draw(c)
	if c.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight/2 {
		t.Fatalf("expected full dimmed backdrop + in-game menu modal, got %d lit pixels", c.NonBlackPixels())
	}

	// Adjust Volume right from 60% -> 65%.
	menu.HandleInput(sdl.InputState{Right: true}, c.Pix, now.Add(340*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(360*time.Millisecond))
	if gotPct, _ := volHUD.Level(); gotPct != 65 {
		t.Fatalf("expected volume incremented to 65%%, got %d%%", gotPct)
	}

	// Navigate down to Brightness and clamp safely above 10%.
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(400*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(420*time.Millisecond))
	if menu.selected != menuBrightness {
		t.Fatalf("expected selected=menuBrightness, got %v", menu.selected)
	}
	menu.brightnessPct = 10
	menu.HandleInput(sdl.InputState{Left: true}, c.Pix, now.Add(440*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(460*time.Millisecond))
	if menu.brightnessPct != 10 {
		t.Fatalf("expected brightness clamped at >=10%%, got %d%%", menu.brightnessPct)
	}

	// Pressing B closes the in-game menu and resumes gameplay immediately.
	act := menu.HandleInput(sdl.InputState{B: true}, c.Pix, now.Add(500*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(520*time.Millisecond))
	if act != sysActionNone || menu.Open() {
		t.Fatalf("expected B to resume game cleanly, got act=%v open=%t", act, menu.Open())
	}

	// Re-open, navigate to Quit Game (index 3), cancel with B, then confirm with A -> sysActionLibrary.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now.Add(560*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(600*time.Millisecond))
	menu.HandleInput(sdl.InputState{Up: true}, c.Pix, now.Add(640*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(660*time.Millisecond))
	if menu.selected != menuLibrary {
		t.Fatalf("expected wrapping Up from Volume to select Quit Game (menuLibrary), got %v", menu.selected)
	}
	act = menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(700*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(720*time.Millisecond))
	if act != sysActionNone || menu.confirming != menuLibrary {
		t.Fatalf("expected confirmation for Quit Game, got act=%v confirming=%v", act, menu.confirming)
	}
	menu.HandleInput(sdl.InputState{B: true}, c.Pix, now.Add(760*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(780*time.Millisecond))
	if menu.confirming != 0 || !menu.Open() {
		t.Fatal("expected B to cancel Quit confirmation while keeping menu open")
	}
	menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(820*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(840*time.Millisecond))
	act = menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(880*time.Millisecond))
	if act != sysActionLibrary || menu.Open() {
		t.Fatalf("expected sysActionLibrary and closed menu on Quit confirm, got act=%v open=%t", act, menu.Open())
	}
}

func TestLibrarySysMenuPowerOffAndLifecycle(t *testing.T) {
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 84, Brightness: 204, VolumePct: 60}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.runCmd = func(string, ...string) {}
	menu.SetLibraryMode(true, true)

	wantLib := []sysMenuItem{menuColor, menuVolume, menuBrightness, menuParentConnect, menuSleep, menuPowerOff}
	if got := menu.visibleItems(); !slices.Equal(got, wantLib) {
		t.Fatalf("library visibleItems = %v, want %v", got, wantLib)
	}

	now := time.Date(2026, 12, 23, 11, 15, 0, 0, time.UTC)
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	c.Clear(fb.RGB(20, 40, 80))

	// Open Library OS menu (starts on Color); pressing B closes it cleanly.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now)
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(40*time.Millisecond))
	if !menu.Open() || menu.selected != menuColor {
		t.Fatalf("expected open library menu starting at menuColor, got open=%t selected=%v", menu.Open(), menu.selected)
	}
	menu.HandleInput(sdl.InputState{B: true}, c.Pix, now.Add(70*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(90*time.Millisecond))
	if menu.Open() {
		t.Fatal("expected B to close library OS menu")
	}

	// Re-open Library OS menu and wrap Up once to select Power Off.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now.Add(110*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(140*time.Millisecond))
	menu.HandleInput(sdl.InputState{Up: true}, c.Pix, now.Add(160*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(170*time.Millisecond))
	if menu.selected != menuPowerOff {
		t.Fatalf("expected selected=menuPowerOff, got %v", menu.selected)
	}

	act := menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(180*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(200*time.Millisecond))
	if act != sysActionNone || menu.confirming != menuPowerOff {
		t.Fatalf("expected confirmation prompt for Power Off, got act=%v confirming=%v", act, menu.confirming)
	}
	act = menu.HandleInput(sdl.InputState{A: true}, c.Pix, now.Add(240*time.Millisecond))
	if act != sysActionPowerOff || menu.Open() {
		t.Fatalf("expected sysActionPowerOff and closed menu, got act=%v open=%t", act, menu.Open())
	}

	menu.DrawPoweringOff(c)
	if menu.Open() || c.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight/2 {
		t.Fatalf("expected DrawPoweringOff to render full frame and preserve closed state")
	}
}
