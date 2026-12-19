package simws

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"io"
	"net"
	"testing"
)

func TestComputeAcceptKeyRFC6455Vector(t *testing.T) {
	// Official RFC 6455 Section 4.2.2 test vector.
	got := computeAcceptKey("dGhlIHNhbXBsZSBub25jZQ==")
	want := "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="
	if got != want {
		t.Fatalf("computeAcceptKey = %q want %q", got, want)
	}
}

func TestReadWriteFramesOverPipe(t *testing.T) {
	serverPipe, clientPipe := net.Pipe()
	defer func() {
		_ = serverPipe.Close()
		_ = clientPipe.Close()
	}()

	sConn := &Conn{
		netConn: serverPipe,
		br:      bufio.NewReader(serverPipe),
		bw:      bufio.NewWriter(serverPipe),
	}

	done := make(chan error, 1)
	go func() {
		// Client writes a masked binary frame to server.
		payload := []byte("rg35xx-pro-input")
		mask := [4]byte{0x12, 0x34, 0x56, 0x78}
		var frame bytes.Buffer
		frame.WriteByte(0x80 | OpBinary)
		frame.WriteByte(0x80 | byte(len(payload)))
		frame.Write(mask[:])
		for i, b := range payload {
			frame.WriteByte(b ^ mask[i%4])
		}
		if _, err := clientPipe.Write(frame.Bytes()); err != nil {
			done <- err
			return
		}

		// Client reads unmasked binary response from server (size > 125 to test 16-bit length).
		hdr := make([]byte, 4)
		if _, err := io.ReadFull(clientPipe, hdr); err != nil {
			done <- err
			return
		}
		if hdr[0] != (0x80|OpBinary) || hdr[1] != 126 {
			done <- io.ErrUnexpectedEOF
			return
		}
		n := int(binary.BigEndian.Uint16(hdr[2:4]))
		got := make([]byte, n)
		if _, err := io.ReadFull(clientPipe, got); err != nil {
			done <- err
			return
		}
		if n != 300 || got[0] != 0xAA || got[299] != 0x55 {
			done <- io.ErrShortBuffer
			return
		}
		done <- nil
	}()

	op, msg, err := sConn.ReadMessage()
	if err != nil {
		t.Fatalf("ReadMessage: %v", err)
	}
	if op != OpBinary || string(msg) != "rg35xx-pro-input" {
		t.Fatalf("unexpected msg: op=%d data=%q", op, string(msg))
	}

	resp := make([]byte, 300)
	resp[0] = 0xAA
	resp[299] = 0x55
	if err := sConn.WriteBinary(resp); err != nil {
		t.Fatalf("WriteBinary: %v", err)
	}

	if err := <-done; err != nil {
		t.Fatalf("client goroutine failed: %v", err)
	}
}
