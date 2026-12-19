package artwork

import (
	"bytes"
	"encoding/binary"
	"image/png"
	"testing"
)

func TestRenderBootLogoBMPAndPNG(t *testing.T) {
	img, err := RenderBootLogo(BootLogoOptions{
		Title:    "GaymBoiii",
		Subtitle: "BOOTING...",
		Tagline:  "Created by arenpatel.com",
	})
	if err != nil {
		t.Fatalf("RenderBootLogo failed: %v", err)
	}
	if img.Bounds().Dx() != BootLogoWidth || img.Bounds().Dy() != BootLogoHeight {
		t.Fatalf("got %dx%d, want %dx%d", img.Bounds().Dx(), img.Bounds().Dy(), BootLogoWidth, BootLogoHeight)
	}

	bmp := EncodeBMP24(img)
	const wantSize = 14 + 40 + BootLogoWidth*BootLogoHeight*3
	if len(bmp) != wantSize {
		t.Fatalf("BMP size = %d, want %d", len(bmp), wantSize)
	}
	if string(bmp[:2]) != "BM" {
		t.Fatalf("BMP magic = %q, want BM", string(bmp[:2]))
	}
	w := int32(binary.LittleEndian.Uint32(bmp[18:22]))
	h := int32(binary.LittleEndian.Uint32(bmp[22:26]))
	bpp := binary.LittleEndian.Uint16(bmp[28:30])
	if w != BootLogoWidth || h != BootLogoHeight || bpp != 24 {
		t.Fatalf("BMP header = %dx%d %dbpp, want 640x480 24bpp", w, h, bpp)
	}

	pngBytes, err := EncodePNG(img)
	if err != nil {
		t.Fatalf("EncodePNG failed: %v", err)
	}
	decoded, err := png.Decode(bytes.NewReader(pngBytes))
	if err != nil {
		t.Fatalf("png.Decode failed: %v", err)
	}
	if decoded.Bounds().Dx() != BootLogoWidth || decoded.Bounds().Dy() != BootLogoHeight {
		t.Fatalf("decoded PNG = %dx%d, want 640x480", decoded.Bounds().Dx(), decoded.Bounds().Dy())
	}

	// Verify exact horizontal centering (within 1.0px of 319.5) for all text bands.
	bands := []struct {
		name   string
		y0, y1 int
		isLit  func(r, g, b uint8) bool
	}{
		{"wordmark", 270, 340, func(r, g, b uint8) bool { return r > 180 && g > 170 && b > 240 }},
		{"subtitle", 370, 410, func(r, g, b uint8) bool { return r > 180 && g > 170 && b > 200 }},
		{"tagline", 422, 455, func(r, g, b uint8) bool { return r > 110 && g > 90 && b > 170 }},
	}
	const wantCenter = float64(BootLogoWidth-1) / 2.0
	for _, band := range bands {
		minX, maxX := BootLogoWidth, -1
		for y := band.y0; y < band.y1; y++ {
			for x := 30; x < BootLogoWidth-30; x++ {
				off := img.PixOffset(x, y)
				if band.isLit(img.Pix[off], img.Pix[off+1], img.Pix[off+2]) {
					if x < minX {
						minX = x
					}
					if x > maxX {
						maxX = x
					}
				}
			}
		}
		if maxX < minX {
			t.Fatalf("band %s had no lit pixels", band.name)
		}
		gotCenter := float64(minX+maxX) / 2.0
		if diff := gotCenter - wantCenter; diff < -1.0 || diff > 1.0 {
			t.Errorf("band %s not centered: x=[%d..%d] center=%.1f want=%.1f (delta=%+.1fpx)",
				band.name, minX, maxX, gotCenter, wantCenter, diff)
		}
	}
}
