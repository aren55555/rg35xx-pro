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
	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestHodlClickerWasmGameBootsAndPlays(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "hodl-clicker", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skipf("compiled HODL Clicker WASM bundle not found at %s (run `just build-games --offline`)", bundle)
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:  21000000,
		Theme: "purple",
	})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile(hodl-clicker): %v", err)
	}
	defer host.Close()

	rend := renderer.New()
	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("expected HODL Clicker to emit startup sprite sheet")
	}
	rend.BakeSprites(sheet)
	if rend.SpriteCount() < 16 {
		t.Fatalf("expected >= 16 baked pixel sprites, got %d", rend.SpriteCount())
	}

	// Verify custom chiptune audio bank decodes cleanly into audio.Synth.
	synth := audio.New(44100)
	banks := host.DrainAudioBanks()
	if len(banks) == 0 {
		t.Fatal("expected HODL Clicker to register custom chiptune audio bank via Ports.audio")
	}
	for _, raw := range banks {
		if err := synth.RegisterBankJSON(raw); err != nil {
			t.Fatalf("RegisterBankJSON: %v", err)
		}
	}

	hasText := func(frame elmhost.Frame, needle string) bool {
		for _, d := range frame.Draws {
			if d.Kind == elmhost.CmdText && strings.Contains(d.Str, needle) {
				return true
			}
		}
		return false
	}

	previewDir := os.Getenv("RG_HODLCLICKER_PREVIEW_DIR")
	savePreview := func(name string, c *fb.Canvas) {
		if previewDir == "" {
			return
		}
		if err := os.MkdirAll(previewDir, 0o755); err != nil {
			t.Fatal(err)
		}
		img := image.NewRGBA(image.Rect(0, 0, c.Width, c.Height))
		copy(img.Pix, c.Pix)
		f, err := os.Create(filepath.Join(previewDir, name))
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = f.Close() }()
		if err := png.Encode(f, img); err != nil {
			t.Fatal(err)
		}
	}

	// 1. Verify Title Screen
	titleFrame, err := host.Step(16.666)
	if err != nil {
		t.Fatalf("title Step: %v", err)
	}
	if !hasText(titleFrame, "HODL CLICKER") || !hasText(titleFrame, "START MINING") {
		t.Fatalf("missing expected HODL Clicker title screen text")
	}
	rend.Render(titleFrame.Draws)
	if rend.Canvas.NonBlackPixels() < elmhost.LogicalWidth*elmhost.LogicalHeight*3/4 {
		t.Fatalf("expected full-frame title render, got %d lit pixels", rend.Canvas.NonBlackPixels())
	}
	savePreview("hodl-title.png", rend.Canvas)

	pulse := func(pad elmhost.PadState) (elmhost.Frame, []string) {
		var sfx []string
		if err := host.SendGamepads([4]elmhost.PadState{pad}); err != nil {
			t.Fatal(err)
		}
		f1, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		sfx = append(sfx, f1.SFX...)
		if err := host.SendGamepads([4]elmhost.PadState{}); err != nil {
			t.Fatal(err)
		}
		f2, err := host.Step(16.666)
		if err != nil {
			t.Fatal(err)
		}
		sfx = append(sfx, f2.SFX...)
		return f2, sfx
	}

	// 2. Press A to start mining -> music switches to hodl_beat
	frame, startSFX := pulse(elmhost.PadState{A: true})
	if host.MusicTrack() != "hodl_beat" {
		t.Fatalf("expected active track 'hodl_beat' after starting, got %q", host.MusicTrack())
	}
	if len(startSFX) == 0 {
		t.Fatal("expected start fanfare SFX when leaving title screen")
	}
	if !hasText(frame, "PAPER HANDS") || !hasText(frame, "MOM'S LAPTOP") {
		t.Fatalf("expected starter meme generators visible on Miners tab")
	}

	// 3. Mash A and Y 20 times to mine initial BTC (>= 15) and trigger click + trophy SFX
	gotClickSFX, gotTrophySFX := false, false
	for i := range 20 {
		pad := elmhost.PadState{A: true}
		if i%2 == 1 {
			pad = elmhost.PadState{Y: true}
		}
		var sfx []string
		frame, sfx = pulse(pad)
		for _, s := range sfx {
			if s == "btc_click" || s == "btc_crit" {
				gotClickSFX = true
			}
			if s == "trophy" {
				gotTrophySFX = true
			}
		}
	}
	if !gotClickSFX {
		t.Fatal("expected btc_click or btc_crit SFX when tapping A/Y")
	}
	if !gotTrophySFX {
		t.Fatal("expected trophy SFX for FIRST SATOSHI")
	}

	// 4. Press B to buy PAPER HANDS (costs 15 BTC) -> btc_buy SFX + X1 owned
	var buySFX []string
	frame, buySFX = pulse(elmhost.PadState{B: true})
	gotBuy := false
	for _, s := range buySFX {
		if s == "btc_buy" {
			gotBuy = true
		}
	}
	if !gotBuy {
		t.Fatalf("expected btc_buy SFX after buying Paper Hands, got %v", buySFX)
	}
	if !hasText(frame, "X1") {
		t.Fatal("expected Paper Hands owned badge X1 after buying")
	}
	rend.Render(frame.Draws)
	savePreview("hodl-miners.png", rend.Canvas)

	// 5. Press SELECT to cycle buy quantity x1 -> x10
	frame, _ = pulse(elmhost.PadState{Select: true})
	if !hasText(frame, "QTY:X10") {
		t.Fatal("expected SELECT to switch buy quantity to QTY:X10")
	}
	// Cycle back to x1
	_, _ = pulse(elmhost.PadState{Select: true})
	_, _ = pulse(elmhost.PadState{Select: true})

	// 6. Switch to UPGR tab with R -> DIAMOND HANDS & STRONGER WRISTS unlocked!
	frame, _ = pulse(elmhost.PadState{R: true})
	if !hasText(frame, "DIAMOND HANDS") {
		t.Fatal("expected DIAMOND HANDS upgrade unlocked after 20 clicks")
	}
	rend.Render(frame.Draws)
	savePreview("hodl-upgrades.png", rend.Canvas)

	// 7. Switch to FORK tab with R -> verify GENESIS CHAIN & TROPHIES
	frame, _ = pulse(elmhost.PadState{R: true})
	if !hasText(frame, "GENESIS CHAIN") || !hasText(frame, "FIRST SATOSHI") {
		t.Fatal("expected GENESIS CHAIN and FIRST SATOSHI on Fork tab")
	}
	rend.Render(frame.Draws)
	savePreview("hodl-fork.png", rend.Canvas)

	// Switch back to MINERS tab with L twice
	_, _ = pulse(elmhost.PadState{L: true})
	_, _ = pulse(elmhost.PadState{L: true})

	// 8. Advance simulation time (~19s) until a Golden Meme Event spawns, then catch with X!
	memeSpawned := false
	for range 420 {
		f, err := host.Step(50.0)
		if err != nil {
			t.Fatalf("fast-forward Step: %v", err)
		}
		frame = f
		if hasText(frame, "CATCH!") {
			memeSpawned = true
			break
		}
	}
	if !memeSpawned {
		t.Fatal("expected Golden Meme Event (CATCH!) to spawn within ~21s")
	}
	rend.Render(frame.Draws)
	savePreview("hodl-meme.png", rend.Canvas)

	_, catchSFX := pulse(elmhost.PadState{X: true})
	gotCatch := false
	for _, s := range catchSFX {
		if s == "meme_catch" || s == "rug_jk" {
			gotCatch = true
		}
	}
	if !gotCatch {
		t.Fatalf("expected meme_catch or rug_jk SFX on catching Golden Meme with X, got %v", catchSFX)
	}

	// Render a few frames of audio through Synth to verify custom tracks + SFX synthesize cleanly.
	synth.SetTrack(host.MusicTrack())
	synth.Play("btc_click")
	synth.Play("btc_buy")
	synth.Play("meme_catch")
	pcm := synth.RenderFrame(4410)
	if len(pcm) != 4410 {
		t.Fatalf("expected 4410 PCM samples, got %d", len(pcm))
	}

	// Memory soak check (300 frames)
	_, _, memBefore := host.AllocStats()
	for range 300 {
		if _, err := host.Step(16.666); err != nil {
			t.Fatalf("soak step: %v", err)
		}
	}
	_, _, memAfter := host.AllocStats()
	if memAfter > memBefore+256*1024 {
		t.Fatalf("HODL Clicker WASM memory grew unexpectedly: %d -> %d bytes", memBefore, memAfter)
	}

	// Verify full HODL Clicker save-state persistence across a fresh host reboot.
	saveDir := t.TempDir()
	hSave, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:    21000000,
		Theme:   "purple",
		SaveDir: saveDir,
	})
	if err != nil {
		t.Fatalf("NewFromFile(hodl-clicker save): %v", err)
	}
	// Start game + mash A 20 times + buy first GPU miner with B.
	for i := range 21 {
		_ = hSave.SendGamepads([4]elmhost.PadState{{A: true}})
		_, _ = hSave.Step(16.666)
		_ = hSave.SendGamepads([4]elmhost.PadState{})
		_, _ = hSave.Step(16.666)
		_ = i
	}
	_ = hSave.SendGamepads([4]elmhost.PadState{{B: true}})
	_, _ = hSave.Step(16.666)
	_ = hSave.SendGamepads([4]elmhost.PadState{})
	_, _ = hSave.Step(16.666)
	savedPayload := hSave.SavedState()
	if !strings.Contains(savedPayload, "owned=1,") || !strings.Contains(savedPayload, "total_clicks=20") {
		t.Fatalf("expected HODL Clicker save state to contain owned=1 and total_clicks=20, got %q", savedPayload)
	}
	hSave.Close()

	// Reboot fresh host from the same SaveDir -> owned=1 and total_clicks=20 persist!
	hReload, err := wasmhost.NewFromFile(bundle, wasmhost.Config{
		Seed:    21000000,
		Theme:   "purple",
		SaveDir: saveDir,
	})
	if err != nil {
		t.Fatalf("NewFromFile(hodl-clicker reload): %v", err)
	}
	defer hReload.Close()
	_ = hReload.SendGamepads([4]elmhost.PadState{{A: true}})
	_, _ = hReload.Step(16.666)
	_ = hReload.SendGamepads([4]elmhost.PadState{})
	reloadFrame, err := hReload.Step(16.666)
	if err != nil {
		t.Fatalf("reload step: %v", err)
	}
	if !strings.Contains(hReload.SavedState(), "owned=1,") {
		t.Fatalf("expected reloaded HODL Clicker to retain owned=1, got %q", hReload.SavedState())
	}
	if !hasText(reloadFrame, "BTC/S") {
		t.Fatalf("expected reloaded HODL Clicker to render live BTC/S from persisted miner")
	}

	if previewDir != "" {
		gamesDir := filepath.Join("..", "..", ".build", "games")
		entries := discoverLibraryEntries(gamesDir)
		selIdx := 0
		for i, e := range entries {
			if e.ID == "hodl-clicker" {
				selIdx = i
				break
			}
		}
		lib := newLibraryUI(entries)
		lib.selected = selIdx
		hwHost := &fakeHWHost{hw: simproto.HardwareState{BatteryPct: 95, Brightness: 204, VolumePct: 60}}
		volHUD := newVolumeHUD(hwHost)
		defer volHUD.Close()
		themes := newThemeStore()
		defer themes.Close()
		themes.Set(artwork.ThemePurple)
		menu := newSysMenu(hwHost, volHUD)
		defer menu.Close()
		menu.SetThemeStore(themes)
		menu.refreshHardwareStatus()
		libCanvas := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
		lib.Draw(libCanvas, menu, time.Date(2026, 12, 23, 9, 45, 0, 0, time.UTC))
		savePreview("hodl-library.png", libCanvas)
	}
}
