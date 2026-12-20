package main

import (
	"context"
	"fmt"
	"math"
	"os"
	"os/exec"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

const (
	volHUDShowDuration = 1800 * time.Millisecond
	volHUDFadeDuration = 300 * time.Millisecond
)

type hwStateProvider interface {
	HardwareState() simproto.HardwareState
}

type volumeSample struct {
	pct   int
	muted bool
	valid bool
}

// volumeHUD tracks system volume changes non-blockingly and draws a compact
// dark-purple & brushed-chrome volume pill whenever the user adjusts volume.
type volumeHUD struct {
	hwProv    hwStateProvider
	themes    *themeStore
	volPath   string
	alsaPath  string
	maxPath   string
	ovdPath   string
	hasWpctl  bool
	useSystem bool

	mu           sync.Mutex
	pct          int
	muted        bool
	initialized  bool
	visibleTill  time.Time
	suppressTill time.Time
	lastVolBtn   bool

	kickCh chan struct{}
	stopCh chan struct{}
	doneCh chan struct{}
	once   sync.Once
}

func (h *volumeHUD) SetThemeStore(ts *themeStore) {
	h.themes = ts
}

func (h *volumeHUD) palette() artwork.ThemePalette {
	if h != nil && h.themes != nil {
		return h.themes.Palette()
	}
	return artwork.ThemeByID(artwork.ThemePurple)
}

func newVolumeHUD(host runtimeHost) *volumeHUD {
	h := &volumeHUD{
		volPath:  "/opt/muos/config/settings/general/volume",
		alsaPath: "/run/muos/alsa_volume",
		maxPath:  "/opt/muos/device/config/audio/max",
		ovdPath:  "/opt/muos/config/settings/advanced/overdrive",
		pct:      50,
		kickCh:   make(chan struct{}, 2),
		stopCh:   make(chan struct{}),
		doneCh:   make(chan struct{}),
	}
	if hp, ok := host.(hwStateProvider); ok {
		h.hwProv = hp
		hw := hp.HardwareState()
		h.pct = clampPct(int(hw.VolumePct))
		h.muted = hw.Muted || h.pct == 0
		h.initialized = true
		close(h.doneCh)
		return h
	}

	if runtime.GOOS == "linux" {
		if _, err := exec.LookPath("wpctl"); err == nil {
			h.hasWpctl = true
		}
		if _, err := os.Stat(h.volPath); err == nil {
			h.useSystem = true
		} else if _, err := os.Stat(h.alsaPath); err == nil {
			h.useSystem = true
		} else if h.hasWpctl {
			h.useSystem = true
		}
	}

	if h.useSystem {
		go h.watchLoop()
	} else {
		close(h.doneCh)
	}
	return h
}

// Close stops the background volume watcher cleanly.
func (h *volumeHUD) Close() {
	h.once.Do(func() {
		close(h.stopCh)
		<-h.doneCh
	})
}

// Level returns the current tracked volume percentage (0..100) and mute state.
func (h *volumeHUD) Level() (int, bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.pct, h.muted
}

// SetLevel updates the displayed volume level (e.g. from the in-game System Menu)
// and briefly suppresses background file polling so stale disk reads never snap it back.
func (h *volumeHUD) SetLevel(pct int, muted bool, showPill bool) {
	pct = clampPct(pct)
	now := time.Now()
	h.mu.Lock()
	h.pct = pct
	h.muted = muted || pct == 0
	h.initialized = true
	h.suppressTill = now.Add(700 * time.Millisecond)
	if showPill {
		h.visibleTill = now.Add(volHUDShowDuration)
	}
	h.mu.Unlock()
}

// Update processes live input/simulator volume changes without ever blocking the frame loop.
func (h *volumeHUD) Update(in sdl.InputState, now time.Time) {
	if h.hwProv != nil {
		hw := h.hwProv.HardwareState()
		pct := clampPct(int(hw.VolumePct))
		muted := hw.Muted || pct == 0
		h.mu.Lock()
		if !h.initialized {
			h.pct = pct
			h.muted = muted
			h.initialized = true
		} else if pct != h.pct || muted != h.muted {
			h.pct = pct
			h.muted = muted
			h.visibleTill = now.Add(volHUDShowDuration)
		}
		h.mu.Unlock()
		return
	}

	volBtn := in.VolumeUp || in.VolumeDown
	if volBtn {
		h.mu.Lock()
		h.visibleTill = now.Add(volHUDShowDuration)
		if !h.useSystem && !h.lastVolBtn {
			// Local desktop fallback when testing without muOS/PipeWire.
			if in.VolumeUp {
				h.pct = clampPct(h.pct + 10)
			} else if in.VolumeDown {
				h.pct = clampPct(h.pct - 10)
			}
			h.muted = h.pct == 0
		}
		h.lastVolBtn = true
		h.mu.Unlock()

		if h.useSystem {
			select {
			case h.kickCh <- struct{}{}:
			default:
			}
		}
	} else {
		h.mu.Lock()
		h.lastVolBtn = false
		h.mu.Unlock()
	}
}

func (h *volumeHUD) watchLoop() {
	defer close(h.doneCh)

	// Capture initial startup volume silently without popping up the HUD.
	if s := h.readSystemVolume(true); s.valid {
		h.mu.Lock()
		h.pct = s.pct
		h.muted = s.muted
		h.initialized = true
		h.mu.Unlock()
	}

	ticker := time.NewTicker(100 * time.Millisecond)
	defer ticker.Stop()

	for {
		select {
		case <-h.stopCh:
			return
		case <-h.kickCh:
			// Short wait lets muOS audio.sh finish stepping PipeWire, then query immediately
			// without stalling rapid repeat taps.
			select {
			case <-h.stopCh:
				return
			case <-time.After(35 * time.Millisecond):
				h.applySample(h.readSystemVolume(true), time.Now(), true)
			}
			// One quick follow-up read catches slower PipeWire steps while still staying responsive.
			select {
			case <-h.stopCh:
				return
			case <-h.kickCh:
				h.applySample(h.readSystemVolume(true), time.Now(), true)
			case <-time.After(85 * time.Millisecond):
				h.applySample(h.readSystemVolume(true), time.Now(), false)
			}
		case <-ticker.C:
			// Fast file-only poll (15us) during steady gameplay; only invokes wpctl on change/button press.
			if s := h.readFileVolume(); s.valid {
				h.applySample(s, time.Now(), false)
			}
		}
	}
}

func (h *volumeHUD) applySample(s volumeSample, now time.Time, forceShow bool) {
	if !s.valid {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	if !forceShow && now.Before(h.suppressTill) {
		return
	}
	if !h.initialized {
		h.pct = s.pct
		h.muted = s.muted
		h.initialized = true
		if forceShow {
			h.visibleTill = now.Add(volHUDShowDuration)
		}
		return
	}
	if s.pct != h.pct || s.muted != h.muted {
		h.pct = s.pct
		h.muted = s.muted
		h.visibleTill = now.Add(volHUDShowDuration)
	} else if forceShow {
		h.visibleTill = now.Add(volHUDShowDuration)
	}
}

func (h *volumeHUD) readSystemVolume(allowWpctl bool) volumeSample {
	maxVol := h.readMaxVolume()
	if allowWpctl && h.hasWpctl {
		if pct, muted, ok := queryWpctlVolume(maxVol); ok {
			return volumeSample{pct: pct, muted: muted, valid: true}
		}
	}
	return h.readFileVolume()
}

func (h *volumeHUD) readFileVolume() volumeSample {
	maxVol := h.readMaxVolume()
	for _, p := range []string{h.volPath, h.alsaPath} {
		if raw, err := os.ReadFile(p); err == nil {
			if val, parseErr := strconv.Atoi(strings.TrimSpace(string(raw))); parseErr == nil {
				pct := normalizeVolumePct(val, maxVol)
				return volumeSample{pct: pct, muted: pct == 0, valid: true}
			}
		}
	}
	return volumeSample{}
}

func (h *volumeHUD) readMaxVolume() int {
	if raw, err := os.ReadFile(h.ovdPath); err == nil && strings.TrimSpace(string(raw)) == "1" {
		return 200
	}
	if raw, err := os.ReadFile(h.maxPath); err == nil {
		if v, parseErr := strconv.Atoi(strings.TrimSpace(string(raw))); parseErr == nil && v > 0 {
			return v
		}
	}
	return 100
}

func queryWpctlVolume(maxVol int) (int, bool, bool) {
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	out, err := exec.CommandContext(ctx, "wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@").Output()
	if err != nil {
		return 0, false, false
	}
	return parseWpctlOutput(string(out), maxVol)
}

func parseWpctlOutput(out string, maxVol int) (int, bool, bool) {
	muted := strings.Contains(out, "MUTED")
	for _, tok := range strings.Fields(out) {
		if f, err := strconv.ParseFloat(tok, 64); err == nil {
			rawPct := int(math.Round(f * 100.0))
			pct := normalizeVolumePct(rawPct, maxVol)
			return pct, muted || pct == 0, true
		}
	}
	return 0, false, false
}

func normalizeVolumePct(val, maxVol int) int {
	if maxVol <= 0 {
		maxVol = 100
	}
	if val <= 0 {
		return 0
	}
	pct := int(math.Round(float64(val) * 100.0 / float64(maxVol)))
	return clampPct(pct)
}

func clampPct(v int) int {
	if v < 0 {
		return 0
	}
	if v > 100 {
		return 100
	}
	return v
}

// Draw renders the dark-purple & brushed-chrome Volume HUD pill onto c when active.
func (h *volumeHUD) Draw(c *fb.Canvas, now time.Time) {
	if c == nil || c.Width < 160 || c.Height < 40 {
		return
	}
	h.mu.Lock()
	remaining := h.visibleTill.Sub(now)
	pct := h.pct
	muted := h.muted
	h.mu.Unlock()

	if remaining <= 0 {
		return
	}

	alpha := uint8(255)
	if remaining < volHUDFadeDuration {
		frac := float64(remaining) / float64(volHUDFadeDuration)
		if frac < 0 {
			frac = 0
		}
		alpha = uint8(math.Round(frac * 255.0))
	}
	if alpha == 0 {
		return
	}

	prevAlpha := c.Alpha
	c.Alpha = alpha
	defer func() { c.Alpha = prevAlpha }()

	const (
		pillW = 158
		pillH = 20
		pillY = 8
	)
	pillX := (c.Width - pillW) / 2

	pal := h.palette()

	// Translucent themed pill backdrop + border + subtle top sheen.
	c.FillRect(pillX+1, pillY+1, pillW-2, pillH-2, fb.Color{R: pal.PanelBg.R, G: pal.PanelBg.G, B: pal.PanelBg.B, A: 224})
	c.DrawRect(pillX, pillY, pillW, pillH, pal.PanelBorder)
	c.FillRect(pillX+2, pillY+1, pillW-4, 1, pal.PanelSheen)

	// Speaker icon (left side).
	drawSpeakerIcon(c, pillX+6, pillY+5, muted || pct == 0, pct, pal)

	// 10-segment glowing themed volume meter.
	const (
		segs    = 10
		segW    = 7
		segH    = 8
		segGap  = 2
		barX    = 23
		barTopY = 6
	)
	litSegs := 0
	if !muted && pct > 0 {
		litSegs = (pct*segs + 99) / 100 // 1..10% shows at least 1 lit segment so user sees audio isn't muted
		if litSegs > segs {
			litSegs = segs
		}
	}
	for i := 0; i < segs; i++ {
		sx := pillX + barX + i*(segW+segGap)
		sy := pillY + barTopY
		if i < litSegs {
			t := float64(i) / float64(segs-1)
			r := splashLerpU8(pal.SliderLo.R, pal.SliderHi.R, t)
			g := splashLerpU8(pal.SliderLo.G, pal.SliderHi.G, t)
			b := splashLerpU8(pal.SliderLo.B, pal.SliderHi.B, t)
			c.FillRect(sx, sy, segW, segH, fb.RGB(r, g, b))
			c.FillRect(sx, sy, segW, 2, fb.RGB(uint8(min(255, int(r)+35)), uint8(min(255, int(g)+35)), uint8(min(255, int(b)+35))))
		} else {
			c.FillRect(sx, sy, segW, segH, pal.SliderEmpty)
		}
	}

	// Crisp right-side status text: MUTE, MAX, or XX%.
	var label string
	labelCol := pal.TextPrimary
	switch {
	case muted || pct == 0:
		label = "MUTE"
		labelCol = fb.RGB(255, 132, 172)
	case pct >= 100:
		label = "MAX"
		labelCol = pal.TextPrimary
	default:
		label = fmt.Sprintf("%d%%", pct)
	}
	labelW := len(label)*6 - 1
	labelX := pillX + pillW - 6 - labelW
	c.DrawText(labelX, pillY+7, label, labelCol, 1)
}

func drawSpeakerIcon(c *fb.Canvas, x, y int, muted bool, pct int, pal artwork.ThemePalette) {
	bodyCol := pal.TextPrimary
	// Speaker box + flared cone.
	c.FillRect(x, y+3, 2, 4, bodyCol)
	c.FillRect(x+2, y+2, 1, 6, bodyCol)
	c.FillRect(x+3, y+1, 1, 8, bodyCol)
	c.FillRect(x+4, y, 1, 10, bodyCol)

	if muted {
		xCol := fb.RGB(255, 118, 158)
		c.DrawLine(x+7, y+2, x+11, y+7, xCol)
		c.DrawLine(x+11, y+2, x+7, y+7, xCol)
		return
	}

	waveCol := pal.Swatch
	if pct >= 1 {
		c.FillRect(x+7, y+3, 1, 4, waveCol)
	}
	if pct >= 45 {
		c.FillRect(x+9, y+2, 1, 6, waveCol)
	}
	if pct >= 85 {
		c.FillRect(x+11, y+1, 1, 8, pal.TextPrimary)
	}
}
