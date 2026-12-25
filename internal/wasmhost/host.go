// Package wasmhost runs sandboxed wasm-canvas-v1 cartridges (e.g. compiled from Roc)
// inside pure-Go wazero with zero Node.js, zero OS/FS/network imports, and hard memory caps.
package wasmhost

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"math"
	"math/rand/v2"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/tetratelabs/wazero"
	"github.com/tetratelabs/wazero/api"
	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

const (
	// DefaultMaxMemoryPages caps guest linear memory at 32 MiB (512 * 64 KiB pages).
	DefaultMaxMemoryPages uint32 = 512
	// DefaultStepTimeout bounds any single frame step so an infinite loop cannot hang the console.
	DefaultStepTimeout = 500 * time.Millisecond
	// MaxSaveStateBytes caps per-cartridge persistent save payloads at 64 KiB.
	MaxSaveStateBytes = 64 * 1024
	// DefaultSaveFlushInterval throttles SD card writes during continuous gameplay.
	DefaultSaveFlushInterval = 2 * time.Second
)

// Config controls wasm-canvas-v1 sandbox limits and initial flags.
type Config struct {
	Seed           uint32
	Theme          string // "purple" | "ruby" | "teal" | "stealth" | "forest"
	EpochMs        int64  // Unix epoch milliseconds passed to gb.epoch_ms() (0 = time.Now())
	SaveDir        string // Optional persistent save directory (<SaveDir>/state.txt)
	InitialState   string // Optional initial save payload (overrides SaveDir load when non-empty)
	MaxMemoryPages uint32
	StepTimeout    time.Duration
}

// ThemeID maps a GAYMBOIII colorway slug to the numeric theme ID passed to gb_init.
func ThemeID(theme string) uint32 {
	switch strings.ToLower(strings.TrimSpace(theme)) {
	case "ruby":
		return 1
	case "teal":
		return 2
	case "stealth":
		return 3
	case "forest":
		return 4
	default:
		return 0 // purple
	}
}

// Host executes a single sandboxed wasm-canvas-v1 cartridge inside wazero.
// Its public surface matches elmhost.Host so rg-runtime can drive both transparently.
type Host struct {
	rt          wazero.Runtime
	mod         api.Module
	fnStep      api.Function
	fnAlloc     api.Function
	fnDealloc   api.Function
	stepTimeout time.Duration
	stepArity   int
	epochMs     int64

	sheet      elmhost.SpriteSheet
	hasSheet   bool
	audioBanks [][]byte
	music      string
	frame      elmhost.Frame
	lastPads   [4]elmhost.PadState
	lastErr    error

	savePath   string
	savedState []byte
	saveDirty  bool
	lastFlush  time.Time
}

// NewFromFile loads and boots a compiled .wasm cartridge inside a strict wazero sandbox.
func NewFromFile(path string, cfg Config) (*Host, error) {
	wasmBytes, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read wasm cartridge %s: %w", path, err)
	}
	return New(wasmBytes, cfg)
}

// New instantiates raw .wasm bytes inside a strict zero-OS-capability wazero sandbox.
func New(wasmBytes []byte, cfg Config) (*Host, error) {
	maxPages := cfg.MaxMemoryPages
	if maxPages == 0 {
		maxPages = DefaultMaxMemoryPages
	}
	timeout := cfg.StepTimeout
	if timeout <= 0 {
		timeout = DefaultStepTimeout
	}

	ctx := context.Background()
	rtCfg := wazero.NewRuntimeConfig().
		WithMemoryLimitPages(maxPages).
		WithCloseOnContextDone(true)

	rt := wazero.NewRuntimeWithConfig(ctx, rtCfg)

	epochMs := cfg.EpochMs
	if epochMs == 0 {
		epochMs = time.Now().UnixMilli()
	}

	var savePath string
	var initialSave []byte
	if dir := strings.TrimSpace(cfg.SaveDir); dir != "" {
		savePath = filepath.Join(dir, "state.txt")
	}
	if cfg.InitialState != "" {
		raw := []byte(cfg.InitialState)
		if len(raw) > MaxSaveStateBytes {
			raw = raw[:MaxSaveStateBytes]
		}
		initialSave = append([]byte(nil), raw...)
	} else if savePath != "" {
		if raw, err := os.ReadFile(savePath); err == nil && len(raw) > 0 {
			if len(raw) > MaxSaveStateBytes {
				raw = raw[:MaxSaveStateBytes]
			}
			initialSave = raw
		}
	}

	h := &Host{
		rt:          rt,
		stepTimeout: timeout,
		epochMs:     epochMs,
		music:       "none",
		savePath:    savePath,
		savedState:  initialSave,
		frame: elmhost.Frame{
			Draws: make([]elmhost.DrawCmd, 0, 256),
			SFX:   make([]string, 0, 16),
		},
	}

	// Register ONLY the minimal "gb" canvas/audio host module — zero WASI, zero FS, zero net, zero exec!
	if err := h.registerHostModule(ctx); err != nil {
		_ = rt.Close(ctx)
		return nil, err
	}

	compiled, err := rt.CompileModule(ctx, wasmBytes)
	if err != nil {
		_ = rt.Close(ctx)
		return nil, fmt.Errorf("compile wasm cartridge: %w", err)
	}

	initCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()

	mod, err := rt.InstantiateModule(initCtx, compiled, wazero.NewModuleConfig().WithName("cartridge"))
	if err != nil {
		_ = rt.Close(ctx)
		return nil, fmt.Errorf("instantiate wasm cartridge (must only import \"gb\"): %w", err)
	}

	fnInit := mod.ExportedFunction("gb_init")
	fnStep := mod.ExportedFunction("gb_step")
	if fnInit == nil || fnStep == nil {
		_ = rt.Close(ctx)
		return nil, fmt.Errorf("wasm cartridge missing required gb_init / gb_step exports")
	}

	h.mod = mod
	h.fnStep = fnStep
	h.stepArity = len(fnStep.Definition().ParamTypes())
	h.fnAlloc = mod.ExportedFunction("gb_alloc_count")
	h.fnDealloc = mod.ExportedFunction("gb_dealloc_count")

	seed := cfg.Seed
	if seed == 0 {
		seed = 1 + rand.Uint32N(2147483646) //nolint:gosec // non-cryptographic game RNG seed
	}
	themeID := ThemeID(cfg.Theme)

	var initArgs []uint64
	if len(fnInit.Definition().ParamTypes()) >= 2 {
		initArgs = []uint64{uint64(seed), uint64(themeID)}
	} else {
		initArgs = []uint64{uint64(seed)}
	}

	if _, err := fnInit.Call(initCtx, initArgs...); err != nil {
		_ = rt.Close(ctx)
		if h.lastErr != nil {
			return nil, fmt.Errorf("gb_init failed: %w (%w)", err, h.lastErr)
		}
		return nil, fmt.Errorf("gb_init failed: %w", err)
	}
	return h, nil
}

func (h *Host) registerHostModule(ctx context.Context) error {
	_, err := h.rt.NewHostModuleBuilder("gb").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, x, y, w, ht float32, rgba uint32) {
			h.frame.Draws = append(h.frame.Draws, elmhost.DrawCmd{
				Kind:  elmhost.CmdRect,
				X:     float64(x),
				Y:     float64(y),
				W:     float64(w),
				H:     float64(ht),
				Color: rgbaToHex(rgba),
			})
		}).
		Export("draw_rect").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, x, y, r float32, rgba uint32, filled int32) {
			h.frame.Draws = append(h.frame.Draws, elmhost.DrawCmd{
				Kind:   elmhost.CmdCircle,
				X:      float64(x),
				Y:      float64(y),
				W:      float64(r),
				Color:  rgbaToHex(rgba),
				Filled: filled != 0,
			})
		}).
		Export("draw_circle").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, x1, y1, x2, y2, thickness float32, rgba uint32) {
			h.frame.Draws = append(h.frame.Draws, elmhost.DrawCmd{
				Kind:  elmhost.CmdLine,
				X:     float64(x1),
				Y:     float64(y1),
				W:     float64(x2),
				H:     float64(y2),
				Scale: float64(thickness),
				Color: rgbaToHex(rgba),
			})
		}).
		Export("draw_line").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32, x, y float32, rgba uint32, align, scale int32) {
			str := readGuestString(m, ptr, length)
			h.frame.Draws = append(h.frame.Draws, elmhost.DrawCmd{
				Kind:   elmhost.CmdText,
				Str:    str,
				X:      float64(x),
				Y:      float64(y),
				Color:  rgbaToHex(rgba),
				Anchor: int(align),
				Scale:  float64(scale),
			})
		}).
		Export("draw_text").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32, x, y float32, anchor, flip, flash int32, scale float32) {
			id := readGuestString(m, ptr, length)
			h.frame.Draws = append(h.frame.Draws, elmhost.DrawCmd{
				Kind:   elmhost.CmdSprite,
				Str:    id,
				X:      float64(x),
				Y:      float64(y),
				Anchor: int(anchor),
				Flip:   flip != 0,
				Flash:  flash != 0,
				Scale:  float64(scale),
			})
		}).
		Export("draw_sprite").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, a float32) {
			h.frame.Draws = append(h.frame.Draws, elmhost.DrawCmd{
				Kind: elmhost.CmdAlpha,
				W:    float64(a),
			})
		}).
		Export("set_alpha").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			h.frame.SFX = append(h.frame.SFX, readGuestString(m, ptr, length))
		}).
		Export("play_sfx").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			track := readGuestString(m, ptr, length)
			if track != "" {
				h.music = track
			}
		}).
		Export("set_music").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			raw := readGuestBytes(m, ptr, length)
			h.decodeSpriteSheetJSON(raw)
		}).
		Export("register_sprites_json").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			raw := readGuestBytes(m, ptr, length)
			h.decodeSpriteSheetPB(raw)
		}).
		Export("register_sprites_pb").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			raw := readGuestBytes(m, ptr, length)
			if len(raw) > 0 && json.Valid(raw) {
				cp := make([]byte, len(raw))
				copy(cp, raw)
				h.audioBanks = append(h.audioBanks, cp)
			}
		}).
		Export("register_audio_json").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			raw := readGuestBytes(m, ptr, length)
			if len(raw) > 0 {
				cp := make([]byte, len(raw))
				copy(cp, raw)
				h.audioBanks = append(h.audioBanks, cp)
			}
		}).
		Export("register_audio_pb").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context) int64 {
			return h.epochMs
		}).
		Export("epoch_ms").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, dstPtr, maxLen uint32) uint32 {
			n := len(h.savedState)
			if n == 0 {
				return 0
			}
			if dstPtr == 0 && maxLen == 0 {
				return uint32(n)
			}
			if m == nil || m.Memory() == nil || maxLen == 0 {
				return 0
			}
			if n > int(maxLen) {
				n = int(maxLen)
			}
			if !m.Memory().Write(dstPtr, h.savedState[:n]) {
				return 0
			}
			return uint32(n)
		}).
		Export("load_state").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			if length == 0 || length > MaxSaveStateBytes {
				return
			}
			raw := readGuestBytes(m, ptr, length)
			if len(raw) == 0 || bytes.Equal(raw, h.savedState) {
				return
			}
			h.savedState = append(h.savedState[:0], raw...)
			h.saveDirty = true
		}).
		Export("save_state").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, m api.Module, ptr, length uint32) {
			h.lastErr = fmt.Errorf("cartridge panic: %s", readGuestString(m, ptr, length))
		}).
		Export("panic").
		NewFunctionBuilder().
		WithFunc(func(_ context.Context, _ api.Module, _, _ uint32) {
			// Debug output ignored in release sandbox.
		}).
		Export("dbg").
		Instantiate(ctx)
	return err
}

func readGuestBytes(m api.Module, ptr, length uint32) []byte {
	if length == 0 || m == nil || m.Memory() == nil {
		return nil
	}
	b, ok := m.Memory().Read(ptr, length)
	if !ok {
		return nil
	}
	return b
}

func readGuestString(m api.Module, ptr, length uint32) string {
	b := readGuestBytes(m, ptr, length)
	if len(b) == 0 {
		return ""
	}
	return string(b)
}

func rgbaToHex(rgba uint32) string {
	r := (rgba >> 24) & 0xff
	g := (rgba >> 16) & 0xff
	b := (rgba >> 8) & 0xff
	const hex = "0123456789abcdef"
	var buf [7]byte
	buf[0] = '#'
	buf[1] = hex[r>>4]
	buf[2] = hex[r&0xf]
	buf[3] = hex[g>>4]
	buf[4] = hex[g&0xf]
	buf[5] = hex[b>>4]
	buf[6] = hex[b&0xf]
	return string(buf[:])
}

func (h *Host) decodeSpriteSheetJSON(raw []byte) {
	if len(raw) == 0 {
		return
	}
	var parsed struct {
		Palette map[string]string `json:"palette"`
		Sprites []struct {
			ID   string            `json:"id"`
			Rows []string          `json:"rows"`
			Pal  map[string]string `json:"pal"`
		} `json:"sprites"`
	}
	if err := json.Unmarshal(raw, &parsed); err != nil {
		h.lastErr = fmt.Errorf("decode sprite sheet json: %w", err)
		return
	}
	toBytePal := func(in map[string]string) map[byte]string {
		out := make(map[byte]string, len(in))
		for k, v := range in {
			if len(k) == 1 {
				out[k[0]] = v
			}
		}
		return out
	}
	sheet := elmhost.SpriteSheet{
		Palette: toBytePal(parsed.Palette),
		Sprites: make([]elmhost.SpriteDef, 0, len(parsed.Sprites)),
	}
	for _, s := range parsed.Sprites {
		sheet.Sprites = append(sheet.Sprites, elmhost.SpriteDef{
			ID:   s.ID,
			Rows: s.Rows,
			Pal:  toBytePal(s.Pal),
		})
	}
	h.sheet = sheet
	h.hasSheet = true
}

func (h *Host) decodeSpriteSheetPB(raw []byte) {
	if len(raw) == 0 {
		return
	}
	var pb settingspb.SpriteSheet
	if err := proto.Unmarshal(raw, &pb); err != nil {
		h.lastErr = fmt.Errorf("decode sprite sheet protobuf: %w", err)
		return
	}
	toBytePal := func(swatches []*settingspb.ColorSwatch) map[byte]string {
		out := make(map[byte]string, len(swatches))
		for _, sw := range swatches {
			k := sw.GetKey()
			if len(k) == 1 {
				out[k[0]] = sw.GetHex()
			}
		}
		return out
	}
	sheet := elmhost.SpriteSheet{
		Palette: toBytePal(pb.GetPalette()),
		Sprites: make([]elmhost.SpriteDef, 0, len(pb.GetSprites())),
	}
	for _, s := range pb.GetSprites() {
		sheet.Sprites = append(sheet.Sprites, elmhost.SpriteDef{
			ID:   s.GetId(),
			Rows: append([]string(nil), s.GetRows()...),
			Pal:  toBytePal(s.GetPal()),
		})
	}
	h.sheet = sheet
	h.hasSheet = true
}

// SavedState returns the latest persisted save payload held by the host.
func (h *Host) SavedState() string {
	return string(h.savedState)
}

// FlushSave atomically writes any pending save state to <SaveDir>/state.txt.
func (h *Host) FlushSave() error {
	if !h.saveDirty || h.savePath == "" {
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(h.savePath), 0o755); err != nil {
		return fmt.Errorf("create save dir: %w", err)
	}
	tmpPath := h.savePath + ".tmp"
	f, err := os.OpenFile(tmpPath, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600)
	if err != nil {
		return fmt.Errorf("open temp save file: %w", err)
	}
	if _, err := f.Write(h.savedState); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return fmt.Errorf("write temp save file: %w", err)
	}
	if err := f.Sync(); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return fmt.Errorf("sync temp save file: %w", err)
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return fmt.Errorf("close temp save file: %w", err)
	}
	if err := os.Rename(tmpPath, h.savePath); err != nil {
		_ = os.Remove(tmpPath)
		return fmt.Errorf("rename save file: %w", err)
	}
	h.saveDirty = false
	h.lastFlush = time.Now()
	return nil
}

// Close flushes any pending save state, tears down the wazero sandbox, and frees guest memory.
func (h *Host) Close() {
	_ = h.FlushSave()
	if h.rt != nil {
		_ = h.rt.Close(context.Background())
		h.rt = nil
	}
}

// SpriteSheet returns the startup sprite sheet registered by the cartridge.
func (h *Host) SpriteSheet() (elmhost.SpriteSheet, bool) {
	return h.sheet, h.hasSheet
}

// DrainAudioBanks returns and clears any custom chiptune audio banks emitted by the cartridge.
func (h *Host) DrainAudioBanks() [][]byte {
	if len(h.audioBanks) == 0 {
		return nil
	}
	out := make([][]byte, len(h.audioBanks))
	copy(out, h.audioBanks)
	h.audioBanks = h.audioBanks[:0]
	return out
}

// MusicTrack returns the current chiptune track name requested by the cartridge.
func (h *Host) MusicTrack() string {
	return h.music
}

// SendGamepads updates the player pad state delivered on the next Step.
func (h *Host) SendGamepads(pads [4]elmhost.PadState) error {
	h.lastPads = pads
	return nil
}

// Step advances the WASM cartridge by dtMs milliseconds inside the sandbox.
func (h *Host) Step(dtMs float64) (elmhost.Frame, error) {
	h.frame.Draws = h.frame.Draws[:0]
	h.frame.SFX = h.frame.SFX[:0]
	h.lastErr = nil

	p0 := h.lastPads[0]
	mask := padMask(p0)
	lx := int32(math.Round(p0.LeftX * 1000))
	ly := int32(math.Round(p0.LeftY * 1000))
	rx := int32(math.Round(p0.RightX * 1000))
	ry := int32(math.Round(p0.RightY * 1000))

	ctx, cancel := context.WithTimeout(context.Background(), h.stepTimeout)
	defer cancel()

	args := []uint64{
		uint64(math.Float32bits(float32(dtMs))),
		uint64(mask),
		uint64(uint32(lx)),
		uint64(uint32(ly)),
	}
	if h.stepArity >= 6 {
		args = append(args, uint64(uint32(rx)), uint64(uint32(ry)))
	}

	if _, err := h.fnStep.Call(ctx, args...); err != nil {
		if h.lastErr != nil {
			return elmhost.Frame{}, fmt.Errorf("gb_step failed: %w (%w)", err, h.lastErr)
		}
		return elmhost.Frame{}, fmt.Errorf("gb_step failed: %w", err)
	}
	if h.saveDirty && h.savePath != "" && (h.lastFlush.IsZero() || time.Since(h.lastFlush) >= DefaultSaveFlushInterval) {
		_ = h.FlushSave()
	}
	return h.frame, nil
}

// AllocStats returns (allocCount, deallocCount, memoryBytes) for leak & memory inspection.
func (h *Host) AllocStats() (uint32, uint32, uint32) {
	ctx := context.Background()
	var allocs, deallocs, memBytes uint32
	if h.fnAlloc != nil {
		if res, err := h.fnAlloc.Call(ctx); err == nil && len(res) > 0 {
			allocs = uint32(res[0])
		}
	}
	if h.fnDealloc != nil {
		if res, err := h.fnDealloc.Call(ctx); err == nil && len(res) > 0 {
			deallocs = uint32(res[0])
		}
	}
	if h.mod != nil && h.mod.Memory() != nil {
		memBytes = h.mod.Memory().Size()
	}
	return allocs, deallocs, memBytes
}

func padMask(p elmhost.PadState) uint32 {
	var m uint32
	if p.Left {
		m |= 1
	}
	if p.Right {
		m |= 2
	}
	if p.Up {
		m |= 4
	}
	if p.Down {
		m |= 8
	}
	if p.Start {
		m |= 16
	}
	if p.A {
		m |= 32
	}
	if p.B {
		m |= 64
	}
	if p.X {
		m |= 128
	}
	if p.Y {
		m |= 256
	}
	if p.L {
		m |= 512
	}
	if p.R {
		m |= 1024
	}
	if p.Select {
		m |= 2048
	}
	return m
}
