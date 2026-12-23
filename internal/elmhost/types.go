package elmhost

// LogicalWidth and LogicalHeight match Mount Diablo's 384x240 logical pixel canvas.
const (
	LogicalWidth  = 384
	LogicalHeight = 240
)

// PadState mirrors the elm-canvas-v1 Ports.gamepads player snapshot.
// Mount Diablo decodes {left, right, up, down, start}; newer games can also read
// {a, b, x, y, l, r, select} and normalized analog sticks {lx, ly, rx, ry} in [-1, 1].
type PadState struct {
	Left   bool    `json:"left"`
	Right  bool    `json:"right"`
	Up     bool    `json:"up"`
	Down   bool    `json:"down"`
	A      bool    `json:"a"`
	B      bool    `json:"b"`
	X      bool    `json:"x"`
	Y      bool    `json:"y"`
	L      bool    `json:"l"`
	R      bool    `json:"r"`
	Start  bool    `json:"start"`
	Select bool    `json:"select"`
	LeftX  float64 `json:"lx,omitempty"`
	LeftY  float64 `json:"ly,omitempty"`
	RightX float64 `json:"rx,omitempty"`
	RightY float64 `json:"ry,omitempty"`
}

// SpriteDef mirrors a single entry in Mount Diablo's startup sprites port.
type SpriteDef struct {
	ID   string
	Rows []string
	Pal  map[byte]string
}

// SpriteSheet mirrors the startup payload emitted on Ports.sprites.
type SpriteSheet struct {
	Palette map[byte]string
	Sprites []SpriteDef
}

// CmdKind identifies one of the 6 Elm draw primitives from platform/main.ts.
type CmdKind uint8

// Supported elm-canvas-v1 draw primitive kinds.
const (
	CmdRect   CmdKind = iota // ['r', x, y, w, h, color]
	CmdSprite                // ['s', id, x, y, anchor, flip, flash, scale]
	CmdText                  // ['t', text, x, y, color, align, scale]
	CmdCircle                // ['c', x, y, r, color, filled]
	CmdLine                  // ['l', x1, y1, x2, y2, thickness, color]
	CmdAlpha                 // ['a', alpha]
)

// DrawCmd is a flat, allocation-free representation of one Elm draw primitive.
type DrawCmd struct {
	Kind   CmdKind
	Str    string // sprite ID or text string
	Color  string // hex color string
	X, Y   float64
	W, H   float64 // also X2, Y2 for line; R for circle; Alpha for alpha
	Scale  float64 // sprite scale, text scale, or line thickness
	Anchor int     // sprite anchor (0=top-left, 1=bottom-center, 2=center) or text align (0=left, 1=center, 2=right)
	Flip   bool    // sprite horizontal flip
	Flash  bool    // sprite white hit-flash
	Filled bool    // circle filled flag
}

// Frame mirrors one animation frame emitted on Ports.frame.
type Frame struct {
	Draws []DrawCmd
	SFX   []string
	Muted bool
}
