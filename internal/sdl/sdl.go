//go:build cgo && !nosdl2

package sdl

/*
#cgo darwin CFLAGS: -I/opt/homebrew/include -I/opt/homebrew/include/SDL2
#cgo darwin LDFLAGS: -L/opt/homebrew/lib -lSDL2
#cgo linux CFLAGS: -I/usr/include/SDL2 -D_REENTRANT
#cgo linux LDFLAGS: -lSDL2

#include <SDL.h>
#include <stdlib.h>

static int rg_init_sdl(int enable_audio) {
    Uint32 flags = SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER | SDL_INIT_JOYSTICK;
    if (enable_audio) {
        flags |= SDL_INIT_AUDIO;
    }
    return SDL_Init(flags);
}

static SDL_AudioDeviceID rg_open_audio(int freq, int samples, int *out_freq) {
    SDL_AudioSpec want;
    SDL_AudioSpec have;
    SDL_zero(want);
    want.freq = freq;
    want.format = AUDIO_S16LSB;
    want.channels = 1;
    want.samples = (Uint16)samples;
    want.callback = NULL; // Push-based SDL_QueueAudio

    SDL_AudioDeviceID dev = SDL_OpenAudioDevice(NULL, 0, &want, &have, 0);
    if (dev != 0) {
        if (out_freq != NULL) {
            *out_freq = have.freq;
        }
        SDL_PauseAudioDevice(dev, 0);
    }
    return dev;
}

static int rg_poll_event_type(SDL_Event *ev) {
    return SDL_PollEvent(ev);
}

static Uint32 rg_event_type(const SDL_Event *ev) {
    return ev->type;
}

static SDL_Keycode rg_event_keycode(const SDL_Event *ev) {
    return ev->key.keysym.sym;
}

static int rg_event_which(const SDL_Event *ev) {
    return (int)ev->cdevice.which;
}

static int rg_key_pressed(const Uint8 *keys, SDL_Scancode sc) {
    return keys[sc] ? 1 : 0;
}
*/
import "C"

import (
	"errors"
	"fmt"
	"os"
	"slices"
	"unsafe"
)

const (
	// muOSRG35XXProMapping is the exact SDL_GameControllerDB mapping captured from
	// /opt/muos/device/config/board/sdl_map on muOS 2606.0 Andromeda for RG35XX Pro.
	muOSRG35XXProMapping = "060000006d750000080700006f730000,muOS-Keys," +
		"a:b2,b:b3,x:b4,y:b5,leftshoulder:b6,rightshoulder:b7," +
		"lefttrigger:b8,righttrigger:b9,guide:b12,start:b11,back:b10," +
		"dpup:h0.1,dpleft:h0.8,dpright:h0.2,dpdown:h0.4," +
		"volumedown:b0,volumeup:b1,leftx:a0,lefty:a1,rightx:a2,righty:a3," +
		"leftstick:b13,rightstick:b14,platform:Linux,"

	stickDeadzone = 0.25
)

// Host owns the active SDL2 window, renderer, streaming texture, audio device, and controllers.
type Host struct {
	window        *C.SDL_Window
	renderer      *C.SDL_Renderer
	texture       *C.SDL_Texture
	audioDev      C.SDL_AudioDeviceID
	sampleRate    int
	logicalWidth  int
	logicalHeight int
	controllers   map[C.SDL_JoystickID]*C.SDL_GameController
	quitEvent     bool
}

// Init initializes SDL2 video, audio (optional), and game controllers.
// Caller must invoke this on the main OS thread (runtime.LockOSThread).
func Init(cfg Config) (*Host, error) {
	if cfg.WindowWidth <= 0 {
		cfg.WindowWidth = 640
	}
	if cfg.WindowHeight <= 0 {
		cfg.WindowHeight = 480
	}
	if cfg.LogicalWidth <= 0 {
		cfg.LogicalWidth = cfg.WindowWidth
	}
	if cfg.LogicalHeight <= 0 {
		cfg.LogicalHeight = cfg.WindowHeight
	}
	if cfg.SampleRate <= 0 {
		cfg.SampleRate = 44100
	}
	if cfg.Title == "" {
		cfg.Title = "rg35xx-pro"
	}

	audioFlag := C.int(0)
	if cfg.AudioEnabled {
		audioFlag = 1
	}
	if C.rg_init_sdl(audioFlag) != 0 {
		return nil, fmt.Errorf("SDL_Init: %w", sdlError())
	}

	h := &Host{
		sampleRate:    cfg.SampleRate,
		logicalWidth:  cfg.LogicalWidth,
		logicalHeight: cfg.LogicalHeight,
		controllers:   make(map[C.SDL_JoystickID]*C.SDL_GameController),
	}

	// Ensure nearest-neighbor scaling for crisp pixel art.
	setHint("SDL_RENDER_SCALE_QUALITY", "0")

	// Register built-in RG35XX Pro muOS-Keys mapping + system gamecontrollerdb if present.
	addMapping(muOSRG35XXProMapping)
	if gcdb := os.Getenv("SDL_GAMECONTROLLERCONFIG_FILE"); gcdb != "" {
		loadMappingsFile(gcdb)
	} else if _, err := os.Stat("/usr/lib/gamecontrollerdb.txt"); err == nil {
		loadMappingsFile("/usr/lib/gamecontrollerdb.txt")
	}

	cTitle := C.CString(cfg.Title)
	defer C.free(unsafe.Pointer(cTitle))

	winFlags := C.Uint32(C.SDL_WINDOW_SHOWN)
	if cfg.Fullscreen {
		winFlags |= C.SDL_WINDOW_FULLSCREEN_DESKTOP
	}
	h.window = C.SDL_CreateWindow(
		cTitle,
		C.SDL_WINDOWPOS_CENTERED,
		C.SDL_WINDOWPOS_CENTERED,
		C.int(cfg.WindowWidth),
		C.int(cfg.WindowHeight),
		winFlags,
	)
	if h.window == nil {
		h.Close()
		return nil, fmt.Errorf("SDL_CreateWindow: %w", sdlError())
	}

	h.renderer = C.SDL_CreateRenderer(h.window, -1, C.SDL_RENDERER_ACCELERATED|C.SDL_RENDERER_PRESENTVSYNC)
	if h.renderer == nil {
		// Fall back to software renderer (used under headless SDL_VIDEODRIVER=dummy).
		h.renderer = C.SDL_CreateRenderer(h.window, -1, C.SDL_RENDERER_SOFTWARE)
	}
	if h.renderer == nil {
		h.Close()
		return nil, fmt.Errorf("SDL_CreateRenderer: %w", sdlError())
	}

	if C.SDL_RenderSetLogicalSize(h.renderer, C.int(cfg.LogicalWidth), C.int(cfg.LogicalHeight)) != 0 {
		h.Close()
		return nil, fmt.Errorf("SDL_RenderSetLogicalSize: %w", sdlError())
	}

	// ABGR8888 on little-endian CPUs (ARM64/x86_64) corresponds to byte order [R, G, B, A].
	h.texture = C.SDL_CreateTexture(
		h.renderer,
		C.SDL_PIXELFORMAT_ABGR8888,
		C.SDL_TEXTUREACCESS_STREAMING,
		C.int(cfg.LogicalWidth),
		C.int(cfg.LogicalHeight),
	)
	if h.texture == nil {
		h.Close()
		return nil, fmt.Errorf("SDL_CreateTexture: %w", sdlError())
	}

	C.SDL_ShowCursor(C.SDL_DISABLE)

	if cfg.AudioEnabled {
		var actualFreq C.int
		h.audioDev = C.rg_open_audio(C.int(cfg.SampleRate), 1024, &actualFreq)
		if h.audioDev != 0 && actualFreq > 0 {
			h.sampleRate = int(actualFreq)
		}
	}

	h.openAttachedControllers()
	return h, nil
}

// SampleRate returns the negotiated audio sample rate in Hz.
func (h *Host) SampleRate() int {
	return h.sampleRate
}

// AudioReady reports whether an SDL2 audio output device is open.
func (h *Host) AudioReady() bool {
	return h.audioDev != 0
}

// Present uploads the RGBA8888 framebuffer (len == LogicalWidth*LogicalHeight*4) and presents it.
func (h *Host) Present(rgba []byte) error {
	wantLen := h.logicalWidth * h.logicalHeight * 4
	if len(rgba) != wantLen {
		return fmt.Errorf("framebuffer size %d does not match %dx%dx4 (%d)", len(rgba), h.logicalWidth, h.logicalHeight, wantLen)
	}
	pitch := C.int(h.logicalWidth * 4)
	if C.SDL_UpdateTexture(h.texture, nil, unsafe.Pointer(&rgba[0]), pitch) != 0 {
		return fmt.Errorf("SDL_UpdateTexture: %w", sdlError())
	}
	C.SDL_SetRenderDrawColor(h.renderer, 0, 0, 0, 255)
	C.SDL_RenderClear(h.renderer)
	if C.SDL_RenderCopy(h.renderer, h.texture, nil, nil) != 0 {
		return fmt.Errorf("SDL_RenderCopy: %w", sdlError())
	}
	C.SDL_RenderPresent(h.renderer)
	return nil
}

// QueueAudio pushes mono signed 16-bit PCM samples to SDL2's audio queue.
func (h *Host) QueueAudio(samples []int16) error {
	if h.audioDev == 0 || len(samples) == 0 {
		return nil
	}
	byteLen := C.Uint32(len(samples) * 2)
	if C.SDL_QueueAudio(h.audioDev, unsafe.Pointer(&samples[0]), byteLen) != 0 {
		return fmt.Errorf("SDL_QueueAudio: %w", sdlError())
	}
	return nil
}

// QueuedAudioBytes returns how many bytes are currently queued for playback.
func (h *Host) QueuedAudioBytes() uint32 {
	if h.audioDev == 0 {
		return 0
	}
	return uint32(C.SDL_GetQueuedAudioSize(h.audioDev))
}

// PollInput pumps SDL2 events and returns the current merged controller + keyboard state.
func (h *Host) PollInput() InputState {
	var ev C.SDL_Event
	for C.rg_poll_event_type(&ev) != 0 {
		switch C.rg_event_type(&ev) {
		case C.SDL_QUIT:
			h.quitEvent = true
		case C.SDL_KEYDOWN:
			if C.rg_event_keycode(&ev) == C.SDLK_ESCAPE {
				h.quitEvent = true
			}
		case C.SDL_CONTROLLERDEVICEADDED:
			h.openControllerAtIndex(int(C.rg_event_which(&ev)))
		case C.SDL_CONTROLLERDEVICEREMOVED:
			id := C.rg_event_which(&ev)
			if ctrl, ok := h.controllers[id]; ok {
				C.SDL_GameControllerClose(ctrl)
				delete(h.controllers, id)
			}
		}
	}

	var st InputState
	st.Quit = h.quitEvent
	st.ControllersOpen = len(h.controllers)

	// Merge keyboard state (for macOS local testing).
	keys := C.SDL_GetKeyboardState(nil)
	if keys != nil {
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_UP) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_W) != 0 {
			st.Up = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_DOWN) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_S) != 0 {
			st.Down = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_LEFT) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_A) != 0 {
			st.Left = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_RIGHT) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_D) != 0 {
			st.Right = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_Z) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_K) != 0 {
			st.A = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_X) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_J) != 0 {
			st.B = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_C) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_I) != 0 {
			st.X = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_V) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_U) != 0 {
			st.Y = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_Q) != 0 {
			st.L1 = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_E) != 0 {
			st.R1 = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_TAB) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_RSHIFT) != 0 {
			st.Select = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_RETURN) != 0 || C.rg_key_pressed(keys, C.SDL_SCANCODE_SPACE) != 0 {
			st.Start = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_M) != 0 {
			st.Menu = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_VOLUMEUP) != 0 {
			st.VolumeUp = true
		}
		if C.rg_key_pressed(keys, C.SDL_SCANCODE_VOLUMEDOWN) != 0 {
			st.VolumeDown = true
		}
	}

	// Merge all connected SDL_GameControllers (including RG35XX Pro's muOS-Keys)
	// in deterministic joystick-ID order so controller 0 is always Player 1.
	ids := make([]C.SDL_JoystickID, 0, len(h.controllers))
	for id := range h.controllers {
		ids = append(ids, id)
	}
	slices.Sort(ids)

	for idx, id := range ids {
		ctrl := h.controllers[id]
		var pad PadSnapshot
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_DPAD_UP) != 0 {
			st.Up = true
			pad.Up = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_DPAD_DOWN) != 0 {
			st.Down = true
			pad.Down = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_DPAD_LEFT) != 0 {
			st.Left = true
			pad.Left = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_DPAD_RIGHT) != 0 {
			st.Right = true
			pad.Right = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_A) != 0 {
			st.A = true
			pad.A = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_B) != 0 {
			st.B = true
			pad.B = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_X) != 0 {
			st.X = true
			pad.X = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_Y) != 0 {
			st.Y = true
			pad.Y = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_LEFTSHOULDER) != 0 {
			st.L1 = true
			pad.L = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_RIGHTSHOULDER) != 0 {
			st.R1 = true
			pad.R = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_BACK) != 0 {
			st.Select = true
			pad.Select = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_START) != 0 {
			st.Start = true
			pad.Start = true
		}
		if C.SDL_GameControllerGetButton(ctrl, C.SDL_CONTROLLER_BUTTON_GUIDE) != 0 {
			st.Menu = true
		}
		// RG35XX Pro muOS-Keys exposes physical volume rocker as raw joystick buttons b0 (down) and b1 (up).
		if name := C.SDL_GameControllerName(ctrl); name != nil && C.GoString(name) == "muOS-Keys" {
			if joy := C.SDL_GameControllerGetJoystick(ctrl); joy != nil {
				if C.SDL_JoystickGetButton(joy, 0) != 0 {
					st.VolumeDown = true
				}
				if C.SDL_JoystickGetButton(joy, 1) != 0 {
					st.VolumeUp = true
				}
			}
		}

		lx := normalizeAxis(C.SDL_GameControllerGetAxis(ctrl, C.SDL_CONTROLLER_AXIS_LEFTX))
		ly := normalizeAxis(C.SDL_GameControllerGetAxis(ctrl, C.SDL_CONTROLLER_AXIS_LEFTY))
		rx := normalizeAxis(C.SDL_GameControllerGetAxis(ctrl, C.SDL_CONTROLLER_AXIS_RIGHTX))
		ry := normalizeAxis(C.SDL_GameControllerGetAxis(ctrl, C.SDL_CONTROLLER_AXIS_RIGHTY))
		if absFloat32(lx) > absFloat32(st.LeftX) {
			st.LeftX = lx
		}
		if absFloat32(ly) > absFloat32(st.LeftY) {
			st.LeftY = ly
		}
		if absFloat32(rx) > absFloat32(st.RightX) {
			st.RightX = rx
		}
		if absFloat32(ry) > absFloat32(st.RightY) {
			st.RightY = ry
		}
		pad.LeftX = lx
		pad.LeftY = ly
		pad.RightX = rx
		pad.RightY = ry
		if C.SDL_GameControllerGetAxis(ctrl, C.SDL_CONTROLLER_AXIS_TRIGGERLEFT) > 8000 {
			st.L2 = true
			pad.L = true
		}
		if C.SDL_GameControllerGetAxis(ctrl, C.SDL_CONTROLLER_AXIS_TRIGGERRIGHT) > 8000 {
			st.R2 = true
			pad.R = true
		}
		if lx < -stickDeadzone {
			st.Left = true
			pad.Left = true
		}
		if lx > stickDeadzone {
			st.Right = true
			pad.Right = true
		}
		if ly < -stickDeadzone {
			st.Up = true
			pad.Up = true
		}
		if ly > stickDeadzone {
			st.Down = true
			pad.Down = true
		}

		if idx < len(st.Pads) {
			st.Pads[idx] = pad
		}
	}

	// Merge keyboard controls into Player 1 (for macOS local testing) with pure 12-button fidelity.
	st.Pads[0].Left = st.Pads[0].Left || st.Left
	st.Pads[0].Right = st.Pads[0].Right || st.Right
	st.Pads[0].Up = st.Pads[0].Up || st.Up
	st.Pads[0].Down = st.Pads[0].Down || st.Down
	st.Pads[0].A = st.Pads[0].A || st.A
	st.Pads[0].B = st.Pads[0].B || st.B
	st.Pads[0].X = st.Pads[0].X || st.X
	st.Pads[0].Y = st.Pads[0].Y || st.Y
	st.Pads[0].L = st.Pads[0].L || st.L1 || st.L2
	st.Pads[0].R = st.Pads[0].R || st.R1 || st.R2
	st.Pads[0].Start = st.Pads[0].Start || st.Start
	st.Pads[0].Select = st.Pads[0].Select || st.Select
	if absFloat32(st.LeftX) > absFloat32(st.Pads[0].LeftX) {
		st.Pads[0].LeftX = st.LeftX
	}
	if absFloat32(st.LeftY) > absFloat32(st.Pads[0].LeftY) {
		st.Pads[0].LeftY = st.LeftY
	}
	if absFloat32(st.RightX) > absFloat32(st.Pads[0].RightX) {
		st.Pads[0].RightX = st.RightX
	}
	if absFloat32(st.RightY) > absFloat32(st.Pads[0].RightY) {
		st.Pads[0].RightY = st.RightY
	}

	return st
}

// Delay sleeps for ms milliseconds via SDL_Delay.
func Delay(ms uint32) {
	C.SDL_Delay(C.Uint32(ms))
}

// Close tears down all SDL2 resources cleanly.
func (h *Host) Close() {
	for id, ctrl := range h.controllers {
		C.SDL_GameControllerClose(ctrl)
		delete(h.controllers, id)
	}
	if h.audioDev != 0 {
		C.SDL_CloseAudioDevice(h.audioDev)
		h.audioDev = 0
	}
	if h.texture != nil {
		C.SDL_DestroyTexture(h.texture)
		h.texture = nil
	}
	if h.renderer != nil {
		C.SDL_DestroyRenderer(h.renderer)
		h.renderer = nil
	}
	if h.window != nil {
		C.SDL_DestroyWindow(h.window)
		h.window = nil
	}
	C.SDL_Quit()
}

func (h *Host) openAttachedControllers() {
	n := int(C.SDL_NumJoysticks())
	for i := range n {
		h.openControllerAtIndex(i)
	}
}

func (h *Host) openControllerAtIndex(idx int) {
	if C.SDL_IsGameController(C.int(idx)) == C.SDL_FALSE {
		return
	}
	ctrl := C.SDL_GameControllerOpen(C.int(idx))
	if ctrl == nil {
		return
	}
	joy := C.SDL_GameControllerGetJoystick(ctrl)
	if joy == nil {
		C.SDL_GameControllerClose(ctrl)
		return
	}
	id := C.SDL_JoystickInstanceID(joy)
	if _, exists := h.controllers[id]; exists {
		C.SDL_GameControllerClose(ctrl)
		return
	}
	h.controllers[id] = ctrl
}

func setHint(name, val string) {
	cName := C.CString(name)
	cVal := C.CString(val)
	defer C.free(unsafe.Pointer(cName))
	defer C.free(unsafe.Pointer(cVal))
	C.SDL_SetHint(cName, cVal)
}

func addMapping(mapping string) {
	cMap := C.CString(mapping)
	defer C.free(unsafe.Pointer(cMap))
	C.SDL_GameControllerAddMapping(cMap)
}

func loadMappingsFile(path string) {
	cPath := C.CString(path)
	cMode := C.CString("rb")
	defer C.free(unsafe.Pointer(cPath))
	defer C.free(unsafe.Pointer(cMode))
	rw := C.SDL_RWFromFile(cPath, cMode)
	if rw != nil {
		C.SDL_GameControllerAddMappingsFromRW(rw, 1)
	}
}

func sdlError() error {
	return errors.New(C.GoString(C.SDL_GetError()))
}

func normalizeAxis(v C.Sint16) float32 {
	if v == 0 {
		return 0
	}
	f := float32(v) / 32767.0
	if f < -1.0 {
		return -1.0
	}
	if f > 1.0 {
		return 1.0
	}
	return f
}

func absFloat32(v float32) float32 {
	if v < 0 {
		return -v
	}
	return v
}
