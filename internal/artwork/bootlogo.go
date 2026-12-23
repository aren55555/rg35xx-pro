// Package artwork renders GAYMBOIII Silkscreen boot/shutdown graphics and defines the 5 system colorways.
package artwork

import (
	"bytes"
	_ "embed"
	"encoding/binary"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"math"

	"golang.org/x/image/font"
	"golang.org/x/image/font/opentype"
	"golang.org/x/image/math/fixed"

	"github.com/aren55555/rg35xx-pro/internal/fb"
)

// BootLogoWidth and BootLogoHeight match the RG35XX Pro's 640x480 IPS panel.
const (
	BootLogoWidth  = 640
	BootLogoHeight = 480
)

//go:embed fonts/Silkscreen-Regular.ttf
var silkscreenRegularTTF []byte

// BootLogoOptions configures text and colorway rendered onto the 640x480 boot/shutdown screen.
type BootLogoOptions struct {
	Title    string
	Subtitle string
	Tagline  string
	Theme    ThemeID // defaults to ThemePurple
}

// RenderBootLogo renders the 640x480 vintage GAYMBOIII splash screen in the selected colorway
// using the embedded Google Fonts Silkscreen TrueType typeface.
func RenderBootLogo(opts BootLogoOptions) (*image.RGBA, error) {
	if opts.Title == "" {
		opts.Title = "GaymBoiii"
	}
	if opts.Subtitle == "" {
		opts.Subtitle = "BOOTING..."
	}
	if opts.Tagline == "" {
		opts.Tagline = "Created by arenpatel.com"
	}
	pal := ThemeByID(opts.Theme)

	regFont, err := opentype.Parse(silkscreenRegularTTF)
	if err != nil {
		return nil, fmt.Errorf("parse Silkscreen-Regular.ttf: %w", err)
	}

	c := fb.New(BootLogoWidth, BootLogoHeight)

	// 1. Deep studio backdrop with soft radial spotlight in the active colorway.
	drawHeritageBackdrop(c, pal)

	// 2. Vintage 3D isometric monolith 'G' in colorway + Brushed Chrome Silver.
	drawCobaltIsometricG(c, BootLogoWidth/2, 158, pal)

	// 3. SEGA-style metallic chrome wordmark rendered in Silkscreen Regular for crisp, open letterforms.
	if err := drawSilkscreenWordmark(c, regFont, opts.Title, 276, pal); err != nil {
		return nil, err
	}

	// 4. Crisp Silkscreen Regular subtitle & hardware tagline.
	if err := drawSilkscreenFooter(c, regFont, opts.Subtitle, opts.Tagline, pal); err != nil {
		return nil, err
	}

	img := image.NewRGBA(image.Rect(0, 0, BootLogoWidth, BootLogoHeight))
	copy(img.Pix, c.Pix)
	return img, nil
}

// RenderBootLogoBMP renders the boot screen and encodes it as a 640x480 24-bit uncompressed BMP
// (921,654 bytes — exact format required by muOS / Allwinner H700 at /mnt/boot/bootlogo.bmp).
func RenderBootLogoBMP(opts BootLogoOptions) ([]byte, error) {
	img, err := RenderBootLogo(opts)
	if err != nil {
		return nil, err
	}
	return EncodeBMP24(img), nil
}

// EncodePNG encodes img into PNG bytes for local previewing.
func EncodePNG(img image.Image) ([]byte, error) {
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		return nil, fmt.Errorf("encode png: %w", err)
	}
	return buf.Bytes(), nil
}

func drawHeritageBackdrop(c *fb.Canvas, pal ThemePalette) {
	const cx, cy = 320.0, 210.0
	for y := 0; y < c.Height; y++ {
		vy := float64(y) / float64(c.Height-1)
		for x := 0; x < c.Width; x++ {
			dx := (float64(x) - cx) / 340.0
			dy := (float64(y) - cy) / 250.0
			dist := math.Sqrt(dx*dx + dy*dy)
			glow := math.Max(0, 1.0-dist*0.92)
			glow *= glow

			r := pal.BgBase[0] + glow*pal.BgGlow[0] + (1.0-vy)*pal.BgTopTint[0]
			g := pal.BgBase[1] + glow*pal.BgGlow[1] + (1.0-vy)*pal.BgTopTint[1]
			b := pal.BgBase[2] + glow*pal.BgGlow[2] + (1.0-vy)*pal.BgTopTint[2]
			c.SetPixel(x, y, fb.RGB(clampU8(r), clampU8(g), clampU8(b)))
		}
	}
}

type box3D struct {
	x0, y0, z0 float64
	x1, y1, z1 float64
	top        fb.Color
	left       fb.Color
	right      fb.Color
}

type pt2 struct {
	x, y float64
}

func drawCobaltIsometricG(c *fb.Canvas, centerX, centerY int, pal ThemePalette) {
	purpleTop, purpleLeft, purpleRight := pal.MonoTop, pal.MonoLeft, pal.MonoRight
	steelTop, steelLeft, steelRight := pal.MonoSteelTop, pal.MonoSteelLeft, pal.MonoSteelRight
	deepTop, deepLeft, deepRight := pal.MonoDeepTop, pal.MonoDeepLeft, pal.MonoDeepRight

	// Soft elliptical floor shadow beneath the 3D monolith.
	for dy := -16; dy <= 16; dy++ {
		for dx := -74; dx <= 74; dx++ {
			nx := float64(dx) / 74.0
			ny := float64(dy) / 16.0
			d := nx*nx + ny*ny
			if d <= 1.0 {
				alpha := uint8(math.Round((1.0 - d) * 130.0))
				c.SetPixel(centerX+dx, centerY+76+dy, fb.Color{R: pal.ShadowTint.R, G: pal.ShadowTint.G, B: pal.ShadowTint.B, A: alpha})
			}
		}
	}

	const depth = 1.65
	boxes := []box3D{
		{0, 0, 0, 1.25, 5.0, depth, purpleTop, purpleLeft, purpleRight},
		{1.25, 0, 0, 5.0, 1.2, depth, deepTop, deepLeft, deepRight},
		{2.45, 1.85, 0, 3.8, 2.7, depth, steelTop, steelLeft, steelRight},
		{3.8, 1.2, 0, 5.0, 2.7, depth, steelTop, steelLeft, steelRight},
		{3.8, 3.4, 0, 5.0, 3.8, depth, deepTop, deepLeft, deepRight},
		{1.25, 3.8, 0, 5.0, 5.0, depth, purpleTop, purpleLeft, purpleRight},
	}

	const scale = 22.5
	project := func(x, y, z float64) pt2 {
		lx := x - 2.5
		ly := y - 2.5
		lz := z - depth*0.5
		sx := float64(centerX) + (lx*0.92-lz*0.62)*scale
		sy := float64(centerY) + (lx*0.24+lz*0.44-ly*0.98)*scale
		return pt2{x: sx, y: sy}
	}

	for _, b := range boxes {
		front := []pt2{
			project(b.x0, b.y0, b.z1),
			project(b.x1, b.y0, b.z1),
			project(b.x1, b.y1, b.z1),
			project(b.x0, b.y1, b.z1),
		}
		right := []pt2{
			project(b.x1, b.y0, b.z1),
			project(b.x1, b.y0, b.z0),
			project(b.x1, b.y1, b.z0),
			project(b.x1, b.y1, b.z1),
		}
		top := []pt2{
			project(b.x0, b.y1, b.z1),
			project(b.x1, b.y1, b.z1),
			project(b.x1, b.y1, b.z0),
			project(b.x0, b.y1, b.z0),
		}

		fillQuad(c, right, b.right)
		fillQuad(c, front, b.left)
		fillQuad(c, top, b.top)

		edgeDark := fb.Color{R: 8, G: 14, B: 30, A: 180}
		edgeHi := fb.Color{R: 255, G: 255, B: 255, A: 110}
		strokePoly(c, right, edgeDark)
		strokePoly(c, front, edgeDark)
		strokePoly(c, top, edgeDark)
		c.DrawLine(int(math.Round(top[0].x)), int(math.Round(top[0].y)), int(math.Round(top[1].x)), int(math.Round(top[1].y)), edgeHi)
	}
}

func rasterizeCrispMask(fnt *opentype.Font, text string, sizePt float64) (*image.Alpha, int, int, error) {
	face, err := opentype.NewFace(fnt, &opentype.FaceOptions{
		Size:    sizePt,
		DPI:     72,
		Hinting: font.HintingFull,
	})
	if err != nil {
		return nil, 0, 0, fmt.Errorf("create font face (%.1fpt): %w", sizePt, err)
	}
	defer func() { _ = face.Close() }()

	bounds, adv := font.BoundString(face, text)
	minX := bounds.Min.X.Floor()
	maxX := bounds.Max.X.Ceil()
	minY := bounds.Min.Y.Floor()
	maxY := bounds.Max.Y.Ceil()

	w := max(maxX-minX, adv.Ceil()) + 8
	h := maxY - minY + 8
	if w < 1 {
		w = 1
	}
	if h < 1 {
		h = 1
	}

	dst := image.NewAlpha(image.Rect(0, 0, w, h))
	d := &font.Drawer{
		Dst:  dst,
		Src:  image.NewUniform(color.Alpha{A: 255}),
		Face: face,
		Dot:  fixed.P(4-minX, 4-minY),
	}
	d.DrawString(text)

	// Snap to crisp pixel edges and tighten bounding box around lit pixels.
	bMinX, bMinY := w, h
	bMaxX, bMaxY := -1, -1
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			if dst.AlphaAt(x, y).A >= 128 {
				dst.SetAlpha(x, y, color.Alpha{A: 255})
				if x < bMinX {
					bMinX = x
				}
				if y < bMinY {
					bMinY = y
				}
				if x > bMaxX {
					bMaxX = x
				}
				if y > bMaxY {
					bMaxY = y
				}
			} else {
				dst.SetAlpha(x, y, color.Alpha{A: 0})
			}
		}
	}
	if bMaxX < bMinX || bMaxY < bMinY {
		return image.NewAlpha(image.Rect(0, 0, 1, 1)), 1, 1, nil
	}

	tightW := bMaxX - bMinX + 1
	tightH := bMaxY - bMinY + 1
	tight := image.NewAlpha(image.Rect(0, 0, tightW, tightH))
	for y := range tightH {
		for x := range tightW {
			tight.SetAlpha(x, y, dst.AlphaAt(bMinX+x, bMinY+y))
		}
	}
	return tight, tightW, tightH, nil
}

func drawSilkscreenWordmark(c *fb.Canvas, regFont *opentype.Font, title string, topY int, pal ThemePalette) error {
	// Pick largest crisp pixel-grid Silkscreen Regular size (multiples of 8pt) that fits 640px.
	sizePt := 64.0
	var mask *image.Alpha
	var wordW, wordH int
	for sizePt >= 24.0 {
		var err error
		mask, wordW, wordH, err = rasterizeCrispMask(regFont, title, sizePt)
		if err != nil {
			return err
		}
		if wordW <= c.Width-100 {
			break
		}
		sizePt -= 8.0
	}

	startX := (c.Width - wordW) / 2
	pad := 5
	isLit := func(x, y int) bool {
		if x < 0 || y < 0 || x >= wordW || y >= wordH {
			return false
		}
		return mask.AlphaAt(x, y).A > 0
	}

	// 1. Deep drop shadow (+4, +4).
	shadowCol := fb.Color{R: pal.ShadowTint.R, G: pal.ShadowTint.G, B: pal.ShadowTint.B, A: 220}
	for y := 0; y < wordH; y++ {
		for x := 0; x < wordW; x++ {
			if isLit(x, y) {
				c.SetPixel(startX+x+4, topY+y+4, shadowCol)
			}
		}
	}

	// 2. Crisp 2px outer outline (keeps counters like M, B, O wide open).
	purpleOuter := pal.WordOuter
	purpleRim := pal.WordRim
	for y := -pad; y < wordH+pad; y++ {
		for x := -pad; x < wordW+pad; x++ {
			if isLit(x, y) {
				continue
			}
			near := false
			nearTop := false
			for dy := -2; dy <= 2 && !near; dy++ {
				for dx := -2; dx <= 2; dx++ {
					if dx*dx+dy*dy <= 5 && isLit(x+dx, y+dy) {
						near = true
						if dy > 0 {
							nearTop = true
						}
						break
					}
				}
			}
			if near {
				col := purpleOuter
				if nearTop && y < wordH/2 {
					col = purpleRim
				}
				c.SetPixel(startX+x, topY+y, col)
			}
		}
	}

	// 3. Smooth metallic chrome gradient (pure white top -> tinted midpoint -> colorway chrome bottom).
	for y := 0; y < wordH; y++ {
		t := float64(y) / float64(max(wordH-1, 1))
		var core fb.Color
		if t < 0.50 {
			k := t / 0.50
			core = fb.RGB(lerpU8(255, pal.WordMid.R, k), lerpU8(255, pal.WordMid.G, k), lerpU8(255, pal.WordMid.B, k))
		} else {
			k := (t - 0.50) / 0.50
			core = fb.RGB(lerpU8(pal.WordMid.R, pal.WordBot.R, k), lerpU8(pal.WordMid.G, pal.WordBot.G, k), lerpU8(pal.WordMid.B, pal.WordBot.B, k))
		}
		for x := 0; x < wordW; x++ {
			if isLit(x, y) {
				c.SetPixel(startX+x, topY+y, core)
			}
		}
	}

	// Crisp Silkscreen 'TM' superscript right of the wordmark.
	if err := drawSilkscreenText(c, regFont, "TM", 10.0, startX+wordW+8, topY+2, pal.WordTM, false); err != nil {
		return err
	}
	return nil
}

func drawSilkscreenFooter(c *fb.Canvas, regFont *opentype.Font, subtitle, tagline string, pal ThemePalette) error {
	if subtitle != "" {
		mask, w, _, err := rasterizeCrispMask(regFont, subtitle, 18.0)
		if err != nil {
			return err
		}
		sx := (c.Width - w) / 2
		blitMask(c, mask, sx+2, 378+2, pal.ShadowTint)
		blitMask(c, mask, sx, 378, pal.SubText)
	}
	if tagline != "" {
		mask, w, _, err := rasterizeCrispMask(regFont, tagline, 12.0)
		if err != nil {
			return err
		}
		sx := (c.Width - w) / 2
		blitMask(c, mask, sx, 430, pal.TagText)
	}
	return nil
}

func drawSilkscreenText(c *fb.Canvas, fnt *opentype.Font, text string, sizePt float64, x, y int, col fb.Color, shadow bool) error {
	mask, _, _, err := rasterizeCrispMask(fnt, text, sizePt)
	if err != nil {
		return err
	}
	if shadow {
		blitMask(c, mask, x+2, y+2, fb.RGB(4, 8, 22))
	}
	blitMask(c, mask, x, y, col)
	return nil
}

func blitMask(c *fb.Canvas, mask *image.Alpha, dstX, dstY int, col fb.Color) {
	b := mask.Bounds()
	for y := 0; y < b.Dy(); y++ {
		for x := 0; x < b.Dx(); x++ {
			if mask.AlphaAt(b.Min.X+x, b.Min.Y+y).A > 0 {
				c.SetPixel(dstX+x, dstY+y, col)
			}
		}
	}
}

func fillQuad(c *fb.Canvas, pts []pt2, col fb.Color) {
	if len(pts) != 4 {
		return
	}
	fillTriangle(c, pts[0], pts[1], pts[2], col)
	fillTriangle(c, pts[0], pts[2], pts[3], col)
}

func fillTriangle(c *fb.Canvas, a, b, d pt2, col fb.Color) {
	minX := max(0, int(math.Floor(math.Min(a.x, math.Min(b.x, d.x)))))
	maxX := min(c.Width-1, int(math.Ceil(math.Max(a.x, math.Max(b.x, d.x)))))
	minY := max(0, int(math.Floor(math.Min(a.y, math.Min(b.y, d.y)))))
	maxY := min(c.Height-1, int(math.Ceil(math.Max(a.y, math.Max(b.y, d.y)))))

	edge := func(p0, p1 pt2, px, py float64) float64 {
		return (px-p0.x)*(p1.y-p0.y) - (py-p0.y)*(p1.x-p0.x)
	}
	area := edge(a, b, d.x, d.y)
	if math.Abs(area) < 1e-6 {
		return
	}
	sign := 1.0
	if area < 0 {
		sign = -1.0
	}

	for y := minY; y <= maxY; y++ {
		py := float64(y) + 0.5
		for x := minX; x <= maxX; x++ {
			px := float64(x) + 0.5
			if edge(a, b, px, py)*sign >= -0.01 &&
				edge(b, d, px, py)*sign >= -0.01 &&
				edge(d, a, px, py)*sign >= -0.01 {
				c.SetPixel(x, y, col)
			}
		}
	}
}

func strokePoly(c *fb.Canvas, pts []pt2, col fb.Color) {
	for i := range pts {
		p0 := pts[i]
		p1 := pts[(i+1)%len(pts)]
		c.DrawLine(
			int(math.Round(p0.x)), int(math.Round(p0.y)),
			int(math.Round(p1.x)), int(math.Round(p1.y)),
			col,
		)
	}
}

func lerpU8(a, b uint8, t float64) uint8 {
	if t < 0 {
		t = 0
	} else if t > 1 {
		t = 1
	}
	return uint8(math.Round(float64(a) + (float64(b)-float64(a))*t))
}

func clampU8(v float64) uint8 {
	if v < 0 {
		return 0
	}
	if v > 255 {
		return 255
	}
	return uint8(math.Round(v))
}

// EncodeBMP24 encodes a 640x480 RGBA image into a standard bottom-up 24-bit uncompressed BGR BMP.
func EncodeBMP24(img *image.RGBA) []byte {
	const (
		fileHeaderSize = 14
		infoHeaderSize = 40
	)
	w := img.Bounds().Dx()
	h := img.Bounds().Dy()
	rowBytes := ((w*3 + 3) / 4) * 4
	pixelDataSize := rowBytes * h
	fileSize := fileHeaderSize + infoHeaderSize + pixelDataSize

	buf := bytes.NewBuffer(make([]byte, 0, fileSize))

	// BITMAPFILEHEADER (14 bytes)
	buf.WriteString("BM")
	_ = binary.Write(buf, binary.LittleEndian, uint32(fileSize))
	_ = binary.Write(buf, binary.LittleEndian, uint16(0))
	_ = binary.Write(buf, binary.LittleEndian, uint16(0))
	_ = binary.Write(buf, binary.LittleEndian, uint32(fileHeaderSize+infoHeaderSize))

	// BITMAPINFOHEADER (40 bytes)
	_ = binary.Write(buf, binary.LittleEndian, uint32(infoHeaderSize))
	_ = binary.Write(buf, binary.LittleEndian, int32(w))
	_ = binary.Write(buf, binary.LittleEndian, int32(h))
	_ = binary.Write(buf, binary.LittleEndian, uint16(1))
	_ = binary.Write(buf, binary.LittleEndian, uint16(24))
	_ = binary.Write(buf, binary.LittleEndian, uint32(0))
	_ = binary.Write(buf, binary.LittleEndian, uint32(pixelDataSize))
	_ = binary.Write(buf, binary.LittleEndian, int32(2835))
	_ = binary.Write(buf, binary.LittleEndian, int32(2835))
	_ = binary.Write(buf, binary.LittleEndian, uint32(0))
	_ = binary.Write(buf, binary.LittleEndian, uint32(0))

	row := make([]byte, rowBytes)
	for dy := h - 1; dy >= 0; dy-- {
		for dx := range w {
			offSrc := img.PixOffset(img.Bounds().Min.X+dx, img.Bounds().Min.Y+dy)
			offDst := dx * 3
			row[offDst] = img.Pix[offSrc+2]   // B
			row[offDst+1] = img.Pix[offSrc+1] // G
			row[offDst+2] = img.Pix[offSrc]   // R
		}
		buf.Write(row)
	}

	return buf.Bytes()
}
