package elmhost

import (
	"encoding/json"
	"fmt"
	"math/rand/v2"
	"os"

	"github.com/buke/quickjs-go"
)

// Config controls Elm runtime initialization flags.
type Config struct {
	Debug      bool
	TitleBoss  int            // 1..11; 0 picks randomly
	Seed       int            // optional >0 seed flag for elm-canvas-v1 games
	ExtraFlags map[string]any // optional extra JSON flags merged into init flags
}

// ParseFlagsJSON parses a JSON object string into ExtraFlags.
func ParseFlagsJSON(raw string) (map[string]any, error) {
	if raw == "" {
		return nil, nil
	}
	var out map[string]any
	if err := json.Unmarshal([]byte(raw), &out); err != nil {
		return nil, fmt.Errorf("parse --flags-json: %w", err)
	}
	if out == nil {
		return nil, fmt.Errorf("parse --flags-json: expected a JSON object")
	}
	return out, nil
}

// BuildFlags constructs the init flags object passed to Elm.Main.init.
// It always includes debug and titleBoss so Mount Diablo's decoder remains intact.
func BuildFlags(cfg Config) map[string]any {
	titleBoss := cfg.TitleBoss
	if titleBoss < 1 || titleBoss > 11 {
		titleBoss = 1 + rand.IntN(11)
	}
	flags := map[string]any{
		"debug":     cfg.Debug,
		"titleBoss": titleBoss,
	}
	if cfg.Seed > 0 {
		flags["seed"] = cfg.Seed
	}
	for k, v := range cfg.ExtraFlags {
		flags[k] = v
	}
	return flags
}

// Host embeds a compiled Elm Browser.element bundle (e.g. Mount Diablo elm.js)
// inside QuickJS with a minimal browser/rAF/port shim.
type Host struct {
	rt         *quickjs.Runtime
	ctx        *quickjs.Context
	stepFn     *quickjs.Value
	sendPadsFn *quickjs.Value
	keyEventFn *quickjs.Value

	sheet      SpriteSheet
	hasSheet   bool
	audioBanks [][]byte
	music      string
	frame      Frame
	hasFrame   bool
	lastPads   [4]PadState
	padsSent   bool
	frameCount uint64
	lastErr    error
}

const browserShimJS = `
(function(global) {
  var nowMs = 0;
  var nextRafId = 1;
  var rafQueue = [];
  var listeners = {};

  function addListener(type, fn) {
    if (!listeners[type]) listeners[type] = [];
    listeners[type].push(fn);
  }
  function removeListener(type, fn) {
    var list = listeners[type];
    if (!list) return;
    for (var i = list.length - 1; i >= 0; i--) {
      if (list[i] === fn) list.splice(i, 1);
    }
  }
  function makeNode(tag) {
    return {
      nodeType: 1,
      tagName: tag || 'DIV',
      attributes: [],
      childNodes: [],
      style: {},
      parentNode: null,
      appendChild: function(c) { c.parentNode = this; this.childNodes.push(c); return c; },
      removeChild: function(c) {
        var i = this.childNodes.indexOf(c);
        if (i >= 0) this.childNodes.splice(i, 1);
        c.parentNode = null;
        return c;
      },
      replaceChild: function(n, o) {
        var i = this.childNodes.indexOf(o);
        n.parentNode = this;
        if (i >= 0) this.childNodes[i] = n;
        else this.childNodes.push(n);
        return o;
      },
      insertBefore: function(n, ref) {
        n.parentNode = this;
        var i = this.childNodes.indexOf(ref);
        if (i >= 0) this.childNodes.splice(i, 0, n);
        else this.childNodes.push(n);
        return n;
      },
      setAttribute: function() {},
      removeAttribute: function() {},
      addEventListener: addListener,
      removeEventListener: removeListener
    };
  }

  var doc = {
    hidden: false,
    visibilityState: 'visible',
    body: makeNode('BODY'),
    documentElement: makeNode('HTML'),
    createTextNode: function(text) { return { nodeType: 3, data: String(text), replaceData: function(o, l, s) { this.data = s; } }; },
    createElement: makeNode,
    createElementNS: function(_ns, tag) { return makeNode(tag); },
    createDocumentFragment: function() { return makeNode('#fragment'); },
    addEventListener: addListener,
    removeEventListener: removeListener
  };

  global.window = global;
  global.self = global;
  global.document = doc;
  global.navigator = { userAgent: 'rg35xx-pro' };
  global.location = { href: 'http://localhost/', search: '', pathname: '/', hash: '' };
  global.console = global.console || { log: function() {}, warn: function() {}, error: function() {} };
  global.performance = { now: function() { return nowMs; } };
  global.Date.now = function() { return Math.floor(nowMs); };

  global.addEventListener = addListener;
  global.removeEventListener = removeListener;

  global.requestAnimationFrame = function(cb) {
    var id = nextRafId++;
    rafQueue.push({ id: id, cb: cb });
    return id;
  };
  global.cancelAnimationFrame = function(id) {
    for (var i = rafQueue.length - 1; i >= 0; i--) {
      if (rafQueue[i].id === id) rafQueue.splice(i, 1);
    }
  };
  global.setTimeout = function(cb) {
    return global.requestAnimationFrame(cb);
  };
  global.clearTimeout = global.cancelAnimationFrame;

  global.__rgStep = function(dtMs) {
    nowMs += dtMs;
    var batch = rafQueue;
    rafQueue = [];
    for (var i = 0; i < batch.length; i++) {
      batch[i].cb(nowMs);
    }
  };

  global.__rgDispatchKey = function(type, code, repeat) {
    var list = listeners[type];
    if (!list) return;
    var ev = { type: type, code: code, key: code, repeat: !!repeat, preventDefault: function() {} };
    for (var i = 0; i < list.length; i++) {
      list[i](ev);
    }
  };

  global.__rgBoot = function(flagsJSON) {
    if (!global.Elm || !global.Elm.Main || !global.Elm.Main.init) {
      throw new Error('Elm.Main.init not found');
    }
    var parent = makeNode('DIV');
    var mount = makeNode('DIV');
    parent.appendChild(mount);

    var flags = JSON.parse(flagsJSON);
    var app = global.Elm.Main.init({
      node: mount,
      flags: flags
    });
    if (app.ports && app.ports.sprites) {
      app.ports.sprites.subscribe(function(sheet) {
        global.__rgOnSprites(JSON.stringify(sheet));
      });
    }
    if (app.ports && app.ports.audio) {
      app.ports.audio.subscribe(function(bank) {
        global.__rgOnAudio(JSON.stringify(bank));
      });
    }
    if (app.ports && app.ports.frame) {
      app.ports.frame.subscribe(function(f) {
        global.__rgOnFrame(JSON.stringify(f));
      });
    }
    if (app.ports && app.ports.music) {
      app.ports.music.subscribe(function(t) {
        global.__rgOnMusic(String(t));
      });
    }
    global.__rgSendPads = function(padsJSON) {
      if (!app.ports || !app.ports.gamepads) return;
      app.ports.gamepads.send(JSON.parse(padsJSON));
    };
  };
})(globalThis);
`

// NewFromFile loads a compiled Elm JS file (e.g. .build/games/mount-diablo/elm.js)
// and boots Elm.Main in QuickJS.
func NewFromFile(path string, cfg Config) (*Host, error) {
	src, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read Elm bundle %s: %w", path, err)
	}
	return New(src, cfg)
}

// New compiles and boots an Elm JS bundle in an isolated QuickJS runtime.
func New(elmJS []byte, cfg Config) (*Host, error) {
	rt := quickjs.NewRuntime(
		quickjs.WithMemoryLimit(128*1024*1024), // 128 MB cap well inside RG35XX Pro's 1 GB RAM
		quickjs.WithMaxStackSize(0),            // Safe across Go goroutine OS-thread migration
	)
	ctx := rt.NewContext()

	h := &Host{
		rt:    rt,
		ctx:   ctx,
		music: "none",
		frame: Frame{
			Draws: make([]DrawCmd, 0, 512),
			SFX:   make([]string, 0, 16),
		},
	}

	cleanup := true
	defer func() {
		if cleanup {
			h.Close()
		}
	}()

	if err := evalCheck(ctx, browserShimJS, "init browser shim"); err != nil {
		return nil, err
	}

	// Register Go port receivers on globalThis.
	globals := ctx.Globals()
	globals.Set("__rgOnSprites", ctx.Function(func(_ *quickjs.Context, _ *quickjs.Value, args []*quickjs.Value) *quickjs.Value {
		if len(args) > 0 {
			if err := h.decodeSpriteSheetJSON(args[0].String()); err != nil {
				h.lastErr = err
			}
		}
		return ctx.Undefined()
	}))
	globals.Set("__rgOnFrame", ctx.Function(func(_ *quickjs.Context, _ *quickjs.Value, args []*quickjs.Value) *quickjs.Value {
		if len(args) > 0 {
			if err := h.decodeFrameJSON(args[0].String()); err != nil {
				h.lastErr = err
			}
		}
		return ctx.Undefined()
	}))
	globals.Set("__rgOnAudio", ctx.Function(func(_ *quickjs.Context, _ *quickjs.Value, args []*quickjs.Value) *quickjs.Value {
		if len(args) > 0 {
			raw := []byte(args[0].String())
			if !json.Valid(raw) {
				h.lastErr = fmt.Errorf("decode audio port: invalid JSON")
			} else {
				h.audioBanks = append(h.audioBanks, raw)
			}
		}
		return ctx.Undefined()
	}))
	globals.Set("__rgOnMusic", ctx.Function(func(_ *quickjs.Context, _ *quickjs.Value, args []*quickjs.Value) *quickjs.Value {
		if len(args) > 0 {
			h.music = args[0].String()
		}
		return ctx.Undefined()
	}))

	if err := evalCheck(ctx, string(elmJS), "evaluate Elm bundle"); err != nil {
		return nil, err
	}

	flagsBytes, err := json.Marshal(BuildFlags(cfg))
	if err != nil {
		return nil, fmt.Errorf("marshal Elm flags: %w", err)
	}

	bootFn := globals.Get("__rgBoot")
	defer bootFn.Free()
	if !bootFn.IsFunction() {
		return nil, fmt.Errorf("missing __rgBoot helper")
	}

	argFlags := ctx.String(string(flagsBytes))
	bootRes := ctx.Invoke(bootFn, globals, argFlags)
	argFlags.Free()
	if bootRes.IsException() {
		err := ctx.Exception()
		bootRes.Free()
		return nil, fmt.Errorf("Elm.Main.init failed: %w", err)
	}
	bootRes.Free()

	h.stepFn = globals.Get("__rgStep")
	h.sendPadsFn = globals.Get("__rgSendPads")
	h.keyEventFn = globals.Get("__rgDispatchKey")
	if !h.stepFn.IsFunction() || !h.sendPadsFn.IsFunction() || !h.keyEventFn.IsFunction() {
		return nil, fmt.Errorf("missing QuickJS runtime helper functions")
	}

	// Flush initial Elm animation frame / startup sprites port.
	if _, err := h.Step(0); err != nil {
		return nil, fmt.Errorf("initial Elm tick failed: %w", err)
	}
	if h.lastErr != nil {
		return nil, h.lastErr
	}

	cleanup = false
	return h, nil
}

// Close frees the QuickJS context and runtime cleanly.
func (h *Host) Close() {
	if h.stepFn != nil {
		h.stepFn.Free()
		h.stepFn = nil
	}
	if h.sendPadsFn != nil {
		h.sendPadsFn.Free()
		h.sendPadsFn = nil
	}
	if h.keyEventFn != nil {
		h.keyEventFn.Free()
		h.keyEventFn = nil
	}
	if h.ctx != nil {
		h.ctx.Close()
		h.ctx = nil
	}
	if h.rt != nil {
		h.rt.Close()
		h.rt = nil
	}
}

// SpriteSheet returns the startup sprite definitions emitted on Ports.sprites.
func (h *Host) SpriteSheet() (SpriteSheet, bool) {
	return h.sheet, h.hasSheet
}

// DrainAudioBanks returns and clears any audio bank JSON payloads emitted on Ports.audio.
func (h *Host) DrainAudioBanks() [][]byte {
	if len(h.audioBanks) == 0 {
		return nil
	}
	out := make([][]byte, len(h.audioBanks))
	copy(out, h.audioBanks)
	h.audioBanks = h.audioBanks[:0]
	return out
}

// MusicTrack returns the current background music track name (e.g. "title", "climb", "cruise", "none").
func (h *Host) MusicTrack() string {
	return h.music
}

// SendGamepads sends 4-player gamepad state into Ports.gamepads when changed.
func (h *Host) SendGamepads(pads [4]PadState) error {
	if h.padsSent && pads == h.lastPads {
		return nil
	}
	payload, err := json.Marshal(pads)
	if err != nil {
		return fmt.Errorf("marshal gamepads: %w", err)
	}

	arg := h.ctx.String(string(payload))
	res := h.ctx.Invoke(h.sendPadsFn, h.ctx.Globals(), arg)
	arg.Free()
	if res.IsException() {
		err := h.ctx.Exception()
		res.Free()
		return fmt.Errorf("send gamepads: %w", err)
	}
	res.Free()
	h.lastPads = pads
	h.padsSent = true
	return nil
}

// DispatchKey dispatches a synthetic DOM keydown or keyup event ("KeyW", "Enter", etc.).
func (h *Host) DispatchKey(down bool, code string, repeat bool) error {
	evType := "keyup"
	if down {
		evType = "keydown"
	}
	a0 := h.ctx.String(evType)
	a1 := h.ctx.String(code)
	a2 := h.ctx.Bool(repeat)
	res := h.ctx.Invoke(h.keyEventFn, h.ctx.Globals(), a0, a1, a2)
	a0.Free()
	a1.Free()
	a2.Free()
	if res.IsException() {
		err := h.ctx.Exception()
		res.Free()
		return fmt.Errorf("dispatch key %s: %w", code, err)
	}
	res.Free()
	return nil
}

// Step advances Elm by dtMs milliseconds and returns the emitted frame.
func (h *Host) Step(dtMs float64) (Frame, error) {
	h.hasFrame = false
	h.lastErr = nil
	h.frame.SFX = h.frame.SFX[:0]

	arg := h.ctx.Float64(dtMs)
	res := h.ctx.Invoke(h.stepFn, h.ctx.Globals(), arg)
	arg.Free()
	if res.IsException() {
		err := h.ctx.Exception()
		res.Free()
		return Frame{}, fmt.Errorf("elm step %d failed: %w", h.frameCount, err)
	}
	res.Free()
	if h.lastErr != nil {
		return Frame{}, h.lastErr
	}
	h.frameCount++
	return h.frame, nil
}

func evalCheck(ctx *quickjs.Context, code, label string) error {
	v := ctx.Eval(code)
	if v.IsException() {
		err := ctx.Exception()
		v.Free()
		return fmt.Errorf("%s: %w", label, err)
	}
	v.Free()
	return nil
}

type rawSpriteSheet struct {
	Palette map[string]string `json:"palette"`
	Sprites []struct {
		ID   string            `json:"id"`
		Rows []string          `json:"rows"`
		Pal  map[string]string `json:"pal"`
	} `json:"sprites"`
}

func (h *Host) decodeSpriteSheetJSON(raw string) error {
	var parsed rawSpriteSheet
	if err := json.Unmarshal([]byte(raw), &parsed); err != nil {
		return fmt.Errorf("decode sprites port: %w", err)
	}

	sheet := SpriteSheet{
		Palette: toBytePalette(parsed.Palette),
		Sprites: make([]SpriteDef, 0, len(parsed.Sprites)),
	}
	for _, s := range parsed.Sprites {
		sheet.Sprites = append(sheet.Sprites, SpriteDef{
			ID:   s.ID,
			Rows: s.Rows,
			Pal:  toBytePalette(s.Pal),
		})
	}
	h.sheet = sheet
	h.hasSheet = true
	return nil
}

func toBytePalette(in map[string]string) map[byte]string {
	out := make(map[byte]string, len(in))
	for k, v := range in {
		if len(k) == 1 {
			out[k[0]] = v
		}
	}
	return out
}

type rawFrame struct {
	Draws [][]any  `json:"draws"`
	SFX   []string `json:"sfx"`
	Muted bool     `json:"muted"`
}

func (h *Host) decodeFrameJSON(raw string) error {
	var parsed rawFrame
	if err := json.Unmarshal([]byte(raw), &parsed); err != nil {
		return fmt.Errorf("decode frame port: %w", err)
	}

	h.frame.Muted = parsed.Muted
	h.frame.SFX = append(h.frame.SFX[:0], parsed.SFX...)
	h.frame.Draws = h.frame.Draws[:0]
	if cap(h.frame.Draws) < len(parsed.Draws) {
		h.frame.Draws = make([]DrawCmd, 0, len(parsed.Draws))
	}

	for _, d := range parsed.Draws {
		if len(d) == 0 {
			continue
		}
		tag, _ := d[0].(string)
		switch tag {
		case "r":
			if len(d) >= 6 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind:  CmdRect,
					X:     asFloat(d[1]),
					Y:     asFloat(d[2]),
					W:     asFloat(d[3]),
					H:     asFloat(d[4]),
					Color: asString(d[5]),
				})
			}
		case "s":
			if len(d) >= 8 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind:   CmdSprite,
					Str:    asString(d[1]),
					X:      asFloat(d[2]),
					Y:      asFloat(d[3]),
					Anchor: int(asFloat(d[4])),
					Flip:   asFloat(d[5]) != 0,
					Flash:  asFloat(d[6]) != 0,
					Scale:  asFloat(d[7]),
				})
			}
		case "t":
			if len(d) >= 7 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind:   CmdText,
					Str:    asString(d[1]),
					X:      asFloat(d[2]),
					Y:      asFloat(d[3]),
					Color:  asString(d[4]),
					Anchor: int(asFloat(d[5])),
					Scale:  asFloat(d[6]),
				})
			}
		case "c":
			if len(d) >= 6 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind:   CmdCircle,
					X:      asFloat(d[1]),
					Y:      asFloat(d[2]),
					W:      asFloat(d[3]),
					Color:  asString(d[4]),
					Filled: asFloat(d[5]) != 0,
				})
			}
		case "l":
			if len(d) >= 7 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind:  CmdLine,
					X:     asFloat(d[1]),
					Y:     asFloat(d[2]),
					W:     asFloat(d[3]),
					H:     asFloat(d[4]),
					Scale: asFloat(d[5]),
					Color: asString(d[6]),
				})
			}
		case "a":
			if len(d) >= 2 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind: CmdAlpha,
					W:    asFloat(d[1]),
				})
			}
		}
	}

	h.hasFrame = true
	return nil
}

func asFloat(v any) float64 {
	f, _ := v.(float64)
	return f
}

func asString(v any) string {
	s, _ := v.(string)
	return s
}
