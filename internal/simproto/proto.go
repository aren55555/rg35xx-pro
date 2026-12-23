// Package simproto defines the binary framing protocol shared between simulator guests and cmd/rgsim.
package simproto

import (
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"

	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

// Message types for the length-prefixed Guest <-> Simulator binary stream.
const (
	MsgHello byte = 1
	MsgFrame byte = 2
	MsgAudio byte = 3
	MsgInput byte = 4

	// MaxPayloadBytes bounds frame/message allocation to prevent runaway reads.
	MaxPayloadBytes = 16 * 1024 * 1024

	frameHeaderBytes = 18
	inputPacketBytes = 28
)

// Button bitmask positions in InputPacket.Buttons.
const (
	BtnUp uint16 = 1 << iota
	BtnDown
	BtnLeft
	BtnRight
	BtnA
	BtnB
	BtnX
	BtnY
	BtnL1
	BtnR1
	BtnL2
	BtnR2
	BtnSelect
	BtnStart
	BtnMenu
	BtnQuit
)

// Hardware state bitmask positions in InputPacket.HWFlags.
const (
	HWHdmiConnected uint8 = 1 << iota
	HWCharging
	HWMuted
	HWSleep
)

// Hello is sent by the guest runtime immediately after connecting to the simulator.
type Hello struct {
	Width      int    `json:"width"`
	Height     int    `json:"height"`
	SampleRate int    `json:"sample_rate"`
	AppName    string `json:"app_name"`
	GOOS       string `json:"goos"`
	GOARCH     string `json:"goarch"`
	PID        int    `json:"pid"`
}

// Frame carries one raw RGBA8888 video frame plus timing telemetry.
type Frame struct {
	FrameNum    uint64
	FrameTimeUs uint32
	FPSx10      uint16
	Width       uint16
	Height      uint16
	RGBA        []byte
}

// HardwareState mirrors simulated RG35XX Pro sysfs/hardware properties.
type HardwareState struct {
	HDMIConnected bool  `json:"hdmi_connected"`
	Charging      bool  `json:"charging"`
	Muted         bool  `json:"muted"`
	Sleep         bool  `json:"sleep"`
	BatteryPct    uint8 `json:"battery_pct"`
	Brightness    uint8 `json:"brightness"`
	VolumePct     uint8 `json:"volume_pct"`
}

// InputPacket carries live button, analog stick, and hardware state from Simulator to Guest.
type InputPacket struct {
	Buttons         uint16
	LeftX           int16
	LeftY           int16
	RightX          int16
	RightY          int16
	ControllersOpen uint8
	HWFlags         uint8
	BatteryPct      uint8
	Brightness      uint8
	VolumePct       uint8
}

// WriteMessage writes a single length-prefixed binary packet.
func WriteMessage(w io.Writer, msgType byte, payload []byte) error {
	if len(payload) > MaxPayloadBytes {
		return fmt.Errorf("simproto: payload size %d exceeds max %d", len(payload), MaxPayloadBytes)
	}
	var hdr [5]byte
	hdr[0] = msgType
	binary.BigEndian.PutUint32(hdr[1:5], uint32(len(payload)))
	if _, err := w.Write(hdr[:]); err != nil {
		return err
	}
	if len(payload) == 0 {
		return nil
	}
	_, err := w.Write(payload)
	return err
}

// ReadMessage reads a single length-prefixed binary packet.
func ReadMessage(r io.Reader) (byte, []byte, error) {
	var hdr [5]byte
	if _, err := io.ReadFull(r, hdr[:]); err != nil {
		return 0, nil, err
	}
	msgType := hdr[0]
	n := binary.BigEndian.Uint32(hdr[1:5])
	if n > MaxPayloadBytes {
		return 0, nil, fmt.Errorf("simproto: incoming payload size %d exceeds max %d", n, MaxPayloadBytes)
	}
	payload := make([]byte, n)
	if n > 0 {
		if _, err := io.ReadFull(r, payload); err != nil {
			return 0, nil, err
		}
	}
	return msgType, payload, nil
}

// EncodeHello serializes a Hello handshake payload.
func EncodeHello(h Hello) ([]byte, error) {
	return json.Marshal(h)
}

// DecodeHello deserializes a Hello handshake payload.
func DecodeHello(data []byte) (Hello, error) {
	var h Hello
	if err := json.Unmarshal(data, &h); err != nil {
		return Hello{}, err
	}
	return h, nil
}

// EncodeFrame serializes a video frame into a single binary payload.
func EncodeFrame(f Frame) ([]byte, error) {
	want := int(f.Width) * int(f.Height) * 4
	if len(f.RGBA) != want {
		return nil, fmt.Errorf("simproto: frame RGBA len %d != %dx%dx4 (%d)", len(f.RGBA), f.Width, f.Height, want)
	}
	buf := make([]byte, frameHeaderBytes+len(f.RGBA))
	binary.LittleEndian.PutUint64(buf[0:8], f.FrameNum)
	binary.LittleEndian.PutUint32(buf[8:12], f.FrameTimeUs)
	binary.LittleEndian.PutUint16(buf[12:14], f.FPSx10)
	binary.LittleEndian.PutUint16(buf[14:16], f.Width)
	binary.LittleEndian.PutUint16(buf[16:18], f.Height)
	copy(buf[frameHeaderBytes:], f.RGBA)
	return buf, nil
}

// DecodeFrame parses a serialized Frame payload.
func DecodeFrame(data []byte) (Frame, error) {
	if len(data) < frameHeaderBytes {
		return Frame{}, errors.New("simproto: truncated frame header")
	}
	f := Frame{
		FrameNum:    binary.LittleEndian.Uint64(data[0:8]),
		FrameTimeUs: binary.LittleEndian.Uint32(data[8:12]),
		FPSx10:      binary.LittleEndian.Uint16(data[12:14]),
		Width:       binary.LittleEndian.Uint16(data[14:16]),
		Height:      binary.LittleEndian.Uint16(data[16:18]),
	}
	want := int(f.Width) * int(f.Height) * 4
	if len(data)-frameHeaderBytes != want {
		return Frame{}, fmt.Errorf("simproto: frame payload %d != expected %d", len(data)-frameHeaderBytes, want)
	}
	f.RGBA = data[frameHeaderBytes:]
	return f, nil
}

// EncodeAudio serializes mono S16LE PCM audio samples.
func EncodeAudio(sampleRate uint16, samples []int16) []byte {
	buf := make([]byte, 2+len(samples)*2)
	binary.LittleEndian.PutUint16(buf[0:2], sampleRate)
	for i, s := range samples {
		binary.LittleEndian.PutUint16(buf[2+i*2:4+i*2], uint16(s))
	}
	return buf
}

// DecodeAudio parses a serialized PCM audio payload.
func DecodeAudio(data []byte) (uint16, []int16, error) {
	if len(data) < 2 || (len(data)-2)%2 != 0 {
		return 0, nil, errors.New("simproto: invalid audio payload length")
	}
	sr := binary.LittleEndian.Uint16(data[0:2])
	n := (len(data) - 2) / 2
	out := make([]int16, n)
	for i := range n {
		out[i] = int16(binary.LittleEndian.Uint16(data[2+i*2 : 4+i*2]))
	}
	return sr, out, nil
}

// EncodeInput serializes an InputPacket into a fixed 28-byte buffer.
func EncodeInput(p InputPacket) []byte {
	buf := make([]byte, inputPacketBytes)
	binary.LittleEndian.PutUint16(buf[0:2], p.Buttons)
	binary.LittleEndian.PutUint16(buf[2:4], uint16(p.LeftX))
	binary.LittleEndian.PutUint16(buf[4:6], uint16(p.LeftY))
	binary.LittleEndian.PutUint16(buf[6:8], uint16(p.RightX))
	binary.LittleEndian.PutUint16(buf[8:10], uint16(p.RightY))
	buf[10] = p.ControllersOpen
	buf[11] = p.HWFlags
	buf[12] = p.BatteryPct
	buf[13] = p.Brightness
	buf[14] = p.VolumePct
	return buf
}

// DecodeInput parses a 28-byte InputPacket buffer.
func DecodeInput(data []byte) (InputPacket, error) {
	if len(data) < inputPacketBytes {
		return InputPacket{}, errors.New("simproto: truncated input packet")
	}
	return InputPacket{
		Buttons:         binary.LittleEndian.Uint16(data[0:2]),
		LeftX:           int16(binary.LittleEndian.Uint16(data[2:4])),
		LeftY:           int16(binary.LittleEndian.Uint16(data[4:6])),
		RightX:          int16(binary.LittleEndian.Uint16(data[6:8])),
		RightY:          int16(binary.LittleEndian.Uint16(data[8:10])),
		ControllersOpen: data[10],
		HWFlags:         data[11],
		BatteryPct:      data[12],
		Brightness:      data[13],
		VolumePct:       data[14],
	}, nil
}

// ToSDLInput converts a wire InputPacket into the runtime's sdl.InputState.
func (p InputPacket) ToSDLInput() sdl.InputState {
	lx := float32(p.LeftX) / 32767.0
	ly := float32(p.LeftY) / 32767.0
	rx := float32(p.RightX) / 32767.0
	ry := float32(p.RightY) / 32767.0

	st := sdl.InputState{
		Up:              p.Buttons&BtnUp != 0,
		Down:            p.Buttons&BtnDown != 0,
		Left:            p.Buttons&BtnLeft != 0,
		Right:           p.Buttons&BtnRight != 0,
		A:               p.Buttons&BtnA != 0,
		B:               p.Buttons&BtnB != 0,
		X:               p.Buttons&BtnX != 0,
		Y:               p.Buttons&BtnY != 0,
		L1:              p.Buttons&BtnL1 != 0,
		R1:              p.Buttons&BtnR1 != 0,
		L2:              p.Buttons&BtnL2 != 0,
		R2:              p.Buttons&BtnR2 != 0,
		Select:          p.Buttons&BtnSelect != 0,
		Start:           p.Buttons&BtnStart != 0,
		Menu:            p.Buttons&BtnMenu != 0,
		Quit:            p.Buttons&BtnQuit != 0,
		LeftX:           clampAxis(lx),
		LeftY:           clampAxis(ly),
		RightX:          clampAxis(rx),
		RightY:          clampAxis(ry),
		ControllersOpen: int(p.ControllersOpen),
	}

	const deadzone = 0.25
	if st.LeftX < -deadzone {
		st.Left = true
	}
	if st.LeftX > deadzone {
		st.Right = true
	}
	if st.LeftY < -deadzone {
		st.Up = true
	}
	if st.LeftY > deadzone {
		st.Down = true
	}

	// Mirror internal/sdl Player 1 pad mapping (A = jump/up, B/X/Y = attack/down)
	// while forwarding every physical RG35XX Pro button for newer elm-canvas-v1 games.
	st.Pads[0] = sdl.PadSnapshot{
		Left:   st.Left,
		Right:  st.Right,
		Up:     st.Up || st.A,
		Down:   st.Down || st.B || st.X || st.Y,
		A:      st.A,
		B:      st.B,
		X:      st.X,
		Y:      st.Y,
		L:      st.L1 || st.L2,
		R:      st.R1 || st.R2,
		Start:  st.Start,
		Select: st.Select,
		LeftX:  st.LeftX,
		LeftY:  st.LeftY,
		RightX: st.RightX,
		RightY: st.RightY,
	}
	return st
}

// Hardware extracts the simulated hardware state fields from an InputPacket.
func (p InputPacket) Hardware() HardwareState {
	return HardwareState{
		HDMIConnected: p.HWFlags&HWHdmiConnected != 0,
		Charging:      p.HWFlags&HWCharging != 0,
		Muted:         p.HWFlags&HWMuted != 0,
		Sleep:         p.HWFlags&HWSleep != 0,
		BatteryPct:    p.BatteryPct,
		Brightness:    p.Brightness,
		VolumePct:     p.VolumePct,
	}
}

// AxisToInt16 converts a normalized [-1.0, 1.0] axis float to signed 16-bit integer.
func AxisToInt16(v float64) int16 {
	if v > 1.0 {
		v = 1.0
	} else if v < -1.0 {
		v = -1.0
	}
	return int16(math.Round(v * 32767.0))
}

func clampAxis(v float32) float32 {
	if v > 1.0 {
		return 1.0
	}
	if v < -1.0 {
		return -1.0
	}
	return v
}
