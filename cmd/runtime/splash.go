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

// drawThemedLoadingSplash renders the cartridge load-in screen shown while Node/V8
// initializes the Elm bundle or a native cartridge boots.
// When cover is provided, the cartridge artwork takes the full screen with zero OS
// header or system text overlays (aspect-preserving full-height nearest-neighbor fill
// with seamless row edge-bleed to the screen edges).
func drawThemedLoadingSplash(c *fb.Canvas, title, subtitle string, cover *fb.Canvas, pal artwork.ThemePalette) {
	if c == nil || c.Width <= 0 || c.Height <= 0 {
		return
	}
	w, h := c.Width, c.Height
	c.Alpha = 255

	if cover != nil && cover.Width > 0 && cover.Height > 0 {
		blitCoverFullStage(c, cover)
		return
	}

	// Fallback when a game provides no cover artwork at all.
	drawLibraryBackdrop(c, pal)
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

// blitCoverFullStage scales src nearest-neighbor to fill dst's full height (or width
// if wider than dst's aspect ratio) centered on screen, and clamps outer edge pixels
// horizontally/vertically so the cartridge's own colors & horizon lines bleed seamlessly
// edge-to-edge without stretching circles or cropping artwork.
func blitCoverFullStage(dst, src *fb.Canvas) {
	if dst == nil || src == nil || dst.Width <= 0 || dst.Height <= 0 || src.Width <= 0 || src.Height <= 0 {
		return
	}
	dw, dh := dst.Width, dst.Height
	sw, sh := src.Width, src.Height

	// Compute aspect-preserving target rectangle that touches at least one full screen dimension.
	var artW, artH int
	if sw*dh <= dw*sh {
		artH = dh
		artW = max(1, (sw*dh+sh/2)/sh)
	} else {
		artW = dw
		artH = max(1, (sh*dw+sw/2)/sw)
	}
	offX := (dw - artW) / 2
	offY := (dh - artH) / 2

	for ty := range dh {
		var sy int
		switch {
		case ty < offY:
			sy = 0
		case ty >= offY+artH:
			sy = sh - 1
		default:
			sy = ((ty - offY) * sh) / artH
		}
		srcRow := sy * sw * 4
		dstRow := ty * dw * 4

		for tx := range dw {
			var sx int
			switch {
			case tx < offX:
				sx = 0
			case tx >= offX+artW:
				sx = sw - 1
			default:
				sx = ((tx - offX) * sw) / artW
			}
			sIdx := srcRow + sx*4
			dIdx := dstRow + tx*4
			dst.Pix[dIdx] = src.Pix[sIdx]
			dst.Pix[dIdx+1] = src.Pix[sIdx+1]
			dst.Pix[dIdx+2] = src.Pix[sIdx+2]
			dst.Pix[dIdx+3] = 255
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
