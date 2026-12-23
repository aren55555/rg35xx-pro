package main

import (
	"image"
	"image/png"
	"os"
	"path/filepath"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/artwork"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
)

func TestDrawLoadingSplash(t *testing.T) {
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	drawLoadingSplash(c, "MOUNT DIABLO", "CLIMBING THE MOUNTAIN...")

	nonBlack := c.NonBlackPixels()
	total := elmhost.LogicalWidth * elmhost.LogicalHeight
	if nonBlack < total/2 {
		t.Fatalf("expected rich splash screen (>= %d non-black pixels), got %d", total/2, nonBlack)
	}

	// Verify amber horizon line at y=190.
	horizon := c.At(10, 190)
	if horizon.R != 240 || horizon.G != 168 || horizon.B != 48 {
		t.Fatalf("expected amber horizon pixel (240,168,48), got %+v", horizon)
	}
}

func TestDrawThemedLoadingSplashFullScreenArtworkNoSystemText(t *testing.T) {
	cover := fb.New(96, 72)
	want := fb.RGB(240, 168, 48)
	cover.FillRect(0, 0, 96, 72, want)

	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	drawThemedLoadingSplash(c, "TIMES TABLE", "LOADING...", cover, artwork.ThemeByID(artwork.ThemePurple))

	// Every pixel on the 384x240 canvas must belong purely to the cartridge artwork
	// (no OS header bar at top, no system title or LOADING text below).
	for _, pt := range [][2]int{{0, 0}, {32, 0}, {192, 120}, {351, 239}, {383, 239}, {192, 220}} {
		got := c.At(pt[0], pt[1])
		if got.R != want.R || got.G != want.G || got.B != want.B {
			t.Fatalf("pixel (%d,%d) = %+v, want pure full-screen cover color %+v", pt[0], pt[1], got, want)
		}
	}

	previewDir := os.Getenv("RG_SPLASH_PREVIEW_DIR")
	if previewDir == "" {
		return
	}
	if err := os.MkdirAll(previewDir, 0o755); err != nil {
		t.Fatal(err)
	}
	for _, slug := range []string{"hodl-clicker", "more-cowbell", "solar-system", "hear-and-count"} {
		covPath := filepath.Join("..", "..", "games", slug, "cover.png")
		if _, err := os.Stat(covPath); err != nil {
			continue
		}
		cov := loadCoverPNG(covPath, slug)
		out := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
		drawThemedLoadingSplash(out, slug, "LOADING...", cov, artwork.ThemeByID(artwork.ThemePurple))
		img := image.NewRGBA(image.Rect(0, 0, out.Width, out.Height))
		copy(img.Pix, out.Pix)
		f, err := os.Create(filepath.Join(previewDir, "splash-"+slug+".png"))
		if err != nil {
			t.Fatal(err)
		}
		_ = png.Encode(f, img)
		_ = f.Close()
	}
}
