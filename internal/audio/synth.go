// Package audio implements the pure-Go chiptune PCM synthesizer and acoustic profiles for rg-runtime.
package audio

import (
	"bytes"
	"encoding/json"
	"fmt"
	"math"
	"math/rand/v2"
	"strings"

	"google.golang.org/protobuf/proto"

	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

type waveKind uint8

const (
	waveSquare waveKind = iota
	waveTriangle
	waveSawtooth
	waveSine
	waveNoise
)

type filterKind uint8

const (
	filterNone filterKind = iota
	filterLowpass
	filterBandpass
)

type envKind uint8

const (
	envExpDecay envKind = iota
	envNote
	envWobble
	envLinear
)

// SongDef defines a looping chiptune or space-synth background track (MIDI note numbers; 0 = rest).
type SongDef struct {
	BPM       float64 `json:"bpm"`
	Bass      []int   `json:"bass"`
	Lead      []int   `json:"lead"`
	Pad       []int   `json:"pad,omitempty"`
	Arp       []int   `json:"arp,omitempty"`
	Style     string  `json:"style,omitempty"` // "" (chiptune) | "space" (ethereal synth + dotted-8th echo)
	HiHatStep int     `json:"hihat_step,omitempty"`
}

// SFXStep defines one tone, arpeggio sequence, or filtered noise burst in a custom SFX cue.
type SFXStep struct {
	Wave  string  `json:"wave"`            // "square" | "triangle" | "sawtooth" | "sine" | "noise"
	Freq0 float64 `json:"freq0,omitempty"` // start frequency Hz (tones) or lowpass start Hz (noise)
	Freq1 float64 `json:"freq1,omitempty"` // end frequency Hz (0 = steady)
	Dur   float64 `json:"dur"`             // duration in seconds
	Vol   float64 `json:"vol"`             // linear gain (e.g. 0.05..0.5)
	Delay float64 `json:"delay,omitempty"` // start offset in seconds
	Notes []int   `json:"notes,omitempty"` // optional MIDI arpeggio sequence
	Gap   float64 `json:"gap,omitempty"`   // seconds between notes in Notes
}

// SynthLabSpec drives an optional continuous dual-oscillator wave-interference
// synthesizer controlled in real time by an Elm game via Ports.audio.
type SynthLabSpec struct {
	Enabled bool    `json:"enabled"`
	Wave1   string  `json:"wave1"`  // "sine" | "triangle" | "square" | "saw"
	Freq1   float64 `json:"freq1"`  // Hz (clamped 40..2000)
	Wave2   string  `json:"wave2"`  // "sine" | "triangle" | "square" | "saw"
	Freq2   float64 `json:"freq2"`  // Hz (clamped 40..2000)
	Phase2  float64 `json:"phase2"` // degrees (0..360)
	Op      string  `json:"op"`     // "add" (0.5*(w1+w2)) | "sub" (0.5*(w1-w2))
	Gain    float64 `json:"gain"`   // linear amplitude (default 0.34, clamped 0..0.6)
}

// Bank bundles custom background songs, SFX cues, WAV sample clips, optional SynthLab
// continuous dual-wave state, and optional EngineSynth continuous engine synthesizer state.
type Bank struct {
	Songs       map[string]SongDef   `json:"songs,omitempty"`
	SFX         map[string][]SFXStep `json:"sfx,omitempty"`
	Samples     map[string]SampleDef `json:"samples,omitempty"`
	SynthLab    *SynthLabSpec        `json:"synth_lab,omitempty"`
	EngineSynth *EngineSynthSpec     `json:"engine_synth,omitempty"`
}

var defaultSongs = map[string]SongDef{
	// Mount Diablo tracks
	"title": {
		BPM:  120,
		Bass: []int{48, 0, 55, 0, 48, 0, 55, 0, 45, 0, 52, 0, 45, 0, 52, 0, 41, 0, 48, 0, 41, 0, 48, 0, 43, 0, 50, 0, 43, 0, 47, 0},
		Lead: []int{72, 0, 76, 0, 79, 0, 76, 0, 72, 0, 76, 0, 81, 0, 79, 0, 77, 0, 76, 0, 74, 0, 72, 0, 74, 0, 0, 0, 71, 0, 0, 0},
	},
	"climb": {
		BPM:  140,
		Bass: []int{45, 0, 45, 0, 52, 0, 45, 0, 43, 0, 43, 0, 50, 0, 43, 0, 41, 0, 41, 0, 48, 0, 41, 0, 40, 0, 40, 0, 47, 0, 44, 0},
		Lead: []int{69, 0, 72, 0, 76, 0, 74, 72, 71, 0, 67, 0, 71, 74, 0, 0, 69, 0, 72, 0, 77, 0, 76, 74, 72, 0, 71, 0, 68, 0, 0, 0},
	},
	"boss": {
		BPM:       170,
		Bass:      []int{38, 38, 50, 38, 38, 50, 38, 50, 36, 36, 48, 36, 36, 48, 36, 48, 34, 34, 46, 34, 34, 46, 34, 46, 33, 33, 45, 33, 40, 40, 45, 44},
		Lead:      []int{62, 0, 65, 0, 69, 0, 68, 69, 0, 0, 67, 65, 64, 0, 0, 0, 62, 0, 65, 0, 70, 0, 69, 67, 65, 0, 64, 0, 61, 0, 0, 0},
		HiHatStep: 2,
	},
	"win": {
		BPM:  132,
		Bass: []int{48, 0, 55, 0, 48, 0, 55, 0, 53, 0, 60, 0, 53, 0, 60, 0, 55, 0, 62, 0, 55, 0, 62, 0, 48, 0, 55, 0, 48, 0, 0, 0},
		Lead: []int{72, 76, 79, 84, 0, 79, 84, 0, 77, 81, 84, 89, 0, 84, 89, 0, 79, 83, 86, 91, 0, 86, 91, 0, 84, 0, 84, 0, 84, 0, 0, 0},
	},
	// Freight Company highway game tracks
	"cruise": {
		BPM:  112,
		Bass: []int{38, 0, 45, 0, 38, 0, 45, 0, 43, 0, 50, 0, 43, 0, 48, 0, 41, 0, 48, 0, 41, 0, 48, 0, 45, 0, 52, 0, 45, 0, 43, 0},
		Lead: []int{62, 0, 65, 0, 69, 0, 0, 67, 65, 0, 62, 0, 64, 0, 0, 0, 60, 0, 64, 0, 67, 0, 0, 65, 64, 0, 62, 0, 69, 0, 0, 0},
	},
	"pass": {
		BPM:  128,
		Bass: []int{38, 38, 45, 0, 38, 38, 50, 0, 36, 36, 43, 0, 36, 36, 48, 0, 34, 34, 41, 0, 34, 34, 46, 0, 33, 33, 45, 0, 40, 0, 43, 0},
		Lead: []int{69, 0, 72, 0, 74, 0, 72, 69, 67, 0, 65, 0, 67, 69, 0, 0, 65, 0, 69, 0, 70, 0, 69, 67, 64, 0, 62, 0, 64, 0, 0, 0},
	},
	"hub": {
		BPM:  122,
		Bass: []int{48, 0, 55, 0, 48, 0, 55, 0, 53, 0, 60, 0, 55, 0, 62, 0, 48, 0, 55, 0, 48, 0, 55, 0, 50, 0, 57, 0, 55, 0, 0, 0},
		Lead: []int{72, 76, 79, 0, 84, 0, 79, 0, 77, 81, 84, 0, 79, 0, 0, 0, 72, 76, 79, 0, 84, 0, 86, 0, 84, 0, 0, 0, 79, 0, 0, 0},
	},
}

var popstarTunes = [][]int{
	{72, 74, 76, 79, 76},
	{79, 77, 76, 74, 72, 74},
	{67, 72, 74, 76, 74, 72},
	{76, 76, 79, 81, 79, 76},
	{72, 79, 77, 76, 72},
}

type voice struct {
	wave      waveKind
	env       envKind
	filter    filterKind
	startSec  float64
	durSec    float64
	f0, f1    float64
	vol       float64
	lfoHz     float64
	lfoDepth  float64
	ampLfoHz  float64
	ampLfoDep float64
	filt0     float64
	filt1     float64
	phase     float64
	lfoPhase  float64
	noiseIdx  int
	lpState   float64
	hpState   float64
	prevInput float64
}

// Synth synthesizes 8-bit chiptune music, SFX, and voices into mono S16 PCM.
type Synth struct {
	sampleRate    int
	nowSec        float64
	muted         bool
	track         string
	step          int
	nextNote      float64
	noiseBuf      []float64
	voices        []voice
	lastPlay      map[string]float64
	customSongs   map[string]SongDef
	customSFX     map[string][]SFXStep
	assetDir      string
	wavCache      map[string][]float32
	customSamples map[string]loadedSample
	activeSamples []samplePlayback
	pcmBuf        []int16

	profile     Profile
	outHPState  float64
	outHPPrevIn float64
	outLPState  float64

	// Continuous phase-coherent dual-oscillator SynthLab state.
	labEnabled    bool
	labWave1      waveKind
	labWave2      waveKind
	labFreq1      float64
	labFreq2      float64
	labPhase2Off  float64 // offset in cycles [0, 1)
	labSub        bool    // false = ADD, true = SUB
	labGainTarget float64
	labGainCur    float64
	labPhase1     float64
	labPhase2     float64

	// Continuous physically-modeled 4-engine synthesizer state.
	eng engineSynthState
}

// New creates a chiptune Synth running at sampleRate Hz (e.g. 44100).
func New(sampleRate int) *Synth {
	if sampleRate <= 0 {
		sampleRate = 44100
	}
	// 8-bit sample-and-hold noise buffer matching platform/audio.ts.
	noise := make([]float64, sampleRate)
	rng := rand.New(rand.NewPCG(0xD1AB10, 0x35)) //nolint:gosec // deterministic non-cryptographic noise buffer for chiptune synthesis
	v := 0.0
	for i := range noise {
		if i%4 == 0 {
			v = rng.Float64()*2 - 1
		}
		noise[i] = v
	}
	return &Synth{
		sampleRate:    sampleRate,
		track:         "none",
		noiseBuf:      noise,
		voices:        make([]voice, 0, 64),
		lastPlay:      make(map[string]float64, 32),
		customSongs:   make(map[string]SongDef),
		customSFX:     make(map[string][]SFXStep),
		wavCache:      make(map[string][]float32),
		customSamples: make(map[string]loadedSample),
	}
}

// RegisterSong adds or overrides a named looping chiptune track on this Synth instance.
func (s *Synth) RegisterSong(name string, def SongDef) {
	if name == "" || name == "none" {
		return
	}
	if def.BPM <= 0 {
		def.BPM = 120
	}
	cp := SongDef{
		BPM:       def.BPM,
		Style:     strings.ToLower(strings.TrimSpace(def.Style)),
		HiHatStep: def.HiHatStep,
	}
	if len(def.Bass) > 0 {
		cp.Bass = append([]int(nil), def.Bass...)
	}
	if len(def.Lead) > 0 {
		cp.Lead = append([]int(nil), def.Lead...)
	}
	if len(def.Pad) > 0 {
		cp.Pad = append([]int(nil), def.Pad...)
	}
	if len(def.Arp) > 0 {
		cp.Arp = append([]int(nil), def.Arp...)
	}
	s.customSongs[name] = cp
}

// RegisterSFX adds or overrides a named SFX cue on this Synth instance.
func (s *Synth) RegisterSFX(name string, steps []SFXStep) {
	if name == "" || len(steps) == 0 {
		return
	}
	cp := make([]SFXStep, len(steps))
	for i, st := range steps {
		cp[i] = st
		if len(st.Notes) > 0 {
			cp[i].Notes = append([]int(nil), st.Notes...)
		}
	}
	s.customSFX[name] = cp
}

// SetSynthLab configures the continuous dual-oscillator wave-interference synthesizer.
func (s *Synth) SetSynthLab(spec SynthLabSpec) {
	s.labEnabled = spec.Enabled
	s.labWave1 = parseWaveKind(spec.Wave1)
	s.labWave2 = parseWaveKind(spec.Wave2)
	f1 := spec.Freq1
	if f1 <= 0 {
		f1 = 220
	}
	f1 = max(40.0, min(2000.0, f1))
	f2 := spec.Freq2
	if f2 <= 0 {
		f2 = f1
	}
	f2 = max(40.0, min(2000.0, f2))
	s.labFreq1 = f1
	s.labFreq2 = f2

	off := math.Mod(spec.Phase2, 360.0) / 360.0
	if off < 0 {
		off += 1.0
	}
	s.labPhase2Off = off
	s.labSub = strings.EqualFold(strings.TrimSpace(spec.Op), "sub")

	if !spec.Enabled {
		s.labGainTarget = 0
		return
	}
	g := spec.Gain
	if g <= 0 {
		g = 0.34
	}
	s.labGainTarget = min(0.60, g)
}

// RegisterBank registers all songs, SFX definitions, WAV samples, and optional SynthLab state from a game Bank.
func (s *Synth) RegisterBank(bank Bank) error {
	for name, sg := range bank.Songs {
		s.RegisterSong(name, sg)
	}
	for name, steps := range bank.SFX {
		s.RegisterSFX(name, steps)
	}
	var firstErr error
	for name, smp := range bank.Samples {
		if err := s.RegisterSample(name, smp); err != nil && firstErr == nil {
			firstErr = err
		}
	}
	if bank.SynthLab != nil {
		s.SetSynthLab(*bank.SynthLab)
	}
	if bank.EngineSynth != nil {
		s.SetEngineSynth(*bank.EngineSynth)
	}
	return firstErr
}

// RegisterBankPB decodes a binary gaymboiii.v1.AudioBank protobuf payload and registers it.
func (s *Synth) RegisterBankPB(raw []byte) error {
	var pb settingspb.AudioBank
	if err := proto.Unmarshal(raw, &pb); err != nil {
		return fmt.Errorf("decode audio bank protobuf: %w", err)
	}
	bank := Bank{}
	if len(pb.GetSongs()) > 0 {
		bank.Songs = make(map[string]SongDef, len(pb.GetSongs()))
		for _, sg := range pb.GetSongs() {
			toInts := func(in []uint32) []int {
				if len(in) == 0 {
					return nil
				}
				out := make([]int, len(in))
				for i, v := range in {
					out[i] = int(v)
				}
				return out
			}
			bank.Songs[sg.GetName()] = SongDef{
				BPM:       float64(sg.GetBpm()),
				Bass:      toInts(sg.GetBass()),
				Lead:      toInts(sg.GetLead()),
				Pad:       toInts(sg.GetPad()),
				Arp:       toInts(sg.GetArp()),
				Style:     sg.GetStyle(),
				HiHatStep: int(sg.GetHihatStep()),
			}
		}
	}
	if len(pb.GetSfx()) > 0 {
		bank.SFX = make(map[string][]SFXStep, len(pb.GetSfx()))
		for _, fx := range pb.GetSfx() {
			steps := make([]SFXStep, 0, len(fx.GetSteps()))
			for _, st := range fx.GetSteps() {
				var notes []int
				if len(st.GetNotes()) > 0 {
					notes = make([]int, len(st.GetNotes()))
					for i, n := range st.GetNotes() {
						notes[i] = int(n)
					}
				}
				steps = append(steps, SFXStep{
					Wave:  st.GetWave(),
					Freq0: float64(st.GetFreq0()),
					Freq1: float64(st.GetFreq1()),
					Dur:   float64(st.GetDur()),
					Vol:   float64(st.GetVol()),
					Delay: float64(st.GetDelay()),
					Notes: notes,
					Gap:   float64(st.GetGap()),
				})
			}
			bank.SFX[fx.GetName()] = steps
		}
	}
	if len(pb.GetSamples()) > 0 {
		bank.Samples = make(map[string]SampleDef, len(pb.GetSamples()))
		for _, smp := range pb.GetSamples() {
			bank.Samples[smp.GetName()] = SampleDef{
				Path:      smp.GetPath(),
				StartMs:   float64(smp.GetStartMs()),
				EndMs:     float64(smp.GetEndMs()),
				Gain:      float64(smp.GetGain()),
				Exclusive: smp.GetExclusive(),
				Loop:      smp.GetLoop(),
			}
		}
	}
	if lab := pb.GetSynthLab(); lab != nil {
		bank.SynthLab = &SynthLabSpec{
			Enabled: lab.GetEnabled(),
			Wave1:   lab.GetWave1(),
			Freq1:   float64(lab.GetFreq1()),
			Wave2:   lab.GetWave2(),
			Freq2:   float64(lab.GetFreq2()),
			Phase2:  float64(lab.GetPhase2()),
			Op:      lab.GetOp(),
			Gain:    float64(lab.GetGain()),
		}
	}
	if eng := pb.GetEngineSynth(); eng != nil {
		bank.EngineSynth = &EngineSynthSpec{
			Enabled:  eng.GetEnabled(),
			Engine:   eng.GetEngine(),
			RPM:      float64(eng.GetRpm()),
			Throttle: float64(eng.GetThrottle()),
			Boost:    float64(eng.GetBoost()),
			BOV:      float64(eng.GetBov()),
			Pop:      float64(eng.GetPop()),
			Limiter:  eng.GetLimiter(),
			Cranking: eng.GetCranking(),
			Gain:     float64(eng.GetGain()),
		}
	}
	return s.RegisterBank(bank)
}

// RegisterBankJSON decodes either a JSON Bank payload (legacy elm-canvas-v1 / tests)
// or a binary gaymboiii.v1.AudioBank protobuf payload (wasm-canvas-v1) and registers it.
func (s *Synth) RegisterBankJSON(raw []byte) error {
	trimmed := bytes.TrimSpace(raw)
	if len(trimmed) > 0 && trimmed[0] != '{' {
		return s.RegisterBankPB(raw)
	}
	var bank Bank
	if err := json.Unmarshal(raw, &bank); err != nil {
		return fmt.Errorf("decode audio bank: %w", err)
	}
	return s.RegisterBank(bank)
}

// SetMuted toggles audio output while keeping sequencer timing consistent.
func (s *Synth) SetMuted(m bool) {
	s.muted = m
}

// SetProfile selects the active master voicing / speaker-EQ profile (gapless switching).
func (s *Synth) SetProfile(p Profile) {
	s.profile = p
}

// Profile returns the currently active master voicing profile.
func (s *Synth) Profile() Profile {
	return s.profile
}

// SetTrack switches the active background chiptune track ("title", "climb", "boss", "win", "none").
func (s *Synth) SetTrack(t string) {
	if t == "" {
		t = "none"
	}
	if t == s.track {
		return
	}
	s.track = t
	s.step = 0
	s.nextNote = s.nowSec + 0.02
}

// Play triggers one built-in, custom-registered, or voice_* SFX cue with 45ms debounce.
func (s *Synth) Play(name string) {
	if s.muted || name == "" {
		return
	}
	if prev, ok := s.lastPlay[name]; ok && s.nowSec-prev < 0.045 {
		return
	}
	s.lastPlay[name] = s.nowSec

	if ls, ok := s.customSamples[name]; ok {
		s.playSample(ls)
		return
	}

	if steps, ok := s.customSFX[name]; ok {
		s.playCustomSFX(steps)
		return
	}

	if key, ok := strings.CutPrefix(name, "voice_"); ok {
		s.playVoice(key)
		return
	}

	switch name {
	case "jump":
		s.addTone(300, 0.12, waveSquare, 0.06, 620, 0)
	case "djump":
		s.addTone(480, 0.14, waveSquare, 0.06, 980, 0)
	case "punch":
		s.addNoise(0.08, 0.30, 1400, 300, 0)
	case "swish":
		s.addNoise(0.12, 0.20, 3500, 700, 0)
	case "sword":
		s.addTone(900, 0.18, waveSquare, 0.06, 1900, 0)
		s.addNoise(0.12, 0.12, 5000, 1500, 0)
	case "gun":
		s.addNoise(0.05, 0.20, 2600, 500, 0)
		s.addTone(170, 0.04, waveSquare, 0.05, 80, 0)
	case "rocket":
		s.addNoise(0.35, 0.22, 500, 2200, 0)
	case "boom":
		s.addNoise(0.70, 0.50, 900, 60, 0)
		s.addTone(90, 0.45, waveTriangle, 0.35, 30, 0)
	case "fart":
		s.playFart()
	case "laser":
		s.addTone(1500, 0.20, waveSquare, 0.05, 180, 0)
	case "hurt":
		s.addTone(240, 0.18, waveSquare, 0.10, 110, 0)
	case "coin":
		s.addTone(988, 0.07, waveSquare, 0.05, 0, 0)
		s.addTone(1319, 0.14, waveSquare, 0.05, 0, 0.07)
	case "diamond":
		s.addSeq([]int{84, 88, 91, 96}, 0.12, waveSquare, 0.05, 0.05)
	case "heart":
		s.addSeq([]int{72, 76, 79, 84}, 0.12, waveTriangle, 0.12, 0.06)
	case "pickup":
		s.addSeq([]int{67, 72, 76, 79}, 0.10, waveSquare, 0.07, 0.05)
	case "enemyDie":
		s.addNoise(0.20, 0.20, 2000, 200, 0)
		s.addTone(500, 0.20, waveSquare, 0.06, 120, 0)
	case "ko":
		s.addSeq([]int{69, 66, 63, 57}, 0.18, waveSquare, 0.08, 0.12)
	case "roar":
		s.addNoise(1.20, 0.40, 350, 90, 0)
		s.addTone(80, 1.10, waveSawtooth, 0.12, 45, 0)
	case "clear":
		s.addSeq([]int{72, 76, 79, 84, 79, 84}, 0.22, waveSquare, 0.07, 0.11)
	case "breath":
		s.addNoise(1.60, 0.25, 1200, 300, 0)
	case "freeze":
		s.addTone(1800, 0.30, waveTriangle, 0.05, 2600, 0)
	case "zap":
		s.addTone(220, 1.40, waveSawtooth, 0.05, 160, 0)
		s.addTone(330, 1.40, waveSquare, 0.03, 240, 0)
	case "stomp":
		s.addTone(90, 0.30, waveTriangle, 0.35, 35, 0)
		s.addNoise(0.30, 0.30, 500, 80, 0)
	case "select":
		s.addTone(660, 0.08, waveSquare, 0.07, 0, 0)
		s.addTone(990, 0.10, waveSquare, 0.07, 0, 0.08)
	case "ui_move":
		s.addTone(740, 0.035, waveTriangle, 0.09, 880, 0)
	case "ui_tick":
		s.addTone(640, 0.028, waveTriangle, 0.07, 700, 0)
	case "ui_open":
		s.addTone(523, 0.05, waveTriangle, 0.10, 0, 0)
		s.addTone(784, 0.075, waveTriangle, 0.10, 0, 0.045)
	case "ui_back":
		s.addTone(659, 0.045, waveTriangle, 0.09, 0, 0)
		s.addTone(440, 0.065, waveTriangle, 0.09, 0, 0.04)
	case "ui_locked":
		s.addTone(220, 0.055, waveTriangle, 0.11, 180, 0)
		s.addTone(170, 0.07, waveTriangle, 0.10, 140, 0.06)
	case "ui_launch":
		s.addSeq([]int{72, 76, 79, 84}, 0.085, waveTriangle, 0.13, 0.055)
		s.addTone(1046.5, 0.16, waveSquare, 0.04, 0, 0.165)
	case "shoot":
		s.addTone(600, 0.12, waveSquare, 0.05, 300, 0)
	case "crumble":
		s.addNoise(0.40, 0.15, 800, 200, 0)
	case "cash":
		s.addTone(1568, 0.06, waveSquare, 0.05, 0, 0)
		s.addTone(2093, 0.18, waveSquare, 0.05, 0, 0.06)
		s.addNoise(0.08, 0.10, 6000, 2000, 0)
	case "jet":
		s.addNoise(2.20, 0.18, 400, 2500, 0)
		s.addTone(220, 2.20, waveSawtooth, 0.025, 110, 0)
	case "win":
		s.addSeq([]int{72, 76, 79, 84, 88, 91, 96}, 0.30, waveSquare, 0.08, 0.13)

	// Freight Company highway game cues
	case "horn":
		// Two-tone diesel air horn chord (F3 + A3).
		s.addTone(174.6, 0.34, waveSawtooth, 0.20, 172, 0)
		s.addTone(220, 0.34, waveSawtooth, 0.16, 217, 0)
	case "lane":
		s.addTone(220, 0.06, waveTriangle, 0.12, 290, 0)
	case "boost":
		s.addTone(260, 0.22, waveSawtooth, 0.16, 740, 0)
	case "hub":
		s.addTone(523.25, 0.10, waveSquare, 0.14, 0, 0)
		s.addTone(659.25, 0.10, waveSquare, 0.14, 0, 0.09)
		s.addTone(783.99, 0.12, waveSquare, 0.14, 0, 0.18)
		s.addTone(1046.5, 0.22, waveSquare, 0.16, 0, 0.28)
	case "crash":
		s.addNoise(0.24, 0.28, 3000, 300, 0)
		s.addTone(140, 0.22, waveSawtooth, 0.22, 48, 0)
	case "takeover":
		s.addTone(330, 0.10, waveTriangle, 0.15, 494, 0)
	case "autopilot":
		s.addTone(494, 0.12, waveTriangle, 0.12, 330, 0)
	case "click":
		s.addTone(620, 0.04, waveSquare, 0.09, 740, 0)
	}
}

func (s *Synth) playCustomSFX(steps []SFXStep) {
	for _, st := range steps {
		dur := st.Dur
		if dur <= 0 {
			dur = 0.10
		}
		vol := st.Vol
		if vol <= 0 {
			vol = 0.12
		}
		delay := max(st.Delay, 0)
		w := parseWaveKind(st.Wave)
		if w == waveNoise {
			filt0 := st.Freq0
			if filt0 <= 0 {
				filt0 = 4000
			}
			s.addNoise(dur, vol, filt0, st.Freq1, delay)
			continue
		}
		if len(st.Notes) > 0 {
			gap := st.Gap
			if gap < 0 {
				gap = 0
			}
			for i, n := range st.Notes {
				if n <= 0 {
					continue
				}
				s.addTone(midiHz(n), dur, w, vol, 0, delay+float64(i)*gap)
			}
			continue
		}
		f0 := st.Freq0
		if f0 <= 0 {
			f0 = 440
		}
		s.addTone(f0, dur, w, vol, st.Freq1, delay)
	}
}

func parseWaveKind(name string) waveKind {
	switch strings.ToLower(strings.TrimSpace(name)) {
	case "triangle":
		return waveTriangle
	case "sawtooth", "saw":
		return waveSawtooth
	case "sine":
		return waveSine
	case "noise":
		return waveNoise
	default:
		return waveSquare
	}
}

// RenderFrame advances the synthesizer by numSamples and returns mono S16 PCM.
func (s *Synth) RenderFrame(numSamples int) []int16 {
	if cap(s.pcmBuf) < numSamples {
		s.pcmBuf = make([]int16, numSamples)
	} else {
		s.pcmBuf = s.pcmBuf[:numSamples]
	}

	frameDur := float64(numSamples) / float64(s.sampleRate)
	s.scheduleMusic(s.nowSec + frameDur + 0.05)

	if s.muted {
		clear(s.pcmBuf)
		s.nowSec += frameDur
		s.pruneVoices()
		s.advanceSamplesMuted(numSamples)
		return s.pcmBuf
	}

	dt := 1.0 / float64(s.sampleRate)
	spec := s.profile.Spec()
	masterGain := spec.Gain * 32767.0
	hpAlpha := 0.0
	if spec.HighpassHz > 0 {
		hpAlpha = 1.0 / (2*math.Pi*spec.HighpassHz*dt + 1.0)
	}
	lpAlpha := 0.0
	if spec.LowpassHz > 0 {
		w := 2 * math.Pi * spec.LowpassHz * dt
		lpAlpha = w / (w + 1.0)
	}

	labGainStep := dt / 0.006 // ~6ms linear click-free ramp on mute/unmute
	labActive := s.labEnabled || s.labGainCur > 0
	engActive := s.eng.enabled || s.eng.gainCur > 0

	for i := range numSamples {
		t := s.nowSec + float64(i)*dt
		mix := 0.0
		for vi := range s.voices {
			v := &s.voices[vi]
			age := t - v.startSec
			if age < 0 || age >= v.durSec {
				continue
			}
			mix += v.sample(age, dt, s.noiseBuf, spec.PulseDuty)
		}
		for si := range s.activeSamples {
			pb := &s.activeSamples[si]
			if pb.pos < len(pb.pcm) {
				mix += float64(pb.pcm[pb.pos]) * pb.gain
				pb.pos++
				if pb.loop && pb.pos >= len(pb.pcm) {
					pb.pos = 0
				}
			}
		}
		if labActive {
			if s.labGainCur < s.labGainTarget {
				s.labGainCur = min(s.labGainTarget, s.labGainCur+labGainStep)
			} else if s.labGainCur > s.labGainTarget {
				s.labGainCur = max(s.labGainTarget, s.labGainCur-labGainStep)
			}
			if s.labGainCur > 0 {
				mix += s.sampleSynthLab(dt) * s.labGainCur
			}
		}
		if engActive {
			if s.eng.gainCur < s.eng.gainTarget {
				s.eng.gainCur = min(s.eng.gainTarget, s.eng.gainCur+labGainStep)
			} else if s.eng.gainCur > s.eng.gainTarget {
				s.eng.gainCur = max(s.eng.gainTarget, s.eng.gainCur-labGainStep)
			}
			if s.eng.gainCur > 0 {
				mix += s.sampleEngineSynth(dt) * s.eng.gainCur
			}
		}
		if hpAlpha > 0 {
			s.outHPState = hpAlpha * (s.outHPState + mix - s.outHPPrevIn)
			s.outHPPrevIn = mix
			mix = s.outHPState
		}
		if lpAlpha > 0 {
			s.outLPState += lpAlpha * (mix - s.outLPState)
			mix = s.outLPState
		}
		// Gentle tanh soft-clipping prevents harsh digital distortion on explosions.
		scaled := math.Tanh(mix*spec.Drive) * masterGain
		if scaled > 32767 {
			scaled = 32767
		} else if scaled < -32768 {
			scaled = -32768
		}
		s.pcmBuf[i] = int16(scaled)
	}

	s.nowSec += frameDur
	s.pruneVoices()
	s.pruneSamples()
	return s.pcmBuf
}

func (s *Synth) lookupSong(name string) (SongDef, bool) {
	if sg, ok := s.customSongs[name]; ok {
		return sg, true
	}
	sg, ok := defaultSongs[name]
	return sg, ok
}

func (s *Synth) scheduleMusic(horizonSec float64) {
	if s.track == "none" {
		s.nextNote = s.nowSec + 0.02
		return
	}
	sg, ok := s.lookupSong(s.track)
	if !ok || (len(sg.Lead) == 0 && len(sg.Bass) == 0 && len(sg.Pad) == 0 && len(sg.Arp) == 0) {
		return
	}
	bpm := sg.BPM
	if bpm <= 0 {
		bpm = 120
	}
	stepDur := 60.0 / bpm / 2.0
	const musicGain = 0.50
	isSpace := sg.Style == "space"

	if s.nextNote < s.nowSec-stepDur {
		s.nextNote = s.nowSec
	}
	for s.nextNote < horizonSec {
		if isSpace {
			s.scheduleSpaceStep(sg, stepDur, musicGain)
		} else {
			if len(sg.Lead) > 0 {
				if lead := sg.Lead[s.step%len(sg.Lead)]; lead > 0 {
					s.pushVoice(voice{
						wave:     waveSquare,
						env:      envNote,
						startSec: s.nextNote,
						durSec:   stepDur * 0.90,
						f0:       midiHz(lead),
						vol:      0.05 * musicGain,
					})
				}
			}
			if len(sg.Bass) > 0 {
				if bass := sg.Bass[s.step%len(sg.Bass)]; bass > 0 {
					s.pushVoice(voice{
						wave:     waveTriangle,
						env:      envNote,
						startSec: s.nextNote,
						durSec:   stepDur * 0.95,
						f0:       midiHz(bass),
						vol:      0.12 * musicGain,
					})
				}
			}
			if sg.HiHatStep > 0 && s.step%sg.HiHatStep == 0 {
				s.pushVoice(voice{
					wave:     waveNoise,
					env:      envExpDecay,
					filter:   filterLowpass,
					startSec: s.nextNote,
					durSec:   0.04,
					vol:      0.05 * musicGain,
					filt0:    6000,
					noiseIdx: rand.IntN(len(s.noiseBuf)), //nolint:gosec // non-cryptographic noise offset for hi-hat synthesis
				})
			}
		}
		s.nextNote += stepDur
		s.step++
	}
}

func (s *Synth) scheduleSpaceStep(sg SongDef, stepDur, musicGain float64) {
	if len(sg.Lead) > 0 {
		if lead := sg.Lead[s.step%len(sg.Lead)]; lead > 0 {
			f := midiHz(lead)
			// Shimmering cosmic triangle lead with gentle 5.2 Hz vibrato + octave stardust overtone.
			s.pushVoice(voice{
				wave:     waveTriangle,
				env:      envWobble,
				filter:   filterLowpass,
				startSec: s.nextNote,
				durSec:   stepDur * 1.55,
				f0:       f,
				lfoHz:    5.2,
				lfoDepth: f * 0.007,
				filt0:    3400,
				vol:      0.11 * musicGain,
			})
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envExpDecay,
				startSec: s.nextNote,
				durSec:   stepDur * 1.25,
				f0:       f * 2.0,
				vol:      0.032 * musicGain,
			})
			// Dotted-eighth space tape-echo taps (+1.5x and +3.0x step)!
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envWobble,
				filter:   filterLowpass,
				startSec: s.nextNote + stepDur*1.5,
				durSec:   stepDur * 1.35,
				f0:       f,
				filt0:    2200,
				vol:      0.048 * musicGain,
			})
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envWobble,
				filter:   filterLowpass,
				startSec: s.nextNote + stepDur*3.0,
				durSec:   stepDur * 1.15,
				f0:       f,
				filt0:    1400,
				vol:      0.022 * musicGain,
			})
		}
	}
	if len(sg.Bass) > 0 {
		if bass := sg.Bass[s.step%len(sg.Bass)]; bass > 0 {
			f := midiHz(bass)
			// Warm lowpass-swept analog synth bass + clean sine sub foundation.
			s.pushVoice(voice{
				wave:     waveSawtooth,
				env:      envNote,
				filter:   filterLowpass,
				startSec: s.nextNote,
				durSec:   stepDur * 1.15,
				f0:       f,
				filt0:    680,
				filt1:    210,
				vol:      0.095 * musicGain,
			})
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envNote,
				startSec: s.nextNote,
				durSec:   stepDur * 1.10,
				f0:       f,
				vol:      0.11 * musicGain,
			})
		}
	}
	if len(sg.Pad) > 0 {
		if pad := sg.Pad[s.step%len(sg.Pad)]; pad > 0 {
			f := midiHz(pad)
			// Lush, slow-breathing chorused nebula pad chord (root + gentle detuned 5th/shimmer).
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envWobble,
				startSec: s.nextNote,
				durSec:   stepDur * 4.2,
				f0:       f,
				lfoHz:    1.4,
				lfoDepth: f * 0.004,
				vol:      0.068 * musicGain,
			})
			s.pushVoice(voice{
				wave:     waveTriangle,
				env:      envWobble,
				filter:   filterLowpass,
				startSec: s.nextNote,
				durSec:   stepDur * 4.2,
				f0:       f * 1.0045,
				filt0:    1350,
				vol:      0.042 * musicGain,
			})
		}
	}
	if len(sg.Arp) > 0 {
		if arp := sg.Arp[s.step%len(sg.Arp)]; arp > 0 {
			f := midiHz(arp)
			// Twinkling starlight crystal arpeggio with subtle space echo.
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envExpDecay,
				startSec: s.nextNote,
				durSec:   stepDur * 1.15,
				f0:       f,
				vol:      0.044 * musicGain,
			})
			s.pushVoice(voice{
				wave:     waveSine,
				env:      envExpDecay,
				startSec: s.nextNote + stepDur*1.5,
				durSec:   stepDur * 0.95,
				f0:       f,
				vol:      0.018 * musicGain,
			})
		}
	}
	if sg.HiHatStep > 0 && s.step%sg.HiHatStep == 0 {
		s.pushVoice(voice{
			wave:     waveNoise,
			env:      envExpDecay,
			filter:   filterLowpass,
			startSec: s.nextNote,
			durSec:   0.032,
			vol:      0.026 * musicGain,
			filt0:    7200,
			filt1:    2800,
			noiseIdx: rand.IntN(len(s.noiseBuf)), //nolint:gosec // non-cryptographic noise offset for cosmic shaker
		})
	}
}

func (s *Synth) playVoice(key string) {
	switch key {
	case "goblin":
		for i, d := range []float64{0, 0.1, 0.2} {
			s.addTone(760-float64(i)*60, 0.07, waveSquare, 0.07, 980-float64(i)*80, d)
		}
	case "fairy":
		s.addSeq([]int{96, 100, 103, 108, 103, 108, 112}, 0.08, waveTriangle, 0.07, 0.04)
		s.addNoise(0.40, 0.03, 9000, 5000, 0)
	case "popstar":
		tune := popstarTunes[rand.IntN(len(popstarTunes))] //nolint:gosec // non-cryptographic tune variation for SFX
		for i, n := range tune {
			f := midiHz(n)
			d := float64(i) * 0.15
			s.addWobble(waveTriangle, f, f*1.01, 0.16, 6, f*0.015, 0.12, filterLowpass, 3000, d)
			s.addTone(f*2, 0.12, waveSquare, 0.015, 0, d)
		}
	case "dino":
		s.addWobble(waveSawtooth, 300, 110, 0.55, 18, 25, 0.14, filterLowpass, 1200, 0)
		s.addNoise(0.50, 0.15, 900, 200, 0)
	case "tree":
		s.addWobble(waveSawtooth, 75, 58, 0.70, 7, 22, 0.16, filterBandpass, 700, 0)
		s.addWobble(waveSawtooth, 60, 50, 0.40, 11, 15, 0.12, filterBandpass, 500, 0.45)
	case "pie":
		s.addNoise(0.30, 0.45, 2500, 200, 0)
		s.addTone(140, 0.15, waveTriangle, 0.30, 40, 0)
	case "dog":
		for _, d := range []float64{0, 0.24} {
			s.addTone(430, 0.14, waveSquare, 0.09, 170, d)
			s.addNoise(0.10, 0.15, 1500, 400, d)
		}
	case "block":
		for i, d := range []float64{0, 0.16} {
			s.addTone(230-float64(i)*40, 0.12, waveTriangle, 0.35, 60, d)
			s.addNoise(0.03, 0.25, 5000, 0, d)
		}
	case "poopy":
		s.playFart()
	case "ghost":
		s.addWobble(waveSine, 280, 520, 0.50, 5, 18, 0.12, filterLowpass, 4000, 0)
		s.addWobble(waveSine, 520, 240, 0.70, 5, 18, 0.12, filterLowpass, 4000, 0.45)
	case "beer":
		s.addWobble(waveSawtooth, 110, 80, 0.60, 14, 30, 0.20, filterLowpass, 500, 0)
		s.addNoise(0.50, 0.06, 600, 200, 0)
	case "spider":
		for _, d := range []float64{0, 0.14} {
			s.addNoise(0.10, 0.20, 9000, 1200, d)
			s.addTone(1900, 0.08, waveTriangle, 0.06, 800, d)
		}
	}
}

func (s *Synth) playFart() {
	s.pushVoice(voice{
		wave:      waveSquare,
		env:       envLinear,
		startSec:  s.nowSec,
		durSec:    0.80,
		f0:        90 + rand.Float64()*40, //nolint:gosec // non-cryptographic pitch jitter for SFX
		f1:        45 + rand.Float64()*15, //nolint:gosec // non-cryptographic pitch jitter for SFX
		vol:       0.10,
		ampLfoHz:  22 + rand.Float64()*12, //nolint:gosec // non-cryptographic LFO jitter for SFX
		ampLfoDep: 0.08,
	})
	s.addNoise(0.60, 0.05, 400, 150, 0)
}

func (s *Synth) addTone(f0, dur float64, w waveKind, vol, f1, delay float64) {
	s.pushVoice(voice{
		wave:     w,
		env:      envExpDecay,
		startSec: s.nowSec + delay,
		durSec:   dur,
		f0:       f0,
		f1:       f1,
		vol:      vol,
	})
}

func (s *Synth) addSeq(notes []int, dur float64, w waveKind, vol, gap float64) {
	for i, n := range notes {
		s.addTone(midiHz(n), dur, w, vol, 0, float64(i)*gap)
	}
}

func (s *Synth) addNoise(dur, vol, filt0, filt1, delay float64) {
	s.pushVoice(voice{
		wave:     waveNoise,
		env:      envExpDecay,
		filter:   filterLowpass,
		startSec: s.nowSec + delay,
		durSec:   dur,
		vol:      vol,
		filt0:    filt0,
		filt1:    filt1,
		noiseIdx: rand.IntN(len(s.noiseBuf)), //nolint:gosec // non-cryptographic noise offset for SFX
	})
}

func (s *Synth) addWobble(w waveKind, f0, f1, dur, lfoHz, lfoDepth, vol float64, fk filterKind, filtHz, delay float64) {
	s.pushVoice(voice{
		wave:     w,
		env:      envWobble,
		filter:   fk,
		startSec: s.nowSec + delay,
		durSec:   dur,
		f0:       f0,
		f1:       f1,
		lfoHz:    lfoHz,
		lfoDepth: lfoDepth,
		vol:      vol,
		filt0:    filtHz,
	})
}

func (s *Synth) pushVoice(v voice) {
	if len(s.voices) >= 96 {
		// Drop oldest finished or quietest voice if overloaded.
		s.pruneVoices()
		if len(s.voices) >= 96 {
			s.voices = s.voices[1:]
		}
	}
	s.voices = append(s.voices, v)
}

func (s *Synth) pruneVoices() {
	dst := s.voices[:0]
	for i := range s.voices {
		if s.voices[i].startSec+s.voices[i].durSec > s.nowSec {
			dst = append(dst, s.voices[i])
		}
	}
	s.voices = dst
}

func (v *voice) sample(age, dt float64, noiseBuf []float64, pulseDuty float64) float64 {
	u := age / v.durSec
	if u < 0 {
		u = 0
	} else if u > 1 {
		u = 1
	}

	var raw float64
	if v.wave == waveNoise {
		raw = noiseBuf[v.noiseIdx]
		v.noiseIdx++
		if v.noiseIdx >= len(noiseBuf) {
			v.noiseIdx = 0
		}
	} else {
		freq := v.f0
		if v.f1 > 0 && v.f0 > 0 {
			freq = v.f0 * math.Pow(v.f1/v.f0, u)
		}
		if v.lfoHz > 0 && v.lfoDepth != 0 {
			v.lfoPhase += v.lfoHz * dt
			if v.lfoPhase >= 1 {
				v.lfoPhase--
			}
			freq += math.Sin(v.lfoPhase*2*math.Pi) * v.lfoDepth
		}
		if freq < 1 {
			freq = 1
		}
		v.phase += freq * dt
		if v.phase >= 1 {
			v.phase -= math.Floor(v.phase)
		}
		switch v.wave {
		case waveSquare:
			duty := pulseDuty
			if duty <= 0 || duty >= 1 {
				duty = 0.5
			}
			if duty == 0.5 {
				if v.phase < 0.5 {
					raw = 1
				} else {
					raw = -1
				}
			} else {
				// DC-balanced pulse wave scaled for matched RMS loudness with 50% square.
				if v.phase < duty {
					raw = 1.15
				} else {
					raw = -1.15 * duty / (1.0 - duty)
				}
			}
		case waveTriangle:
			if v.phase < 0.5 {
				raw = 4*v.phase - 1
			} else {
				raw = 3 - 4*v.phase
			}
		case waveSawtooth:
			raw = 2*v.phase - 1
		case waveSine:
			raw = math.Sin(v.phase * 2 * math.Pi)
		}
	}

	// Simple resonant-free 1-pole lowpass / bandpass filter matching WebAudio filter feel.
	if v.filter != filterNone && v.filt0 > 0 {
		fc := v.filt0
		if v.filt1 > 0 {
			fc = v.filt0 * math.Pow(v.filt1/v.filt0, u)
		}
		alpha := (2 * math.Pi * fc * dt) / (2*math.Pi*fc*dt + 1)
		v.lpState += alpha * (raw - v.lpState)
		if v.filter == filterLowpass {
			raw = v.lpState
		} else {
			hpAlpha := 1 / (2*math.Pi*fc*0.5*dt + 1)
			v.hpState = hpAlpha * (v.hpState + v.lpState - v.prevInput)
			v.prevInput = v.lpState
			raw = v.hpState
		}
	}

	// Amplitude envelope.
	var gain float64
	switch v.env {
	case envExpDecay:
		// Exponential ramp from vol -> 0.0001
		gain = v.vol * math.Pow(0.0001/max(v.vol, 0.0002), u)
	case envNote:
		if u < 0.7 {
			gain = v.vol
		} else {
			gain = v.vol * (1 - (u-0.7)/0.3)
		}
	case envWobble:
		switch {
		case age < 0.03:
			gain = v.vol * (age / 0.03)
		case u < 0.7:
			gain = v.vol
		default:
			gain = v.vol * (1 - (u-0.7)/0.3)
		}
	case envLinear:
		gain = v.vol * (1 - u)
	}

	if v.ampLfoHz > 0 {
		v.lfoPhase += v.ampLfoHz * dt
		if v.lfoPhase >= 1 {
			v.lfoPhase--
		}
		lfo := 1.0
		if v.lfoPhase >= 0.5 {
			lfo = -1.0
		}
		gain += lfo * v.ampLfoDep
		if gain < 0 {
			gain = 0
		}
	}

	return raw * gain
}

func (s *Synth) sampleSynthLab(dt float64) float64 {
	s.labPhase1 += s.labFreq1 * dt
	if s.labPhase1 >= 1 {
		s.labPhase1 -= math.Floor(s.labPhase1)
	}

	var p2 float64
	if math.Abs(s.labFreq1-s.labFreq2) < 1e-9 {
		// Exact phase lock when frequencies match so SUB / 180 deg yields pure mathematical cancellation.
		s.labPhase2 = s.labPhase1
		p2 = s.labPhase1 + s.labPhase2Off
	} else {
		s.labPhase2 += s.labFreq2 * dt
		if s.labPhase2 >= 1 {
			s.labPhase2 -= math.Floor(s.labPhase2)
		}
		p2 = s.labPhase2 + s.labPhase2Off
	}
	if p2 >= 1 {
		p2 -= math.Floor(p2)
	}

	w1 := evalLabWave(s.labWave1, s.labPhase1)
	w2 := evalLabWave(s.labWave2, p2)
	if s.labSub {
		return 0.5 * (w1 - w2)
	}
	return 0.5 * (w1 + w2)
}

func evalLabWave(w waveKind, phase float64) float64 {
	switch w {
	case waveSine:
		return math.Sin(phase * 2 * math.Pi)
	case waveTriangle:
		// Sine-aligned odd triangle: 0 at 0, +1 at 0.25, 0 at 0.5, -1 at 0.75.
		switch {
		case phase < 0.25:
			return 4 * phase
		case phase < 0.75:
			return 2 - 4*phase
		default:
			return 4*phase - 4
		}
	case waveSawtooth:
		// Zero-crossing rising sawtooth: 0 -> +1, jumps to -1 -> 0.
		if phase < 0.5 {
			return 2 * phase
		}
		return 2*phase - 2
	default: // waveSquare
		if phase < 0.5 {
			return 1
		}
		return -1
	}
}

func midiHz(n int) float64 {
	return 440.0 * math.Pow(2, float64(n-69)/12.0)
}
