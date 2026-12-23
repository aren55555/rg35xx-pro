// Package fb provides a pure-Go RGBA8888 software framebuffer and 5x7 pixel font renderer.
package fb

import "unicode"

// Color is an RGBA8888 pixel color.
type Color struct {
	R, G, B, A uint8
}

// RGB returns an opaque Color.
func RGB(r, g, b uint8) Color {
	return Color{R: r, G: g, B: b, A: 255}
}

// Canvas is a pure-Go RGBA8888 software framebuffer suitable for crisp pixel art
// scaled via SDL2 nearest-neighbor textures and deterministic headless tests.
type Canvas struct {
	Width  int
	Height int
	Pix    []byte
	Alpha  uint8
}

// New creates a new RGBA8888 Canvas with Alpha=255.
func New(width, height int) *Canvas {
	return &Canvas{
		Width:  width,
		Height: height,
		Pix:    make([]byte, width*height*4),
		Alpha:  255,
	}
}

// Clear fills the entire framebuffer with c (ignoring Canvas.Alpha).
func (c *Canvas) Clear(col Color) {
	for i := 0; i < len(c.Pix); i += 4 {
		c.Pix[i] = col.R
		c.Pix[i+1] = col.G
		c.Pix[i+2] = col.B
		c.Pix[i+3] = col.A
	}
}

// SetPixel blends col at (x, y) modulated by Canvas.Alpha.
func (c *Canvas) SetPixel(x, y int, col Color) {
	if x < 0 || y < 0 || x >= c.Width || y >= c.Height {
		return
	}
	alpha := (uint32(col.A) * uint32(c.Alpha)) / 255
	if alpha == 0 {
		return
	}
	idx := (y*c.Width + x) * 4
	if alpha == 255 {
		c.Pix[idx] = col.R
		c.Pix[idx+1] = col.G
		c.Pix[idx+2] = col.B
		c.Pix[idx+3] = 255
		return
	}
	inv := 255 - alpha
	c.Pix[idx] = uint8((uint32(col.R)*alpha + uint32(c.Pix[idx])*inv) / 255)
	c.Pix[idx+1] = uint8((uint32(col.G)*alpha + uint32(c.Pix[idx+1])*inv) / 255)
	c.Pix[idx+2] = uint8((uint32(col.B)*alpha + uint32(c.Pix[idx+2])*inv) / 255)
	c.Pix[idx+3] = 255
}

// At returns the RGBA pixel at (x, y), or transparent zero if out of bounds.
func (c *Canvas) At(x, y int) Color {
	if x < 0 || y < 0 || x >= c.Width || y >= c.Height {
		return Color{}
	}
	idx := (y*c.Width + x) * 4
	return Color{R: c.Pix[idx], G: c.Pix[idx+1], B: c.Pix[idx+2], A: c.Pix[idx+3]}
}

// FillRect fills a rectangle [x, x+w) x [y, y+h).
func (c *Canvas) FillRect(x, y, w, h int, col Color) {
	if w <= 0 || h <= 0 {
		return
	}
	x0 := max(0, x)
	y0 := max(0, y)
	x1 := min(c.Width, x+w)
	y1 := min(c.Height, y+h)
	if x0 >= x1 || y0 >= y1 {
		return
	}
	if col.A == 255 && c.Alpha == 255 {
		stride := c.Width * 4
		for py := y0; py < y1; py++ {
			off := py*stride + x0*4
			end := py*stride + x1*4
			for idx := off; idx < end; idx += 4 {
				c.Pix[idx] = col.R
				c.Pix[idx+1] = col.G
				c.Pix[idx+2] = col.B
				c.Pix[idx+3] = 255
			}
		}
		return
	}
	for py := y0; py < y1; py++ {
		for px := x0; px < x1; px++ {
			c.SetPixel(px, py, col)
		}
	}
}

// DrawRect strokes a 1px rectangle outline.
func (c *Canvas) DrawRect(x, y, w, h int, col Color) {
	if w <= 0 || h <= 0 {
		return
	}
	c.FillRect(x, y, w, 1, col)
	c.FillRect(x, y+h-1, w, 1, col)
	c.FillRect(x, y, 1, h, col)
	c.FillRect(x+w-1, y, 1, h, col)
}

// DrawLine draws a 1px Bresenham line from (x0, y0) to (x1, y1).
func (c *Canvas) DrawLine(x0, y0, x1, y1 int, col Color) {
	dx := absInt(x1 - x0)
	dy := -absInt(y1 - y0)
	sx := -1
	if x0 < x1 {
		sx = 1
	}
	sy := -1
	if y0 < y1 {
		sy = 1
	}
	err := dx + dy
	for {
		c.SetPixel(x0, y0, col)
		if x0 == x1 && y0 == y1 {
			break
		}
		e2 := 2 * err
		if e2 >= dy {
			err += dy
			x0 += sx
		}
		if e2 <= dx {
			err += dx
			y0 += sy
		}
	}
}

// FillCircle fills a circle centered at (cx, cy) with radius r.
func (c *Canvas) FillCircle(cx, cy, r int, col Color) {
	if r <= 0 {
		return
	}
	r2 := r * r
	for dy := -r; dy <= r; dy++ {
		for dx := -r; dx <= r; dx++ {
			if dx*dx+dy*dy <= r2 {
				c.SetPixel(cx+dx, cy+dy, col)
			}
		}
	}
}

// DrawText renders ASCII text in uppercase using the crisp 5x7 pixel font at integer scale >= 1.
func (c *Canvas) DrawText(x, y int, text string, col Color, scale int) {
	c.drawText(x, y, text, col, scale, true)
}

// DrawTextMixed renders ASCII text preserving mixed case (uppercase and lowercase)
// in the crisp 5x7 pixel font at integer scale >= 1.
func (c *Canvas) DrawTextMixed(x, y int, text string, col Color, scale int) {
	c.drawText(x, y, text, col, scale, false)
}

func (c *Canvas) drawText(x, y int, text string, col Color, scale int, forceUpper bool) {
	if scale < 1 {
		scale = 1
	}
	cx := x
	for _, r := range text {
		lookup := r
		if forceUpper {
			lookup = unicode.ToUpper(r)
		}
		glyph, ok := font5x7[lookup]
		if !ok {
			glyph, ok = font5x7[unicode.ToUpper(r)]
		}
		if !ok {
			glyph = font5x7['?']
		}
		for row := range 7 {
			bits := glyph[row]
			for bit := range 5 {
				if bits&(1<<(4-bit)) != 0 {
					c.FillRect(cx+bit*scale, y+row*scale, scale, scale, col)
				}
			}
		}
		cx += 6 * scale
	}
}

// NonBlackPixels counts pixels with any non-zero RGB channel (useful in headless tests).
func (c *Canvas) NonBlackPixels() int {
	n := 0
	for i := 0; i < len(c.Pix); i += 4 {
		if c.Pix[i] != 0 || c.Pix[i+1] != 0 || c.Pix[i+2] != 0 {
			n++
		}
	}
	return n
}

func absInt(v int) int {
	if v < 0 {
		return -v
	}
	return v
}
