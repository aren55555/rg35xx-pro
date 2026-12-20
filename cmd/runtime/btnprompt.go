package main

import (
	"strings"

	"github.com/aren55555/rg35xx-pro/internal/fb"
)

// Physical RG35XX Pro face-button ink colors (printed on black button caps):
// Up: X (Blue), Right: A (Red), Down: B (Yellow), Left: Y (Green).
var (
	btnColorA = fb.RGB(255, 86, 86)   // Right: A — Red
	btnColorB = fb.RGB(255, 224, 68)  // Down:  B — Yellow
	btnColorX = fb.RGB(96, 162, 255)  // Up:    X — Blue
	btnColorY = fb.RGB(84, 234, 116)  // Left:  Y — Green
	btnColorM = fb.RGB(234, 236, 244) // Menu:  M — Crisp White/Silver
)

type promptToken struct {
	isBtn bool
	btn   byte
	text  string
}

// parsePromptTokens splits strings like "[A] PLAY", "[< >] BROWSE   [A] PLAY   [M] OS MENU",
// or "POWER OFF? [A] YES  [B] NO" into plain text spans and color-coded button cap tokens.
func parsePromptTokens(s string) []promptToken {
	var out []promptToken
	var cur strings.Builder
	flushText := func() {
		if cur.Len() > 0 {
			out = append(out, promptToken{text: cur.String()})
			cur.Reset()
		}
	}

	for i := 0; i < len(s); {
		if s[i] == '[' {
			if i+2 < len(s) && s[i+2] == ']' && isFaceButton(s[i+1]) {
				flushText()
				out = append(out, promptToken{isBtn: true, btn: s[i+1]})
				i += 3
				continue
			}
			if i+4 < len(s) && s[i+2] == '/' && s[i+4] == ']' && isFaceButton(s[i+1]) && isFaceButton(s[i+3]) {
				flushText()
				out = append(out, promptToken{isBtn: true, btn: s[i+1]})
				out = append(out, promptToken{text: "/"})
				out = append(out, promptToken{isBtn: true, btn: s[i+3]})
				i += 5
				continue
			}
		}
		cur.WriteByte(s[i])
		i++
	}
	flushText()
	return out
}

func isFaceButton(ch byte) bool {
	return ch == 'A' || ch == 'B' || ch == 'X' || ch == 'Y' || ch == 'M'
}

func faceButtonColor(ch byte) fb.Color {
	switch ch {
	case 'A':
		return btnColorA
	case 'B':
		return btnColorB
	case 'X':
		return btnColorX
	case 'Y':
		return btnColorY
	default:
		return btnColorM
	}
}

const (
	btnCapW = 11 // 11x9 dark chamfered cap with 5x7 colored letter centered inside
	btnCapH = 9
)

// measurePromptWidth returns the exact pixel width of s when rendered with drawPromptText.
func measurePromptWidth(s string) int {
	tokens := parsePromptTokens(s)
	w := 0
	for i, tok := range tokens {
		if tok.isBtn {
			w += btnCapW
			if i+1 < len(tokens) {
				w++ // 1px breathing room after button cap
			}
		} else {
			if i+1 < len(tokens) {
				w += len(tok.text) * 6
			} else if len(tok.text) > 0 {
				w += len(tok.text)*6 - 1
			}
		}
	}
	return w
}

// drawPromptText draws s at (x, y) using baseCol for normal text and dark charcoal
// chamfered button caps with color-coded A (Red), B (Yellow), X (Blue), Y (Green), M (White).
func drawPromptText(c *fb.Canvas, x, y int, s string, baseCol fb.Color) {
	if c == nil || s == "" {
		return
	}
	tokens := parsePromptTokens(s)
	cx := x
	for i, tok := range tokens {
		if tok.isBtn {
			drawFaceButtonCap(c, cx, y-1, tok.btn)
			cx += btnCapW
			if i+1 < len(tokens) {
				cx++
			}
		} else {
			c.DrawText(cx, y, tok.text, baseCol, 1)
			cx += len(tok.text) * 6
		}
	}
}

// drawCenteredPromptText centers s horizontally within [boxX, boxX+boxW).
func drawCenteredPromptText(c *fb.Canvas, boxX, boxW, y int, s string, baseCol fb.Color) {
	w := measurePromptWidth(s)
	drawPromptText(c, boxX+(boxW-w)/2, y, s, baseCol)
}

func drawFaceButtonCap(c *fb.Canvas, x, y int, ch byte) {
	capFill := fb.RGB(18, 19, 24)
	capRim := fb.RGB(94, 98, 112)
	// Chamfered 11x9 dark button cap matching the black physical RG35XX Pro face buttons.
	c.FillRect(x+1, y, btnCapW-2, btnCapH, capFill)
	c.FillRect(x, y+1, btnCapW, btnCapH-2, capFill)
	// Crisp 1px chamfered rim.
	c.FillRect(x+1, y, btnCapW-2, 1, capRim)
	c.FillRect(x+1, y+btnCapH-1, btnCapW-2, 1, capRim)
	c.FillRect(x, y+1, 1, btnCapH-2, capRim)
	c.FillRect(x+btnCapW-1, y+1, 1, btnCapH-2, capRim)
	// Colored button letter centered inside cap.
	c.DrawText(x+3, y+1, string(ch), faceButtonColor(ch), 1)
}
