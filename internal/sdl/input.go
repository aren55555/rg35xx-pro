package sdl

// PadSnapshot captures one player's directional + start state for gameports.
type PadSnapshot struct {
	Left  bool
	Right bool
	Up    bool
	Down  bool
	Start bool
}

// InputState captures the live handheld/gamepad + keyboard button and stick state.
type InputState struct {
	Up     bool
	Down   bool
	Left   bool
	Right  bool
	A      bool
	B      bool
	X      bool
	Y      bool
	L1     bool
	R1     bool
	L2     bool
	R2     bool
	Select bool
	Start  bool
	Menu   bool
	Quit   bool

	// Normalized stick axes in [-1.0, 1.0].
	LeftX  float32
	LeftY  float32
	RightX float32
	RightY float32

	// Per-player snapshots for up to 4 connected controllers (plus keyboard P1).
	Pads [4]PadSnapshot

	ControllersOpen int
}

// QuitRequested returns true if window close, Esc, SELECT+START, or MENU+START is active.
func (s InputState) QuitRequested() bool {
	return s.Quit || (s.Select && s.Start) || (s.Menu && s.Start)
}
