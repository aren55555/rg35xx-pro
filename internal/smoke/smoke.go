// Package smoke implements the Stage 2 pixel-grid, audio, and controller hardware smoke test.
package smoke

import (
	"fmt"
	"math"

	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

// LogicalWidth and LogicalHeight scale exactly 2x to the RG35XX Pro's 640x480 IPS panel.
const (
	LogicalWidth  = 320
	LogicalHeight = 240
)

// App implements the Stage 2 "Hello Pixels" hardware smoke test:
// crisp 2x pixel grid, 60fps motion, chiptune PCM tones, and live controller HUD.
type App struct {
	Canvas     *fb.Canvas
	SampleRate int

	frame      uint64
	boxX       float64
	boxY       float64
	velX       float64
	velY       float64
	lastInput  sdl.InputState
	phase      float64
	toneFreq   float64
	toneFrames int
}

// New creates a new Stage 2 smoke test app.
func New(sampleRate int) *App {
	if sampleRate <= 0 {
		sampleRate = 44100
	}
	return &App{
		Canvas:     fb.New(LogicalWidth, LogicalHeight),
		SampleRate: sampleRate,
		boxX:       40,
		boxY:       60,
		velX:       1.8,
		velY:       1.35,
	}
}

// Step advances simulation by one 60Hz tick, updates Canvas, and returns mono S16 PCM samples.
func (a *App) Step(in sdl.InputState, fps float64) []int16 {
	a.frame++

	// Play a quick 3-note startup chime (C5 -> E5 -> G5) during the first 24 frames.
	switch a.frame {
	case 1:
		a.triggerTone(523.25, 7)
	case 9:
		a.triggerTone(659.25, 7)
	case 17:
		a.triggerTone(783.99, 10)
	}

	// Trigger distinct 8-bit tones on button edges so audio & controls are verified together.
	switch {
	case in.A && !a.lastInput.A:
		a.triggerTone(523.25, 9) // C5
	case in.B && !a.lastInput.B:
		a.triggerTone(587.33, 9) // D5
	case in.X && !a.lastInput.X:
		a.triggerTone(659.25, 9) // E5
	case in.Y && !a.lastInput.Y:
		a.triggerTone(783.99, 9) // G5
	case in.L1 && !a.lastInput.L1:
		a.triggerTone(392.00, 9) // G4
	case in.R1 && !a.lastInput.R1:
		a.triggerTone(880.00, 9) // A5
	case in.Up && !a.lastInput.Up:
		a.triggerTone(440.00, 5)
	case in.Down && !a.lastInput.Down:
		a.triggerTone(329.63, 5)
	case in.Left && !a.lastInput.Left:
		a.triggerTone(349.23, 5)
	case in.Right && !a.lastInput.Right:
		a.triggerTone(493.88, 5)
	}
	a.lastInput = in

	// Update bouncing pixel box inside the animation strip [10..310) x [44..102).
	a.boxX += a.velX
	a.boxY += a.velY
	if a.boxX < 10 {
		a.boxX = 10
		a.velX = math.Abs(a.velX)
	} else if a.boxX > 294 {
		a.boxX = 294
		a.velX = -math.Abs(a.velX)
	}
	if a.boxY < 46 {
		a.boxY = 46
		a.velY = math.Abs(a.velY)
	} else if a.boxY > 88 {
		a.boxY = 88
		a.velY = -math.Abs(a.velY)
	}

	a.render(in, fps)
	return a.synthAudioFrame()
}

func (a *App) triggerTone(freq float64, frames int) {
	a.toneFreq = freq
	a.toneFrames = frames
}

func (a *App) synthAudioFrame() []int16 {
	samplesPerFrame := a.SampleRate / 60
	pcm := make([]int16, samplesPerFrame)
	if a.toneFrames <= 0 || a.toneFreq <= 0 {
		return pcm
	}

	const amp = 4800.0 // Crisp ~15% peak volume (comfortable on handheld mono speaker)
	step := a.toneFreq / float64(a.SampleRate)
	for i := range samplesPerFrame {
		a.phase += step
		if a.phase >= 1.0 {
			a.phase -= 1.0
		}
		// 25% duty cycle chiptune pulse wave with gentle tail fade.
		val := -amp
		if a.phase < 0.25 {
			val = amp
		}
		if a.toneFrames <= 2 {
			val *= 0.5
		}
		pcm[i] = int16(val)
	}
	a.toneFrames--
	return pcm
}

func (a *App) render(in sdl.InputState, fps float64) {
	c := a.Canvas
	bg := fb.RGB(14, 18, 28)
	panel := fb.RGB(24, 32, 48)
	border := fb.RGB(72, 92, 128)
	white := fb.RGB(240, 246, 255)
	muted := fb.RGB(140, 158, 188)
	accent := fb.RGB(48, 224, 144)

	c.Clear(bg)

	// 1px pixel-sharpness checkerboard border around the entire 320x240 frame.
	for x := 0; x < LogicalWidth; x += 2 {
		c.SetPixel(x, 0, accent)
		c.SetPixel(x+1, LogicalHeight-1, accent)
	}
	for y := 0; y < LogicalHeight; y += 2 {
		c.SetPixel(0, y, accent)
		c.SetPixel(LogicalWidth-1, y+1, accent)
	}

	// Header bar.
	c.FillRect(4, 4, LogicalWidth-8, 22, panel)
	c.DrawRect(4, 4, LogicalWidth-8, 22, border)
	c.DrawText(10, 11, "RG35XX PRO  HELLO PIXELS", white, 1)
	c.DrawText(224, 11, fmt.Sprintf("FPS:%2.0f C:%d", fps, in.ControllersOpen), accent, 1)

	// Color bar strip for IPS display verification.
	bars := []fb.Color{
		fb.RGB(235, 64, 52),
		fb.RGB(245, 166, 35),
		fb.RGB(248, 231, 28),
		fb.RGB(46, 204, 113),
		fb.RGB(52, 152, 219),
		fb.RGB(155, 89, 182),
		fb.RGB(245, 245, 245),
	}
	barW := (LogicalWidth - 16) / len(bars)
	for i, col := range bars {
		c.FillRect(8+i*barW, 30, barW-1, 10, col)
	}

	// 60fps animation arena.
	c.FillRect(8, 44, LogicalWidth-16, 60, fb.RGB(10, 14, 22))
	c.DrawRect(8, 44, LogicalWidth-16, 60, border)
	bx := int(a.boxX)
	by := int(a.boxY)
	c.FillRect(bx, by, 14, 14, fb.RGB(255, 196, 46))
	c.DrawRect(bx, by, 14, 14, white)
	c.DrawText(14, 92, fmt.Sprintf("FRAME %06d  AUDIO:%s", a.frame, toneLabel(a.toneFrames)), muted, 1)

	// Controller diagnostics panel.
	c.FillRect(8, 110, LogicalWidth-16, 106, panel)
	c.DrawRect(8, 110, LogicalWidth-16, 106, border)

	// D-Pad cluster (left).
	drawPadButton(c, 34, 122, 20, 16, "U", in.Up)
	drawPadButton(c, 14, 138, 20, 16, "L", in.Left)
	drawPadButton(c, 54, 138, 20, 16, "R", in.Right)
	drawPadButton(c, 34, 154, 20, 16, "D", in.Down)

	// Face buttons cluster (right, Nintendo diamond layout on RG35XX Pro).
	drawPadButton(c, 260, 122, 20, 16, "X", in.X)
	drawPadButton(c, 240, 138, 20, 16, "Y", in.Y)
	drawPadButton(c, 280, 138, 20, 16, "A", in.A)
	drawPadButton(c, 260, 154, 20, 16, "B", in.B)

	// Shoulders & center buttons.
	drawPadButton(c, 14, 114, 22, 12, "L1", in.L1)
	drawPadButton(c, 52, 114, 22, 12, "L2", in.L2)
	drawPadButton(c, 240, 114, 22, 12, "R2", in.R2)
	drawPadButton(c, 278, 114, 22, 12, "R1", in.R1)

	drawPadButton(c, 96, 122, 34, 14, "SEL", in.Select)
	drawPadButton(c, 140, 122, 36, 14, "MNU", in.Menu)
	drawPadButton(c, 186, 122, 34, 14, "STA", in.Start)

	// Dual analog stick visualizers.
	drawStick(c, 126, 178, 22, "LS", in.LeftX, in.LeftY)
	drawStick(c, 190, 178, 22, "RS", in.RightX, in.RightY)

	// Footer exit hint.
	c.DrawText(22, 224, "HOLD SELECT+START OR MENU+START TO EXIT", muted, 1)
}

func drawPadButton(c *fb.Canvas, x, y, w, h int, label string, active bool) {
	fill := fb.RGB(36, 46, 68)
	outline := fb.RGB(90, 112, 152)
	fg := fb.RGB(200, 215, 240)
	if active {
		fill = fb.RGB(46, 204, 113)
		outline = fb.RGB(240, 255, 245)
		fg = fb.RGB(10, 20, 16)
	}
	c.FillRect(x, y, w, h, fill)
	c.DrawRect(x, y, w, h, outline)
	tx := x + (w-len(label)*6)/2 + 1
	ty := y + (h-7)/2
	c.DrawText(tx, ty, label, fg, 1)
}

func drawStick(c *fb.Canvas, cx, cy, r int, label string, ax, ay float32) {
	c.FillCircle(cx, cy, r, fb.RGB(14, 20, 32))
	c.DrawLine(cx-r, cy, cx+r, cy, fb.RGB(52, 68, 96))
	c.DrawLine(cx, cy-r, cx, cy+r, fb.RGB(52, 68, 96))
	dx := int(float64(ax) * float64(r-4))
	dy := int(float64(ay) * float64(r-4))
	dotCol := fb.RGB(110, 140, 190)
	if math.Abs(float64(ax)) > 0.15 || math.Abs(float64(ay)) > 0.15 {
		dotCol = fb.RGB(48, 224, 144)
	}
	c.FillCircle(cx+dx, cy+dy, 4, dotCol)
	c.DrawText(cx-6, cy+r+3, label, fb.RGB(140, 158, 188), 1)
}

func toneLabel(frames int) string {
	if frames > 0 {
		return "TONE"
	}
	return "IDLE"
}
