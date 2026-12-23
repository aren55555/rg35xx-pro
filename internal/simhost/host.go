// Package simhost provides the TCP-backed runtimeHost client used when rg-runtime runs inside cmd/rgsim.
package simhost

import (
	"bufio"
	"fmt"
	"net"
	"os"
	"runtime"
	"sync"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

// Host streams video frames and PCM audio over TCP to cmd/rgsim and receives live
// controller, keyboard, and virtual hardware state back.
type Host struct {
	conn          net.Conn
	writer        *bufio.Writer
	writeMu       sync.Mutex
	sampleRate    int
	audioEnabled  bool
	logicalWidth  int
	logicalHeight int

	frameNum       uint64
	lastFrameStart time.Time
	fpsWindowStart time.Time
	fpsWindowCount int
	measuredFPS    float64

	mu       sync.Mutex
	input    sdl.InputState
	hw       simproto.HardwareState
	closed   bool
	doneChan chan struct{}
}

// Init connects to the RG35XX Pro simulator at addr and sends the initial Hello handshake.
func Init(addr string, cfg sdl.Config) (*Host, error) {
	conn, err := net.DialTimeout("tcp", addr, 5*time.Second)
	if err != nil {
		return nil, fmt.Errorf("simhost dial %s: %w", addr, err)
	}
	if tc, ok := conn.(*net.TCPConn); ok {
		_ = tc.SetNoDelay(true)
	}
	return InitConn(conn, cfg)
}

// InitConn initializes a simulator host over an existing bidirectional net.Conn.
func InitConn(conn net.Conn, cfg sdl.Config) (*Host, error) {
	if cfg.LogicalWidth <= 0 {
		cfg.LogicalWidth = 320
	}
	if cfg.LogicalHeight <= 0 {
		cfg.LogicalHeight = 240
	}
	if cfg.SampleRate <= 0 {
		cfg.SampleRate = 44100
	}
	if cfg.Title == "" {
		cfg.Title = "rg-runtime"
	}

	now := time.Now()
	h := &Host{
		conn:           conn,
		writer:         bufio.NewWriterSize(conn, 512*1024),
		sampleRate:     cfg.SampleRate,
		audioEnabled:   cfg.AudioEnabled,
		logicalWidth:   cfg.LogicalWidth,
		logicalHeight:  cfg.LogicalHeight,
		lastFrameStart: now,
		fpsWindowStart: now,
		measuredFPS:    60.0,
		doneChan:       make(chan struct{}),
		hw: simproto.HardwareState{
			BatteryPct: 92,
			Brightness: 220,
			VolumePct:  80,
		},
	}

	helloBytes, err := simproto.EncodeHello(simproto.Hello{
		Width:      cfg.LogicalWidth,
		Height:     cfg.LogicalHeight,
		SampleRate: cfg.SampleRate,
		AppName:    cfg.Title,
		GOOS:       runtime.GOOS,
		GOARCH:     runtime.GOARCH,
		PID:        os.Getpid(),
	})
	if err != nil {
		_ = conn.Close()
		return nil, err
	}
	if err := h.send(simproto.MsgHello, helloBytes); err != nil {
		_ = conn.Close()
		return nil, fmt.Errorf("simhost handshake: %w", err)
	}

	go h.readLoop()
	return h, nil
}

// SampleRate returns the configured PCM sample rate in Hz.
func (h *Host) SampleRate() int {
	return h.sampleRate
}

// AudioReady reports whether PCM audio streaming to the simulator is enabled.
func (h *Host) AudioReady() bool {
	return h.audioEnabled
}

// PollInput returns the latest controller/keyboard state received from the simulator.
func (h *Host) PollInput() sdl.InputState {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.lastFrameStart = time.Now()
	return h.input
}

// HardwareState returns the latest virtual hardware state (battery, HDMI, brightness, volume, sleep).
func (h *Host) HardwareState() simproto.HardwareState {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.hw
}

// Present transmits one raw RGBA8888 framebuffer to the simulator.
func (h *Host) Present(rgba []byte) error {
	h.frameNum++
	h.fpsWindowCount++
	now := time.Now()
	if elapsed := now.Sub(h.fpsWindowStart); elapsed >= 500*time.Millisecond {
		h.measuredFPS = float64(h.fpsWindowCount) / elapsed.Seconds()
		h.fpsWindowStart = now
		h.fpsWindowCount = 0
	}

	h.mu.Lock()
	frameUs := uint32(now.Sub(h.lastFrameStart).Microseconds())
	h.mu.Unlock()

	payload, err := simproto.EncodeFrame(simproto.Frame{
		FrameNum:    h.frameNum,
		FrameTimeUs: frameUs,
		FPSx10:      uint16(h.measuredFPS * 10),
		Width:       uint16(h.logicalWidth),
		Height:      uint16(h.logicalHeight),
		RGBA:        rgba,
	})
	if err != nil {
		return err
	}
	return h.send(simproto.MsgFrame, payload)
}

// QueueAudio transmits mono signed 16-bit PCM samples to the simulator.
func (h *Host) QueueAudio(samples []int16) error {
	if !h.audioEnabled || len(samples) == 0 {
		return nil
	}
	payload := simproto.EncodeAudio(uint16(h.sampleRate), samples)
	return h.send(simproto.MsgAudio, payload)
}

// QueuedAudioBytes always returns 0 because the simulator manages audio buffering.
func (h *Host) QueuedAudioBytes() uint32 {
	return 0
}

// Close terminates the TCP connection to the simulator cleanly.
func (h *Host) Close() {
	h.mu.Lock()
	if h.closed {
		h.mu.Unlock()
		return
	}
	h.closed = true
	h.mu.Unlock()
	_ = h.conn.Close()
	<-h.doneChan
}

func (h *Host) send(msgType byte, payload []byte) error {
	h.writeMu.Lock()
	defer h.writeMu.Unlock()
	if err := simproto.WriteMessage(h.writer, msgType, payload); err != nil {
		return err
	}
	return h.writer.Flush()
}

func (h *Host) readLoop() {
	defer close(h.doneChan)
	reader := bufio.NewReaderSize(h.conn, 64*1024)
	for {
		mt, payload, err := simproto.ReadMessage(reader)
		if err != nil {
			h.mu.Lock()
			h.input.Quit = true
			h.mu.Unlock()
			return
		}
		if mt == simproto.MsgInput {
			pkt, err := simproto.DecodeInput(payload)
			if err != nil {
				continue
			}
			h.mu.Lock()
			h.input = pkt.ToSDLInput()
			h.hw = pkt.Hardware()
			h.mu.Unlock()
		}
	}
}
