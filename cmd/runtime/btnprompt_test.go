package main

import (
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/fb"
)

func TestColorCodedFaceButtonPrompts(t *testing.T) {
	c := fb.New(240, 32)
	c.Clear(fb.RGB(10, 10, 14))

	drawCenteredPromptText(c, 0, c.Width, 12, "[X] UP  [A] RIGHT  [B] DOWN  [Y] LEFT", fb.RGB(200, 200, 210))

	hasColor := func(want fb.Color) bool {
		for y := 0; y < c.Height; y++ {
			for x := 0; x < c.Width; x++ {
				if c.At(x, y) == want {
					return true
				}
			}
		}
		return false
	}

	for name, col := range map[string]fb.Color{
		"X (Blue)":   btnColorX,
		"A (Red)":    btnColorA,
		"B (Yellow)": btnColorB,
		"Y (Green)":  btnColorY,
	} {
		if !hasColor(col) {
			t.Errorf("expected rendered prompt to contain %s ink color %+v", name, col)
		}
	}
}
