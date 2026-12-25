package renderer

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/wasmhost"
)

func TestRendererPrimitivesAndSprites(t *testing.T) {
	r := New()
	r.BakeSprites(elmhost.SpriteSheet{
		Palette: map[byte]string{'X': "#00ff00"},
		Sprites: []elmhost.SpriteDef{
			{
				ID:   "hero",
				Rows: []string{".X.", "XXX"},
				Pal:  map[byte]string{},
			},
		},
	})
	if r.SpriteCount() != 1 {
		t.Fatalf("got SpriteCount=%d, want 1", r.SpriteCount())
	}

	r.Render([]elmhost.DrawCmd{
		{Kind: elmhost.CmdRect, X: 10, Y: 10, W: 20, H: 10, Color: "#f00"},
		{Kind: elmhost.CmdSprite, Str: "hero", X: 50, Y: 50, Anchor: 0, Scale: 2},
		{Kind: elmhost.CmdSprite, Str: "hero", X: 70, Y: 50, Anchor: 0, Flash: true, Flip: true, Scale: 1},
		{Kind: elmhost.CmdText, Str: "MOUNT DIABLO", X: 192, Y: 20, Color: "#ffffff", Anchor: 1, Scale: 1},
		{Kind: elmhost.CmdCircle, X: 100, Y: 100, W: 6, Color: "#0000ff", Filled: true},
		{Kind: elmhost.CmdLine, X: 0, Y: 0, W: 10, H: 10, Scale: 2, Color: "#ffff00"},
		{Kind: elmhost.CmdAlpha, W: 0.5},
		{Kind: elmhost.CmdRect, X: 10, Y: 10, W: 5, H: 5, Color: "#0000ff"},
	})

	if got := r.Canvas.At(25, 15); got != fb.RGB(255, 0, 0) {
		t.Errorf("rect pixel = %+v, want red", got)
	}
	if got := r.Canvas.At(52, 50); got != fb.RGB(0, 255, 0) {
		t.Errorf("sprite pixel = %+v, want green", got)
	}
	if got := r.Canvas.At(71, 50); got != fb.RGB(0xfc, 0xfc, 0xfc) {
		t.Errorf("flash sprite pixel = %+v, want #fcfcfc", got)
	}
	if got := r.Canvas.At(100, 100); got != fb.RGB(0, 0, 255) {
		t.Errorf("circle center = %+v, want blue", got)
	}
	if r.Canvas.NonBlackPixels() < 200 {
		t.Errorf("expected >200 non-black pixels, got %d", r.Canvas.NonBlackPixels())
	}
}

func TestRenderRealMountDiabloTitleFrame(t *testing.T) {
	bundle := filepath.Join("..", "..", ".build", "games", "mount-diablo", "game.wasm")
	if _, err := os.Stat(bundle); err != nil {
		t.Skip("Mount Diablo game.wasm not built")
	}

	host, err := wasmhost.NewFromFile(bundle, wasmhost.Config{Seed: 1})
	if err != nil {
		t.Fatalf("wasmhost.NewFromFile: %v", err)
	}
	defer host.Close()

	sheet, ok := host.SpriteSheet()
	if !ok {
		t.Fatal("missing sprite sheet")
	}
	r := New()
	r.BakeSprites(sheet)
	if r.SpriteCount() < 100 {
		t.Fatalf("expected >100 baked sprites, got %d", r.SpriteCount())
	}

	var frame elmhost.Frame
	for i := range 10 {
		frame, err = host.Step(16.666)
		if err != nil {
			t.Fatalf("Step %d: %v", i, err)
		}
	}
	r.Render(frame.Draws)
	if px := r.Canvas.NonBlackPixels(); px < 10000 {
		t.Fatalf("expected rich Mount Diablo title frame (>10000 non-black px), got %d", px)
	}
}
