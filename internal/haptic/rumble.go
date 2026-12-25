// Package haptic drives the RG35XX Pro's AXP2202 vibration motor via sysfs
// without blocking the 60 FPS game loop.
package haptic

import (
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	// DefaultMotorPath is the muOS/AXP2202 vibration motor sysfs control node on the RG35XX Pro.
	DefaultMotorPath = "/sys/class/power_supply/axp2202-battery/moto"
	// MinDuration bounds very short haptic ticks so the motor has time to spin up.
	MinDuration = 25 * time.Millisecond
	// MaxDuration caps any single cartridge-requested vibration pulse for motor/battery safety.
	MaxDuration = 350 * time.Millisecond
)

// ParseCue parses a cartridge SFX cue of the form "rumble:<ms>" into a clamped duration.
func ParseCue(cue string) (time.Duration, bool) {
	if !strings.HasPrefix(cue, "rumble:") {
		return 0, false
	}
	msStr := strings.TrimPrefix(cue, "rumble:")
	ms, err := strconv.Atoi(msStr)
	if err != nil || ms <= 0 {
		return 0, false
	}
	d := min(max(time.Duration(ms)*time.Millisecond, MinDuration), MaxDuration)
	return d, true
}

// Controller manages non-blocking timed vibration pulses on a sysfs motor node.
// When the motor node is absent (e.g., macOS or desktop Linux), Pulse is a cheap no-op.
type Controller struct {
	path    string
	enabled bool

	pulseCh chan time.Duration
	doneCh  chan struct{}
	once    sync.Once
	wg      sync.WaitGroup
}

// NewDefault opens the RG35XX Pro hardware vibration motor if present and writable.
func NewDefault() *Controller {
	return New(DefaultMotorPath)
}

// New creates a haptic Controller targeting the given sysfs motor path.
func New(path string) *Controller {
	c := &Controller{path: path}
	if path == "" {
		return c
	}
	f, err := os.OpenFile(path, os.O_WRONLY, 0)
	if err != nil {
		return c
	}
	_, _ = f.WriteString("0\n")
	_ = f.Close()

	c.enabled = true
	c.pulseCh = make(chan time.Duration, 8)
	c.doneCh = make(chan struct{})
	c.wg.Add(1)
	go c.loop()
	return c
}

// Enabled reports whether a writable hardware rumble motor was detected.
func (c *Controller) Enabled() bool {
	return c != nil && c.enabled
}

// Pulse requests a non-blocking hardware vibration for dur (clamped to [MinDuration, MaxDuration]).
// If a vibration is already active, the active deadline is extended to cover the new pulse.
func (c *Controller) Pulse(dur time.Duration) {
	if c == nil || !c.enabled || dur <= 0 {
		return
	}
	dur = min(max(dur, MinDuration), MaxDuration)
	select {
	case c.pulseCh <- dur:
	default:
		// Channel full; motor is already actively pulsing.
	}
}

// Close stops the background worker and unconditionally turns off the vibration motor.
func (c *Controller) Close() {
	if c == nil || !c.enabled {
		return
	}
	c.once.Do(func() {
		close(c.doneCh)
		c.wg.Wait()
		c.writeState(false)
	})
}

func (c *Controller) loop() {
	defer c.wg.Done()
	defer c.writeState(false)

	var timer *time.Timer
	var timerCh <-chan time.Time
	var deadline time.Time
	active := false

	stopTimer := func() {
		if timer != nil {
			if !timer.Stop() {
				select {
				case <-timer.C:
				default:
				}
			}
			timer = nil
			timerCh = nil
		}
	}

	for {
		select {
		case <-c.doneCh:
			stopTimer()
			return
		case dur := <-c.pulseCh:
			now := time.Now()
			target := now.Add(dur)
			if !active {
				c.writeState(true)
				active = true
			}
			if target.After(deadline) {
				deadline = target
				stopTimer()
				timer = time.NewTimer(time.Until(deadline))
				timerCh = timer.C
			}
		case <-timerCh:
			timer = nil
			timerCh = nil
			deadline = time.Time{}
			if active {
				c.writeState(false)
				active = false
			}
		}
	}
}

func (c *Controller) writeState(on bool) {
	f, err := os.OpenFile(c.path, os.O_WRONLY|os.O_TRUNC, 0)
	if err != nil {
		return
	}
	if on {
		_, _ = f.WriteString("1\n")
	} else {
		_, _ = f.WriteString("0\n")
	}
	_ = f.Close()
}
