package audio

import (
	"encoding/binary"
	"fmt"
	"math"
	"os"
	"path"
	"path/filepath"
	"strings"
)

// SampleDef describes a PCM/mu-law WAV sample clip (or time slice within an atlas WAV)
// registered by an Elm cartridge via Ports.audio and triggered via frame.sfx.
type SampleDef struct {
	Path      string  `json:"path"`                // relative path inside cartridge asset dir (e.g. "assets/numbers.wav")
	StartMs   float64 `json:"start_ms,omitempty"`  // optional slice start in milliseconds
	EndMs     float64 `json:"end_ms,omitempty"`    // optional slice end in milliseconds (0 = end of file)
	Gain      float64 `json:"gain,omitempty"`      // linear gain (default 0.95, clamped 0..1.5)
	Exclusive bool    `json:"exclusive,omitempty"` // true = stop any currently playing exclusive sample before starting
	Loop      bool    `json:"loop,omitempty"`      // true = seamlessly wrap playback when reaching end of slice
}

type loadedSample struct {
	pcm       []float32 // mono samples resampled to Synth.sampleRate
	gain      float64
	exclusive bool
	loop      bool
}

type samplePlayback struct {
	pcm       []float32
	pos       int
	gain      float64
	exclusive bool
	loop      bool
}

// SetAssetDir configures the cartridge root directory used to resolve relative
// SampleDef paths registered via Ports.audio.
func (s *Synth) SetAssetDir(dir string) {
	s.assetDir = filepath.Clean(strings.TrimSpace(dir))
	if s.assetDir == "." && strings.TrimSpace(dir) == "" {
		s.assetDir = ""
	}
}

// RegisterSample loads (with per-file caching) and registers a named WAV sample or slice.
func (s *Synth) RegisterSample(name string, def SampleDef) error {
	if name == "" {
		return nil
	}
	if s.assetDir == "" {
		return fmt.Errorf("register sample %q: asset directory not configured", name)
	}
	rel, err := cleanSampleRelPath(def.Path)
	if err != nil {
		return fmt.Errorf("register sample %q: %w", name, err)
	}
	fullPath := filepath.Join(s.assetDir, filepath.FromSlash(rel))

	filePCM, ok := s.wavCache[fullPath]
	if !ok {
		decoded, err := loadWAVResampled(fullPath, s.sampleRate)
		if err != nil {
			return fmt.Errorf("register sample %q (%s): %w", name, rel, err)
		}
		s.wavCache[fullPath] = decoded
		filePCM = decoded
	}

	startIdx := 0
	if def.StartMs > 0 {
		startIdx = int(math.Round(def.StartMs * float64(s.sampleRate) / 1000.0))
	}
	endIdx := len(filePCM)
	if def.EndMs > 0 {
		endIdx = int(math.Round(def.EndMs * float64(s.sampleRate) / 1000.0))
	}
	startIdx = max(0, min(startIdx, len(filePCM)))
	endIdx = max(startIdx, min(endIdx, len(filePCM)))
	if endIdx <= startIdx {
		return fmt.Errorf("register sample %q: empty slice [%.1fms..%.1fms]", name, def.StartMs, def.EndMs)
	}

	gain := def.Gain
	if gain <= 0 {
		gain = 0.95
	}
	gain = min(1.5, gain)

	s.customSamples[name] = loadedSample{
		pcm:       filePCM[startIdx:endIdx],
		gain:      gain,
		exclusive: def.Exclusive,
		loop:      def.Loop,
	}
	return nil
}

func (s *Synth) playSample(ls loadedSample) {
	if len(ls.pcm) == 0 {
		return
	}
	if ls.exclusive {
		dst := s.activeSamples[:0]
		for _, pb := range s.activeSamples {
			if !pb.exclusive {
				dst = append(dst, pb)
			}
		}
		s.activeSamples = dst
	}
	if len(s.activeSamples) >= 16 {
		s.activeSamples = s.activeSamples[1:]
	}
	s.activeSamples = append(s.activeSamples, samplePlayback{
		pcm:       ls.pcm,
		pos:       0,
		gain:      ls.gain,
		exclusive: ls.exclusive,
		loop:      ls.loop,
	})
}

func (s *Synth) advanceSamplesMuted(numSamples int) {
	dst := s.activeSamples[:0]
	for i := range s.activeSamples {
		pb := &s.activeSamples[i]
		pb.pos += numSamples
		if pb.loop && len(pb.pcm) > 0 {
			pb.pos %= len(pb.pcm)
			dst = append(dst, *pb)
		} else if pb.pos < len(pb.pcm) {
			dst = append(dst, *pb)
		}
	}
	s.activeSamples = dst
}

func (s *Synth) pruneSamples() {
	dst := s.activeSamples[:0]
	for i := range s.activeSamples {
		if s.activeSamples[i].loop || s.activeSamples[i].pos < len(s.activeSamples[i].pcm) {
			dst = append(dst, s.activeSamples[i])
		}
	}
	s.activeSamples = dst
}

func cleanSampleRelPath(raw string) (string, error) {
	if strings.TrimSpace(raw) == "" {
		return "", fmt.Errorf("sample path is empty")
	}
	if strings.Contains(raw, `\`) {
		return "", fmt.Errorf("sample path %q must use forward slashes", raw)
	}
	if strings.HasPrefix(raw, "/") || filepath.IsAbs(raw) {
		return "", fmt.Errorf("sample path %q must be relative", raw)
	}
	clean := path.Clean(raw)
	if clean == "." || clean == ".." || strings.HasPrefix(clean, "../") || strings.HasPrefix(clean, "/") {
		return "", fmt.Errorf("sample path %q escapes cartridge directory", raw)
	}
	return clean, nil
}

// loadWAVResampled decodes a RIFF/WAVE file (16-bit PCM format=1 or 8-bit G.711 mu-law format=7)
// into mono float32 samples in [-1, 1] resampled to targetRate Hz.
func loadWAVResampled(filePath string, targetRate int) ([]float32, error) {
	raw, err := os.ReadFile(filePath)
	if err != nil {
		return nil, err
	}
	if len(raw) < 12 || string(raw[0:4]) != "RIFF" || string(raw[8:12]) != "WAVE" {
		return nil, fmt.Errorf("not a valid RIFF/WAVE file")
	}

	var (
		hasFmt        bool
		audioFormat   uint16
		channels      uint16
		srcSampleRate uint32
		bitsPerSample uint16
		dataChunk     []byte
	)

	off := 12
	for off+8 <= len(raw) {
		chunkID := string(raw[off : off+4])
		chunkSize := int(binary.LittleEndian.Uint32(raw[off+4 : off+8]))
		off += 8
		if chunkSize < 0 || off+chunkSize > len(raw) {
			return nil, fmt.Errorf("truncated WAV chunk %q", chunkID)
		}
		chunk := raw[off : off+chunkSize]
		switch chunkID {
		case "fmt ":
			if len(chunk) < 16 {
				return nil, fmt.Errorf("short WAV fmt chunk")
			}
			audioFormat = binary.LittleEndian.Uint16(chunk[0:2])
			channels = binary.LittleEndian.Uint16(chunk[2:4])
			srcSampleRate = binary.LittleEndian.Uint32(chunk[4:8])
			bitsPerSample = binary.LittleEndian.Uint16(chunk[14:16])
			hasFmt = true
		case "data":
			dataChunk = chunk
		}
		off += chunkSize
		if chunkSize%2 == 1 && off < len(raw) {
			off++ // RIFF chunks are word-aligned
		}
	}

	if !hasFmt || len(dataChunk) == 0 {
		return nil, fmt.Errorf("missing WAV fmt or data chunk")
	}
	if channels == 0 || channels > 2 || srcSampleRate == 0 {
		return nil, fmt.Errorf("unsupported WAV parameters (ch=%d rate=%d)", channels, srcSampleRate)
	}

	var mono []float32
	switch {
	case audioFormat == 1 && bitsPerSample == 16:
		frameBytes := int(channels) * 2
		numFrames := len(dataChunk) / frameBytes
		mono = make([]float32, numFrames)
		for i := range numFrames {
			base := i * frameBytes
			s0 := int16(binary.LittleEndian.Uint16(dataChunk[base : base+2]))
			if channels == 1 {
				mono[i] = float32(s0) / 32768.0
			} else {
				s1 := int16(binary.LittleEndian.Uint16(dataChunk[base+2 : base+4]))
				mono[i] = float32(int32(s0)+int32(s1)) / 65536.0
			}
		}
	case audioFormat == 7 && bitsPerSample == 8:
		frameBytes := int(channels)
		numFrames := len(dataChunk) / frameBytes
		mono = make([]float32, numFrames)
		for i := range numFrames {
			base := i * frameBytes
			s0 := decodeMuLaw(dataChunk[base])
			if channels == 1 {
				mono[i] = float32(s0) / 32768.0
			} else {
				s1 := decodeMuLaw(dataChunk[base+1])
				mono[i] = float32(int32(s0)+int32(s1)) / 65536.0
			}
		}
	default:
		return nil, fmt.Errorf("unsupported WAV encoding (format=%d bits=%d)", audioFormat, bitsPerSample)
	}

	if int(srcSampleRate) == targetRate || len(mono) <= 1 {
		return mono, nil
	}

	// Linear interpolation resample from srcSampleRate -> targetRate.
	ratio := float64(srcSampleRate) / float64(targetRate)
	outLen := int(math.Round(float64(len(mono)) * float64(targetRate) / float64(srcSampleRate)))
	if outLen <= 0 {
		return nil, nil
	}
	out := make([]float32, outLen)
	lastSrc := len(mono) - 1
	for i := range outLen {
		srcPos := float64(i) * ratio
		idx := int(srcPos)
		if idx >= lastSrc {
			out[i] = mono[lastSrc]
			continue
		}
		frac := float32(srcPos - float64(idx))
		out[i] = mono[idx]*(1-frac) + mono[idx+1]*frac
	}
	return out, nil
}

// decodeMuLaw decodes one G.711 mu-law byte into a signed 16-bit linear PCM sample.
func decodeMuLaw(u byte) int16 {
	u = ^u
	sign := u & 0x80
	exponent := (u >> 4) & 0x07
	mantissa := u & 0x0f
	sample := (int16(mantissa)<<3 + 0x84) << exponent
	sample -= 0x84
	if sign != 0 {
		return -sample
	}
	return sample
}
