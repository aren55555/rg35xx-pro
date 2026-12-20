package main

import (
	"encoding/json"
	"fmt"
	"image"
	_ "image/png"
	"math"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

const minLibraryShelfSlots = 3

// libraryEntry represents one slot on the GAYMBOIII horizontal cartridge shelf
// (either an installed playable game or an empty "COMING SOON" cartridge slot).
type libraryEntry struct {
	ID         string
	Title      string
	BundlePath string
	Cover      *fb.Canvas // 96x72 pre-rendered pixel-art cartridge cover
	ComingSoon bool
}

type gameManifestJSON struct {
	ID         string `json:"id"`
	Title      string `json:"title"`
	Entrypoint string `json:"entrypoint"`
}

// discoverLibraryEntries scans gamesDir for installed game bundles (games/<id>/manifest.json + elm.js),
// falling back to fallbackGame if gamesDir has no games, and pads up to minLibraryShelfSlots with
// "COMING SOON" slots so the handheld always presents a crisp multi-cartridge console shelf.
func discoverLibraryEntries(gamesDir, fallbackGame string) []libraryEntry {
	var games []libraryEntry

	if gamesDir != "" {
		if entries, err := os.ReadDir(gamesDir); err == nil {
			for _, ent := range entries {
				if !ent.IsDir() || strings.HasPrefix(ent.Name(), ".") {
					continue
				}
				subDir := filepath.Join(gamesDir, ent.Name())
				id := ent.Name()
				title := prettyTitleFromID(id)
				entryFile := "elm.js"

				if raw, err := os.ReadFile(filepath.Join(subDir, "manifest.json")); err == nil {
					var m gameManifestJSON
					if json.Unmarshal(raw, &m) == nil {
						if strings.TrimSpace(m.ID) != "" {
							id = strings.TrimSpace(m.ID)
						}
						if strings.TrimSpace(m.Title) != "" {
							title = strings.TrimSpace(m.Title)
						}
						if strings.TrimSpace(m.Entrypoint) != "" {
							entryFile = strings.TrimSpace(m.Entrypoint)
						}
					}
				}

				bundlePath := filepath.Join(subDir, entryFile)
				if info, err := os.Stat(bundlePath); err != nil || info.IsDir() {
					continue
				}

				games = append(games, libraryEntry{
					ID:         id,
					Title:      title,
					BundlePath: bundlePath,
					Cover:      loadOrRenderCover(subDir, id, title),
				})
			}
		}
	}

	// Deterministic ordering: mount-diablo first (flagship), then alphabetical by title/ID.
	sort.Slice(games, func(i, j int) bool {
		if games[i].ID == "mount-diablo" && games[j].ID != "mount-diablo" {
			return true
		}
		if games[j].ID == "mount-diablo" && games[i].ID != "mount-diablo" {
			return false
		}
		ti, tj := strings.ToLower(games[i].Title), strings.ToLower(games[j].Title)
		if ti != tj {
			return ti < tj
		}
		return games[i].ID < games[j].ID
	})

	if len(games) == 0 && fallbackGame != "" {
		if info, err := os.Stat(fallbackGame); err == nil && !info.IsDir() {
			dir := filepath.Dir(fallbackGame)
			id := filepath.Base(dir)
			title := prettyTitleFromID(id)
			if raw, err := os.ReadFile(filepath.Join(dir, "manifest.json")); err == nil {
				var m gameManifestJSON
				if json.Unmarshal(raw, &m) == nil && strings.TrimSpace(m.Title) != "" {
					title = strings.TrimSpace(m.Title)
				}
			}
			games = append(games, libraryEntry{
				ID:         id,
				Title:      title,
				BundlePath: fallbackGame,
				Cover:      loadOrRenderCover(dir, id, title),
			})
		}
	}

	// Pad up to 3 slots with subtle "COMING SOON" cartridge shells.
	for len(games) < minLibraryShelfSlots {
		games = append(games, libraryEntry{
			ID:         fmt.Sprintf("coming-soon-%d", len(games)+1),
			Title:      "COMING SOON",
			ComingSoon: true,
		})
	}
	return games
}

func prettyTitleFromID(id string) string {
	switch strings.ToLower(strings.TrimSpace(id)) {
	case "mount-diablo", "mt-diablo":
		return "Mt. Diablo"
	}
	parts := strings.Split(strings.ReplaceAll(id, "_", "-"), "-")
	for i, p := range parts {
		if len(p) > 0 {
			parts[i] = strings.ToUpper(p[:1]) + p[1:]
		}
	}
	title := strings.TrimSpace(strings.Join(parts, " "))
	if title == "" {
		return "Game"
	}
	return title
}

// libraryUI holds interactive selection state and renders the 384x240 GAYMBOIII Game Library Browser.
type libraryUI struct {
	entries      []libraryEntry
	selected     int
	scrollOffset int

	prevLeft  bool
	prevRight bool
	prevL1    bool
	prevR1    bool
	prevA     bool
	prevStart bool

	toastText  string
	toastUntil time.Time
	tick       int
}

func newLibraryUI(entries []libraryEntry) *libraryUI {
	return &libraryUI{
		entries: entries,
	}
}

// SyncButtons snapshots currently held buttons so returning from a game or closing the OS menu
// never accidentally triggers an immediate launch or scroll.
func (l *libraryUI) SyncButtons(in sdl.InputState) {
	l.prevLeft = in.Left
	l.prevRight = in.Right
	l.prevL1 = in.L1
	l.prevR1 = in.R1
	l.prevA = in.A
	l.prevStart = in.Start
}

// HandleInput processes D-pad/L1/R1/A/Start on the Library screen and returns a non-nil *libraryEntry
// when the player launches an installed game.
func (l *libraryUI) HandleInput(in sdl.InputState, uiSynth *audio.Synth, now time.Time) *libraryEntry {
	leftEdge := (in.Left && !l.prevLeft) || (in.L1 && !l.prevL1)
	rightEdge := (in.Right && !l.prevRight) || (in.R1 && !l.prevR1)
	launchEdge := (in.A && !l.prevA) || (in.Start && !l.prevStart && !in.Select)
	l.SyncButtons(in)

	if len(l.entries) == 0 {
		return nil
	}

	if leftEdge {
		if l.selected > 0 {
			l.selected--
			l.keepVisible()
			l.toastText = ""
			if uiSynth != nil {
				uiSynth.Play("ui_move")
			}
		} else if uiSynth != nil {
			uiSynth.Play("ui_locked")
		}
	} else if rightEdge {
		if l.selected < len(l.entries)-1 {
			l.selected++
			l.keepVisible()
			l.toastText = ""
			if uiSynth != nil {
				uiSynth.Play("ui_move")
			}
		} else if uiSynth != nil {
			uiSynth.Play("ui_locked")
		}
	}

	if launchEdge {
		ent := &l.entries[l.selected]
		if ent.ComingSoon {
			l.toastText = "MORE GAMES COMING SOON!"
			l.toastUntil = now.Add(1800 * time.Millisecond)
			if uiSynth != nil {
				uiSynth.Play("ui_locked")
			}
			return nil
		}
		if uiSynth != nil {
			uiSynth.Play("ui_launch")
		}
		return ent
	}
	return nil
}

func (l *libraryUI) keepVisible() {
	if l.selected < l.scrollOffset {
		l.scrollOffset = l.selected
	}
	if l.selected >= l.scrollOffset+minLibraryShelfSlots {
		l.scrollOffset = l.selected - minLibraryShelfSlots + 1
	}
	maxOff := len(l.entries) - minLibraryShelfSlots
	if maxOff < 0 {
		maxOff = 0
	}
	if l.scrollOffset > maxOff {
		l.scrollOffset = maxOff
	}
	if l.scrollOffset < 0 {
		l.scrollOffset = 0
	}
}

// Draw renders the dark-purple GAYMBOIII Game Library Browser onto the 384x240 framebuffer.
func (l *libraryUI) Draw(c *fb.Canvas, menu *sysMenu, now time.Time) {
	if c == nil {
		return
	}
	l.tick++
	c.Alpha = 255

	// 1. Deep obsidian-violet studio backdrop matching bootlogo.bmp & shutdown.png.
	drawLibraryBackdrop(c)

	// 2. Top console header band with mini 3D purple G emblem + GAYMBOIII + live Battery badge.
	c.FillRect(0, 0, c.Width, 25, fb.RGB(22, 12, 48))
	c.FillRect(0, 25, c.Width, 1, fb.RGB(116, 66, 224))
	drawMiniEmblemG(c, 10, 6)
	c.DrawText(27, 9, "GAYMBOIII", fb.RGB(242, 234, 255), 1)
	c.FillRect(87, 7, 49, 11, fb.RGB(44, 22, 92))
	c.DrawRect(87, 7, 49, 11, fb.RGB(116, 72, 206))
	c.DrawText(91, 9, "LIBRARY", fb.RGB(198, 174, 248), 1)

	if menu != nil && menu.batteryPct >= 0 {
		menu.drawBatteryBadge(c, c.Width-10, 8)
	}

	// 3. Horizontal cartridge shelf (3 visible cards, perfectly centered across 384px).
	const (
		cardW  = 108
		cardH  = 124
		cardG  = 12
		startX = 18 // 18 + 3*108 + 2*12 + 18 = 384
		baseY  = 42
	)

	// Subtle shelf rail behind the cartridges.
	c.FillRect(12, baseY+cardH-12, c.Width-24, 2, fb.RGB(42, 22, 84))

	// Scroll chevron hints if > 3 slots exist.
	if l.scrollOffset > 0 {
		c.DrawText(5, baseY+cardH/2-4, "<", fb.RGB(186, 148, 255), 1)
	}
	if l.scrollOffset+minLibraryShelfSlots < len(l.entries) {
		c.DrawText(c.Width-11, baseY+cardH/2-4, ">", fb.RGB(186, 148, 255), 1)
	}

	pulse := 0.5 + 0.5*math.Sin(float64(l.tick)*0.11)

	for slot := 0; slot < minLibraryShelfSlots; slot++ {
		idx := l.scrollOffset + slot
		if idx >= len(l.entries) {
			break
		}
		ent := l.entries[idx]
		cx := startX + slot*(cardW+cardG)
		selected := idx == l.selected
		cy := baseY
		if selected {
			cy -= 5
		}
		drawCartridgeCard(c, cx, cy, cardW, cardH, ent, selected, pulse)
	}

	// 4. Selected-slot action dock (y=178..208).
	const dockX, dockY, dockW, dockH = 18, 177, 348, 30
	c.FillRect(dockX, dockY, dockW, dockH, fb.RGB(20, 11, 44))
	c.DrawRect(dockX, dockY, dockW, dockH, fb.RGB(76, 44, 146))

	if len(l.entries) > 0 {
		sel := l.entries[l.selected]
		if now.Before(l.toastUntil) && l.toastText != "" {
			tw := len(l.toastText)*6 - 1
			c.DrawText(dockX+(dockW-tw)/2, dockY+11, l.toastText, fb.RGB(236, 184, 255), 1)
		} else if sel.ComingSoon {
			c.DrawText(dockX+12, dockY+11, "EMPTY CARTRIDGE SLOT", fb.RGB(144, 124, 192), 1)
			badge := "COMING SOON"
			bw := len(badge)*6 - 1
			c.DrawText(dockX+dockW-12-bw, dockY+11, badge, fb.RGB(116, 94, 168), 1)
		} else {
			titleUp := strings.ToUpper(sel.Title)
			c.DrawText(dockX+12, dockY+11, titleUp, fb.RGB(248, 244, 255), 1)

			// Glowing [A] PLAY CTA button pill.
			const pillW, pillH = 74, 18
			px := dockX + dockW - pillW - 8
			py := dockY + (dockH-pillH)/2
			c.FillRect(px, py, pillW, pillH, fb.RGB(106, 52, 214))
			c.DrawRect(px, py, pillW, pillH, fb.RGB(218, 190, 255))
			cta := "[A] PLAY"
			cw := len(cta)*6 - 1
			c.DrawText(px+(pillW-cw)/2, py+5, cta, fb.RGB(255, 252, 255), 1)
		}
	}

	// 5. Footer controls hint bar (y=215..240).
	c.FillRect(0, 216, c.Width, 1, fb.RGB(44, 24, 88))
	hint := "[< >] BROWSE   [A] PLAY   [M] OS MENU"
	hw := len(hint)*6 - 1
	c.DrawText((c.Width-hw)/2, 224, hint, fb.RGB(142, 120, 198), 1)
}

func drawLibraryBackdrop(c *fb.Canvas) {
	const cx, cy = 192.0, 112.0
	for y := 0; y < c.Height; y++ {
		vy := float64(y) / float64(max(c.Height-1, 1))
		dy := (float64(y) - cy) / 132.0
		dy2 := dy * dy
		rowOff := y * c.Width * 4
		for x := 0; x < c.Width; x++ {
			dx := (float64(x) - cx) / 210.0
			dist := math.Sqrt(dx*dx + dy2)
			glow := 1.0 - dist*0.88
			if glow < 0 {
				glow = 0
			}
			glow *= glow

			r := splashLerpU8(10, 34, glow) + uint8((1.0-vy)*2.0)
			g := splashLerpU8(5, 16, glow)
			b := splashLerpU8(22, 74, glow) + uint8((1.0-vy)*6.0)
			idx := rowOff + x*4
			c.Pix[idx] = r
			c.Pix[idx+1] = g
			c.Pix[idx+2] = b
			c.Pix[idx+3] = 255
		}
	}
}

func drawMiniEmblemG(c *fb.Canvas, x, y int) {
	// Crisp 12x12 mini dark-purple & chrome 'G' icon matching the 3D boot monolith.
	c.FillRect(x, y, 12, 12, fb.RGB(44, 20, 96))
	c.DrawRect(x, y, 12, 12, fb.RGB(162, 112, 255))
	c.FillRect(x+2, y+2, 8, 2, fb.RGB(218, 186, 255)) // top bar
	c.FillRect(x+2, y+2, 2, 8, fb.RGB(168, 118, 255)) // left spine
	c.FillRect(x+2, y+8, 8, 2, fb.RGB(142, 84, 240))  // bottom bar
	c.FillRect(x+8, y+5, 2, 5, fb.RGB(238, 232, 255)) // chrome right hook
	c.FillRect(x+6, y+5, 4, 2, fb.RGB(238, 232, 255)) // chrome crossbar
}

func drawCartridgeCard(c *fb.Canvas, x, y, w, h int, ent libraryEntry, selected bool, pulse float64) {
	// Drop shadow underneath the cartridge.
	shadowOff := 3
	if selected {
		shadowOff = 6
	}
	c.FillRect(x+4, y+shadowOff, w, h, fb.Color{R: 4, G: 2, B: 10, A: 175})

	// Cartridge shell colors.
	shellBg := fb.RGB(24, 13, 52)
	shellBorder := fb.RGB(72, 42, 136)
	ridgeCol := fb.RGB(42, 24, 86)
	if ent.ComingSoon {
		shellBg = fb.RGB(17, 10, 36)
		shellBorder = fb.RGB(50, 30, 94)
		ridgeCol = fb.RGB(30, 17, 62)
	}
	if selected {
		if ent.ComingSoon {
			shellBg = fb.RGB(26, 15, 56)
			shellBorder = fb.RGB(124, 84, 210)
		} else {
			shellBg = fb.RGB(38, 20, 82)
			shellBorder = fb.RGB(
				splashLerpU8(178, 234, pulse),
				splashLerpU8(134, 210, pulse),
				255,
			)
			// Outer royal-purple glow halo around selected playable cartridge.
			c.DrawRect(x-1, y-1, w+2, h+2, fb.Color{R: 152, G: 94, B: 255, A: 190})
		}
	}

	c.FillRect(x, y, w, h, shellBg)
	c.DrawRect(x, y, w, h, shellBorder)

	// Retro handheld cartridge grip ridges across the top bezel.
	for i := 0; i < 3; i++ {
		ry := y + 4 + i*3
		c.FillRect(x+8, ry, w-16, 1, ridgeCol)
	}

	// Cover art inset window (96x72).
	const artW, artH = 96, 72
	artX := x + (w-artW)/2
	artY := y + 16
	if ent.ComingSoon {
		c.FillRect(artX, artY, artW, artH, fb.RGB(12, 7, 26))
		c.DrawRect(artX, artY, artW, artH, fb.RGB(44, 26, 84))
		// Subtle centered mystery cartridge emblem.
		qCol := fb.RGB(76, 52, 134)
		if selected {
			qCol = fb.RGB(142, 104, 224)
		}
		qW := (1*6 - 1) * 3
		c.DrawText(artX+(artW-qW)/2, artY+22, "?", qCol, 3)
	} else if ent.Cover != nil {
		blitCanvas(c, ent.Cover, artX, artY)
		border := fb.RGB(92, 58, 168)
		if selected {
			border = fb.RGB(214, 186, 255)
		}
		c.DrawRect(artX-1, artY-1, artW+2, artH+2, border)
	}

	// Title label centered in the lower cartridge nameplate.
	label := strings.ToUpper(ent.Title)
	if len(label) > 15 {
		label = label[:15]
	}
	lw := len(label)*6 - 1
	labelCol := fb.RGB(178, 162, 218)
	if ent.ComingSoon {
		labelCol = fb.RGB(96, 78, 146)
		if selected {
			labelCol = fb.RGB(154, 128, 218)
		}
	} else if selected {
		labelCol = fb.RGB(255, 252, 255)
	}
	c.DrawText(x+(w-lw)/2, y+96, label, labelCol, 1)

	// Sub-tag pill at the bottom of the cartridge.
	sub := "CARTRIDGE"
	subCol := fb.RGB(118, 94, 178)
	if ent.ComingSoon {
		sub = "LOCKED SLOT"
		subCol = fb.RGB(74, 58, 118)
	} else if selected {
		sub = "READY"
		subCol = fb.RGB(156, 236, 188)
	}
	sw := len(sub)*6 - 1
	c.DrawText(x+(w-sw)/2, y+110, sub, subCol, 1)

	// Small upward pointer triangle under the selected card.
	if selected {
		midX := x + w/2
		py := y + h + 4
		col := fb.RGB(186, 144, 255)
		if ent.ComingSoon {
			col = fb.RGB(112, 80, 184)
		}
		c.FillRect(midX-1, py, 3, 1, col)
		c.FillRect(midX-3, py+1, 7, 1, col)
		c.FillRect(midX-5, py+2, 11, 1, col)
	}
}

func blitCanvas(dst, src *fb.Canvas, dx, dy int) {
	if dst == nil || src == nil {
		return
	}
	for sy := 0; sy < src.Height; sy++ {
		ty := dy + sy
		if ty < 0 || ty >= dst.Height {
			continue
		}
		for sx := 0; sx < src.Width; sx++ {
			tx := dx + sx
			if tx < 0 || tx >= dst.Width {
				continue
			}
			sIdx := (sy*src.Width + sx) * 4
			dIdx := (ty*dst.Width + tx) * 4
			dst.Pix[dIdx] = src.Pix[sIdx]
			dst.Pix[dIdx+1] = src.Pix[sIdx+1]
			dst.Pix[dIdx+2] = src.Pix[sIdx+2]
			dst.Pix[dIdx+3] = 255
		}
	}
}

// loadOrRenderCover loads games/<id>/cover.png if present (scaled cleanly to 96x72),
// otherwise generates bespoke pixel-art cartridge cover art.
func loadOrRenderCover(gameDir, id, title string) *fb.Canvas {
	const cw, ch = 96, 72
	if f, err := os.Open(filepath.Join(gameDir, "cover.png")); err == nil {
		defer func() { _ = f.Close() }()
		if img, _, decErr := image.Decode(f); decErr == nil {
			b := img.Bounds()
			if b.Dx() > 0 && b.Dy() > 0 {
				out := fb.New(cw, ch)
				for y := 0; y < ch; y++ {
					sy := b.Min.Y + (y*b.Dy())/ch
					for x := 0; x < cw; x++ {
						sx := b.Min.X + (x*b.Dx())/cw
						r, g, bl, _ := img.At(sx, sy).RGBA()
						out.SetPixel(x, y, fb.RGB(uint8(r>>8), uint8(g>>8), uint8(bl>>8)))
					}
				}
				return out
			}
		}
	}

	c := fb.New(cw, ch)
	if strings.Contains(strings.ToLower(id+" "+title), "diablo") {
		renderMtDiabloCover(c)
		return c
	}

	// Generic dark-purple cartridge cover with monogram for future games.
	for y := 0; y < ch; y++ {
		t := float64(y) / float64(ch-1)
		c.FillRect(0, y, cw, 1, fb.RGB(
			splashLerpU8(34, 16, t),
			splashLerpU8(16, 8, t),
			splashLerpU8(86, 42, t),
		))
	}
	mono := "?"
	if len(title) > 0 {
		mono = strings.ToUpper(title[:1])
	}
	mw := (len(mono)*6 - 1) * 4
	c.DrawText((cw-mw)/2+1, 22, mono, fb.RGB(20, 8, 48), 4)
	c.DrawText((cw-mw)/2, 20, mono, fb.RGB(238, 224, 255), 4)
	return c
}

// renderMtDiabloCover paints a crisp 96x72 miniature pixel-art cover for Mt. Diablo
// (twilight indigo sky, pixel stars, glowing golden moon, twin peaks with fiery summit, amber horizon).
func renderMtDiabloCover(c *fb.Canvas) {
	w, h := c.Width, c.Height
	c.Alpha = 255

	// Twilight sky gradient.
	for y := 0; y < h; y++ {
		t := float64(y) / float64(max(h-1, 1))
		r := splashLerpU8(14, 52, t*t)
		g := splashLerpU8(14, 22, t)
		b := splashLerpU8(42, 74, 1-math.Abs(t-0.55)*1.3)
		c.FillRect(0, y, w, 1, fb.RGB(r, g, b))
	}

	// Crisp pixel stars.
	stars := [][2]int{
		{8, 7}, {20, 12}, {33, 6}, {48, 10}, {62, 6}, {86, 9},
		{14, 21}, {40, 18}, {56, 19}, {84, 22},
	}
	for i, st := range stars {
		col := fb.RGB(236, 240, 255)
		if i%3 == 0 {
			col = fb.RGB(255, 224, 130)
		}
		c.SetPixel(st[0], st[1], col)
	}

	// Glowing golden moon.
	c.FillCircle(74, 17, 7, fb.RGB(255, 208, 92))
	c.FillCircle(74, 17, 5, fb.RGB(255, 238, 174))

	// Distant ridges.
	drawSplashMountain(c, 20, 56, 44, 22, fb.RGB(30, 30, 60), fb.RGB(48, 50, 92))
	drawSplashMountain(c, 78, 56, 44, 24, fb.RGB(30, 30, 60), fb.RGB(48, 50, 92))

	// Iconic twin peaks of Mt. Diablo.
	drawSplashMountain(c, 38, 60, 50, 34, fb.RGB(22, 18, 40), fb.RGB(74, 46, 86))
	drawSplashMountain(c, 60, 60, 44, 29, fb.RGB(18, 14, 34), fb.RGB(62, 36, 74))

	// Fiery summit ember.
	c.FillCircle(38, 27, 3, fb.RGB(255, 114, 40))
	c.FillCircle(38, 27, 1, fb.RGB(255, 234, 136))

	// Ground bar + amber horizon line.
	c.FillRect(0, 59, w, h-59, fb.RGB(14, 10, 26))
	c.FillRect(0, 59, w, 2, fb.RGB(246, 176, 52))
}
