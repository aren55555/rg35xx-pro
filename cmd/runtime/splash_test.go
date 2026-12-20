package main

import (
	"testing"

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

func TestDrawPowerOffSplash(t *testing.T) {
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	drawPowerOffSplash(c)

	nonBlack := c.NonBlackPixels()
	total := elmhost.LogicalWidth * elmhost.LogicalHeight
	if nonBlack < total/2 {
		t.Fatalf("expected full dark-purple power-off splash (>= %d non-black pixels), got %d", total/2, nonBlack)
	}
}
