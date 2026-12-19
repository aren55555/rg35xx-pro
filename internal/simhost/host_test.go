package simhost

import (
	"net"
	"testing"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/sdl"
	"github.com/aren55555/rg35xx-pro/internal/simproto"
)

func TestSimHostRoundTrip(t *testing.T) {
	serverConn, clientConn := net.Pipe()
	defer func() { _ = serverConn.Close() }()

	serverErr := make(chan error, 1)
	go func() {
		conn := serverConn
		defer func() { _ = conn.Close() }()

		// 1. Expect Hello
		mt, payload, err := simproto.ReadMessage(conn)
		if err != nil || mt != simproto.MsgHello {
			serverErr <- err
			return
		}
		hello, err := simproto.DecodeHello(payload)
		if err != nil || hello.Width != 8 || hello.Height != 4 {
			serverErr <- err
			return
		}

		// 2. Send live InputPacket to guest
		in := simproto.InputPacket{
			Buttons:         simproto.BtnA | simproto.BtnRight,
			ControllersOpen: 1,
			HWFlags:         simproto.HWHdmiConnected,
			BatteryPct:      77,
			Brightness:      180,
			VolumePct:       65,
		}
		if err := simproto.WriteMessage(conn, simproto.MsgInput, simproto.EncodeInput(in)); err != nil {
			serverErr <- err
			return
		}

		// 3. Expect Frame
		mt, payload, err = simproto.ReadMessage(conn)
		if err != nil || mt != simproto.MsgFrame {
			serverErr <- err
			return
		}
		f, err := simproto.DecodeFrame(payload)
		if err != nil || f.Width != 8 || f.Height != 4 || f.FrameNum != 1 {
			serverErr <- err
			return
		}

		// 4. Expect Audio
		mt, payload, err = simproto.ReadMessage(conn)
		if err != nil || mt != simproto.MsgAudio {
			serverErr <- err
			return
		}
		sr, samples, err := simproto.DecodeAudio(payload)
		if err != nil || sr != 44100 || len(samples) != 4 {
			serverErr <- err
			return
		}

		serverErr <- nil
	}()

	host, err := InitConn(clientConn, sdl.Config{
		Title:         "test-app",
		LogicalWidth:  8,
		LogicalHeight: 4,
		SampleRate:    44100,
		AudioEnabled:  true,
	})
	if err != nil {
		t.Fatalf("Init: %v", err)
	}
	defer host.Close()

	// Wait briefly for server's MsgInput to arrive.
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		in := host.PollInput()
		if in.A && in.Right && in.ControllersOpen == 1 {
			break
		}
		time.Sleep(5 * time.Millisecond)
	}

	gotIn := host.PollInput()
	if !gotIn.A || !gotIn.Right || gotIn.ControllersOpen != 1 {
		t.Fatalf("expected input A+Right, got %+v", gotIn)
	}
	hw := host.HardwareState()
	if !hw.HDMIConnected || hw.BatteryPct != 77 || hw.Brightness != 180 || hw.VolumePct != 65 {
		t.Fatalf("unexpected hardware state: %+v", hw)
	}

	rgba := make([]byte, 8*4*4)
	if err := host.Present(rgba); err != nil {
		t.Fatalf("Present: %v", err)
	}
	if err := host.QueueAudio([]int16{100, -100, 200, -200}); err != nil {
		t.Fatalf("QueueAudio: %v", err)
	}

	if err := <-serverErr; err != nil {
		t.Fatalf("server error: %v", err)
	}
}
