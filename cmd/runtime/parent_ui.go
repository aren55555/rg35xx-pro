package main

import (
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/parentconn"
	"github.com/aren55555/rg35xx-pro/internal/qr"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

// parentConnectModal manages the active QR Console Setup screen inside the GAYMBOIII OS menu.
type parentConnectModal struct {
	mu            sync.Mutex
	active        bool
	sess          *parentconn.Session
	qrMode        int // 0 = auto (Wi-Fi -> Portal on join), 1 = force Wi-Fi QR, 2 = force Portal URL QR
	cachedQRText  string
	cachedQR      *qr.Matrix
	themeDirty    bool
	hasDrawnQR    bool
	lastPortalQR  bool
	stepChangedAt time.Time
}

func (p *parentConnectModal) Open(m *sysMenu) {
	p.Close()

	hooks := parentconn.Hooks{
		Settings:   m.settings,
		Cartridges: m.cartridges,
		BuildSHA:   shortBuildSHA(),
		Battery: func() (int, bool) {
			return m.batteryPct, m.charging
		},
		Theme: func() string {
			return string(m.palette().ID)
		},
		SetTheme: func(id string) {
			if m.themes != nil {
				m.themes.Set(artwork.ThemeID(id))
				p.mu.Lock()
				p.themeDirty = true
				p.mu.Unlock()
			}
		},
		OnSettingsApplied: func(ds *settingspb.DeviceSettings) {
			m.ApplyProtoSettings(ds)
			p.mu.Lock()
			p.themeDirty = true
			p.mu.Unlock()
			if m.onCartridgesChanged != nil {
				m.onCartridgesChanged()
			}
		},
		OnCartridgesChanged: func() {
			if m.onCartridgesChanged != nil {
				m.onCartridgesChanged()
			}
		},
		OnPing: func() {
			m.playUI("select")
		},
		OnDisconnect: func() {
			p.mu.Lock()
			p.active = false
			p.mu.Unlock()
		},
	}

	sess := parentconn.NewSession(hooks)
	p.mu.Lock()
	p.active = true
	p.sess = sess
	p.qrMode = 0
	p.cachedQRText = ""
	p.cachedQR = nil
	p.themeDirty = false
	p.hasDrawnQR = false
	p.lastPortalQR = false
	p.stepChangedAt = time.Time{}
	p.mu.Unlock()

	sess.Start()
}

func (p *parentConnectModal) Close() {
	p.mu.Lock()
	sess := p.sess
	p.sess = nil
	p.active = false
	p.qrMode = 0
	p.cachedQRText = ""
	p.cachedQR = nil
	p.hasDrawnQR = false
	p.lastPortalQR = false
	p.stepChangedAt = time.Time{}
	p.mu.Unlock()

	if sess != nil {
		// Stop asynchronously only if called from remote disconnect; on local exit stop synchronously
		// so Wi-Fi is guaranteed unloaded before returning to gameplay.
		sess.Stop()
	}
}

func (p *parentConnectModal) Active() bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.active
}

func (p *parentConnectModal) ToggleQRMode() {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.qrMode == 2 {
		p.qrMode = 1
	} else {
		p.qrMode = 2
	}
}

func (p *parentConnectModal) ConsumeThemeDirty() bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	d := p.themeDirty
	p.themeDirty = false
	return d
}

func (p *parentConnectModal) qrMatrixFor(payload string) *qr.Matrix {
	p.mu.Lock()
	defer p.mu.Unlock()
	if payload == "" {
		return nil
	}
	if payload == p.cachedQRText && p.cachedQR != nil {
		return p.cachedQR
	}
	mat, err := qr.Encode(payload)
	if err != nil {
		return nil
	}
	p.cachedQRText = payload
	p.cachedQR = mat
	return mat
}

func (p *parentConnectModal) Draw(c *fb.Canvas, m *sysMenu) {
	if c == nil {
		return
	}
	if p.ConsumeThemeDirty() {
		m.rebakeBackdrop()
	}
	pal := m.palette()

	if len(m.pausedBackdrop) == len(c.Pix) {
		copy(c.Pix, m.pausedBackdrop)
	} else {
		c.Clear(pal.DimBase)
	}
	c.Alpha = 255

	p.mu.Lock()
	sess := p.sess
	qrMode := p.qrMode
	p.mu.Unlock()

	var snap parentconn.Snapshot
	if sess != nil {
		snap = sess.Snapshot()
	}

	const (
		panelW = 356
		panelH = 216
	)
	px := (c.Width - panelW) / 2
	py := (c.Height - panelH) / 2

	// Drop shadow + modal panel.
	c.FillRect(px+4, py+4, panelW, panelH, fb.Color{R: 1, G: 0, B: 4, A: 215})
	c.FillRect(px, py, panelW, panelH, pal.PanelBg)
	c.DrawRect(px, py, panelW, panelH, pal.PanelBorder)
	c.FillRect(px+2, py+1, panelW-4, 1, pal.PanelSheen)

	// Header band.
	c.FillRect(px+1, py+1, panelW-2, 22, pal.HeaderBg)
	c.FillRect(px+1, py+23, panelW-2, 1, pal.PanelDivider)
	c.DrawText(px+10, py+8, "CONSOLE SETUP", pal.TextPrimary, 1)

	// Status pill on header right.
	pillTxt := "STARTING..."
	pillCol := fb.RGB(255, 206, 112)
	switch snap.State {
	case parentconn.StateWaitingPhone:
		switch {
		case snap.IsHomeWiFi:
			pillTxt = "HOME WIFI"
		case snap.IsLocalDev:
			pillTxt = "LOCAL LAN"
		default:
			pillTxt = "WIFI READY"
		}
		pillCol = pal.Swatch
	case parentconn.StatePhoneJoined:
		pillTxt = "WIFI JOINED!"
		pillCol = fb.RGB(122, 248, 168)
	case parentconn.StatePortalActive:
		pillTxt = "CONNECTED"
		pillCol = fb.RGB(92, 240, 148)
	case parentconn.StateError:
		pillTxt = "AP ERROR"
		pillCol = fb.RGB(255, 118, 148)
	}
	pw := len(pillTxt)*6 - 1
	c.DrawText(px+panelW-pw-10, py+8, pillTxt, pillCol, 1)

	// Choose which QR payload to render.
	twoStep := !snap.IsLocalDev && !snap.IsHomeWiFi
	showPortalQR := snap.IsLocalDev ||
		snap.IsHomeWiFi ||
		qrMode == 2 ||
		(qrMode == 0 && (snap.State == parentconn.StatePhoneJoined || snap.State == parentconn.StatePortalActive))
	if qrMode == 1 && twoStep {
		showPortalQR = false
	}

	// Detect Step 1 <-> Step 2 QR transition so the user gets an unmistakable audio + visual cue.
	qrReady := snap.State != parentconn.StateStarting && snap.State != parentconn.StateStopped && snap.State != parentconn.StateError
	now := time.Now()
	autoStep2Chime := false
	p.mu.Lock()
	if qrReady {
		if p.hasDrawnQR && showPortalQR != p.lastPortalQR {
			p.stepChangedAt = now
			if showPortalQR && qrMode == 0 && twoStep {
				autoStep2Chime = true
			}
		}
		p.hasDrawnQR = true
		p.lastPortalQR = showPortalQR
	}
	changedAt := p.stepChangedAt
	p.mu.Unlock()
	if autoStep2Chime {
		m.playUI("ui_launch")
	}

	justSwitched := !changedAt.IsZero() && now.Sub(changedAt) < 2500*time.Millisecond
	flashPulse := justSwitched && (now.Sub(changedAt)/(220*time.Millisecond))%2 == 0

	qrPayload := snap.WiFiPayload
	qrCaption := "1. SCAN TO JOIN WIFI"
	if showPortalQR && snap.PortalURL != "" {
		qrPayload = snap.PortalURL
		if !twoStep {
			qrCaption = "SCAN TO OPEN SETUP"
		} else {
			qrCaption = "2. SCAN FOR SETUP"
		}
	}

	// Left side: crisp high-contrast QR card (144x144) with clear Step 1 vs Step 2 border + banner.
	const qrBoxSize = 144
	qx := px + 12
	qy := py + 31
	step2Visual := twoStep && showPortalQR && qrReady
	switch snap.State {
	case parentconn.StateStarting, parentconn.StateStopped:
		c.FillRect(qx, qy, qrBoxSize, qrBoxSize, pal.HeaderBg)
		c.DrawRect(qx, qy, qrBoxSize, qrBoxSize, pal.PanelBorder)
		msg1 := "STARTING WIFI..."
		msg2 := "PLEASE WAIT"
		c.DrawText(qx+(qrBoxSize-(len(msg1)*6-1))/2, qy+60, msg1, pal.TextPrimary, 1)
		c.DrawText(qx+(qrBoxSize-(len(msg2)*6-1))/2, qy+74, msg2, pal.TextMuted, 1)
	case parentconn.StateError:
		c.FillRect(qx, qy, qrBoxSize, qrBoxSize, pal.ConfirmBg)
		c.DrawRect(qx, qy, qrBoxSize, qrBoxSize, fb.RGB(242, 86, 116))
		errHdr := "WIFI AP FAILED"
		c.DrawText(qx+(qrBoxSize-(len(errHdr)*6-1))/2, qy+52, errHdr, fb.RGB(255, 178, 196), 1)
		errLine := truncateUpper(snap.ErrorMsg, 22)
		c.DrawText(qx+(qrBoxSize-(len(errLine)*6-1))/2, qy+70, errLine, pal.TextPrimary, 1)
	default:
		mat := p.qrMatrixFor(qrPayload)
		drawQRCardStyled(c, qx, qy, qrBoxSize, mat, pal, step2Visual, flashPulse)
	}

	// Caption pill beneath QR box: flashes bright green "NEW QR! SCAN STEP 2" on transition.
	capY := qy + qrBoxSize + 4
	capH := 13
	switch {
	case step2Visual && justSwitched:
		bannerBg := fb.RGB(72, 232, 136)
		bannerTxt := fb.RGB(8, 28, 16)
		if flashPulse {
			bannerBg = fb.RGB(142, 255, 186)
		}
		c.FillRect(qx, capY, qrBoxSize, capH, bannerBg)
		c.DrawRect(qx, capY, qrBoxSize, capH, fb.RGB(216, 255, 230))
		msg := "NEW QR! SCAN STEP 2"
		c.DrawText(qx+(qrBoxSize-(len(msg)*6-1))/2, capY+3, msg, bannerTxt, 1)
	case step2Visual:
		c.FillRect(qx, capY, qrBoxSize, capH, fb.RGB(16, 62, 36))
		c.DrawRect(qx, capY, qrBoxSize, capH, fb.RGB(92, 240, 148))
		c.DrawText(qx+(qrBoxSize-(len(qrCaption)*6-1))/2, capY+3, qrCaption, fb.RGB(154, 255, 194), 1)
	case twoStep && justSwitched && qrReady:
		c.FillRect(qx, capY, qrBoxSize, capH, pal.RowSelBg)
		c.DrawRect(qx, capY, qrBoxSize, capH, pal.RowSelBorder)
		msg := "QR: STEP 1 WIFI"
		c.DrawText(qx+(qrBoxSize-(len(msg)*6-1))/2, capY+3, msg, pal.TextPrimary, 1)
	default:
		capW := len(qrCaption)*6 - 1
		c.DrawText(qx+(qrBoxSize-capW)/2, capY+3, qrCaption, pal.TextSecondary, 1)
	}

	// Right side: step progress strip, dynamic instructions, and live status.
	rx := qx + qrBoxSize + 12
	rw := (px + panelW - 10) - rx
	ry := qy

	switch {
	case snap.IsHomeWiFi:
		c.DrawText(rx, ry, "HOME WIFI SETUP", pal.TextPrimary, 1)
		c.DrawText(rx, ry+12, "SCAN QR ON PHONE:", pal.TextMuted, 1)
		credY := ry + 28
		c.FillRect(rx, credY, rw, 44, pal.HeaderBg)
		c.DrawRect(rx, credY, rw, 44, pal.PanelDivider)
		c.DrawText(rx+6, credY+8, "WIFI:", pal.TextMuted, 1)
		c.DrawText(rx+38, credY+8, truncateUpper(snap.HomeSSID, 19), pal.TextPrimary, 1)
		shortURL := strings.TrimPrefix(snap.PortalURL, "http://")
		c.DrawText(rx+6, credY+24, truncateUpper(shortURL, 24), pal.TextSecondary, 1)
	case twoStep:
		phoneJoined := snap.State == parentconn.StatePhoneJoined || snap.State == parentconn.StatePortalActive
		portalLive := snap.State == parentconn.StatePortalActive

		// 2-step progress strip: [1 WIFI] > [2 SETUP]
		drawSetupStepStrip(c, rx, ry, rw, showPortalQR, phoneJoined, portalLive, flashPulse, pal)

		instY := ry + 20
		switch {
		case portalLive:
			c.DrawText(rx, instY, "SETUP IS LIVE!", fb.RGB(92, 240, 148), 1)
			c.DrawText(rx, instY+11, "USE YOUR PHONE FOR", pal.TextPrimary, 1)
			c.DrawText(rx, instY+22, "GAMES & SETTINGS", pal.TextSecondary, 1)

			credY := instY + 35
			c.FillRect(rx, credY, rw, 29, pal.HeaderBg)
			c.DrawRect(rx, credY, rw, 29, fb.RGB(92, 224, 136))
			c.DrawText(rx+6, credY+6, "LIVE:", pal.TextMuted, 1)
			c.DrawText(rx+38, credY+6, "10.42.0.1", fb.RGB(154, 255, 194), 1)
			c.DrawText(rx+6, credY+17, "PRESS [B] WHEN DONE", pal.TextSecondary, 1)
		case showPortalQR:
			c.DrawText(rx, instY, "STEP 2: OPEN SETUP", fb.RGB(122, 248, 168), 1)
			if phoneJoined {
				c.DrawText(rx, instY+11, "WIFI JOINED! NOW SCAN", pal.TextPrimary, 1)
			} else {
				c.DrawText(rx, instY+11, "SCAN NEW QR CODE TO", pal.TextPrimary, 1)
			}
			c.DrawText(rx, instY+22, "OPEN SETUP PAGE", pal.TextSecondary, 1)

			credY := instY + 35
			c.FillRect(rx, credY, rw, 29, fb.RGB(14, 44, 28))
			c.DrawRect(rx, credY, rw, 29, fb.RGB(92, 240, 148))
			c.DrawText(rx+6, credY+6, "OPEN:", fb.RGB(142, 232, 176), 1)
			c.DrawText(rx+38, credY+6, "10.42.0.1", pal.TextPrimary, 1)
			c.DrawText(rx+6, credY+17, "OR TAP PHONE POPUP", fb.RGB(154, 255, 194), 1)
		default:
			c.DrawText(rx, instY, "STEP 1: JOIN WIFI", pal.TextPrimary, 1)
			c.DrawText(rx, instY+11, "SCAN QR, TAP JOIN", pal.TextMuted, 1)

			credY := instY + 23
			c.FillRect(rx, credY, rw, 41, pal.HeaderBg)
			c.DrawRect(rx, credY, rw, 41, pal.PanelDivider)
			c.DrawText(rx+6, credY+5, "WIFI:", pal.TextMuted, 1)
			c.DrawText(rx+38, credY+5, truncateUpper(snap.SSID, 19), pal.TextPrimary, 1)
			c.DrawText(rx+6, credY+17, "PASS:", pal.TextMuted, 1)
			c.DrawText(rx+38, credY+17, truncateUpper(snap.Password, 19), fb.RGB(190, 240, 210), 1)
			c.DrawText(rx+6, credY+29, "ADDR:", pal.TextMuted, 1)
			c.DrawText(rx+38, credY+29, "10.42.0.1", pal.TextSecondary, 1)
		}
	default:
		c.DrawText(rx, ry, "LOCAL DEV MODE", pal.TextPrimary, 1)
		c.DrawText(rx, ry+12, "SCAN QR OR OPEN:", pal.TextMuted, 1)
		shortURL := strings.TrimPrefix(snap.PortalURL, "http://")
		c.DrawText(rx, ry+25, truncateUpper(shortURL, 26), pal.TextSecondary, 1)
	}

	// Live telemetry box on bottom-right.
	liveY := ry + 88
	liveH := 60
	c.FillRect(rx, liveY, rw, liveH, pal.HeaderBg)
	liveBorder := pal.PanelDivider
	if snap.State == parentconn.StatePortalActive || snap.State == parentconn.StatePhoneJoined {
		liveBorder = fb.RGB(92, 224, 136)
	}
	c.DrawRect(rx, liveY, rw, liveH, liveBorder)

	statusLine := "WAITING FOR PHONE..."
	statusCol := pal.TextMuted
	switch snap.State {
	case parentconn.StatePhoneJoined:
		statusLine = "JOINED! SCAN STEP 2 QR"
		statusCol = fb.RGB(130, 248, 176)
	case parentconn.StatePortalActive:
		statusLine = "PHONE CONTROL LIVE!"
		statusCol = fb.RGB(92, 240, 148)
	case parentconn.StateError:
		statusLine = "CHECK LOGS / RETRY"
		statusCol = fb.RGB(255, 136, 162)
	}
	c.DrawText(rx+6, liveY+6, truncateUpper(statusLine, 26), statusCol, 1)

	if snap.LastEvent != "" {
		c.DrawText(rx+6, liveY+19, "> "+truncateUpper(snap.LastEvent, 24), pal.TextPrimary, 1)
	} else {
		c.DrawText(rx+6, liveY+19, "OFFLINE ON EXIT", pal.TextMuted, 1)
	}

	clockLine := "CLK " + snap.ConsoleTime
	if snap.ClockSynced {
		clockLine += " OK"
	}
	c.DrawText(rx+6, liveY+33, truncateUpper(clockLine, 26), pal.TextSecondary, 1)

	if snap.SessionRemaining > 0 {
		mins := int(snap.SessionRemaining / time.Minute)
		secs := int((snap.SessionRemaining % time.Minute) / time.Second)
		timerLine := fmt.Sprintf("SESSION %02d:%02d", mins, secs)
		c.DrawText(rx+6, liveY+46, timerLine, fb.RGB(255, 214, 118), 1)
	} else {
		idleM := int(snap.IdleRemaining / time.Minute)
		idleS := int((snap.IdleRemaining % time.Minute) / time.Second)
		c.DrawText(rx+6, liveY+46, fmt.Sprintf("AUTO-OFF %d:%02d", idleM, idleS), pal.TextMuted, 1)
	}

	// Footer hint bar.
	footerY := py + panelH - 18
	c.FillRect(px+1, footerY-1, panelW-2, 1, pal.PanelDivider)
	hint := "[A] SWITCH QR   [B/M] TURN OFF WIFI"
	if snap.IsLocalDev {
		hint = "[B/M] CLOSE CONSOLE SETUP"
	}
	drawCenteredPromptText(c, px, panelW, footerY+5, hint, pal.TextMuted)
}

func drawSetupStepStrip(c *fb.Canvas, x, y, w int, showStep2, phoneJoined, portalLive, flash bool, pal artwork.ThemePalette) {
	const pillH = 14
	gap := 12
	p1W := (w - gap) / 2
	p2W := w - gap - p1W
	p2X := x + p1W + gap

	// Pill 1: Wi-Fi step
	p1Label := "1 WIFI"
	p1Bg := pal.HeaderBg
	p1Bdr := pal.PanelDivider
	p1Txt := pal.TextMuted
	switch {
	case phoneJoined:
		p1Label = "1 WIFI OK"
		p1Bg = fb.RGB(16, 62, 36)
		p1Bdr = fb.RGB(92, 240, 148)
		p1Txt = fb.RGB(148, 255, 190)
	case !showStep2:
		p1Bg = pal.RowSelBg
		p1Bdr = pal.RowSelBorder
		p1Txt = pal.TextPrimary
	}
	c.FillRect(x, y, p1W, pillH, p1Bg)
	c.DrawRect(x, y, p1W, pillH, p1Bdr)
	c.DrawText(x+(p1W-(len(p1Label)*6-1))/2, y+4, p1Label, p1Txt, 1)

	// Arrow between steps
	arrowCol := pal.TextMuted
	if phoneJoined || showStep2 {
		arrowCol = fb.RGB(122, 248, 168)
	}
	c.DrawText(x+p1W+3, y+4, ">", arrowCol, 1)

	// Pill 2: Setup portal step
	p2Label := "2 SETUP"
	p2Bg := pal.HeaderBg
	p2Bdr := pal.PanelDivider
	p2Txt := pal.TextMuted
	switch {
	case portalLive:
		p2Label = "2 LIVE OK"
		p2Bg = fb.RGB(18, 76, 44)
		p2Bdr = fb.RGB(92, 240, 148)
		p2Txt = fb.RGB(154, 255, 194)
	case showStep2:
		p2Bg = fb.RGB(26, 98, 56)
		p2Bdr = fb.RGB(122, 255, 174)
		p2Txt = pal.TextPrimary
		if flash {
			p2Bg = fb.RGB(72, 232, 136)
			p2Bdr = fb.RGB(216, 255, 230)
			p2Txt = fb.RGB(8, 28, 16)
		}
	}
	c.FillRect(p2X, y, p2W, pillH, p2Bg)
	c.DrawRect(p2X, y, p2W, pillH, p2Bdr)
	c.DrawText(p2X+(p2W-(len(p2Label)*6-1))/2, y+4, p2Label, p2Txt, 1)
}

func drawQRCard(c *fb.Canvas, x, y, boxSize int, m *qr.Matrix, pal artwork.ThemePalette) {
	drawQRCardStyled(c, x, y, boxSize, m, pal, false, false)
}

func drawQRCardStyled(c *fb.Canvas, x, y, boxSize int, m *qr.Matrix, pal artwork.ThemePalette, step2, flash bool) {
	bg := pal.QRBg
	if bg == (fb.Color{}) {
		bg = fb.RGB(255, 255, 255)
	}
	fg := pal.QRModule
	if fg == (fb.Color{}) {
		fg = fb.RGB(0, 0, 0)
	}
	eye := pal.QRFinder
	if eye == (fb.Color{}) {
		eye = fg
	}
	// Outer themed bezel outside the quiet zone so camera scanners keep a clean 4-module quiet zone.
	bezel := pal.PanelBorder
	if step2 {
		bezel = fb.RGB(92, 240, 148)
		if flash {
			bezel = fb.RGB(186, 255, 212)
		}
		c.DrawRect(x-2, y-2, boxSize+4, boxSize+4, bezel)
	}
	c.DrawRect(x-1, y-1, boxSize+2, boxSize+2, bezel)
	c.FillRect(x, y, boxSize, boxSize, bg)
	if m == nil || m.Size <= 0 {
		return
	}
	// Guarantee at least a 4-module quiet zone around the QR matrix.
	totalMods := m.Size + 8
	scale := max(boxSize/totalMods, 1)
	qrPix := m.Size * scale
	ox := x + (boxSize-qrPix)/2
	oy := y + (boxSize-qrPix)/2

	for my := 0; my < m.Size; my++ {
		for mx := 0; mx < m.Size; mx++ {
			if m.At(mx, my) {
				col := fg
				if isQRFinderEye(mx, my, m.Size) {
					col = eye
				}
				c.FillRect(ox+mx*scale, oy+my*scale, scale, scale, col)
			}
		}
	}
}

func isQRFinderEye(x, y, size int) bool {
	inTL := x >= 2 && x <= 4 && y >= 2 && y <= 4
	inTR := x >= size-5 && x <= size-3 && y >= 2 && y <= 4
	inBL := x >= 2 && x <= 4 && y >= size-5 && y <= size-3
	return inTL || inTR || inBL
}

func truncateUpper(s string, maxChars int) string {
	u := strings.ToUpper(strings.TrimSpace(s))
	if len(u) <= maxChars {
		return u
	}
	if maxChars <= 2 {
		return u[:maxChars]
	}
	return u[:maxChars-2] + ".."
}
