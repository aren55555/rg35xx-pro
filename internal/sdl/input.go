// Package sdl wraps SDL2 video, audio, and game-controller bindings for rg-runtime.
package sdl

// Config configures the SDL2 video, audio, and controller host.
type Config struct {
	Title         string
	WindowWidth   int
	WindowHeight  int
	LogicalWidth  int
	LogicalHeight int
	Fullscreen    bool
	SampleRate    int
	AudioEnabled  bool
}

// PadSnapshot captures one player's full RG35XX Pro / gamepad button and analog stick state for gameports.
type PadSnapshot struct {
	Left   bool
	Right  bool
	Up     bool
	Down   bool
	A      bool
	B      bool
	X      bool
	Y      bool
	L      bool
	R      bool
	Start  bool
	Select bool
	LeftX  float32
	LeftY  float32
	RightX float32
	RightY float32
}

// InputState captures the live handheld/gamepad + keyboard button and stick state.
type InputState struct {
	Up         bool
	Down       bool
	Left       bool
	Right      bool
	A          bool
	B          bool
	X          bool
	Y          bool
	L1         bool
	R1         bool
	L2         bool
	R2         bool
	Select     bool
	Start      bool
	Menu       bool
	VolumeUp   bool
	VolumeDown bool
	Quit       bool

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

// KioskQuitRequested requires window close/Esc or the 4-button adult maintenance
// chord (L1+R1+SELECT+START) so kids never accidentally exit direct-booted games.
func (s InputState) KioskQuitRequested() bool {
	return s.Quit || (s.L1 && s.R1 && s.Select && s.Start)
}
