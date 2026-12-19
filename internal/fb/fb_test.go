package fb

import "testing"

func TestCanvasPrimitivesAndFont(t *testing.T) {
	c := New(320, 240)
	c.Clear(RGB(0, 0, 0))
	if c.NonBlackPixels() != 0 {
		t.Fatalf("expected 0 non-black pixels after black clear, got %d", c.NonBlackPixels())
	}

	c.FillRect(10, 10, 20, 15, RGB(255, 0, 0))
	if got := c.At(15, 15); got != RGB(255, 0, 0) {
		t.Errorf("At(15,15) = %+v, want red", got)
	}

	c.Alpha = 128
	c.FillRect(10, 10, 20, 15, RGB(0, 0, 255))
	blended := c.At(15, 15)
	if blended.R == 0 || blended.B == 0 {
		t.Errorf("expected alpha-blended purple pixel, got %+v", blended)
	}
	c.Alpha = 255

	c.DrawLine(0, 0, 10, 10, RGB(0, 255, 0))
	if got := c.At(5, 5); got != RGB(0, 255, 0) {
		t.Errorf("expected green diagonal pixel, got %+v", got)
	}

	c.FillCircle(100, 100, 8, RGB(255, 255, 0))
	if got := c.At(100, 100); got != RGB(255, 255, 0) {
		t.Errorf("expected yellow circle center, got %+v", got)
	}

	before := c.NonBlackPixels()
	c.DrawText(20, 40, "HELLO RG35XX PRO!", RGB(255, 255, 255), 1)
	if after := c.NonBlackPixels(); after <= before {
		t.Errorf("expected DrawText to illuminate pixels (before=%d after=%d)", before, after)
	}
}
