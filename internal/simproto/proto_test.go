package simproto

import (
	"bytes"
	"testing"
)

func TestMessageRoundTrip(t *testing.T) {
	var buf bytes.Buffer

	hello := Hello{
		Width:      320,
		Height:     240,
		SampleRate: 44100,
		AppName:    "Hello Pixels",
		GOOS:       "linux",
		GOARCH:     "arm64",
		PID:        42,
	}
	hb, err := EncodeHello(hello)
	if err != nil {
		t.Fatalf("EncodeHello: %v", err)
	}
	if err := WriteMessage(&buf, MsgHello, hb); err != nil {
		t.Fatalf("WriteMessage hello: %v", err)
	}

	rgba := make([]byte, 4*2*4)
	for i := range rgba {
		rgba[i] = byte(i * 7)
	}
	frame := Frame{
		FrameNum:    99,
		FrameTimeUs: 1234,
		FPSx10:      600,
		Width:       4,
		Height:      2,
		RGBA:        rgba,
	}
	fb, err := EncodeFrame(frame)
	if err != nil {
		t.Fatalf("EncodeFrame: %v", err)
	}
	if err := WriteMessage(&buf, MsgFrame, fb); err != nil {
		t.Fatalf("WriteMessage frame: %v", err)
	}

	samples := []int16{-32768, -1024, 0, 1024, 32767}
	ab := EncodeAudio(44100, samples)
	if err := WriteMessage(&buf, MsgAudio, ab); err != nil {
		t.Fatalf("WriteMessage audio: %v", err)
	}

	inPkt := InputPacket{
		Buttons:         BtnA | BtnStart | BtnUp,
		LeftX:           AxisToInt16(-0.5),
		LeftY:           AxisToInt16(0.75),
		RightX:          AxisToInt16(1.0),
		RightY:          AxisToInt16(-1.0),
		ControllersOpen: 2,
		HWFlags:         HWHdmiConnected | HWCharging,
		BatteryPct:      82,
		Brightness:      210,
		VolumePct:       70,
	}
	if err := WriteMessage(&buf, MsgInput, EncodeInput(inPkt)); err != nil {
		t.Fatalf("WriteMessage input: %v", err)
	}

	// Read back Hello
	mt, payload, err := ReadMessage(&buf)
	if err != nil || mt != MsgHello {
		t.Fatalf("ReadMessage hello: mt=%d err=%v", mt, err)
	}
	gotHello, err := DecodeHello(payload)
	if err != nil {
		t.Fatalf("DecodeHello: %v", err)
	}
	if gotHello != hello {
		t.Fatalf("hello mismatch: got %+v want %+v", gotHello, hello)
	}

	// Read back Frame
	mt, payload, err = ReadMessage(&buf)
	if err != nil || mt != MsgFrame {
		t.Fatalf("ReadMessage frame: mt=%d err=%v", mt, err)
	}
	gotFrame, err := DecodeFrame(payload)
	if err != nil {
		t.Fatalf("DecodeFrame: %v", err)
	}
	if gotFrame.FrameNum != frame.FrameNum || gotFrame.FrameTimeUs != frame.FrameTimeUs ||
		gotFrame.FPSx10 != frame.FPSx10 || gotFrame.Width != frame.Width || gotFrame.Height != frame.Height ||
		!bytes.Equal(gotFrame.RGBA, frame.RGBA) {
		t.Fatalf("frame mismatch: got %+v", gotFrame)
	}

	// Read back Audio
	mt, payload, err = ReadMessage(&buf)
	if err != nil || mt != MsgAudio {
		t.Fatalf("ReadMessage audio: mt=%d err=%v", mt, err)
	}
	gotSR, gotSamples, err := DecodeAudio(payload)
	if err != nil {
		t.Fatalf("DecodeAudio: %v", err)
	}
	if gotSR != 44100 || len(gotSamples) != len(samples) {
		t.Fatalf("audio header mismatch: sr=%d len=%d", gotSR, len(gotSamples))
	}
	for i := range samples {
		if gotSamples[i] != samples[i] {
			t.Fatalf("sample[%d] = %d want %d", i, gotSamples[i], samples[i])
		}
	}

	// Read back Input
	mt, payload, err = ReadMessage(&buf)
	if err != nil || mt != MsgInput {
		t.Fatalf("ReadMessage input: mt=%d err=%v", mt, err)
	}
	gotIn, err := DecodeInput(payload)
	if err != nil {
		t.Fatalf("DecodeInput: %v", err)
	}
	if gotIn != inPkt {
		t.Fatalf("input mismatch: got %+v want %+v", gotIn, inPkt)
	}
	sdlIn := gotIn.ToSDLInput()
	if !sdlIn.A || !sdlIn.Start || !sdlIn.Up || !sdlIn.Left || !sdlIn.Down || sdlIn.ControllersOpen != 2 {
		t.Fatalf("ToSDLInput unexpected: %+v", sdlIn)
	}
	if !sdlIn.Pads[0].A || !sdlIn.Pads[0].Start || !sdlIn.Pads[0].Up || !sdlIn.Pads[0].Left || !sdlIn.Pads[0].Down {
		t.Fatalf("ToSDLInput Pads[0] unexpected: %+v", sdlIn.Pads[0])
	}

	// Verify shoulder/trigger/face/select buttons propagate into Pads[0].
	fullPkt := InputPacket{
		Buttons: BtnB | BtnX | BtnY | BtnL2 | BtnR1 | BtnSelect,
	}
	fullIn := fullPkt.ToSDLInput()
	p0 := fullIn.Pads[0]
	if !p0.B || !p0.X || !p0.Y || !p0.L || !p0.R || !p0.Select || !p0.Down || p0.A || p0.Up {
		t.Fatalf("ToSDLInput full button propagation unexpected: %+v", p0)
	}
	hw := gotIn.Hardware()
	if !hw.HDMIConnected || !hw.Charging || hw.Muted || hw.BatteryPct != 82 || hw.Brightness != 210 || hw.VolumePct != 70 {
		t.Fatalf("Hardware unexpected: %+v", hw)
	}
}
