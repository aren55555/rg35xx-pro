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
	"syscall"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

type sysMenuAction uint8

const (
	sysActionNone sysMenuAction = iota
	sysActionRestart
	sysActionLibrary
	sysActionSleep
	sysActionPowerOff
)

type sysMenuItem uint8

const (
	menuResume sysMenuItem = iota
	menuRestart
	menuLibrary
	menuVolume
	menuBrightness
	menuSleep
	menuPowerOff
)

type sysMenu struct {
	hwProv  hwStateProvider
	volHUD  *volumeHUD
	uiSynth *audio.Synth

	hasLibrary bool // true when launched from GAYMBOIII Library (shows BACK TO LIBRARY in-game)
	inLibrary  bool // true when opened directly on the Game Library Browser screen

	// Paths overridable in unit tests.
	brightPath    string
	maxBrightPath string
	battCapPath   string
	usbOnlinePath string
	audioScript   string
	brightScript  string
	suspendScript string
	quitScript    string
	runCmd        func(name string, args ...string)
	startDetached func(name string, args ...string)

	open           bool
	selected       sysMenuItem
	confirming     sysMenuItem // 0 = not confirming; otherwise menuRestart or menuPowerOff
	statusFooter   string      // optional one-shot footer banner (e.g. "SHUTTING DOWN...")
	pausedBackdrop []byte

	// Cached hardware state refreshed when menu opens or adjusted.
	brightnessPct int // 10..100
	maxBrightRaw  int
	batteryPct    int // -1 if unavailable
	charging      bool

	// Clean 'M' tap detector (fires on release only if no other button was pressed with M).
	menuHeld     bool
	menuHeldAt   time.Time
	menuComboHit bool

	// Edge/repeat tracking while menu is open.
	prevUp    bool
	prevDown  bool
	prevLeft  bool
	prevRight bool
	prevA     bool
	prevB     bool
	prevStart bool
	lastNavAt time.Time

	// Serialized coalescing worker for volume & brightness scripts (prevents out-of-order races).
	applyMu       sync.Mutex
	hasPendingVol bool
	pendingVolRaw int
	hasPendingBri bool
	pendingBriRaw int
	applyCh       chan struct{}
	stopCh        chan struct{}
	doneCh        chan struct{}
	closeOnce     sync.Once
}

func newSysMenu(host runtimeHost, volHUD *volumeHUD) *sysMenu {
	m := &sysMenu{
		volHUD:        volHUD,
		brightPath:    "/opt/muos/config/settings/general/brightness",
		maxBrightPath: "/opt/muos/device/config/screen/bright",
		battCapPath:   "/sys/class/power_supply/axp2202-battery/capacity",
		usbOnlinePath: "/sys/class/power_supply/axp2202-usb/online",
		audioScript:   "/opt/muos/script/device/audio.sh",
		brightScript:  "/opt/muos/script/device/bright.sh",
		suspendScript: "/opt/muos/script/system/suspend.sh",
		quitScript:    "/opt/muos/script/mux/quit.sh",
		brightnessPct: 80,
		maxBrightRaw:  255,
		batteryPct:    -1,
	}
	if hp, ok := host.(hwStateProvider); ok {
		m.hwProv = hp
	}
	m.runCmd = runQuickScript
	m.startDetached = startDetachedSession
	m.applyCh = make(chan struct{}, 1)
	m.stopCh = make(chan struct{})
	m.doneCh = make(chan struct{})
	go m.applyWorker()
	return m
}

// Close stops the serialized hardware adjustment worker cleanly.
func (m *sysMenu) Close() {
	m.closeOnce.Do(func() {
		close(m.stopCh)
		<-m.doneCh
	})
}

func (m *sysMenu) applyWorker() {
	defer close(m.doneCh)
	for {
		select {
		case <-m.stopCh:
			return
		case <-m.applyCh:
			for {
				m.applyMu.Lock()
				doVol := m.hasPendingVol
				volRaw := m.pendingVolRaw
				m.hasPendingVol = false
				doBri := m.hasPendingBri
				briRaw := m.pendingBriRaw
				m.hasPendingBri = false
				m.applyMu.Unlock()

				if !doVol && !doBri {
					break
				}
				if doVol {
					// Apply immediately to PipeWire if available, then persist via muOS audio.sh.
					if runtime.GOOS == "linux" && m.runCmd != nil {
						if _, err := exec.LookPath("wpctl"); err == nil {
							m.runCmd("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", fmt.Sprintf("%d%%", volRaw))
						}
						if fileExecutable(m.audioScript) {
							m.runCmd(m.audioScript, strconv.Itoa(volRaw))
						}
					}
				}
				if doBri {
					if runtime.GOOS == "linux" && fileExecutable(m.brightScript) && m.runCmd != nil {
						m.runCmd(m.brightScript, strconv.Itoa(briRaw))
					}
				}
			}
		}
	}
}

func (m *sysMenu) SetUISynth(s *audio.Synth) {
	m.uiSynth = s
}

func (m *sysMenu) SetLibraryMode(hasLibrary, inLibrary bool) {
	m.hasLibrary = hasLibrary
	m.inLibrary = inLibrary
}

func (m *sysMenu) playUI(cue string) {
	if m.uiSynth != nil {
		m.uiSynth.Play(cue)
	}
}

func (m *sysMenu) visibleItems() []sysMenuItem {
	if m.inLibrary {
		return []sysMenuItem{menuResume, menuVolume, menuBrightness, menuSleep, menuPowerOff}
	}
	if m.hasLibrary {
		return []sysMenuItem{menuResume, menuRestart, menuLibrary, menuVolume, menuBrightness, menuSleep, menuPowerOff}
	}
	return []sysMenuItem{menuResume, menuRestart, menuVolume, menuBrightness, menuSleep, menuPowerOff}
}

func (m *sysMenu) Open() bool {
	return m.open
}

// HandleInput processes the physical M button toggle and (when open) menu navigation.
// Returns an action if the user confirmed Restart, Sleep, or Power Off.
func (m *sysMenu) HandleInput(in sdl.InputState, currentFramePix []byte, now time.Time) sysMenuAction {
	if m.checkMenuTap(in, now) {
		if m.open {
			m.close()
			m.playUI("ui_back")
		} else {
			m.openWithBackdrop(currentFramePix)
			m.playUI("ui_open")
		}
		m.syncPrevButtons(in)
		return sysActionNone
	}

	if !m.open {
		m.syncPrevButtons(in)
		return sysActionNone
	}

	upEdge := in.Up && !m.prevUp
	downEdge := in.Down && !m.prevDown
	leftEdge := in.Left && !m.prevLeft
	rightEdge := in.Right && !m.prevRight
	aEdge := (in.A && !m.prevA) || (in.Start && !m.prevStart)
	bEdge := in.B && !m.prevB

	// Allow smooth key repeat when holding Left/Right on Volume or Brightness sliders.
	if (m.selected == menuVolume || m.selected == menuBrightness) && now.Sub(m.lastNavAt) >= 110*time.Millisecond {
		if in.Left && !leftEdge {
			leftEdge = true
		}
		if in.Right && !rightEdge {
			rightEdge = true
		}
	}

	defer m.syncPrevButtons(in)

	// Inline confirmation dialog for destructive actions (Restart / Back to Library / Power Off).
	if m.confirming != 0 {
		if bEdge {
			m.confirming = 0
			m.playUI("ui_back")
			return sysActionNone
		}
		if aEdge {
			act := sysActionNone
			switch m.confirming {
			case menuRestart:
				act = sysActionRestart
			case menuLibrary:
				act = sysActionLibrary
			case menuPowerOff:
				act = sysActionPowerOff
			}
			m.playUI("select")
			m.close()
			return act
		}
		return sysActionNone
	}

	if bEdge {
		m.close()
		m.playUI("ui_back")
		return sysActionNone
	}

	items := m.visibleItems()
	curIdx := 0
	for i, it := range items {
		if it == m.selected {
			curIdx = i
			break
		}
	}

	if upEdge {
		if curIdx == 0 {
			m.selected = items[len(items)-1]
		} else {
			m.selected = items[curIdx-1]
		}
		m.lastNavAt = now
		m.playUI("ui_move")
	} else if downEdge {
		m.selected = items[(curIdx+1)%len(items)]
		m.lastNavAt = now
		m.playUI("ui_move")
	}

	if leftEdge || rightEdge {
		delta := 1
		if leftEdge {
			delta = -1
		}
		switch m.selected {
		case menuVolume:
			m.adjustVolume(delta * 5)
			m.lastNavAt = now
			m.playUI("ui_tick")
		case menuBrightness:
			m.adjustBrightness(delta * 10)
			m.lastNavAt = now
			m.playUI("ui_tick")
		}
	}

	if aEdge {
		switch m.selected {
		case menuResume:
			m.close()
			m.playUI("ui_back")
		case menuRestart:
			m.confirming = menuRestart
			m.playUI("ui_move")
		case menuLibrary:
			m.confirming = menuLibrary
			m.playUI("ui_move")
		case menuSleep:
			m.close()
			m.playUI("ui_back")
			return sysActionSleep
		case menuPowerOff:
			m.confirming = menuPowerOff
			m.playUI("ui_move")
		}
	}

	return sysActionNone
}

// checkMenuTap returns true on clean release of M (Menu) when no other button was combined
// with it (so muOS combos like M+Vol+/- brightness or M+Start never trigger the pause menu).
func (m *sysMenu) checkMenuTap(in sdl.InputState, now time.Time) bool {
	otherActive := in.VolumeUp || in.VolumeDown || in.Start || in.Select ||
		in.L1 || in.R1 || in.L2 || in.R2 || in.Up || in.Down || in.Left || in.Right ||
		in.A || in.B || in.X || in.Y

	if in.Menu {
		if !m.menuHeld {
			m.menuHeld = true
			m.menuHeldAt = now
			m.menuComboHit = otherActive
		} else if otherActive {
			m.menuComboHit = true
		}
		return false
	}

	if m.menuHeld {
		heldDur := now.Sub(m.menuHeldAt)
		combo := m.menuComboHit
		m.menuHeld = false
		m.menuComboHit = false
		return !combo && heldDur < 700*time.Millisecond
	}
	return false
}

func (m *sysMenu) syncPrevButtons(in sdl.InputState) {
	m.prevUp = in.Up
	m.prevDown = in.Down
	m.prevLeft = in.Left
	m.prevRight = in.Right
	m.prevA = in.A
	m.prevB = in.B
	m.prevStart = in.Start
}

func (m *sysMenu) openWithBackdrop(framePix []byte) {
	m.open = true
	m.selected = menuResume
	m.confirming = 0
	if len(framePix) > 0 {
		if len(m.pausedBackdrop) != len(framePix) {
			m.pausedBackdrop = make([]byte, len(framePix))
		}
		// Pre-bake a desaturated, near-black obsidian-violet dim (~5% monochrome ghost)
		// so the paused game recedes deeply and the GAYMBOIII OS menu commands the screen.
		for i := 0; i+3 < len(framePix); i += 4 {
			lum := (uint32(framePix[i])*77 + uint32(framePix[i+1])*150 + uint32(framePix[i+2])*29) >> 8
			m.pausedBackdrop[i] = uint8(4 + (lum*5)/100)
			m.pausedBackdrop[i+1] = uint8(2 + (lum*3)/100)
			m.pausedBackdrop[i+2] = uint8(10 + (lum*8)/100)
			m.pausedBackdrop[i+3] = 255
		}
	}
	m.refreshHardwareStatus()
}

func (m *sysMenu) close() {
	m.open = false
	m.confirming = 0
}

func (m *sysMenu) refreshHardwareStatus() {
	if m.hwProv != nil {
		hw := m.hwProv.HardwareState()
		m.batteryPct = clampPct(int(hw.BatteryPct))
		m.charging = hw.Charging
		m.maxBrightRaw = 255
		m.brightnessPct = clampBrightPct(int(math.Round(float64(hw.Brightness) * 100.0 / 255.0)))
		return
	}

	if capVal, ok := readIntFile(m.battCapPath); ok {
		m.batteryPct = clampPct(capVal)
	}
	if usbVal, ok := readIntFile(m.usbOnlinePath); ok {
		m.charging = usbVal != 0
	}

	maxRaw := 255
	if v, ok := readIntFile(m.maxBrightPath); ok && v > 0 {
		maxRaw = v
	}
	m.maxBrightRaw = maxRaw
	if cur, ok := readIntFile(m.brightPath); ok {
		m.brightnessPct = clampBrightPct(int(math.Round(float64(cur) * 100.0 / float64(maxRaw))))
	}
}

func (m *sysMenu) adjustVolume(deltaPct int) {
	curPct, _ := m.currentVolume()
	nextPct := clampPct(curPct + deltaPct)
	if m.volHUD != nil {
		m.volHUD.SetLevel(nextPct, nextPct == 0, false)
	}
	maxVol := 100
	if m.volHUD != nil {
		maxVol = m.volHUD.readMaxVolume()
	}
	rawVal := int(math.Round(float64(nextPct) * float64(maxVol) / 100.0))
	m.applyMu.Lock()
	m.pendingVolRaw = rawVal
	m.hasPendingVol = true
	m.applyMu.Unlock()
	select {
	case m.applyCh <- struct{}{}:
	default:
	}
}

func (m *sysMenu) adjustBrightness(deltaPct int) {
	nextPct := clampBrightPct(m.brightnessPct + deltaPct)
	m.brightnessPct = nextPct
	rawVal := int(math.Round(float64(nextPct) * float64(m.maxBrightRaw) / 100.0))
	if rawVal < 16 {
		rawVal = 16
	}
	m.applyMu.Lock()
	m.pendingBriRaw = rawVal
	m.hasPendingBri = true
	m.applyMu.Unlock()
	select {
	case m.applyCh <- struct{}{}:
	default:
	}
}

func (m *sysMenu) currentVolume() (int, bool) {
	if m.volHUD != nil {
		return m.volHUD.Level()
	}
	return 50, false
}

// ExecuteSleep runs muOS suspend.sh in a detached session (no timeout, so wake/RESUME completes).
func (m *sysMenu) ExecuteSleep() {
	if runtime.GOOS == "linux" && fileExecutable(m.suspendScript) && m.startDetached != nil {
		m.startDetached(m.suspendScript)
	}
}

// ExecutePowerOff triggers clean muOS shutdown in a detached session so rg-runtime can exit
// immediately while quit.sh unmounts storage and powers off without being killed or timing out.
func (m *sysMenu) ExecutePowerOff() {
	if runtime.GOOS != "linux" || m.startDetached == nil {
		return
	}
	if fileExecutable(m.quitScript) {
		m.startDetached(m.quitScript, "poweroff", "frontend")
		return
	}
	m.startDetached("poweroff")
}

// DrawPoweringOff renders the GAYMBOIII OS menu modal with a "SHUTTING DOWN..." footer
// so the display stays steady for ~0.4s until muOS musplash draws the native 640x480
// dark-purple shutdown.png cleanly once.
func (m *sysMenu) DrawPoweringOff(c *fb.Canvas) {
	if c == nil {
		return
	}
	prevOpen := m.open
	prevConfirm := m.confirming
	prevFooter := m.statusFooter
	m.open = true
	m.confirming = 0
	m.statusFooter = "SHUTTING DOWN..."
	m.Draw(c)
	m.open = prevOpen
	m.confirming = prevConfirm
	m.statusFooter = prevFooter
}

// Draw renders the dimmed paused game backdrop plus the dark-purple GAYMBOIII System Menu modal.
func (m *sysMenu) Draw(c *fb.Canvas) {
	if !m.open || c == nil {
		return
	}

	// Restore pre-dimmed desaturated paused game backdrop.
	if len(m.pausedBackdrop) == len(c.Pix) {
		copy(c.Pix, m.pausedBackdrop)
	} else {
		c.Clear(fb.RGB(4, 2, 10))
	}
	c.Alpha = 255

	// Build visible menu rows dynamically based on Library vs In-Game mode.
	volPct, volMuted := m.currentVolume()
	type menuRow struct {
		item  sysMenuItem
		label string
		bar   bool
		pct   int
		val   string
	}
	var rows []menuRow
	for _, it := range m.visibleItems() {
		switch it {
		case menuResume:
			lbl := "RESUME GAME"
			if m.inLibrary {
				lbl = "CLOSE MENU"
			}
			rows = append(rows, menuRow{menuResume, lbl, false, 0, ""})
		case menuRestart:
			rows = append(rows, menuRow{menuRestart, "RESTART GAME", false, 0, ""})
		case menuLibrary:
			rows = append(rows, menuRow{menuLibrary, "BACK TO LIBRARY", false, 0, ""})
		case menuVolume:
			rows = append(rows, menuRow{menuVolume, "VOLUME", true, volPct, formatVolLabel(volPct, volMuted)})
		case menuBrightness:
			rows = append(rows, menuRow{menuBrightness, "BRIGHTNESS", true, m.brightnessPct, fmt.Sprintf("%d%%", m.brightnessPct)})
		case menuSleep:
			rows = append(rows, menuRow{menuSleep, "SLEEP", false, 0, ""})
		case menuPowerOff:
			rows = append(rows, menuRow{menuPowerOff, "POWER OFF", false, 0, ""})
		}
	}

	const (
		panelW    = 248
		rowStartY = 31
		rowH      = 19
	)
	panelH := rowStartY + len(rows)*rowH + 22
	px := (c.Width - panelW) / 2
	py := (c.Height - panelH) / 2

	// Drop shadow + dark-purple obsidian panel + royal-purple border + subtle lavender top sheen.
	c.FillRect(px+4, py+4, panelW, panelH, fb.Color{R: 1, G: 0, B: 4, A: 210})
	c.FillRect(px, py, panelW, panelH, fb.RGB(16, 9, 34))
	c.DrawRect(px, py, panelW, panelH, fb.RGB(146, 88, 248))
	c.FillRect(px+2, py+1, panelW-4, 1, fb.Color{R: 206, G: 174, B: 255, A: 110})

	// Header band: GAYMBOIII OS title on left, live battery readout on right.
	c.FillRect(px+1, py+1, panelW-2, 23, fb.RGB(28, 16, 58))
	c.FillRect(px+1, py+24, panelW-2, 1, fb.RGB(84, 48, 152))
	c.DrawText(px+10, py+9, "GAYMBOIII OS", fb.RGB(238, 228, 255), 1)
	if m.batteryPct >= 0 {
		m.drawBatteryBadge(c, px+panelW-10, py+8)
	} else {
		c.DrawText(px+panelW-46, py+9, "PAUSED", fb.RGB(166, 134, 232), 1)
	}

	for i, r := range rows {
		ry := py + rowStartY + i*rowH
		selected := r.item == m.selected && m.confirming == 0

		if selected {
			c.FillRect(px+7, ry, panelW-14, rowH-2, fb.RGB(88, 42, 178))
			c.DrawRect(px+7, ry, panelW-14, rowH-2, fb.RGB(186, 140, 255))
		}

		textCol := fb.RGB(196, 184, 228)
		if selected {
			textCol = fb.RGB(252, 248, 255)
		} else if r.item == menuPowerOff {
			textCol = fb.RGB(236, 156, 188)
		}

		prefix := "  "
		if selected {
			prefix = "> "
		}
		c.DrawText(px+12, ry+5, prefix+r.label, textCol, 1)

		if r.bar {
			m.drawInlineSlider(c, px+114, ry+4, r.pct, r.val, r.item == menuVolume && (volMuted || volPct == 0), selected)
		}
	}

	// Footer bar, status banner, or inline confirmation overlay.
	footerY := py + panelH - 18
	c.FillRect(px+1, footerY-1, panelW-2, 1, fb.RGB(62, 36, 114))
	if m.statusFooter != "" {
		c.FillRect(px+1, footerY, panelW-2, 17, fb.RGB(48, 22, 98))
		sw := len(m.statusFooter)*6 - 1
		c.DrawText(px+(panelW-sw)/2, footerY+5, m.statusFooter, fb.RGB(238, 228, 255), 1)
		return
	}
	if m.confirming != 0 {
		c.FillRect(px+1, footerY, panelW-2, 17, fb.RGB(78, 24, 68))
		prompt := "RESTART? [A] YES  [B] NO"
		switch m.confirming {
		case menuLibrary:
			prompt = "BACK TO LIBRARY? [A] YES  [B] NO"
		case menuPowerOff:
			prompt = "POWER OFF? [A] YES  [B] NO"
		}
		pw := len(prompt)*6 - 1
		c.DrawText(px+(panelW-pw)/2, footerY+5, prompt, fb.RGB(255, 224, 238), 1)
		return
	}

	closeVerb := "RESUME"
	if m.inLibrary {
		closeVerb = "CLOSE"
	}
	hint := fmt.Sprintf("[A] SELECT   [B/M] %s", closeVerb)
	if m.selected == menuVolume || m.selected == menuBrightness {
		hint = fmt.Sprintf("[< >] ADJUST   [B/M] %s", closeVerb)
	}
	hw := len(hint)*6 - 1
	c.DrawText(px+(panelW-hw)/2, footerY+5, hint, fb.RGB(146, 122, 202), 1)
}

func (m *sysMenu) drawInlineSlider(c *fb.Canvas, x, y, pct int, label string, muted, selected bool) {
	const (
		segs   = 10
		segW   = 6
		segH   = 8
		segGap = 2
	)
	lit := 0
	if !muted && pct > 0 {
		lit = (pct*segs + 99) / 100
		if lit > segs {
			lit = segs
		}
	}
	for i := 0; i < segs; i++ {
		sx := x + i*(segW+segGap)
		if i < lit {
			col := fb.RGB(156, 102, 250)
			if selected {
				col = fb.RGB(232, 218, 255)
			}
			c.FillRect(sx, y, segW, segH, col)
		} else {
			unlit := fb.RGB(42, 26, 74)
			if selected {
				unlit = fb.RGB(56, 28, 116)
			}
			c.FillRect(sx, y, segW, segH, unlit)
		}
	}
	valCol := fb.RGB(214, 202, 244)
	if muted {
		valCol = fb.RGB(255, 138, 178)
	} else if selected {
		valCol = fb.RGB(255, 252, 255)
	}
	c.DrawText(x+segs*(segW+segGap)+6, y+1, label, valCol, 1)
}

func (m *sysMenu) drawBatteryBadge(c *fb.Canvas, rightX, y int) {
	txt := fmt.Sprintf("%d%%", m.batteryPct)
	if m.charging {
		txt = "+" + txt
	}
	tw := len(txt)*6 - 1
	textX := rightX - tw
	col := fb.RGB(198, 186, 232)
	if m.charging {
		col = fb.RGB(148, 240, 178)
	} else if m.batteryPct <= 15 {
		col = fb.RGB(255, 126, 152)
	}
	c.DrawText(textX, y+1, txt, col, 1)

	// Mini pixel battery outline left of percentage.
	bx := textX - 20
	by := y
	c.DrawRect(bx, by, 15, 9, fb.RGB(178, 156, 228))
	c.FillRect(bx+15, by+2, 2, 5, fb.RGB(178, 156, 228))
	fillW := (m.batteryPct * 11) / 100
	if fillW < 1 && m.batteryPct > 0 {
		fillW = 1
	}
	fillCol := fb.RGB(146, 98, 246)
	if m.charging {
		fillCol = fb.RGB(92, 224, 136)
	} else if m.batteryPct <= 15 {
		fillCol = fb.RGB(242, 86, 116)
	}
	if fillW > 0 {
		c.FillRect(bx+2, by+2, fillW, 5, fillCol)
	}
}

func formatVolLabel(pct int, muted bool) string {
	if muted || pct <= 0 {
		return "MUTE"
	}
	if pct >= 100 {
		return "MAX"
	}
	return fmt.Sprintf("%d%%", pct)
}

func clampBrightPct(v int) int {
	if v < 10 {
		return 10
	}
	if v > 100 {
		return 100
	}
	return v
}

func readIntFile(path string) (int, bool) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return 0, false
	}
	v, err := strconv.Atoi(strings.TrimSpace(string(raw)))
	if err != nil {
		return 0, false
	}
	return v, true
}

func fileExecutable(path string) bool {
	info, err := os.Stat(path)
	return err == nil && !info.IsDir() && info.Mode()&0o111 != 0
}

func runQuickScript(name string, args ...string) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = exec.CommandContext(ctx, name, args...).Run()
}

func startDetachedSession(name string, args ...string) {
	cmd := exec.Command(name, args...)
	cmd.Stdin = nil
	cmd.Stdout = nil
	cmd.Stderr = nil
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	_ = cmd.Start()
}
