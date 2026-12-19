package sim

import (
	"bytes"
	"fmt"
	"image"
	"image/png"
	"os"
	"path/filepath"
	"time"
)

// EncodeRGBAPNG encodes an RGBA8888 pixel slice into a crisp lossless PNG byte slice.
func EncodeRGBAPNG(width, height int, rgba []byte) ([]byte, error) {
	if width <= 0 || height <= 0 {
		return nil, fmt.Errorf("invalid framebuffer dimensions %dx%d", width, height)
	}
	want := width * height * 4
	if len(rgba) != want {
		return nil, fmt.Errorf("rgba buffer length %d != %d", len(rgba), want)
	}
	img := &image.RGBA{
		Pix:    rgba,
		Stride: width * 4,
		Rect:   image.Rect(0, 0, width, height),
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// SaveScreenshot writes a timestamped PNG screenshot into screenshotsDir and returns its path.
func SaveScreenshot(screenshotsDir string, width, height int, rgba []byte) (string, []byte, error) {
	pngBytes, err := EncodeRGBAPNG(width, height, rgba)
	if err != nil {
		return "", nil, err
	}
	if err := os.MkdirAll(screenshotsDir, 0o755); err != nil {
		return "", nil, err
	}
	name := fmt.Sprintf("rg35xx-pro-%s.png", time.Now().Format("20060102-150405.000"))
	outPath := filepath.Join(screenshotsDir, name)
	if err := os.WriteFile(outPath, pngBytes, 0o644); err != nil {
		return "", nil, err
	}
	return outPath, pngBytes, nil
}
