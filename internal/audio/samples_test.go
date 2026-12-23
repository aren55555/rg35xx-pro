package audio

import (
	"encoding/binary"
	"math"
	"os"
	"path/filepath"
	"testing"
)

func writeTestPCM16WAV(t *testing.T, p string, sampleRate int, samples []int16) {
	t.Helper()
	dataSize := len(samples) * 2
	buf := make([]byte, 44+dataSize)
	copy(buf[0:4], "RIFF")
	binary.LittleEndian.PutUint32(buf[4:8], uint32(36+dataSize))
	copy(buf[8:12], "WAVE")
	copy(buf[12:16], "fmt ")
	binary.LittleEndian.PutUint32(buf[16:20], 16)
	binary.LittleEndian.PutUint16(buf[20:22], 1) // PCM
	binary.LittleEndian.PutUint16(buf[22:24], 1) // mono
	binary.LittleEndian.PutUint32(buf[24:28], uint32(sampleRate))
	binary.LittleEndian.PutUint32(buf[28:32], uint32(sampleRate*2))
	binary.LittleEndian.PutUint16(buf[32:34], 2)
	binary.LittleEndian.PutUint16(buf[34:36], 16)
	copy(buf[36:40], "data")
	binary.LittleEndian.PutUint32(buf[40:44], uint32(dataSize))
	for i, s := range samples {
		binary.LittleEndian.PutUint16(buf[44+i*2:46+i*2], uint16(s))
	}
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, buf, 0o644); err != nil {
		t.Fatal(err)
	}
}

func TestSynthWAVSampleSlicePlaybackAndExclusiveCutoff(t *testing.T) {
	tmp := t.TempDir()
	// 16kHz 400ms WAV: first 200ms silent, second 200ms 440Hz sine wave.
	const sr = 16000
	samples := make([]int16, sr*4/10)
	for i := sr * 2 / 10; i < len(samples); i++ {
		samples[i] = int16(24000 * math.Sin(2*math.Pi*440*float64(i)/sr))
	}
	writeTestPCM16WAV(t, filepath.Join(tmp, "assets", "atlas.wav"), sr, samples)

	s := New(44100)
	s.SetAssetDir(tmp)

	bank := []byte(`{
		"samples": {
			"silent_half": {"path": "assets/atlas.wav", "start_ms": 0, "end_ms": 180, "exclusive": true},
			"tone_half":   {"path": "assets/atlas.wav", "start_ms": 210, "end_ms": 390, "exclusive": true}
		}
	}`)
	if err := s.RegisterBankJSON(bank); err != nil {
		t.Fatalf("RegisterBankJSON: %v", err)
	}

	// Playing tone_half produces strong audible PCM.
	s.Play("tone_half")
	pcm := s.RenderFrame(2205) // 50ms at 44.1kHz
	peak := int16(0)
	for _, v := range pcm {
		if v < 0 {
			v = -v
		}
		if v > peak {
			peak = v
		}
	}
	if peak < 3000 {
		t.Fatalf("expected audible tone_half sample playback (peak >= 3000), got %d", peak)
	}

	// Triggering exclusive silent_half immediately cuts off tone_half!
	s.Play("silent_half")
	pcm2 := s.RenderFrame(2205)
	peak2 := int16(0)
	for _, v := range pcm2 {
		if v < 0 {
			v = -v
		}
		if v > peak2 {
			peak2 = v
		}
	}
	if peak2 > 200 {
		t.Fatalf("expected exclusive silent_half to stop tone_half, got peak %d", peak2)
	}

	// Reject path traversal outside asset directory.
	if err := s.RegisterSample("bad", SampleDef{Path: "../etc/passwd"}); err == nil {
		t.Fatal("expected error for escaping relative sample path")
	}
}

func TestDecodeMuLawSymmetry(t *testing.T) {
	if got := decodeMuLaw(0xFF); got != 0 {
		t.Fatalf("expected 0xFF mu-law to decode to 0, got %d", got)
	}
	pos := decodeMuLaw(0x80) // max positive
	neg := decodeMuLaw(0x00) // max negative
	if pos <= 30000 || neg >= -30000 || pos != -neg {
		t.Fatalf("unexpected mu-law extremes: pos=%d neg=%d", pos, neg)
	}
}

func TestSynthLoopingWAVSampleWrapsSeamlessly(t *testing.T) {
	tmp := t.TempDir()
	const sr = 16000
	samples := make([]int16, sr/10) // 100ms steady 440Hz sine loop
	for i := range samples {
		samples[i] = int16(20000 * math.Sin(2*math.Pi*440*float64(i)/sr))
	}
	writeTestPCM16WAV(t, filepath.Join(tmp, "assets", "loop.wav"), sr, samples)

	s := New(44100)
	s.SetAssetDir(tmp)
	if err := s.RegisterSample("bg", SampleDef{Path: "assets/loop.wav", Loop: true, Exclusive: true}); err != nil {
		t.Fatalf("RegisterSample: %v", err)
	}
	s.Play("bg")
	// Render 350ms (3.5x the 100ms loop length) and verify audio is still strong on the final 50ms!
	for range 6 {
		_ = s.RenderFrame(2205)
	}
	tail := s.RenderFrame(2205)
	peak := int16(0)
	for _, v := range tail {
		if v < 0 {
			v = -v
		}
		if v > peak {
			peak = v
		}
	}
	if peak < 2500 {
		t.Fatalf("expected looping WAV sample to stay active past 3x loop length, got peak %d", peak)
	}
}
