package renderer

import (
	"math"
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
)

type bakedSprite struct {
	w, h  int
	img   []fb.Color // A == 0 means transparent
	flash []fb.Color
}

// Renderer executes Mount Diablo's 6 Elm draw primitives onto a 384x240 RGBA framebuffer.
type Renderer struct {
	Canvas     *fb.Canvas
	sprites    map[string]bakedSprite
	colorCache map[string]fb.Color
}

// New creates a Renderer with a 384x240 software framebuffer.
func New() *Renderer {
	return &Renderer{
		Canvas:     fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight),
		sprites:    make(map[string]bakedSprite),
		colorCache: make(map[string]fb.Color, 64),
	}
}

// BakeSprites pre-bakes all ASCII pixel-art sprites and their #fcfcfc flash silhouettes.
func (r *Renderer) BakeSprites(sheet elmhost.SpriteSheet) {
	flashCol := fb.RGB(0xfc, 0xfc, 0xfc)
	for _, def := range sheet.Sprites {
		h := len(def.Rows)
		w := 0
		if h > 0 {
			w = len(def.Rows[0])
		}
		if w <= 0 || h <= 0 {
			continue
		}
		img := make([]fb.Color, w*h)
		flash := make([]fb.Color, w*h)
		for y, row := range def.Rows {
			for x := 0; x < len(row) && x < w; x++ {
				ch := row[x]
				if ch == '.' {
					continue
				}
				hexStr, ok := def.Pal[ch]
				if !ok {
					hexStr, ok = sheet.Palette[ch]
				}
				if !ok || hexStr == "" {
					continue
				}
				col := r.parseColor(hexStr)
				if col.A == 0 {
					continue
				}
				idx := y*w + x
				img[idx] = col
				flash[idx] = flashCol
			}
		}
		r.sprites[def.ID] = bakedSprite{w: w, h: h, img: img, flash: flash}
	}
}

// SpriteCount returns how many sprites are baked and ready for drawing.
func (r *Renderer) SpriteCount() int {
	return len(r.sprites)
}

// Render draws one Elm frame onto r.Canvas (mirrors platform/main.ts render()).
func (r *Renderer) Render(draws []elmhost.DrawCmd) {
	c := r.Canvas
	c.Alpha = 255
	c.Clear(fb.RGB(0, 0, 0))

	for i := range draws {
		d := &draws[i]
		switch d.Kind {
		case elmhost.CmdRect:
			w := int(math.Round(d.W))
			h := int(math.Round(d.H))
			if w <= 0 || h <= 0 {
				continue
			}
			c.FillRect(int(math.Round(d.X)), int(math.Round(d.Y)), w, h, r.parseColor(d.Color))

		case elmhost.CmdSprite:
			s, ok := r.sprites[d.Str]
			if !ok {
				continue
			}
			scale := d.Scale
			if scale <= 0 {
				scale = 1
			}
			w := float64(s.w) * scale
			h := float64(s.h) * scale
			var left, top int
			switch d.Anchor {
			case 0:
				left = int(math.Round(d.X))
				top = int(math.Round(d.Y))
			case 1:
				left = int(math.Round(d.X - w/2))
				top = int(math.Round(d.Y - h))
			default:
				left = int(math.Round(d.X - w/2))
				top = int(math.Round(d.Y - h/2))
			}
			pix := s.img
			if d.Flash {
				pix = s.flash
			}
			r.blitSprite(s.w, s.h, pix, left, top, scale, d.Flip)

		case elmhost.CmdText:
			scale := int(math.Round(d.Scale))
			if scale < 1 {
				scale = 1
			}
			text := strings.ToUpper(d.Str)
			width := (len(text)*6 - 1) * scale
			if len(text) == 0 {
				continue
			}
			cx := int(math.Round(d.X))
			switch d.Anchor {
			case 1:
				cx = int(math.Round(d.X - float64(width)/2))
			case 2:
				cx = int(math.Round(d.X)) - width
			}
			c.DrawText(cx, int(math.Round(d.Y)), text, r.parseColor(d.Color), scale)

		case elmhost.CmdCircle:
			r.drawPixelCircle(int(math.Round(d.X)), int(math.Round(d.Y)), d.W, r.parseColor(d.Color), d.Filled)

		case elmhost.CmdLine:
			t := int(math.Round(d.Scale))
			if t < 1 {
				t = 1
			}
			r.drawPixelLine(d.X, d.Y, d.W, d.H, t, r.parseColor(d.Color))

		case elmhost.CmdAlpha:
			a := d.W
			if a < 0 {
				a = 0
			} else if a > 1 {
				a = 1
			}
			c.Alpha = uint8(math.Round(a * 255))
		}
	}

	c.Alpha = 255
}

func (r *Renderer) blitSprite(sw, sh int, pix []fb.Color, left, top int, scale float64, flip bool) {
	c := r.Canvas
	intScale := int(math.Round(scale))
	if math.Abs(scale-float64(intScale)) < 1e-6 && intScale >= 1 {
		for sy := 0; sy < sh; sy++ {
			dy := top + sy*intScale
			if dy+intScale <= 0 || dy >= c.Height {
				continue
			}
			rowOff := sy * sw
			for sx := 0; sx < sw; sx++ {
				srcX := sx
				if flip {
					srcX = sw - 1 - sx
				}
				col := pix[rowOff+srcX]
				if col.A == 0 {
					continue
				}
				dx := left + sx*intScale
				if intScale == 1 {
					c.SetPixel(dx, dy, col)
				} else {
					c.FillRect(dx, dy, intScale, intScale, col)
				}
			}
		}
		return
	}

	// Non-integer scale nearest-neighbor fallback.
	dw := int(math.Round(float64(sw) * scale))
	dh := int(math.Round(float64(sh) * scale))
	if dw <= 0 || dh <= 0 {
		return
	}
	for py := 0; py < dh; py++ {
		dy := top + py
		if dy < 0 || dy >= c.Height {
			continue
		}
		sy := (py * sh) / dh
		rowOff := sy * sw
		for px := 0; px < dw; px++ {
			dx := left + px
			if dx < 0 || dx >= c.Width {
				continue
			}
			sx := (px * sw) / dw
			if flip {
				sx = sw - 1 - sx
			}
			col := pix[rowOff+sx]
			if col.A != 0 {
				c.SetPixel(dx, dy, col)
			}
		}
	}
}

func (r *Renderer) drawPixelCircle(cx, cy int, radius float64, col fb.Color, filled bool) {
	rr := int(math.Round(radius))
	if rr < 0 {
		rr = 0
	}
	if filled {
		for dy := -rr; dy <= rr; dy++ {
			dx := int(math.Floor(math.Sqrt(float64(rr*rr - dy*dy))))
			r.Canvas.FillRect(cx-dx, cy+dy, dx*2+1, 1, col)
		}
		return
	}
	lim := int(math.Ceil(float64(rr) * math.Sqrt2 / 2))
	for x := 0; x <= lim; x++ {
		y := int(math.Round(math.Sqrt(float64(rr*rr - x*x))))
		r.Canvas.SetPixel(cx+x, cy+y, col)
		r.Canvas.SetPixel(cx+y, cy+x, col)
		r.Canvas.SetPixel(cx-x, cy+y, col)
		r.Canvas.SetPixel(cx-y, cy+x, col)
		r.Canvas.SetPixel(cx+x, cy-y, col)
		r.Canvas.SetPixel(cx+y, cy-x, col)
		r.Canvas.SetPixel(cx-x, cy-y, col)
		r.Canvas.SetPixel(cx-y, cy-x, col)
	}
}

func (r *Renderer) drawPixelLine(x1, y1, x2, y2 float64, thickness int, col fb.Color) {
	steps := int(math.Max(math.Max(math.Abs(x2-x1), math.Abs(y2-y1)), 1))
	o := thickness / 2
	for i := 0; i <= steps; i++ {
		t := float64(i) / float64(steps)
		x := int(math.Round(x1 + (x2-x1)*t))
		y := int(math.Round(y1 + (y2-y1)*t))
		r.Canvas.FillRect(x-o, y-o, thickness, thickness, col)
	}
}

func (r *Renderer) parseColor(s string) fb.Color {
	if c, ok := r.colorCache[s]; ok {
		return c
	}
	c := decodeHexColor(s)
	r.colorCache[s] = c
	return c
}

func decodeHexColor(s string) fb.Color {
	hex := strings.TrimPrefix(strings.TrimSpace(s), "#")
	switch len(hex) {
	case 3:
		r := hexNib(hex[0]) * 17
		g := hexNib(hex[1]) * 17
		b := hexNib(hex[2]) * 17
		return fb.Color{R: r, G: g, B: b, A: 255}
	case 4:
		r := hexNib(hex[0]) * 17
		g := hexNib(hex[1]) * 17
		b := hexNib(hex[2]) * 17
		a := hexNib(hex[3]) * 17
		return fb.Color{R: r, G: g, B: b, A: a}
	case 6:
		r := hexNib(hex[0])<<4 | hexNib(hex[1])
		g := hexNib(hex[2])<<4 | hexNib(hex[3])
		b := hexNib(hex[4])<<4 | hexNib(hex[5])
		return fb.Color{R: r, G: g, B: b, A: 255}
	case 8:
		r := hexNib(hex[0])<<4 | hexNib(hex[1])
		g := hexNib(hex[2])<<4 | hexNib(hex[3])
		b := hexNib(hex[4])<<4 | hexNib(hex[5])
		a := hexNib(hex[6])<<4 | hexNib(hex[7])
		return fb.Color{R: r, G: g, B: b, A: a}
	default:
		return fb.RGB(255, 0, 255)
	}
}

func hexNib(b byte) uint8 {
	switch {
	case b >= '0' && b <= '9':
		return b - '0'
	case b >= 'a' && b <= 'f':
		return b - 'a' + 10
	case b >= 'A' && b <= 'F':
		return b - 'A' + 10
	default:
		return 0
	}
}
