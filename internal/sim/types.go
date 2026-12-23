// Package sim supervises virtual RG35XX Pro simulator backends, hardware state, and browser sessions.
package sim

import "github.com/aren55555/rg35xx-pro/internal/simproto"

// BackendID selects which guest execution environment runs inside the simulator.
type BackendID string

// Supported simulator execution backends.
const (
	BackendNative     BackendID = "native"
	BackendLinuxARM64 BackendID = "linux-arm64"
	BackendMuOSRootfs BackendID = "muos-rootfs"
)

// PowerState represents the virtual handheld's power lifecycle.
type PowerState string

// Virtual handheld power lifecycle states.
const (
	PowerOff      PowerState = "off"
	PowerBooting  PowerState = "booting"
	PowerRunning  PowerState = "running"
	PowerSleeping PowerState = "sleeping"
)

// BackendStatus reports readiness of one simulator backend.
type BackendStatus struct {
	ID        BackendID `json:"id"`
	Label     string    `json:"label"`
	Available bool      `json:"available"`
	Detail    string    `json:"detail"`
}

// LogEntry is one timestamped console line streamed from the guest or supervisor.
type LogEntry struct {
	Time   string `json:"time"`
	Source string `json:"source"`
	Text   string `json:"text"`
}

// Status is the live simulator state snapshot sent to UI clients.
type Status struct {
	Backend           BackendID              `json:"backend"`
	Power             PowerState             `json:"power"`
	AppName           string                 `json:"app_name"`
	Mode              string                 `json:"mode,omitempty"`
	GamePath          string                 `json:"game_path,omitempty"`
	GuestGOOS         string                 `json:"guest_goos"`
	GuestGOARCH       string                 `json:"guest_goarch"`
	GuestPID          int                    `json:"guest_pid"`
	Width             int                    `json:"width"`
	Height            int                    `json:"height"`
	SampleRate        int                    `json:"sample_rate"`
	FPS               float64                `json:"fps"`
	FrameNum          uint64                 `json:"frame_num"`
	FrameTimeUs       uint32                 `json:"frame_time_us"`
	BootlogoAvailable bool                   `json:"bootlogo_available"`
	SDLShimAvailable  bool                   `json:"sdl_shim_available"`
	Hardware          simproto.HardwareState `json:"hardware"`
	Backends          []BackendStatus        `json:"backends"`
	Error             string                 `json:"error,omitempty"`
}

// SDEntry represents a file or directory on the virtual /mnt/mmc microSD card.
type SDEntry struct {
	Path  string `json:"path"`
	IsDir bool   `json:"is_dir"`
	Size  int64  `json:"size"`
}
