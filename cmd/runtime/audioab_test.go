package main

import (
	"strings"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

func TestAudioABSessionFlowAndRendering(t *testing.T) {
	sess := newABSession()
	if len(sess.rounds) != 6 {
		t.Fatalf("expected 6 all-pairs rounds for 4 profiles, got %d", len(sess.rounds))
	}

	synth := audio.New(44100)
	c := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	now := time.Date(2026, 12, 19, 21, 30, 0, 0, time.UTC)

	// Active round screen renders cleanly.
	sess.draw(c)
	if c.NonBlackPixels() < 5000 {
		t.Fatalf("expected rich active A/B test UI, got %d lit pixels", c.NonBlackPixels())
	}

	// Vote through all 6 rounds alternating A, B, and Tie.
	for i := 0; i < 6; i++ {
		if i%3 == 1 {
			sess.handleInput(sdl.InputState{Right: true}, synth, now)
			sess.handleInput(sdl.InputState{}, synth, now)
			if !sess.listeningB {
				t.Fatalf("round %d: expected Right to select Clip B", i)
			}
		}
		if i%3 == 2 {
			sess.handleInput(sdl.InputState{B: true}, synth, now)
		} else {
			sess.handleInput(sdl.InputState{A: true}, synth, now)
		}
		sess.handleInput(sdl.InputState{}, synth, now)
	}

	if !sess.done {
		t.Fatal("expected session done after 6 votes")
	}

	report := sess.formatReport()
	if !strings.Contains(report, "GAYMBOIII Blind A/B Audio Test Results") || !strings.Contains(report, "Round 6:") {
		t.Fatalf("unexpected report:\n%s", report)
	}

	// Results screen renders cleanly.
	c.Clear(fb.RGB(0, 0, 0))
	sess.draw(c)
	if c.NonBlackPixels() < 5000 {
		t.Fatalf("expected rich results screen UI, got %d lit pixels", c.NonBlackPixels())
	}
}
