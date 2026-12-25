package main

import (
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"maps"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync/atomic"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/haptic"
	"github.com/aren55555/rg35xx-pro/internal/renderer"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/simhost"
	"github.com/aren55555/rg35xx-pro/internal/smoke"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

type canvasHost interface {
	SpriteSheet() (elmhost.SpriteSheet, bool)
	DrainAudioBanks() [][]byte
	MusicTrack() string
	SendGamepads([4]elmhost.PadState) error
	Step(float64) (elmhost.Frame, error)
	FlushSave() error
	Close()
}

type runtimeHost interface {
	SampleRate() int
	AudioReady() bool
	PollInput() sdl.InputState
	Present(rgba []byte) error
	QueueAudio(samples []int16) error
	QueuedAudioBytes() uint32
	Close()
}

func openHost(simAddr string, cfg sdl.Config) (runtimeHost, bool, error) {
	if simAddr != "" {
		h, err := simhost.Init(simAddr, cfg)
		return h, true, err
	}
	h, err := sdl.Init(cfg)
	return h, false, err
}

const targetFrameDuration = time.Second / 60

func paceFrame(frameStart time.Time, isSim bool) {
	if elapsed := time.Since(frameStart); elapsed < targetFrameDuration {
		if isSim {
			time.Sleep(targetFrameDuration - elapsed)
		} else {
			sleepMs := uint32((targetFrameDuration - elapsed) / time.Millisecond)
			if sleepMs > 0 {
				sdl.Delay(sleepMs)
			}
		}
	}
}

func init() {
	// SDL2 video/events must stay pinned to the main OS thread.
	runtime.LockOSThread()
}

var errOSUpdateRestart = errors.New("restarting into updated GAYMBOIII OS")

const osUpdateRestartExitCode = 42

func resolveAppDir(explicit string) string {
	if explicit != "" {
		return explicit
	}
	if wd, err := os.Getwd(); err == nil {
		if _, err := os.Stat(filepath.Join(wd, "rg-runtime")); err == nil {
			return wd
		}
	}
	const defaultDeviceAppDir = "/mnt/mmc/MUOS/application/Mount Diablo"
	if info, err := os.Stat(defaultDeviceAppDir); err == nil && info.IsDir() {
		return defaultDeviceAppDir
	}
	return ""
}

func main() {
	if err := run(); err != nil {
		if errors.Is(err, errOSUpdateRestart) {
			fmt.Fprintln(os.Stderr, "rg-runtime: OS update installed; exiting for clean restart")
			os.Exit(osUpdateRestartExitCode)
		}
		fmt.Fprintf(os.Stderr, "rg-runtime error: %v\n", err)
		os.Exit(1)
	}
}

func run() error {
	mode := flag.String("mode", "elm", "runtime mode: launcher | elm | smoke | audio-ab")
	appDir := flag.String("app-dir", "", "GAYMBOIII OS application directory containing rg-runtime and mux_launch.sh (used for offline OTA OS updates)")
	dataDir := flag.String("data-dir", "", "GAYMBOIII data directory containing cartridges/, saves/, config/ (default: /mnt/mmc/MUOS/gaymboiii on device or .build/gaymboiii locally)")
	gamesDir := flag.String("games-dir", ".build/games", "legacy fallback directory containing unpacked game subfolders (for --mode=launcher)")
	gamePath := flag.String("game", ".build/games/mount-diablo/game.wasm", "path to compiled wasm-canvas-v1 cartridge (.wasm)")
	titleBoss := flag.Int("title-boss", 0, "optional title boss override 1..11 (0 = random)")
	seed := flag.Int("seed", 0, "optional positive integer seed flag passed to Elm init")
	flagsJSON := flag.String("flags-json", "", "optional JSON object of extra Elm init flags (merged with {debug, titleBoss})")
	debugMode := flag.Bool("debug", false, "pass debug=true flag to Elm")
	maxFrames := flag.Int("frames", 0, "exit cleanly after N frames (0 = run until quit chord)")
	windowed := flag.Bool("windowed", runtime.GOOS == "darwin", "run in a 640x480 window instead of fullscreen")
	mute := flag.Bool("mute", false, "disable SDL2 audio output")
	kiosk := flag.Bool("kiosk", os.Getenv("RG_KIOSK") == "1", "kiosk mode: require L1+R1+SELECT+START chord to exit")
	simAddr := flag.String("sim-addr", os.Getenv("RG_SIM_ADDR"), "connect to RG35XX Pro simulator at host:port instead of local SDL2")
	showVer := flag.Bool("version", false, "print GAYMBOIII OS build git short SHA and exit")
	flag.Parse()
	if *showVer {
		fmt.Printf("rg-runtime (GAYMBOIII OS %s)\n", shortBuildSHA())
		return nil
	}
	fmt.Fprintf(os.Stderr, "rg-runtime: GAYMBOIII OS build=%s mode=%s\n", shortBuildSHA(), *mode)

	switch *mode {
	case "smoke":
		return runSmoke(*maxFrames, *windowed, *mute, *simAddr)
	case "audio-ab":
		return runAudioAB(*maxFrames, *windowed, *mute, *simAddr)
	case "launcher":
		extraFlags, err := elmhost.ParseFlagsJSON(*flagsJSON)
		if err != nil {
			return err
		}
		return runLauncher(resolveAppDir(*appDir), *dataDir, *gamesDir, *gamePath, elmhost.Config{
			Debug:      *debugMode,
			TitleBoss:  *titleBoss,
			Seed:       *seed,
			ExtraFlags: extraFlags,
		}, *maxFrames, *windowed, *mute, *kiosk, *simAddr)
	case "elm":
		extraFlags, err := elmhost.ParseFlagsJSON(*flagsJSON)
		if err != nil {
			return err
		}
		return runElm(*gamePath, elmhost.Config{
			Debug:      *debugMode,
			TitleBoss:  *titleBoss,
			Seed:       *seed,
			ExtraFlags: extraFlags,
		}, *maxFrames, *windowed, *mute, *kiosk, *simAddr)
	default:
		return fmt.Errorf("unsupported --mode %q (expected: launcher, elm, smoke, audio-ab)", *mode)
	}
}

func runLauncher(appDir, dataDir, gamesDir, fallbackGame string, elmCfg elmhost.Config, maxFrames int, windowed, mute, kiosk bool, simAddr string) error {
	rend := renderer.New()
	host, isSim, err := openHost(simAddr, sdl.Config{
		Title:         "GAYMBOIII — Game Library",
		WindowWidth:   640,
		WindowHeight:  480,
		LogicalWidth:  elmhost.LogicalWidth,
		LogicalHeight: elmhost.LogicalHeight,
		Fullscreen:    !windowed,
		SampleRate:    44100,
		AudioEnabled:  !mute,
	})
	if err != nil {
		return err
	}
	defer host.Close()

	resolvedDataDir := cartridge.ResolveDataDir(dataDir)
	cartStore := cartridge.OpenStore(resolvedDataDir)
	cartStore.CleanStaging()

	settingsStore := settings.NewStoreForDataDir(resolvedDataDir)
	settingsStore.EnsurePublishers([]*settingspb.TrustedPublisher{cartridge.DefaultBuiltinPublisher()})
	themes := newThemeStoreForDataDir(resolvedDataDir)
	defer themes.Close()
	if ds := settingsStore.Snapshot(); ds.Revision > 0 {
		themes.Set(settings.ThemeIDFromProto(ds.Display.Theme))
	}
	volHUD := newVolumeHUD(host)
	defer volHUD.Close()
	volHUD.SetThemeStore(themes)
	uiSynth := audio.New(host.SampleRate())
	menu := newSysMenu(host, volHUD)
	defer menu.Close()
	menu.SetUISynth(uiSynth)
	menu.SetThemeStore(themes)
	menu.SetSettingsStore(settingsStore)
	menu.SetLibraryMode(true, true)
	menu.refreshHardwareStatus()

	var libraryDirty atomic.Bool
	var osRestartRequested atomic.Bool
	menu.SetCartridgeStore(cartStore, func() {
		libraryDirty.Store(true)
	})
	menu.SetOSUpdateHooks(appDir, func() {
		osRestartRequested.Store(true)
	})

	reloadEntries := func() []libraryEntry {
		// First discover raw titles and sync TitlePolicy defaults before filtering by enabled.
		_, summaries := discoverCartridgeEntries(cartStore, nil, gamesDir, fallbackGame)
		settingsStore.SyncTitles(summaries)
		entries, _ := discoverCartridgeEntries(cartStore, settingsStore.Snapshot(), gamesDir, fallbackGame)
		return entries
	}

	entries := reloadEntries()
	lib := newLibraryUI(entries)
	lib.SyncButtons(host.PollInput())

	samplesPerFrame := host.SampleRate() / 60
	targetQueuedBytes := uint32(host.SampleRate() * 2 * 80 / 1000)

	if host.AudioReady() && !isSim {
		_ = host.QueueAudio(uiSynth.RenderFrame(int(targetQueuedBytes / 2)))
	}

	totalFrames := 0
	lastStatusRefresh := time.Now()

	for {
		frameStart := time.Now()
		if osRestartRequested.Load() {
			drawThemedLoadingSplash(rend.Canvas, "GAYMBOIII OS", "RESTARTING...", nil, themes.Palette())
			_ = host.Present(rend.Canvas.Pix)
			themes.flushPending()
			time.Sleep(300 * time.Millisecond)
			return errOSUpdateRestart
		}
		if libraryDirty.Swap(false) {
			lib.SetEntries(reloadEntries())
		}
		if frameStart.Sub(lastStatusRefresh) >= 15*time.Second {
			menu.refreshHardwareStatus()
			lastStatusRefresh = frameStart
		}

		in := host.PollInput()
		volHUD.Update(in, frameStart)
		if kiosk {
			if in.KioskQuitRequested() {
				return nil
			}
		} else if in.QuitRequested() {
			return nil
		}

		wasOpen := menu.Open()
		switch menu.HandleInput(in, rend.Canvas.Pix, frameStart) {
		case sysActionSleep:
			menu.ExecuteSleep()
			lib.SyncButtons(host.PollInput())
			continue
		case sysActionPowerOff:
			menu.DrawPoweringOff(rend.Canvas)
			_ = host.Present(rend.Canvas.Pix)
			_ = host.PollInput()
			themes.flushPending()
			menu.ExecutePowerOff()
			if runtime.GOOS == "linux" && !isSim {
				time.Sleep(15 * time.Second)
			}
			return nil
		}

		if menu.Open() {
			menu.Draw(rend.Canvas)
		} else {
			if wasOpen {
				lib.SyncButtons(in)
			} else if launched := lib.HandleInput(in, uiSynth, frameStart); launched != nil {
				// Let the rising cartridge-launch chime ring briefly over the GAYMBOIII OS loading screen.
				splashTitle := strings.ToUpper(launched.Title)
				drawThemedLoadingSplash(rend.Canvas, splashTitle, "LOADING...", launched.Cover, themes.Palette())
				_ = host.Present(rend.Canvas.Pix)
				if host.AudioReady() {
					_ = host.QueueAudio(uiSynth.RenderFrame(host.SampleRate() / 4))
				}

				if launched.SaveDir != "" {
					_ = os.MkdirAll(launched.SaveDir, 0o755)
				}

				if launched.Runtime == settingspb.CartridgeRuntime_CARTRIDGE_RUNTIME_NATIVE_ARM64 {
					if err := launchNativeCartridge(launched, string(themes.Palette().ID)); err != nil {
						fmt.Fprintf(os.Stderr, "native cartridge %s error: %v\n", launched.ID, err)
					}
					menu.SetLibraryMode(true, true)
					menu.refreshHardwareStatus()
					lastStatusRefresh = time.Now()
					lib.SyncButtons(host.PollInput())
					continue
				}

				// Pass active GAYMBOIII colorway & cartridge paths to Elm games via standard ExtraFlags.
				launchCfg := elmCfg
				mergedFlags := make(map[string]any, len(elmCfg.ExtraFlags)+3)
				maps.Copy(mergedFlags, elmCfg.ExtraFlags)
				mergedFlags["theme"] = string(themes.Palette().ID)
				if launched.CartridgeDir != "" {
					mergedFlags["cartridgeDir"] = launched.CartridgeDir
				}
				if launched.SaveDir != "" {
					mergedFlags["saveDir"] = launched.SaveDir
				}
				launchCfg.ExtraFlags = mergedFlags

				menu.SetLibraryMode(true, false)
				returnToLib, sessErr := runElmSession(host, isSim, volHUD, menu, uiSynth, rend, launched.BundlePath, launched.Title, launched.Cover, launchCfg, maxFrames, kiosk)
				if sessErr != nil {
					return sessErr
				}
				if !returnToLib {
					return nil
				}
				// Returned from game via M -> BACK TO LIBRARY.
				menu.SetLibraryMode(true, true)
				menu.refreshHardwareStatus()
				lastStatusRefresh = time.Now()
				if libraryDirty.Swap(false) {
					lib.SetEntries(reloadEntries())
				}
				lib.SyncButtons(host.PollInput())
				continue
			}
			lib.Draw(rend.Canvas, menu, frameStart)
		}

		volHUD.Draw(rend.Canvas, frameStart)
		if err := host.Present(rend.Canvas.Pix); err != nil {
			return err
		}

		queueUIFrame(host, uiSynth, samplesPerFrame, targetQueuedBytes, isSim)

		totalFrames++
		if maxFrames > 0 && totalFrames >= maxFrames {
			return nil
		}
		paceFrame(frameStart, isSim)
	}
}

func launchNativeCartridge(ent *libraryEntry, themeID string) error {
	if ent == nil || ent.BundlePath == "" {
		return fmt.Errorf("empty native cartridge entrypoint")
	}
	execPath := ent.BundlePath
	// On Linux exFAT (noexec), stage a copy in /tmp/gaymboiii-run/<id>/ with 0755 permissions.
	if runtime.GOOS == "linux" {
		runDir := filepath.Join("/tmp", "gaymboiii-run", ent.ID)
		if err := os.MkdirAll(runDir, 0o755); err == nil {
			dst := filepath.Join(runDir, filepath.Base(ent.BundlePath))
			if raw, err := os.ReadFile(ent.BundlePath); err == nil {
				if err := os.WriteFile(dst, raw, 0o755); err == nil {
					execPath = dst
				}
			}
		}
	}
	cmd := exec.Command(execPath)
	cmd.Dir = ent.CartridgeDir
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	cmd.Env = append(os.Environ(),
		"GAYMBOIII_CARTRIDGE_ID="+ent.ID,
		"GAYMBOIII_CARTRIDGE_DIR="+ent.CartridgeDir,
		"GAYMBOIII_SAVE_DIR="+ent.SaveDir,
		"GAYMBOIII_THEME="+themeID,
	)
	return cmd.Run()
}

func queueUIFrame(host runtimeHost, uiSynth *audio.Synth, samplesPerFrame int, targetQueuedBytes uint32, isSim bool) {
	if !host.AudioReady() {
		_ = uiSynth.RenderFrame(samplesPerFrame)
		return
	}
	if isSim {
		_ = host.QueueAudio(uiSynth.RenderFrame(samplesPerFrame))
		return
	}
	if queued := host.QueuedAudioBytes(); queued < targetQueuedBytes {
		needSamples := min(max(int((targetQueuedBytes-queued)/2), samplesPerFrame/2), samplesPerFrame*4)
		_ = host.QueueAudio(uiSynth.RenderFrame(needSamples))
	}
}

func runElm(gamePath string, elmCfg elmhost.Config, maxFrames int, windowed, mute, kiosk bool, simAddr string) error {
	rend := renderer.New()

	// Initialize display first and immediately present a loading screen
	// so the handheld never shows a blank black screen during engine startup.
	host, isSim, err := openHost(simAddr, sdl.Config{
		Title:         windowTitleForGame(gamePath),
		WindowWidth:   640,
		WindowHeight:  480,
		LogicalWidth:  elmhost.LogicalWidth,
		LogicalHeight: elmhost.LogicalHeight,
		Fullscreen:    !windowed,
		SampleRate:    44100,
		AudioEnabled:  !mute,
	})
	if err != nil {
		return err
	}
	defer host.Close()

	settingsStore := settings.NewDefaultStore()
	themes := newThemeStore()
	defer themes.Close()
	if ds := settingsStore.Snapshot(); ds.Revision > 0 {
		themes.Set(settings.ThemeIDFromProto(ds.Display.Theme))
	}
	volHUD := newVolumeHUD(host)
	defer volHUD.Close()
	volHUD.SetThemeStore(themes)
	uiSynth := audio.New(host.SampleRate())
	menu := newSysMenu(host, volHUD)
	defer menu.Close()
	menu.SetUISynth(uiSynth)
	menu.SetThemeStore(themes)
	menu.SetSettingsStore(settingsStore)

	var cover *fb.Canvas
	coverPath := filepath.Join(filepath.Dir(gamePath), cartridge.DefaultCoverPath)
	if _, statErr := os.Stat(coverPath); statErr == nil {
		cover = loadCoverPNG(coverPath, "MT. DIABLO")
	}
	_, err = runElmSession(host, isSim, volHUD, menu, uiSynth, rend, gamePath, "MT. DIABLO", cover, elmCfg, maxFrames, kiosk)
	return err
}

func runElmSession(
	host runtimeHost,
	isSim bool,
	volHUD *volumeHUD,
	menu *sysMenu,
	uiSynth *audio.Synth,
	rend *renderer.Renderer,
	gamePath string,
	gameTitle string,
	cover *fb.Canvas,
	elmCfg elmhost.Config,
	maxFrames int,
	kiosk bool,
) (bool, error) {
	bootStart := time.Now()
	splashTitle := strings.ToUpper(strings.TrimSpace(gameTitle))
	if splashTitle == "" {
		splashTitle = "MT. DIABLO"
	}
	drawThemedLoadingSplash(rend.Canvas, splashTitle, "LOADING...", cover, menu.palette())
	_ = host.Present(rend.Canvas.Pix)
	_ = host.PollInput()

	bootGame := func() (canvasHost, *audio.Synth, error) {
		if !strings.HasSuffix(strings.ToLower(gamePath), ".wasm") {
			return nil, nil, fmt.Errorf("unsupported cartridge %q: rg-runtime only executes sandboxed wasm-canvas-v1 (.wasm) cartridges", gamePath)
		}
		themeStr := "purple"
		if t, ok := elmCfg.ExtraFlags["theme"].(string); ok && t != "" {
			themeStr = t
		}
		saveDir := ""
		if d, ok := elmCfg.ExtraFlags["saveDir"].(string); ok && d != "" {
			saveDir = d
		}
		gh, err := wasmhost.NewFromFile(gamePath, wasmhost.Config{
			Seed:    uint32(max(elmCfg.Seed, 0)),
			Theme:   themeStr,
			SaveDir: saveDir,
		})
		if err != nil {
			return nil, nil, err
		}
		if sheet, ok := gh.SpriteSheet(); ok {
			rend.BakeSprites(sheet)
		}
		s := audio.New(host.SampleRate())
		s.SetAssetDir(filepath.Dir(gamePath))
		for _, bankRaw := range gh.DrainAudioBanks() {
			if err := s.RegisterBankJSON(bankRaw); err != nil {
				fmt.Fprintf(os.Stderr, "rg-runtime audio bank warning: %v\n", err)
			}
		}
		s.SetTrack(gh.MusicTrack())
		return gh, s, nil
	}

	elm, synth, err := bootGame()
	if err != nil {
		return false, err
	}
	defer func() {
		if elm != nil {
			elm.Close()
		}
	}()
	bootDur := time.Since(bootStart)
	rumbler := haptic.NewDefault()
	defer rumbler.Close()

	samplesPerFrame := host.SampleRate() / 60
	// On real SDL2/PipeWire hardware (!isSim), keep ~80ms buffered so 45-55 FPS frames on
	// Cortex-A53 never underrun or crackle (fixing fixed 16.67ms push starvation at <60 FPS).
	targetQueuedBytes := uint32(host.SampleRate() * 2 * 80 / 1000)

	var (
		totalFrames       int
		totalAudioSamples int64
		totalElmDur       time.Duration
		totalRenderDur    time.Duration
		maxControllers    int
		returnToLibrary   bool
	)

	if host.AudioReady() && !isSim {
		prefill := synth.RenderFrame(int(targetQueuedBytes / 2))
		if err := host.QueueAudio(prefill); err != nil {
			return false, err
		}
		totalAudioSamples += int64(len(prefill))
	}

	start := time.Now()
	prevTick := start

	for {
		frameStart := time.Now()
		dtMs := frameStart.Sub(prevTick).Seconds() * 1000.0
		prevTick = frameStart
		if dtMs < 1.0 || dtMs > 33.3 {
			dtMs = 16.666
		}

		in := host.PollInput()
		volHUD.Update(in, frameStart)
		if in.ControllersOpen > maxControllers {
			maxControllers = in.ControllersOpen
		}
		if kiosk {
			if in.KioskQuitRequested() {
				break
			}
		} else if in.QuitRequested() {
			break
		}

		// Handle physical M (Menu) button pause overlay & system controls.
		switch menu.HandleInput(in, rend.Canvas.Pix, frameStart) {
		case sysActionRestart:
			drawThemedLoadingSplash(rend.Canvas, splashTitle, "RESTARTING...", cover, menu.palette())
			_ = host.Present(rend.Canvas.Pix)
			_ = host.PollInput()
			if elm != nil {
				elm.Close()
				elm = nil
			}
			var restartErr error
			elm, synth, restartErr = bootGame()
			if restartErr != nil {
				return false, restartErr
			}
			prevTick = time.Now()
			continue
		case sysActionLibrary:
			returnToLibrary = true
		case sysActionSleep:
			if elm != nil {
				_ = elm.FlushSave()
			}
			menu.ExecuteSleep()
			prevTick = time.Now()
			continue
		case sysActionPowerOff:
			if elm != nil {
				_ = elm.FlushSave()
			}
			menu.DrawPoweringOff(rend.Canvas)
			_ = host.Present(rend.Canvas.Pix)
			_ = host.PollInput()
			if menu.themes != nil {
				menu.themes.flushPending()
			}
			menu.ExecutePowerOff()
			// Hold the GAYMBOIII OS menu frame on Linux until muOS musplash takes over
			// with our native 640x480 dark-purple shutdown.png (zero app-list flash).
			if runtime.GOOS == "linux" && !isSim {
				time.Sleep(15 * time.Second)
			}
			return false, nil
		}
		if returnToLibrary {
			break
		}

		if menu.Open() {
			menu.Draw(rend.Canvas)
			volHUD.Draw(rend.Canvas, frameStart)
			if err := host.Present(rend.Canvas.Pix); err != nil {
				return false, err
			}
			queueUIFrame(host, uiSynth, samplesPerFrame, targetQueuedBytes, isSim)
			paceFrame(frameStart, isSim)
			continue
		}

		// Legacy 5-button Mount Diablo expects face buttons A -> Up (jump) and B/X/Y -> Down (attack).
		// Modern 12-button elm-canvas-v1 games (like Times Table) receive pure independent buttons.
		gameDirName := strings.ToLower(filepath.Base(filepath.Dir(gamePath)))
		legacyFiveBtn := strings.Contains(strings.ToLower(gameTitle), "diablo") || strings.Contains(gameDirName, "diablo")

		var pads [4]elmhost.PadState
		for i := range 4 {
			up := in.Pads[i].Up
			down := in.Pads[i].Down
			if legacyFiveBtn {
				up = up || in.Pads[i].A
				down = down || in.Pads[i].B || in.Pads[i].X || in.Pads[i].Y
			}
			pads[i] = elmhost.PadState{
				Left:   in.Pads[i].Left,
				Right:  in.Pads[i].Right,
				Up:     up,
				Down:   down,
				A:      in.Pads[i].A,
				B:      in.Pads[i].B,
				X:      in.Pads[i].X,
				Y:      in.Pads[i].Y,
				L:      in.Pads[i].L,
				R:      in.Pads[i].R,
				Start:  in.Pads[i].Start,
				Select: in.Pads[i].Select,
				LeftX:  float64(in.Pads[i].LeftX),
				LeftY:  float64(in.Pads[i].LeftY),
				RightX: float64(in.Pads[i].RightX),
				RightY: float64(in.Pads[i].RightY),
			}
		}
		if err := elm.SendGamepads(pads); err != nil {
			return false, err
		}

		t0 := time.Now()
		frame, err := elm.Step(dtMs)
		if err != nil {
			return false, err
		}
		totalElmDur += time.Since(t0)

		t1 := time.Now()
		rend.Render(frame.Draws)
		volHUD.Draw(rend.Canvas, frameStart)
		if err := host.Present(rend.Canvas.Pix); err != nil {
			return false, err
		}
		totalRenderDur += time.Since(t1)

		for _, bankRaw := range elm.DrainAudioBanks() {
			if err := synth.RegisterBankJSON(bankRaw); err != nil {
				fmt.Fprintf(os.Stderr, "rg-runtime audio bank warning: %v\n", err)
			}
		}
		synth.SetMuted(frame.Muted)
		synth.SetTrack(elm.MusicTrack())
		for _, cue := range frame.SFX {
			if dur, ok := haptic.ParseCue(cue); ok {
				rumbler.Pulse(dur)
				continue
			}
			synth.Play(cue)
		}

		if host.AudioReady() {
			if isSim {
				pcm := synth.RenderFrame(samplesPerFrame)
				if err := host.QueueAudio(pcm); err != nil {
					return false, err
				}
				totalAudioSamples += int64(len(pcm))
			} else if queued := host.QueuedAudioBytes(); queued < targetQueuedBytes {
				needSamples := min(max(int((targetQueuedBytes-queued)/2), samplesPerFrame/2), samplesPerFrame*4)
				pcm := synth.RenderFrame(needSamples)
				if err := host.QueueAudio(pcm); err != nil {
					return false, err
				}
				totalAudioSamples += int64(len(pcm))
			}
		} else {
			// Keep synth clock advancing even when audio is muted/disabled.
			_ = synth.RenderFrame(samplesPerFrame)
		}

		totalFrames++
		if maxFrames > 0 && totalFrames >= maxFrames {
			break
		}

		paceFrame(frameStart, isSim)
	}

	elapsed := time.Since(start)
	avgFPS := float64(totalFrames) / max(elapsed.Seconds(), 0.001)
	avgElmMs := float64(totalElmDur.Microseconds()) / 1000.0 / float64(max(totalFrames, 1))
	avgRenderMs := float64(totalRenderDur.Microseconds()) / 1000.0 / float64(max(totalFrames, 1))
	fmt.Printf("rg-runtime (elm): boot=%s sprites=%d frames=%d elapsed=%s avg_fps=%.1f avg_elm_ms=%.2f avg_render_ms=%.2f audio_ready=%t audio_samples=%d controllers=%d\n",
		bootDur.Round(time.Millisecond), rend.SpriteCount(), totalFrames, elapsed.Round(time.Millisecond),
		avgFPS, avgElmMs, avgRenderMs, host.AudioReady(), totalAudioSamples, maxControllers)
	return returnToLibrary, nil
}

func windowTitleForGame(gamePath string) string {
	manifestPath := filepath.Join(filepath.Dir(gamePath), "manifest.json")
	if raw, err := os.ReadFile(manifestPath); err == nil {
		var m struct {
			Title string `json:"title"`
		}
		if json.Unmarshal(raw, &m) == nil && strings.TrimSpace(m.Title) != "" {
			return fmt.Sprintf("%s — RG35XX Pro", strings.TrimSpace(m.Title))
		}
	}
	if strings.Contains(filepath.ToSlash(gamePath), "mount-diablo") {
		return "Mount Diablo — RG35XX Pro"
	}
	return "RG35XX Pro — Elm Runtime"
}

func runSmoke(maxFrames int, windowed, mute bool, simAddr string) error {
	host, isSim, err := openHost(simAddr, sdl.Config{
		Title:         "RG35XX Pro — Hello Pixels",
		WindowWidth:   640,
		WindowHeight:  480,
		LogicalWidth:  smoke.LogicalWidth,
		LogicalHeight: smoke.LogicalHeight,
		Fullscreen:    !windowed,
		SampleRate:    44100,
		AudioEnabled:  !mute,
	})
	if err != nil {
		return err
	}
	defer host.Close()

	volHUD := newVolumeHUD(host)
	defer volHUD.Close()

	app := smoke.New(host.SampleRate())

	start := time.Now()
	fpsWindowStart := start
	fpsWindowFrames := 0
	displayFPS := 60.0
	var totalFrames int
	var totalAudioSamples int64
	maxControllers := 0

	for {
		frameStart := time.Now()

		in := host.PollInput()
		volHUD.Update(in, frameStart)
		if in.ControllersOpen > maxControllers {
			maxControllers = in.ControllersOpen
		}
		if in.QuitRequested() {
			break
		}

		pcm := app.Step(in, displayFPS)
		volHUD.Draw(app.Canvas, frameStart)
		if err := host.Present(app.Canvas.Pix); err != nil {
			return err
		}

		// Keep audio queue low-latency (~3 frames max buffered).
		if host.AudioReady() && host.QueuedAudioBytes() < uint32(len(pcm)*2*4) {
			if err := host.QueueAudio(pcm); err != nil {
				return err
			}
			totalAudioSamples += int64(len(pcm))
		}

		totalFrames++
		fpsWindowFrames++
		if elapsed := time.Since(fpsWindowStart); elapsed >= 500*time.Millisecond {
			displayFPS = float64(fpsWindowFrames) / elapsed.Seconds()
			fpsWindowStart = time.Now()
			fpsWindowFrames = 0
		}

		if maxFrames > 0 && totalFrames >= maxFrames {
			break
		}

		paceFrame(frameStart, isSim)
	}

	elapsed := time.Since(start)
	avgFPS := float64(totalFrames) / max(elapsed.Seconds(), 0.001)
	fmt.Printf("rg-runtime (smoke): frames=%d elapsed=%s avg_fps=%.1f audio_ready=%t audio_samples=%d controllers=%d\n",
		totalFrames, elapsed.Round(time.Millisecond), avgFPS, host.AudioReady(), totalAudioSamples, maxControllers)
	return nil
}
