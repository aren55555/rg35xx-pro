package main

import (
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

func TestDrawThemedLoadingSplashWithCover(t *testing.T) {
	cover := fb.New(96, 72)
	want := fb.RGB(240, 168, 48)
	cover.FillRect(0, 0, 96, 72, want)

	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	drawThemedLoadingSplash(c, "TIMES TABLE", "LOADING...", cover, artwork.ThemeByID(artwork.ThemePurple))

	// Cover should be blitted at 2x (192x144) centered horizontally at x=96, y=38.
	for _, pt := range [][2]int{{96, 38}, {192, 110}, {287, 181}} {
		got := c.At(pt[0], pt[1])
		if got.R != want.R || got.G != want.G || got.B != want.B {
			t.Fatalf("pixel (%d,%d) = %+v, want cover color %+v", pt[0], pt[1], got, want)
		}
	}
}
