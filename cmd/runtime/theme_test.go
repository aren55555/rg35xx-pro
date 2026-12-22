package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestThemeStorePersistenceAndSplashSync(t *testing.T) {
	tmp := t.TempDir()
	bootDir := filepath.Join(tmp, "boot")
	themeDir := filepath.Join(tmp, "theme", "640x480", "image")
	if err := os.MkdirAll(bootDir, 0o755); err != nil {
		t.Fatal(err)
	}

	store := newThemeStore()
	store.statePath = filepath.Join(tmp, "config", "gaymboiii-theme.txt")
	store.bootLogoPath = filepath.Join(bootDir, "bootlogo.bmp")
	store.themeImgDir = themeDir
	store.syncSplashes = true

	if got := store.Palette().ID; got != artwork.ThemePurple {
		t.Fatalf("expected default theme purple, got %q", got)
	}

	// Cycle through all 5 themes: purple -> ruby -> teal -> stealth -> forest -> purple.
	if got := store.Step(1).ID; got != artwork.ThemeRuby {
		t.Fatalf("step 1 = %q, want ruby", got)
	}
	if got := store.Step(1).ID; got != artwork.ThemeTeal {
		t.Fatalf("step 2 = %q, want teal", got)
	}
	if got := store.Step(1).ID; got != artwork.ThemeStealth {
		t.Fatalf("step 3 = %q, want stealth", got)
	}
	if got := store.Step(1).ID; got != artwork.ThemeForest {
		t.Fatalf("step 4 = %q, want forest", got)
	}
	if got := store.Step(-1).ID; got != artwork.ThemeStealth {
		t.Fatalf("step -1 = %q, want stealth", got)
	}
	if got := store.Step(-1).ID; got != artwork.ThemeTeal {
		t.Fatalf("step -2 = %q, want teal", got)
	}

	// Closing flushes the coalesced background worker cleanly.
	store.Close()

	raw, err := os.ReadFile(store.statePath)
	if err != nil || strings.TrimSpace(string(raw)) != "teal" {
		t.Fatalf("expected persisted theme 'teal', got %q (err=%v)", string(raw), err)
	}
	bmp, err := os.ReadFile(store.bootLogoPath)
	if err != nil || len(bmp) != 921654 {
		t.Fatalf("expected regenerated 640x480 bootlogo.bmp, got %d bytes (err=%v)", len(bmp), err)
	}
	for _, f := range []string{"bootlogo.png", "shutdown.png", "reboot.png"} {
		data, err := os.ReadFile(filepath.Join(themeDir, f))
		if err != nil || len(data) < 8 || string(data[1:4]) != "PNG" {
			t.Fatalf("expected regenerated %s, got %d bytes (err=%v)", f, len(data), err)
		}
	}
}

func TestSysMenuColorPickerOnLibrary(t *testing.T) {
	hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 88, Brightness: 204, VolumePct: 60}}
	volHUD := newVolumeHUD(hwHost)
	defer volHUD.Close()
	themes := newThemeStore()
	defer themes.Close()
	volHUD.SetThemeStore(themes)

	menu := newSysMenu(hwHost, volHUD)
	defer menu.Close()
	menu.SetThemeStore(themes)
	menu.SetLibraryMode(true, true)
	menu.refreshHardwareStatus()

	entries := discoverLibraryEntries("", "")
	entries[0] = libraryEntry{
		ID:    "mount-diablo",
		Title: "Mt. Diablo",
		Cover: loadCoverPNG("../../config/overrides/mount-diablo/cover.png", "Mt. Diablo"),
	}
	lib := newLibraryUI(entries)
	now := time.Date(2026, 12, 19, 23, 50, 0, 0, time.UTC)
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	lib.Draw(c, menu, now)

	// Tap M -> opens OS menu in Library mode -> Down selects COLOR -> Right switches to RUBY RED.
	menu.HandleInput(sdl.InputState{Menu: true}, c.Pix, now)
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(40*time.Millisecond))
	menu.HandleInput(sdl.InputState{Down: true}, c.Pix, now.Add(80*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(100*time.Millisecond))
	if menu.selected != menuColor {
		t.Fatalf("expected menuColor selected in Library OS menu, got %v", menu.selected)
	}
	menu.HandleInput(sdl.InputState{Right: true}, c.Pix, now.Add(120*time.Millisecond))
	menu.HandleInput(sdl.InputState{}, c.Pix, now.Add(140*time.Millisecond))
	if got := themes.Palette().ID; got != artwork.ThemeRuby {
		t.Fatalf("expected theme switched to ruby, got %q", got)
	}

	previewDir := os.Getenv("RG_THEME_PREVIEW_DIR")
	if previewDir == "" {
		return
	}
	if err := os.MkdirAll(previewDir, 0o755); err != nil {
		t.Fatal(err)
	}
	saveCanvas := func(name string, src *fb.Canvas) {
		img := image.NewRGBA(image.Rect(0, 0, src.Width, src.Height))
		copy(img.Pix, src.Pix)
		f, err := os.Create(filepath.Join(previewDir, name))
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = f.Close() }()
		if err := png.Encode(f, img); err != nil {
			t.Fatal(err)
		}
	}
	for _, th := range artwork.AllThemes() {
		themes.Set(th.ID)
		lib.Draw(c, menu, now)
		saveCanvas("lib-"+string(th.ID)+".png", c)
		menu.openWithBackdrop(c.Pix)
		menu.selected = menuColor
		menu.Draw(c)
		saveCanvas("menu-"+string(th.ID)+".png", c)
	}
}
