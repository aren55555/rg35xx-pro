// Package elmhost runs compiled Elm games in an out-of-process Node.js V8 worker over NDJSON pipes.
package elmhost

import (
	"bufio"
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"maps"
	"math/rand/v2"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Config controls Elm runtime initialization flags and Node.js V8 JIT binary path.
type Config struct {
	Debug      bool
	TitleBoss  int            // 1..11; 0 picks randomly
	Seed       int            // optional >0 seed flag for elm-canvas-v1 games
	EpochMs    int64          // optional Unix epoch milliseconds (>0); defaults to current wall clock
	ExtraFlags map[string]any // optional extra JSON flags merged into init flags
	NodePath   string         // optional explicit path to node binary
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
		titleBoss = 1 + rand.IntN(11) //nolint:gosec // non-cryptographic title-screen boss picker
	}
	seed := cfg.Seed
	if seed <= 0 {
		seed = 1 + rand.IntN(2147483646) //nolint:gosec // non-cryptographic game RNG seed
	}
	epochMs := cfg.EpochMs
	if epochMs <= 0 {
		epochMs = time.Now().UnixMilli()
	}
	flags := map[string]any{
		"debug":     cfg.Debug,
		"titleBoss": titleBoss,
		"seed":      seed,
		"epochMs":   epochMs,
	}
	maps.Copy(flags, cfg.ExtraFlags)
	return flags
}

// Host runs a compiled Elm Browser.element bundle (e.g. Mount Diablo elm.js)
// inside a persistent Node.js V8 JIT helper process communicating over stdin/stdout.
type Host struct {
	cmd        *exec.Cmd
	stdin      io.WriteCloser
	stdinBuf   *bufio.Writer
	stdoutBuf  *bufio.Reader
	stderrBuf  bytes.Buffer
	tempBundle string

	sheet      SpriteSheet
	hasSheet   bool
	audioBanks [][]byte
	music      string
	frame      Frame
	lastPads   [4]PadState
	frameCount uint64
}

const nodeRunnerJS = `
'use strict';
const fs = require('fs');

const bundlePath = process.argv[1];
const initFlags = JSON.parse(process.argv[2] || '{}');

let nowMs = 0;
let nextRafId = 1;
let rafQueue = [];
const listeners = Object.create(null);

function addListener(type, fn) {
  if (!listeners[type]) listeners[type] = [];
  listeners[type].push(fn);
}
function removeListener(type, fn) {
  const list = listeners[type];
  if (!list) return;
  for (let i = list.length - 1; i >= 0; i--) {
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
    appendChild(c) { c.parentNode = this; this.childNodes.push(c); return c; },
    removeChild(c) {
      const i = this.childNodes.indexOf(c);
      if (i >= 0) this.childNodes.splice(i, 1);
      c.parentNode = null;
      return c;
    },
    replaceChild(n, o) {
      const i = this.childNodes.indexOf(o);
      n.parentNode = this;
      if (i >= 0) this.childNodes[i] = n;
      else this.childNodes.push(n);
      return o;
    },
    insertBefore(n, ref) {
      n.parentNode = this;
      const i = this.childNodes.indexOf(ref);
      if (i >= 0) this.childNodes.splice(i, 0, n);
      else this.childNodes.push(n);
      return n;
    },
    setAttribute() {},
    removeAttribute() {},
    addEventListener: addListener,
    removeEventListener: removeListener
  };
}

const doc = {
  hidden: false,
  visibilityState: 'visible',
  body: makeNode('BODY'),
  documentElement: makeNode('HTML'),
  createTextNode(text) { return { nodeType: 3, data: String(text), replaceData(_o, _l, s) { this.data = s; } }; },
  createElement: makeNode,
  createElementNS(_ns, tag) { return makeNode(tag); },
  createDocumentFragment() { return makeNode('#fragment'); },
  addEventListener: addListener,
  removeEventListener: removeListener
};

globalThis.window = globalThis;
globalThis.self = globalThis;
globalThis.document = doc;
if (!globalThis.navigator) globalThis.navigator = { userAgent: 'rg35xx-pro' };
globalThis.location = { href: 'http://localhost/', search: '', pathname: '/', hash: '' };
globalThis.performance = { now: () => nowMs };
Date.now = () => Math.floor(nowMs);
globalThis.addEventListener = addListener;
globalThis.removeEventListener = removeListener;

globalThis.requestAnimationFrame = (cb) => {
  const id = nextRafId++;
  rafQueue.push({ id, cb });
  return id;
};
globalThis.cancelAnimationFrame = (id) => {
  for (let i = rafQueue.length - 1; i >= 0; i--) {
    if (rafQueue[i].id === id) rafQueue.splice(i, 1);
  }
};
globalThis.setTimeout = (cb) => globalThis.requestAnimationFrame(cb);
globalThis.clearTimeout = globalThis.cancelAnimationFrame;

const code = fs.readFileSync(bundlePath, 'utf8');
new Function(code).call(globalThis);

if (!globalThis.Elm || !globalThis.Elm.Main || !globalThis.Elm.Main.init) {
  throw new Error('Elm.Main.init not found in ' + bundlePath);
}

let spriteSheet = null;
let currentMusic = 'none';
let pendingAudioBanks = [];
let lastFrame = { draws: [], sfx: [], muted: false };

const parent = makeNode('DIV');
const mount = makeNode('DIV');
parent.appendChild(mount);

const app = globalThis.Elm.Main.init({
  node: mount,
  flags: initFlags
});

if (app.ports && app.ports.sprites) {
  app.ports.sprites.subscribe((sheet) => { spriteSheet = sheet; });
}
if (app.ports && app.ports.audio) {
  app.ports.audio.subscribe((bank) => { pendingAudioBanks.push(JSON.stringify(bank)); });
}
if (app.ports && app.ports.frame) {
  app.ports.frame.subscribe((f) => { lastFrame = f; });
}
if (app.ports && app.ports.music) {
  app.ports.music.subscribe((t) => { currentMusic = String(t); });
}

function stepRaf(dtMs) {
  nowMs += dtMs;
  const batch = rafQueue;
  rafQueue = [];
  for (let i = 0; i < batch.length; i++) {
    batch[i].cb(nowMs);
  }
}

function decodePad(m, lx, ly, rx, ry) {
  return {
    left: (m & 1) !== 0,
    right: (m & 2) !== 0,
    up: (m & 4) !== 0,
    down: (m & 8) !== 0,
    start: (m & 16) !== 0,
    a: (m & 32) !== 0,
    b: (m & 64) !== 0,
    x: (m & 128) !== 0,
    y: (m & 256) !== 0,
    l: (m & 512) !== 0,
    r: (m & 1024) !== 0,
    select: (m & 2048) !== 0,
    lx: (lx || 0) / 1000,
    ly: (ly || 0) / 1000,
    rx: (rx || 0) / 1000,
    ry: (ry || 0) / 1000
  };
}

let lastPadKey = '';

// Flush initial startup commands (sprites, audio, initial music ports).
stepRaf(0);
const startupBanks = pendingAudioBanks;
pendingAudioBanks = [];
process.stdout.write(JSON.stringify({ sprites: spriteSheet, music: currentMusic, audioBanks: startupBanks }) + '\n');

let pending = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (chunk) => {
  pending += chunk;
  let nl;
  while ((nl = pending.indexOf('\n')) !== -1) {
    const line = pending.slice(0, nl);
    pending = pending.slice(nl + 1);
    if (!line) continue;
    const parts = line.split(' ');
    const op = parts[0];
    if (op === 'K') {
      const type = parts[1] === '1' ? 'keydown' : 'keyup';
      const repeat = parts[2] === '1';
      const code = parts[3] || '';
      const list = listeners[type];
      if (list) {
        const ev = { type, code, key: code, repeat, preventDefault() {} };
        for (let i = 0; i < list.length; i++) list[i](ev);
      }
      continue;
    }
    if (op === 'S') {
      const dtMs = parseFloat(parts[1]) || 16.666;
      const m0 = parseInt(parts[2], 10) || 0;
      const m1 = parseInt(parts[3], 10) || 0;
      const m2 = parseInt(parts[4], 10) || 0;
      const m3 = parseInt(parts[5], 10) || 0;
      const lx0 = parseInt(parts[6], 10) || 0;
      const ly0 = parseInt(parts[7], 10) || 0;
      const rx0 = parseInt(parts[8], 10) || 0;
      const ry0 = parseInt(parts[9], 10) || 0;
      const padKey = m0 + ',' + m1 + ',' + m2 + ',' + m3 + ',' + lx0 + ',' + ly0 + ',' + rx0 + ',' + ry0;
      if (padKey !== lastPadKey) {
        lastPadKey = padKey;
        if (app.ports && app.ports.gamepads) {
          app.ports.gamepads.send([decodePad(m0, lx0, ly0, rx0, ry0), decodePad(m1, 0, 0, 0, 0), decodePad(m2, 0, 0, 0, 0), decodePad(m3, 0, 0, 0, 0)]);
        }
      }
      lastFrame = { draws: [], sfx: [], muted: lastFrame.muted };
      stepRaf(dtMs);
      const draws = lastFrame.draws || [];
      const sfx = lastFrame.sfx || [];
      const banks = pendingAudioBanks;
      pendingAudioBanks = [];
      let out = 'F ' + (lastFrame.muted ? '1' : '0') + ' ' + (currentMusic || 'none') + ' ' + sfx.length + ' ' + draws.length + ' ' + banks.length + '\n';
      for (let i = 0; i < banks.length; i++) {
        out += banks[i] + '\n';
      }
      for (let i = 0; i < sfx.length; i++) {
        out += sfx[i] + '\n';
      }
      for (let i = 0; i < draws.length; i++) {
        const d = draws[i];
        switch (d[0]) {
          case 'r': out += 'r\t' + d[1] + '\t' + d[2] + '\t' + d[3] + '\t' + d[4] + '\t' + d[5] + '\n'; break;
          case 's': out += 's\t' + d[1] + '\t' + d[2] + '\t' + d[3] + '\t' + d[4] + '\t' + d[5] + '\t' + d[6] + '\t' + d[7] + '\n'; break;
          case 't': out += 't\t' + d[2] + '\t' + d[3] + '\t' + d[4] + '\t' + d[5] + '\t' + d[6] + '\t' + String(d[1]).replace(/[\r\n]+/g, ' ') + '\n'; break;
          case 'c': out += 'c\t' + d[1] + '\t' + d[2] + '\t' + d[3] + '\t' + d[4] + '\t' + d[5] + '\n'; break;
          case 'l': out += 'l\t' + d[1] + '\t' + d[2] + '\t' + d[3] + '\t' + d[4] + '\t' + d[5] + '\t' + d[6] + '\n'; break;
          case 'a': out += 'a\t' + d[1] + '\n'; break;
          default: out += 'x\n'; break;
        }
      }
      process.stdout.write(out);
    }
  }
});
process.stdin.on('end', () => process.exit(0));
`

// NewFromFile boots a compiled Elm JS file inside a Node.js V8 JIT worker process.
func NewFromFile(path string, cfg Config) (*Host, error) {
	absPath, err := filepath.Abs(path)
	if err != nil {
		return nil, fmt.Errorf("resolve Elm bundle %s: %w", path, err)
	}
	if _, err := os.Stat(absPath); err != nil {
		return nil, fmt.Errorf("stat Elm bundle %s: %w", absPath, err)
	}
	return spawnHost(absPath, "", cfg)
}

// New boots raw Elm JS bytes inside a Node.js V8 JIT worker process.
func New(elmJS []byte, cfg Config) (*Host, error) {
	tmp, err := os.CreateTemp("", "rg-elm-*.js")
	if err != nil {
		return nil, fmt.Errorf("create temp Elm bundle: %w", err)
	}
	tmpPath := tmp.Name()
	if _, err := tmp.Write(elmJS); err != nil {
		_ = tmp.Close()
		_ = os.Remove(tmpPath)
		return nil, err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return nil, err
	}
	return spawnHost(tmpPath, tmpPath, cfg)
}

func spawnHost(bundlePath, tempBundle string, cfg Config) (*Host, error) {
	nodeBin, err := resolveNodeBinary(cfg.NodePath, bundlePath)
	if err != nil {
		if tempBundle != "" {
			_ = os.Remove(tempBundle)
		}
		return nil, err
	}

	flagsBytes, err := json.Marshal(BuildFlags(cfg))
	if err != nil {
		if tempBundle != "" {
			_ = os.Remove(tempBundle)
		}
		return nil, fmt.Errorf("marshal Elm flags: %w", err)
	}

	cmd := exec.Command(
		nodeBin,
		"--max-old-space-size=128",
		"-e", nodeRunnerJS,
		bundlePath,
		string(flagsBytes),
	)
	cmd.Env = filteredChildEnv(os.Environ())

	h := &Host{
		cmd:        cmd,
		tempBundle: tempBundle,
		music:      "none",
		frame: Frame{
			Draws: make([]DrawCmd, 0, 512),
			SFX:   make([]string, 0, 16),
		},
	}
	cmd.Stderr = &h.stderrBuf

	stdin, err := cmd.StdinPipe()
	if err != nil {
		h.cleanupTemp()
		return nil, fmt.Errorf("open node stdin pipe: %w", err)
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		_ = stdin.Close()
		h.cleanupTemp()
		return nil, fmt.Errorf("open node stdout pipe: %w", err)
	}

	if err := cmd.Start(); err != nil {
		_ = stdin.Close()
		h.cleanupTemp()
		return nil, fmt.Errorf("start node (%s): %w", nodeBin, err)
	}

	h.stdin = stdin
	h.stdinBuf = bufio.NewWriterSize(stdin, 4096)
	h.stdoutBuf = bufio.NewReaderSize(stdout, 256*1024)

	// Read startup ready message containing the baked sprite sheet, audio banks & initial music track.
	readyLine, err := h.stdoutBuf.ReadBytes('\n')
	if err != nil {
		stderrMsg := strings.TrimSpace(h.stderrBuf.String())
		h.Close()
		if stderrMsg != "" {
			return nil, fmt.Errorf("elm V8 boot failed: %w: %s", err, stderrMsg)
		}
		return nil, fmt.Errorf("elm V8 boot failed: %w", err)
	}

	if err := h.decodeReadyJSON(readyLine); err != nil {
		h.Close()
		return nil, err
	}

	return h, nil
}

func filteredChildEnv(environ []string) []string {
	out := make([]string, 0, len(environ))
	for _, kv := range environ {
		if strings.HasPrefix(kv, "LD_PRELOAD=") {
			continue
		}
		out = append(out, kv)
	}
	return out
}

func resolveNodeBinary(explicit, bundlePath string) (string, error) {
	candidates := make([]string, 0, 10)
	if explicit != "" {
		candidates = append(candidates, explicit)
	}
	if env := os.Getenv("RG_NODE_BIN"); env != "" {
		candidates = append(candidates, env)
	}
	if exe, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(exeDir, "node"),
			filepath.Join(exeDir, "bin", "node"),
		)
	}
	if bundlePath != "" {
		// Support both <appDir>/game/elm.js and <appDir>/games/<id>/elm.js layouts.
		p2 := filepath.Dir(filepath.Dir(bundlePath))
		p3 := filepath.Dir(p2)
		candidates = append(candidates,
			filepath.Join(p2, "node"),
			filepath.Join(p2, "bin", "node"),
			filepath.Join(p3, "node"),
			filepath.Join(p3, "bin", "node"),
		)
	}

	for _, c := range candidates {
		if info, err := os.Stat(c); err == nil && !info.IsDir() {
			return c, nil
		}
	}

	if p, err := exec.LookPath("node"); err == nil {
		return p, nil
	}
	// Fallback to mise-installed Node 22 if PATH wasn't wrapped by mise exec.
	if home, err := os.UserHomeDir(); err == nil {
		matches, _ := filepath.Glob(filepath.Join(home, ".local", "share", "mise", "installs", "node", "*", "bin", "node"))
		if len(matches) > 0 {
			return matches[len(matches)-1], nil
		}
	}
	return "", fmt.Errorf("node binary not found (set RG_NODE_BIN or install node via mise)")
}

// Close shuts down the Node.js V8 helper process cleanly.
func (h *Host) Close() {
	if h.stdin != nil {
		_ = h.stdin.Close()
		h.stdin = nil
	}
	if h.cmd != nil && h.cmd.Process != nil {
		_ = h.cmd.Wait()
		h.cmd = nil
	}
	h.cleanupTemp()
}

func (h *Host) cleanupTemp() {
	if h.tempBundle != "" {
		_ = os.Remove(h.tempBundle)
		h.tempBundle = ""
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

// SendGamepads updates the 4-player gamepad state that will be delivered on the next Step.
func (h *Host) SendGamepads(pads [4]PadState) error {
	h.lastPads = pads
	return nil
}

// DispatchKey dispatches a synthetic DOM keydown or keyup event ("KeyW", "Enter", etc.).
func (h *Host) DispatchKey(down bool, code string, repeat bool) error {
	d := 0
	if down {
		d = 1
	}
	r := 0
	if repeat {
		r = 1
	}
	_, err := fmt.Fprintf(h.stdinBuf, "K %d %d %s\n", d, r, code)
	return err
}

// Step advances Elm by dtMs milliseconds in V8 JIT and returns the emitted frame.
func (h *Host) Step(dtMs float64) (Frame, error) {
	p0 := h.lastPads[0]
	if _, err := fmt.Fprintf(h.stdinBuf, "S %.3f %d %d %d %d %d %d %d %d\n",
		dtMs,
		padMask(p0),
		padMask(h.lastPads[1]),
		padMask(h.lastPads[2]),
		padMask(h.lastPads[3]),
		quantizeAxis(p0.LeftX),
		quantizeAxis(p0.LeftY),
		quantizeAxis(p0.RightX),
		quantizeAxis(p0.RightY),
	); err != nil {
		return Frame{}, fmt.Errorf("elm step %d write: %w", h.frameCount, err)
	}
	if err := h.stdinBuf.Flush(); err != nil {
		return Frame{}, fmt.Errorf("elm step %d flush: %w", h.frameCount, err)
	}

	if err := h.readFrameLines(); err != nil {
		stderrMsg := strings.TrimSpace(h.stderrBuf.String())
		if stderrMsg != "" {
			return Frame{}, fmt.Errorf("elm step %d read: %w: %s", h.frameCount, err, stderrMsg)
		}
		return Frame{}, fmt.Errorf("elm step %d read: %w", h.frameCount, err)
	}
	h.frameCount++
	return h.frame, nil
}

func padMask(p PadState) int {
	m := 0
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

type rawReady struct {
	Sprites    *rawSpriteSheet `json:"sprites"`
	Music      string          `json:"music"`
	AudioBanks []string        `json:"audioBanks"`
}

type rawSpriteSheet struct {
	Palette map[string]string `json:"palette"`
	Sprites []struct {
		ID   string            `json:"id"`
		Rows []string          `json:"rows"`
		Pal  map[string]string `json:"pal"`
	} `json:"sprites"`
}

func (h *Host) decodeReadyJSON(raw []byte) error {
	var parsed rawReady
	if err := json.Unmarshal(raw, &parsed); err != nil {
		return fmt.Errorf("decode elm ready payload: %w", err)
	}
	if parsed.Music != "" {
		h.music = parsed.Music
	}
	for _, b := range parsed.AudioBanks {
		rawBank := []byte(b)
		if json.Valid(rawBank) {
			h.audioBanks = append(h.audioBanks, rawBank)
		}
	}
	if parsed.Sprites != nil {
		sheet := SpriteSheet{
			Palette: toBytePalette(parsed.Sprites.Palette),
			Sprites: make([]SpriteDef, 0, len(parsed.Sprites.Sprites)),
		}
		for _, s := range parsed.Sprites.Sprites {
			sheet.Sprites = append(sheet.Sprites, SpriteDef{
				ID:   s.ID,
				Rows: s.Rows,
				Pal:  toBytePalette(s.Pal),
			})
		}
		h.sheet = sheet
		h.hasSheet = true
	}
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

func (h *Host) readFrameLines() error {
	hdrLine, err := h.stdoutBuf.ReadString('\n')
	if err != nil {
		return err
	}
	hdr := strings.Fields(hdrLine)
	if len(hdr) != 6 || hdr[0] != "F" {
		return fmt.Errorf("invalid frame header %q", strings.TrimSpace(hdrLine))
	}
	h.frame.Muted = hdr[1] == "1"
	h.music = hdr[2]
	sfxCount, err := strconv.Atoi(hdr[3])
	if err != nil {
		return fmt.Errorf("invalid sfx count %q: %w", hdr[3], err)
	}
	drawCount, err := strconv.Atoi(hdr[4])
	if err != nil {
		return fmt.Errorf("invalid draw count %q: %w", hdr[4], err)
	}
	bankCount, err := strconv.Atoi(hdr[5])
	if err != nil {
		return fmt.Errorf("invalid audio bank count %q: %w", hdr[5], err)
	}

	for range bankCount {
		line, err := h.stdoutBuf.ReadString('\n')
		if err != nil {
			return err
		}
		rawBank := []byte(strings.TrimRight(line, "\r\n"))
		if json.Valid(rawBank) {
			h.audioBanks = append(h.audioBanks, rawBank)
		}
	}

	h.frame.SFX = h.frame.SFX[:0]
	for range sfxCount {
		line, err := h.stdoutBuf.ReadString('\n')
		if err != nil {
			return err
		}
		h.frame.SFX = append(h.frame.SFX, strings.TrimRight(line, "\r\n"))
	}

	h.frame.Draws = h.frame.Draws[:0]
	if cap(h.frame.Draws) < drawCount {
		h.frame.Draws = make([]DrawCmd, 0, drawCount)
	}
	for range drawCount {
		line, err := h.stdoutBuf.ReadString('\n')
		if err != nil {
			return err
		}
		line = strings.TrimRight(line, "\r\n")
		if len(line) < 2 {
			continue
		}
		switch line[0] {
		case 'r':
			f := splitTab6(line)
			h.frame.Draws = append(h.frame.Draws, DrawCmd{
				Kind:  CmdRect,
				X:     parseF(f[1]),
				Y:     parseF(f[2]),
				W:     parseF(f[3]),
				H:     parseF(f[4]),
				Color: f[5],
			})
		case 's':
			f := splitTab8(line)
			h.frame.Draws = append(h.frame.Draws, DrawCmd{
				Kind:   CmdSprite,
				Str:    f[1],
				X:      parseF(f[2]),
				Y:      parseF(f[3]),
				Anchor: parseI(f[4]),
				Flip:   f[5] == "1" || f[5] == "true",
				Flash:  f[6] == "1" || f[6] == "true",
				Scale:  parseF(f[7]),
			})
		case 't':
			f := splitTab7Tail(line)
			h.frame.Draws = append(h.frame.Draws, DrawCmd{
				Kind:   CmdText,
				X:      parseF(f[1]),
				Y:      parseF(f[2]),
				Color:  f[3],
				Anchor: parseI(f[4]),
				Scale:  parseF(f[5]),
				Str:    f[6],
			})
		case 'c':
			f := splitTab6(line)
			h.frame.Draws = append(h.frame.Draws, DrawCmd{
				Kind:   CmdCircle,
				X:      parseF(f[1]),
				Y:      parseF(f[2]),
				W:      parseF(f[3]),
				Color:  f[4],
				Filled: f[5] == "1" || f[5] == "true",
			})
		case 'l':
			f := splitTab7Tail(line)
			h.frame.Draws = append(h.frame.Draws, DrawCmd{
				Kind:  CmdLine,
				X:     parseF(f[1]),
				Y:     parseF(f[2]),
				W:     parseF(f[3]),
				H:     parseF(f[4]),
				Scale: parseF(f[5]),
				Color: f[6],
			})
		case 'a':
			if idx := strings.IndexByte(line, '\t'); idx >= 0 {
				h.frame.Draws = append(h.frame.Draws, DrawCmd{
					Kind: CmdAlpha,
					W:    parseF(line[idx+1:]),
				})
			}
		}
	}
	return nil
}

func splitTab6(s string) [6]string {
	var out [6]string
	for i := range 5 {
		idx := strings.IndexByte(s, '\t')
		if idx < 0 {
			out[i] = s
			return out
		}
		out[i] = s[:idx]
		s = s[idx+1:]
	}
	out[5] = s
	return out
}

func splitTab7Tail(s string) [7]string {
	var out [7]string
	for i := range 6 {
		idx := strings.IndexByte(s, '\t')
		if idx < 0 {
			out[i] = s
			return out
		}
		out[i] = s[:idx]
		s = s[idx+1:]
	}
	out[6] = s
	return out
}

func splitTab8(s string) [8]string {
	var out [8]string
	for i := range 7 {
		idx := strings.IndexByte(s, '\t')
		if idx < 0 {
			out[i] = s
			return out
		}
		out[i] = s[:idx]
		s = s[idx+1:]
	}
	out[7] = s
	return out
}

func parseF(s string) float64 {
	v, _ := strconv.ParseFloat(s, 64)
	return v
}

func parseI(s string) int {
	v, _ := strconv.Atoi(s)
	return v
}

func quantizeAxis(v float64) int {
	if v < -1 {
		v = -1
	} else if v > 1 {
		v = 1
	}
	if v > 0 {
		return int(v*1000.0 + 0.5)
	}
	return int(v*1000.0 - 0.5)
}
