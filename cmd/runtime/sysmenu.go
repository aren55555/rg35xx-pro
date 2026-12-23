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

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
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
	menuColor
	menuVolume
	menuBrightness
	menuParentConnect
	menuSleep
	menuPowerOff
)

type sysMenu struct {
	hwProv              hwStateProvider
	volHUD              *volumeHUD
	uiSynth             *audio.Synth
	themes              *themeStore
	settings            *settings.Store
	cartridges          *cartridge.Store
	onCartridgesChanged func()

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
	confirming     sysMenuItem // 0 = not confirming; otherwise menuRestart, menuLibrary, or menuPowerOff
	parentConn     parentConnectModal
	statusFooter   string // optional one-shot footer banner (e.g. "SHUTTING DOWN...")
	rawBackdrop    []byte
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

// Close stops the serialized hardware adjustment worker and any active Parent Connect AP cleanly.
func (m *sysMenu) Close() {
	m.parentConn.Close()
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

func (m *sysMenu) SetThemeStore(ts *themeStore) {
	m.themes = ts
}

func (m *sysMenu) SetSettingsStore(st *settings.Store) {
	m.settings = st
}

func (m *sysMenu) SetCartridgeStore(cs *cartridge.Store, onChanged func()) {
	m.cartridges = cs
	m.onCartridgesChanged = onChanged
}

// ApplyProtoSettings applies live hardware settings received from a DeviceSettings protobuf
// (e.g. saved from the Parent Connect Web UI or uploaded as a .pb file).
func (m *sysMenu) ApplyProtoSettings(ds *settingspb.DeviceSettings) {
	if ds == nil {
		return
	}
	if ds.Display != nil {
		if m.themes != nil {
			m.themes.Set(settings.ThemeIDFromProto(ds.Display.Theme))
		}
		m.setBrightness(int(ds.Display.BrightnessPct), false)
	}
	if ds.Audio != nil {
		m.setVolume(int(ds.Audio.VolumePct), ds.Audio.Muted, false)
	}
}

func (m *sysMenu) palette() artwork.ThemePalette {
	if m != nil && m.themes != nil {
		return m.themes.Palette()
	}
	return artwork.ThemeByID(artwork.ThemePurple)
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
		return []sysMenuItem{menuResume, menuColor, menuVolume, menuBrightness, menuParentConnect, menuSleep, menuPowerOff}
	}
	if m.hasLibrary {
		return []sysMenuItem{menuResume, menuRestart, menuLibrary, menuVolume, menuBrightness, menuParentConnect, menuSleep, menuPowerOff}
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
		if m.parentConn.Active() {
			m.parentConn.Close()
			m.playUI("ui_back")
			m.syncPrevButtons(in)
			return sysActionNone
		}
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

	// Parent Connect QR modal owns input while active; B/M stops AP & returns to System Menu.
	if m.parentConn.Active() {
		if bEdge {
			m.parentConn.Close()
			m.playUI("ui_back")
			return sysActionNone
		}
		if aEdge || leftEdge || rightEdge {
			m.parentConn.ToggleQRMode()
			m.playUI("ui_tick")
		}
		return sysActionNone
	}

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
		case menuColor:
			if m.themes != nil {
				pal := m.themes.Step(delta)
				m.rebakeBackdrop()
				m.persistThemeSetting(pal.ID)
			}
			m.lastNavAt = now
			m.playUI("ui_tick")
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
		case menuColor:
			if m.themes != nil {
				pal := m.themes.Step(1)
				m.rebakeBackdrop()
				m.persistThemeSetting(pal.ID)
			}
			m.playUI("ui_tick")
		case menuRestart:
			m.confirming = menuRestart
			m.playUI("ui_move")
		case menuLibrary:
			m.confirming = menuLibrary
			m.playUI("ui_move")
		case menuParentConnect:
			m.parentConn.Open(m)
			m.playUI("select")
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
		if len(m.rawBackdrop) != len(framePix) {
			m.rawBackdrop = make([]byte, len(framePix))
		}
		copy(m.rawBackdrop, framePix)
		m.rebakeBackdrop()
	}
	m.refreshHardwareStatus()
}

func (m *sysMenu) rebakeBackdrop() {
	if len(m.rawBackdrop) == 0 {
		return
	}
	if len(m.pausedBackdrop) != len(m.rawBackdrop) {
		m.pausedBackdrop = make([]byte, len(m.rawBackdrop))
	}
	pal := m.palette()
	// Pre-bake a desaturated, near-black ~5% monochrome ghost tinted by the active colorway
	// so the paused game/library recedes deeply and the GAYMBOIII OS menu commands the screen.
	baseR, baseG, baseB := uint32(pal.DimBase.R), uint32(pal.DimBase.G), uint32(pal.DimBase.B)
	tR, tG, tB := uint32(pal.DimTint[0]), uint32(pal.DimTint[1]), uint32(pal.DimTint[2])
	for i := 0; i+3 < len(m.rawBackdrop); i += 4 {
		lum := (uint32(m.rawBackdrop[i])*77 + uint32(m.rawBackdrop[i+1])*150 + uint32(m.rawBackdrop[i+2])*29) >> 8
		m.pausedBackdrop[i] = uint8(min(255, int(baseR+(lum*tR)/100)))
		m.pausedBackdrop[i+1] = uint8(min(255, int(baseG+(lum*tG)/100)))
		m.pausedBackdrop[i+2] = uint8(min(255, int(baseB+(lum*tB)/100)))
		m.pausedBackdrop[i+3] = 255
	}
}

func (m *sysMenu) close() {
	m.parentConn.Close()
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

func (m *sysMenu) persistThemeSetting(id artwork.ThemeID) {
	if m.settings == nil {
		return
	}
	_, _ = m.settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.Display.Theme = settings.ThemeProtoFromID(id)
	})
}

func (m *sysMenu) adjustVolume(deltaPct int) {
	curPct, _ := m.currentVolume()
	nextPct := clampPct(curPct + deltaPct)
	m.setVolume(nextPct, nextPct == 0, true)
}

func (m *sysMenu) setVolume(pct int, muted, persist bool) {
	nextPct := clampPct(pct)
	effectiveMuted := muted || nextPct == 0
	if m.volHUD != nil {
		m.volHUD.SetLevel(nextPct, effectiveMuted, false)
	}
	maxVol := 100
	if m.volHUD != nil {
		maxVol = m.volHUD.readMaxVolume()
	}
	appliedPct := nextPct
	if effectiveMuted {
		appliedPct = 0
	}
	rawVal := int(math.Round(float64(appliedPct) * float64(maxVol) / 100.0))
	m.applyMu.Lock()
	m.pendingVolRaw = rawVal
	m.hasPendingVol = true
	m.applyMu.Unlock()
	select {
	case m.applyCh <- struct{}{}:
	default:
	}
	if persist && m.settings != nil {
		_, _ = m.settings.Update(func(ds *settingspb.DeviceSettings) {
			ds.Audio.VolumePct = uint32(nextPct)
			ds.Audio.Muted = effectiveMuted
		})
	}
}

func (m *sysMenu) adjustBrightness(deltaPct int) {
	m.setBrightness(m.brightnessPct+deltaPct, true)
}

func (m *sysMenu) setBrightness(pct int, persist bool) {
	nextPct := clampBrightPct(pct)
	m.brightnessPct = nextPct
	rawVal := max(int(math.Round(float64(nextPct)*float64(m.maxBrightRaw)/100.0)), 16)
	m.applyMu.Lock()
	m.pendingBriRaw = rawVal
	m.hasPendingBri = true
	m.applyMu.Unlock()
	select {
	case m.applyCh <- struct{}{}:
	default:
	}
	if persist && m.settings != nil {
		_, _ = m.settings.Update(func(ds *settingspb.DeviceSettings) {
			ds.Display.BrightnessPct = uint32(nextPct)
		})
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

// Draw renders the dimmed paused backdrop plus the GAYMBOIII OS System Menu modal in the active colorway.
func (m *sysMenu) Draw(c *fb.Canvas) {
	if !m.open || c == nil {
		return
	}
	if m.parentConn.Active() {
		m.parentConn.Draw(c, m)
		return
	}
	pal := m.palette()

	// Restore pre-dimmed desaturated paused backdrop.
	if len(m.pausedBackdrop) == len(c.Pix) {
		copy(c.Pix, m.pausedBackdrop)
	} else {
		c.Clear(pal.DimBase)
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
		case menuColor:
			rows = append(rows, menuRow{menuColor, "COLOR", false, 0, pal.Label})
		case menuVolume:
			rows = append(rows, menuRow{menuVolume, "VOLUME", true, volPct, formatVolLabel(volPct, volMuted)})
		case menuBrightness:
			rows = append(rows, menuRow{menuBrightness, "BRIGHTNESS", true, m.brightnessPct, fmt.Sprintf("%d%%", m.brightnessPct)})
		case menuParentConnect:
			rows = append(rows, menuRow{menuParentConnect, "PARENT CONNECT", false, 0, ""})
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

	// Drop shadow + obsidian panel + themed border + subtle top sheen.
	c.FillRect(px+4, py+4, panelW, panelH, fb.Color{R: 1, G: 0, B: 4, A: 210})
	c.FillRect(px, py, panelW, panelH, pal.PanelBg)
	c.DrawRect(px, py, panelW, panelH, pal.PanelBorder)
	c.FillRect(px+2, py+1, panelW-4, 1, pal.PanelSheen)

	// Header band: GAYMBOIII OS + short git SHA on left, live battery readout on right.
	c.FillRect(px+1, py+1, panelW-2, 23, pal.HeaderBg)
	c.FillRect(px+1, py+24, panelW-2, 1, pal.PanelDivider)
	c.DrawText(px+10, py+9, "GAYMBOIII OS", pal.TextPrimary, 1)
	if sha := strings.ToUpper(shortBuildSHA()); sha != "" {
		c.DrawText(px+88, py+9, sha, pal.TextMuted, 1)
	}
	if m.batteryPct >= 0 {
		m.drawBatteryBadge(c, px+panelW-10, py+8)
	} else {
		c.DrawText(px+panelW-46, py+9, "PAUSED", pal.TextMuted, 1)
	}

	for i, r := range rows {
		ry := py + rowStartY + i*rowH
		selected := r.item == m.selected && m.confirming == 0

		if selected {
			c.FillRect(px+7, ry, panelW-14, rowH-2, pal.RowSelBg)
			c.DrawRect(px+7, ry, panelW-14, rowH-2, pal.RowSelBorder)
		}

		textCol := pal.TextSecondary
		if selected {
			textCol = pal.TextPrimary
		} else if r.item == menuPowerOff {
			textCol = fb.RGB(238, 152, 174)
		}

		prefix := "  "
		if selected {
			prefix = "> "
		}
		c.DrawText(px+12, ry+5, prefix+r.label, textCol, 1)

		if r.item == menuColor {
			m.drawColorPicker(c, px+panelW-14, ry+4, pal, selected)
		} else if r.bar {
			m.drawInlineSlider(c, px+114, ry+4, r.pct, r.val, r.item == menuVolume && (volMuted || volPct == 0), selected)
		}
	}

	// Footer bar, status banner, or inline confirmation overlay.
	footerY := py + panelH - 18
	c.FillRect(px+1, footerY-1, panelW-2, 1, pal.PanelDivider)
	if m.statusFooter != "" {
		c.FillRect(px+1, footerY, panelW-2, 17, pal.StatusBg)
		sw := len(m.statusFooter)*6 - 1
		c.DrawText(px+(panelW-sw)/2, footerY+5, m.statusFooter, pal.TextPrimary, 1)
		return
	}
	if m.confirming != 0 {
		c.FillRect(px+1, footerY, panelW-2, 17, pal.ConfirmBg)
		prompt := "RESTART? [A] YES  [B] NO"
		switch m.confirming {
		case menuLibrary:
			prompt = "BACK TO LIBRARY? [A] YES  [B] NO"
		case menuPowerOff:
			prompt = "POWER OFF? [A] YES  [B] NO"
		}
		drawCenteredPromptText(c, px, panelW, footerY+5, prompt, fb.RGB(255, 224, 238))
		return
	}

	closeVerb := "RESUME"
	if m.inLibrary {
		closeVerb = "CLOSE"
	}
	hint := fmt.Sprintf("[A] SELECT   [B/M] %s", closeVerb)
	if m.selected == menuVolume || m.selected == menuBrightness || m.selected == menuColor {
		hint = fmt.Sprintf("[< >] CHANGE   [B/M] %s", closeVerb)
	}
	drawCenteredPromptText(c, px, panelW, footerY+5, hint, pal.TextMuted)
}

func (m *sysMenu) drawColorPicker(c *fb.Canvas, rightX, y int, pal artwork.ThemePalette, selected bool) {
	label := fmt.Sprintf("< %s >", pal.Label)
	lw := len(label)*6 - 1
	tx := rightX - lw
	txtCol := pal.TextSecondary
	if selected {
		txtCol = pal.TextPrimary
	}
	c.DrawText(tx, y+1, label, txtCol, 1)

	// Bright colorway swatch box just left of "< LABEL >".
	sx := tx - 14
	c.FillRect(sx, y, 9, 9, pal.Swatch)
	c.DrawRect(sx, y, 9, 9, pal.TextPrimary)
}

func (m *sysMenu) drawInlineSlider(c *fb.Canvas, x, y, pct int, label string, muted, selected bool) {
	pal := m.palette()
	const (
		segs   = 10
		segW   = 6
		segH   = 8
		segGap = 2
	)
	lit := 0
	if !muted && pct > 0 {
		lit = min((pct*segs+99)/100, segs)
	}
	for i := range segs {
		sx := x + i*(segW+segGap)
		if i < lit {
			col := pal.SliderLo
			if selected {
				col = pal.SliderHi
			}
			c.FillRect(sx, y, segW, segH, col)
		} else {
			unlit := pal.SliderEmpty
			if selected {
				unlit = pal.PillBg
			}
			c.FillRect(sx, y, segW, segH, unlit)
		}
	}
	valCol := pal.TextSecondary
	if muted {
		valCol = fb.RGB(255, 138, 178)
	} else if selected {
		valCol = pal.TextPrimary
	}
	c.DrawText(x+segs*(segW+segGap)+6, y+1, label, valCol, 1)
}

func (m *sysMenu) drawBatteryBadge(c *fb.Canvas, rightX, y int) {
	pal := m.palette()
	txt := fmt.Sprintf("%d%%", m.batteryPct)
	if m.charging {
		txt = "+" + txt
	}
	tw := len(txt)*6 - 1
	textX := rightX - tw
	col := pal.TextSecondary
	if m.charging {
		col = fb.RGB(148, 240, 178)
	} else if m.batteryPct <= 15 {
		col = fb.RGB(255, 126, 152)
	}
	c.DrawText(textX, y+1, txt, col, 1)

	// Mini pixel battery outline left of percentage.
	bx := textX - 20
	by := y
	c.DrawRect(bx, by, 15, 9, pal.PillText)
	c.FillRect(bx+15, by+2, 2, 5, pal.PillText)
	fillW := (m.batteryPct * 11) / 100
	if fillW < 1 && m.batteryPct > 0 {
		fillW = 1
	}
	fillCol := pal.Swatch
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
	_ = exec.CommandContext(ctx, name, args...).Run() //nolint:gosec // executes fixed internal muOS power/sleep scripts
}

func startDetachedSession(name string, args ...string) {
	cmd := exec.Command(name, args...) //nolint:gosec // executes fixed internal muOS power/shutdown script
	cmd.Stdin = nil
	cmd.Stdout = nil
	cmd.Stderr = nil
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	_ = cmd.Start()
}
