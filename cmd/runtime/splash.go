package main

import (
	"math"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/fb"
)

// drawLoadingSplash renders an instant Mount Diablo pixel-art boot/loading frame
// directly onto the 384x240 software canvas before Node/V8 + Elm finishes starting.
func drawLoadingSplash(c *fb.Canvas, title, subtitle string) {
	if c == nil || c.Width <= 0 || c.Height <= 0 {
		return
	}
	w, h := c.Width, c.Height
	c.Alpha = 255

	// Deep twilight sky gradient (midnight indigo -> warm volcano dusk).
	for y := range h {
		t := float64(y) / float64(max(h-1, 1))
		r := splashLerpU8(12, 46, t*t)
		g := splashLerpU8(16, 22, t)
		b := splashLerpU8(38, 62, 1-math.Abs(t-0.55)*1.4)
		c.FillRect(0, y, w, 1, fb.RGB(r, g, b))
	}

	// Deterministic pixel stars across the upper sky.
	stars := [][2]int{
		{28, 18}, {68, 30}, {108, 14}, {154, 24}, {210, 16}, {254, 28}, {304, 19}, {352, 26},
		{46, 50}, {132, 44}, {238, 46}, {330, 52}, {18, 72}, {364, 68}, {186, 36}, {288, 38},
	}
	for i, st := range stars {
		sx := (st[0] * w) / 384
		sy := (st[1] * h) / 240
		col := fb.RGB(235, 240, 255)
		if i%3 == 0 {
			col = fb.RGB(255, 224, 130)
		}
		c.SetPixel(sx, sy, col)
		if i%4 == 0 {
			c.SetPixel(sx+1, sy, fb.RGB(150, 170, 210))
		}
	}

	// Glowing golden moon behind the twin peaks.
	moonX := (294 * w) / 384
	moonY := (56 * h) / 240
	c.FillCircle(moonX, moonY, 16, fb.RGB(255, 214, 102))
	c.FillCircle(moonX, moonY, 13, fb.RGB(255, 238, 172))

	// Distant ridge silhouettes.
	drawSplashMountain(c, (86*w)/384, (166*h)/240, (176*w)/384, (74*h)/240, fb.RGB(28, 30, 56), fb.RGB(44, 48, 84))
	drawSplashMountain(c, (304*w)/384, (166*h)/240, (182*w)/384, (78*h)/240, fb.RGB(28, 30, 56), fb.RGB(44, 48, 84))

	// Mount Diablo iconic twin peaks in foreground.
	mainPeakX := (158 * w) / 384
	baseY := (192 * h) / 240
	mainHeight := (108 * h) / 240
	drawSplashMountain(c, mainPeakX, baseY, (206*w)/384, mainHeight, fb.RGB(22, 20, 38), fb.RGB(66, 44, 76))
	drawSplashMountain(c, (236*w)/384, baseY, (192*w)/384, (96*h)/240, fb.RGB(18, 16, 32), fb.RGB(58, 36, 68))

	// Subtle fiery summit glow at the main peak.
	summitY := baseY - mainHeight + 2
	c.FillCircle(mainPeakX, summitY, 5, fb.RGB(255, 118, 42))
	c.FillCircle(mainPeakX, summitY, 2, fb.RGB(255, 228, 118))

	// Foreground ground bar + amber horizon line.
	groundY := (190 * h) / 240
	c.FillRect(0, groundY, w, h-groundY, fb.RGB(12, 12, 22))
	c.FillRect(0, groundY, w, 2, fb.RGB(240, 168, 48))

	// Crisp shadowed pixel title centered above the horizon.
	if title != "" {
		titleScale := 3
		titleW := (len(title)*6 - 1) * titleScale
		if titleW > w-16 {
			titleScale = 2
			titleW = (len(title)*6 - 1) * titleScale
		}
		titleX := (w - titleW) / 2
		titleY := (136 * h) / 240
		c.DrawText(titleX+1, titleY+1, title, fb.RGB(14, 8, 22), titleScale)
		c.DrawText(titleX, titleY, title, fb.RGB(255, 204, 54), titleScale)
	}

	// Subtitle centered inside the lower bar.
	if subtitle != "" {
		subW := len(subtitle)*6 - 1
		subX := (w - subW) / 2
		subY := (208 * h) / 240
		c.DrawText(subX, subY, subtitle, fb.RGB(184, 198, 224), 1)
	}
}

// drawThemedLoadingSplash renders the unified colorway-matched GAYMBOIII OS loading screen
// shown for every game while Node/V8 initializes the Elm bundle or a native cartridge boots.
// When cover is provided, it showcases the cartridge's 96x72 pixel-art load-in artwork at crisp 2x scale.
func drawThemedLoadingSplash(c *fb.Canvas, title, subtitle string, cover *fb.Canvas, pal artwork.ThemePalette) {
	if c == nil || c.Width <= 0 || c.Height <= 0 {
		return
	}
	drawLibraryBackdrop(c, pal)
	w, h := c.Width, c.Height
	c.Alpha = 255

	// Top GAYMBOIII OS header bar so loading is unmistakably part of the console OS.
	c.FillRect(0, 0, w, 25, pal.HeaderBg)
	c.FillRect(0, 25, w, 1, pal.HeaderRule)
	drawMiniEmblemG(c, 10, 6, pal)
	c.DrawText(27, 9, "GAYMBOIII OS", pal.TextPrimary, 1)
	const badge = "CARTRIDGE"
	badgeW := len(badge)*6 + 7
	c.FillRect(w-10-badgeW, 7, badgeW, 11, pal.PillBg)
	c.DrawRect(w-10-badgeW, 7, badgeW, 11, pal.PillBorder)
	c.DrawText(w-10-badgeW+4, 9, badge, pal.PillText, 1)

	if cover != nil && cover.Width > 0 && cover.Height > 0 {
		// Showcase the cartridge's pixel-art load-in artwork at crisp integer 2x (192x144 for 96x72 cover).
		scale := 2
		for scale > 1 && (cover.Width*scale > w-32 || cover.Height*scale > h-92) {
			scale--
		}
		artW, artH := cover.Width*scale, cover.Height*scale
		artX := (w - artW) / 2
		artY := 38

		// Framed GAYMBOIII OS artwork showcase bezel with drop shadow & colorway halo.
		const pad = 5
		fx, fy := artX-pad, artY-pad
		fw, fh := artW+pad*2, artH+pad*2
		c.FillRect(fx+4, fy+5, fw, fh, fb.Color{R: 3, G: 2, B: 6, A: 185})
		c.DrawRect(fx-1, fy-1, fw+2, fh+2, pal.CardSelHalo)
		c.FillRect(fx, fy, fw, fh, pal.CardSelBg)
		c.FillRect(fx+1, fy+1, fw-2, 1, pal.PanelSheen)
		c.FillRect(fx+1, fy+1, 1, fh-2, pal.PanelSheen)
		c.DrawRect(fx, fy, fw, fh, pal.CTABorder)

		// Recessed inner artwork pocket.
		c.FillRect(artX-2, artY-2, artW+4, artH+4, pal.EmptyWellBg)
		c.DrawRect(artX-2, artY-2, artW+4, artH+4, pal.CardBorder)
		blitCanvasScaled(c, cover, artX, artY, scale)

		if title != "" {
			titleScale := 2
			tw := (len(title)*6 - 1) * titleScale
			if tw > w-24 {
				titleScale = 1
				tw = (len(title)*6 - 1) * titleScale
			}
			tx := (w - tw) / 2
			ty := fy + fh + 7
			c.DrawText(tx+1, ty+2, title, pal.ShadowTint, titleScale)
			c.DrawText(tx, ty, title, pal.TextPrimary, titleScale)
		}
		if subtitle != "" {
			sw := len(subtitle)*6 - 1
			pw := sw + 14
			px := (w - pw) / 2
			py := h - 26
			c.FillRect(px, py, pw, 13, pal.PillBg)
			c.DrawRect(px, py, pw, 13, pal.PillBorder)
			c.DrawText((w-sw)/2, py+3, subtitle, pal.PillText, 1)
		}
		return
	}

	if title != "" {
		scale := 3
		tw := (len(title)*6 - 1) * scale
		if tw > w-24 {
			scale = 2
			tw = (len(title)*6 - 1) * scale
		}
		tx := (w - tw) / 2
		ty := h/2 - 14
		c.DrawText(tx+1, ty+2, title, pal.ShadowTint, scale)
		c.DrawText(tx, ty, title, pal.TextPrimary, scale)
	}
	if subtitle != "" {
		sw := len(subtitle)*6 - 1
		c.DrawText((w-sw)/2, h/2+24, subtitle, pal.PillText, 1)
	}
}

func blitCanvasScaled(dst, src *fb.Canvas, dx, dy, scale int) {
	if dst == nil || src == nil || scale <= 0 {
		return
	}
	for sy := range src.Height {
		for sx := range src.Width {
			sIdx := (sy*src.Width + sx) * 4
			r, g, b := src.Pix[sIdx], src.Pix[sIdx+1], src.Pix[sIdx+2]
			baseX := dx + sx*scale
			baseY := dy + sy*scale
			for oy := range scale {
				ty := baseY + oy
				if ty < 0 || ty >= dst.Height {
					continue
				}
				rowOff := ty * dst.Width * 4
				for ox := range scale {
					tx := baseX + ox
					if tx < 0 || tx >= dst.Width {
						continue
					}
					dIdx := rowOff + tx*4
					dst.Pix[dIdx] = r
					dst.Pix[dIdx+1] = g
					dst.Pix[dIdx+2] = b
					dst.Pix[dIdx+3] = 255
				}
			}
		}
	}
}

func drawSplashMountain(c *fb.Canvas, peakX, baseY, halfW, height int, body, highlight fb.Color) {
	for dy := range height {
		span := (halfW * dy) / max(height, 1)
		y := baseY - height + dy
		c.FillRect(peakX-span, y, span*2+1, 1, body)
		litW := max(1, span/4)
		c.FillRect(peakX-span, y, litW, 1, highlight)
	}
}

func splashLerpU8(a, b uint8, t float64) uint8 {
	if t < 0 {
		t = 0
	} else if t > 1 {
		t = 1
	}
	return uint8(math.Round(float64(a) + (float64(b)-float64(a))*t))
}
