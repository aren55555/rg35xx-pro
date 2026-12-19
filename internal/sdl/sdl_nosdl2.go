//go:build !cgo || nosdl2

package sdl

import (
	"errors"
	"time"
)

var errSDLUnavailable = errors.New("SDL2 is not available in this build (install SDL2 or connect via --sim-addr)")

// Host is a stub SDL2 host used when built without CGo/SDL2 (e.g. rgsim host or simhost-only runtime).
type Host struct{}

// Init always returns an error when SDL2 support is disabled.
func Init(_ Config) (*Host, error) {
	return nil, errSDLUnavailable
}

// SampleRate returns the default PCM sample rate.
func (*Host) SampleRate() int {
	return 44100
}

// AudioReady always returns false when SDL2 is disabled.
func (*Host) AudioReady() bool {
	return false
}

// PollInput signals quit when SDL2 is disabled.
func (*Host) PollInput() InputState {
	return InputState{Quit: true}
}

// Present returns an error when SDL2 is disabled.
func (*Host) Present([]byte) error {
	return errSDLUnavailable
}

// QueueAudio is a no-op when SDL2 is disabled.
func (*Host) QueueAudio([]int16) error {
	return nil
}

// QueuedAudioBytes always returns 0 when SDL2 is disabled.
func (*Host) QueuedAudioBytes() uint32 {
	return 0
}

// Close is a no-op when SDL2 is disabled.
func (*Host) Close() {}

// Delay sleeps for ms milliseconds.
func Delay(ms uint32) {
	time.Sleep(time.Duration(ms) * time.Millisecond)
}
