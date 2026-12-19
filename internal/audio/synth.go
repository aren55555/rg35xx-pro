package audio

import (
	"math"
	"math/rand/v2"
	"strings"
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

type song struct {
	bpm  float64
	bass []int
	lead []int
}

var songs = map[string]song{
	"title": {
		bpm:  120,
		bass: []int{48, 0, 55, 0, 48, 0, 55, 0, 45, 0, 52, 0, 45, 0, 52, 0, 41, 0, 48, 0, 41, 0, 48, 0, 43, 0, 50, 0, 43, 0, 47, 0},
		lead: []int{72, 0, 76, 0, 79, 0, 76, 0, 72, 0, 76, 0, 81, 0, 79, 0, 77, 0, 76, 0, 74, 0, 72, 0, 74, 0, 0, 0, 71, 0, 0, 0},
	},
	"climb": {
		bpm:  140,
		bass: []int{45, 0, 45, 0, 52, 0, 45, 0, 43, 0, 43, 0, 50, 0, 43, 0, 41, 0, 41, 0, 48, 0, 41, 0, 40, 0, 40, 0, 47, 0, 44, 0},
		lead: []int{69, 0, 72, 0, 76, 0, 74, 72, 71, 0, 67, 0, 71, 74, 0, 0, 69, 0, 72, 0, 77, 0, 76, 74, 72, 0, 71, 0, 68, 0, 0, 0},
	},
	"boss": {
		bpm:  170,
		bass: []int{38, 38, 50, 38, 38, 50, 38, 50, 36, 36, 48, 36, 36, 48, 36, 48, 34, 34, 46, 34, 34, 46, 34, 46, 33, 33, 45, 33, 40, 40, 45, 44},
		lead: []int{62, 0, 65, 0, 69, 0, 68, 69, 0, 0, 67, 65, 64, 0, 0, 0, 62, 0, 65, 0, 70, 0, 69, 67, 65, 0, 64, 0, 61, 0, 0, 0},
	},
	"win": {
		bpm:  132,
		bass: []int{48, 0, 55, 0, 48, 0, 55, 0, 53, 0, 60, 0, 53, 0, 60, 0, 55, 0, 62, 0, 55, 0, 62, 0, 48, 0, 55, 0, 48, 0, 0, 0},
		lead: []int{72, 76, 79, 84, 0, 79, 84, 0, 77, 81, 84, 89, 0, 84, 89, 0, 79, 83, 86, 91, 0, 86, 91, 0, 84, 0, 84, 0, 84, 0, 0, 0},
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

// Synth synthesizes Mount Diablo's 8-bit chiptune music, SFX, and voices into mono S16 PCM.
type Synth struct {
	sampleRate int
	nowSec     float64
	muted      bool
	track      string
	step       int
	nextNote   float64
	noiseBuf   []float64
	voices     []voice
	lastPlay   map[string]float64
	pcmBuf     []int16
}

// New creates a chiptune Synth running at sampleRate Hz (e.g. 44100).
func New(sampleRate int) *Synth {
	if sampleRate <= 0 {
		sampleRate = 44100
	}
	// 8-bit sample-and-hold noise buffer matching platform/audio.ts.
	noise := make([]float64, sampleRate)
	rng := rand.New(rand.NewPCG(0xD1AB10, 0x35))
	v := 0.0
	for i := range noise {
		if i%4 == 0 {
			v = rng.Float64()*2 - 1
		}
		noise[i] = v
	}
	return &Synth{
		sampleRate: sampleRate,
		track:      "none",
		noiseBuf:   noise,
		voices:     make([]voice, 0, 64),
		lastPlay:   make(map[string]float64, 32),
	}
}

// SetMuted toggles audio output while keeping sequencer timing consistent.
func (s *Synth) SetMuted(m bool) {
	s.muted = m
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

// Play triggers one Mount Diablo SFX or voice_* cue with 45ms debounce.
func (s *Synth) Play(name string) {
	if s.muted || name == "" {
		return
	}
	if prev, ok := s.lastPlay[name]; ok && s.nowSec-prev < 0.045 {
		return
	}
	s.lastPlay[name] = s.nowSec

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
		s.addNoise(0.08, 0.30, 1400, 300, 0, 1.0)
	case "swish":
		s.addNoise(0.12, 0.20, 3500, 700, 0, 1.0)
	case "sword":
		s.addTone(900, 0.18, waveSquare, 0.06, 1900, 0)
		s.addNoise(0.12, 0.12, 5000, 1500, 0, 1.0)
	case "gun":
		s.addNoise(0.05, 0.20, 2600, 500, 0, 1.0)
		s.addTone(170, 0.04, waveSquare, 0.05, 80, 0)
	case "rocket":
		s.addNoise(0.35, 0.22, 500, 2200, 0, 1.0)
	case "boom":
		s.addNoise(0.70, 0.50, 900, 60, 0, 1.0)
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
		s.addNoise(0.20, 0.20, 2000, 200, 0, 1.0)
		s.addTone(500, 0.20, waveSquare, 0.06, 120, 0)
	case "ko":
		s.addSeq([]int{69, 66, 63, 57}, 0.18, waveSquare, 0.08, 0.12)
	case "roar":
		s.addNoise(1.20, 0.40, 350, 90, 0, 1.0)
		s.addTone(80, 1.10, waveSawtooth, 0.12, 45, 0)
	case "clear":
		s.addSeq([]int{72, 76, 79, 84, 79, 84}, 0.22, waveSquare, 0.07, 0.11)
	case "breath":
		s.addNoise(1.60, 0.25, 1200, 300, 0, 1.0)
	case "freeze":
		s.addTone(1800, 0.30, waveTriangle, 0.05, 2600, 0)
	case "zap":
		s.addTone(220, 1.40, waveSawtooth, 0.05, 160, 0)
		s.addTone(330, 1.40, waveSquare, 0.03, 240, 0)
	case "stomp":
		s.addTone(90, 0.30, waveTriangle, 0.35, 35, 0)
		s.addNoise(0.30, 0.30, 500, 80, 0, 1.0)
	case "select":
		s.addTone(660, 0.08, waveSquare, 0.07, 0, 0)
		s.addTone(990, 0.10, waveSquare, 0.07, 0, 0.08)
	case "shoot":
		s.addTone(600, 0.12, waveSquare, 0.05, 300, 0)
	case "crumble":
		s.addNoise(0.40, 0.15, 800, 200, 0, 1.0)
	case "cash":
		s.addTone(1568, 0.06, waveSquare, 0.05, 0, 0)
		s.addTone(2093, 0.18, waveSquare, 0.05, 0, 0.06)
		s.addNoise(0.08, 0.10, 6000, 2000, 0, 1.0)
	case "jet":
		s.addNoise(2.20, 0.18, 400, 2500, 0, 1.0)
		s.addTone(220, 2.20, waveSawtooth, 0.025, 110, 0)
	case "win":
		s.addSeq([]int{72, 76, 79, 84, 88, 91, 96}, 0.30, waveSquare, 0.08, 0.13)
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
		return s.pcmBuf
	}

	dt := 1.0 / float64(s.sampleRate)
	const masterGain = 0.45 * 32767.0 // Matches WebAudio master=0.3 with crisp handheld speaker loudness

	for i := 0; i < numSamples; i++ {
		t := s.nowSec + float64(i)*dt
		mix := 0.0
		for vi := range s.voices {
			v := &s.voices[vi]
			age := t - v.startSec
			if age < 0 || age >= v.durSec {
				continue
			}
			mix += v.sample(age, dt, s.noiseBuf)
		}
		// Gentle tanh soft-clipping prevents harsh digital distortion on explosions.
		scaled := math.Tanh(mix*1.4) * masterGain
		if scaled > 32767 {
			scaled = 32767
		} else if scaled < -32768 {
			scaled = -32768
		}
		s.pcmBuf[i] = int16(scaled)
	}

	s.nowSec += frameDur
	s.pruneVoices()
	return s.pcmBuf
}

func (s *Synth) scheduleMusic(horizonSec float64) {
	if s.track == "none" {
		s.nextNote = s.nowSec + 0.02
		return
	}
	sg, ok := songs[s.track]
	if !ok || len(sg.lead) == 0 {
		return
	}
	stepDur := 60.0 / sg.bpm / 2.0
	const musicGain = 0.50

	if s.nextNote < s.nowSec-stepDur {
		s.nextNote = s.nowSec
	}
	for s.nextNote < horizonSec {
		idx := s.step % len(sg.lead)
		if lead := sg.lead[idx]; lead > 0 {
			s.pushVoice(voice{
				wave:     waveSquare,
				env:      envNote,
				startSec: s.nextNote,
				durSec:   stepDur * 0.90,
				f0:       midiHz(lead),
				vol:      0.05 * musicGain,
			})
		}
		if bass := sg.bass[idx]; bass > 0 {
			s.pushVoice(voice{
				wave:     waveTriangle,
				env:      envNote,
				startSec: s.nextNote,
				durSec:   stepDur * 0.95,
				f0:       midiHz(bass),
				vol:      0.12 * musicGain,
			})
		}
		if s.track == "boss" && idx%2 == 0 {
			s.pushVoice(voice{
				wave:     waveNoise,
				env:      envExpDecay,
				filter:   filterLowpass,
				startSec: s.nextNote,
				durSec:   0.04,
				vol:      0.05 * musicGain,
				filt0:    6000,
				noiseIdx: rand.IntN(len(s.noiseBuf)),
			})
		}
		s.nextNote += stepDur
		s.step++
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
		s.addNoise(0.40, 0.03, 9000, 5000, 0, 1.0)
	case "popstar":
		tune := popstarTunes[rand.IntN(len(popstarTunes))]
		for i, n := range tune {
			f := midiHz(n)
			d := float64(i) * 0.15
			s.addWobble(waveTriangle, f, f*1.01, 0.16, 6, f*0.015, 0.12, filterLowpass, 3000, d)
			s.addTone(f*2, 0.12, waveSquare, 0.015, 0, d)
		}
	case "dino":
		s.addWobble(waveSawtooth, 300, 110, 0.55, 18, 25, 0.14, filterLowpass, 1200, 0)
		s.addNoise(0.50, 0.15, 900, 200, 0, 1.0)
	case "tree":
		s.addWobble(waveSawtooth, 75, 58, 0.70, 7, 22, 0.16, filterBandpass, 700, 0)
		s.addWobble(waveSawtooth, 60, 50, 0.40, 11, 15, 0.12, filterBandpass, 500, 0.45)
	case "pie":
		s.addNoise(0.30, 0.45, 2500, 200, 0, 1.0)
		s.addTone(140, 0.15, waveTriangle, 0.30, 40, 0)
	case "dog":
		for _, d := range []float64{0, 0.24} {
			s.addTone(430, 0.14, waveSquare, 0.09, 170, d)
			s.addNoise(0.10, 0.15, 1500, 400, d, 1.0)
		}
	case "block":
		for i, d := range []float64{0, 0.16} {
			s.addTone(230-float64(i)*40, 0.12, waveTriangle, 0.35, 60, d)
			s.addNoise(0.03, 0.25, 5000, 0, d, 1.0)
		}
	case "poopy":
		s.playFart()
	case "ghost":
		s.addWobble(waveSine, 280, 520, 0.50, 5, 18, 0.12, filterLowpass, 4000, 0)
		s.addWobble(waveSine, 520, 240, 0.70, 5, 18, 0.12, filterLowpass, 4000, 0.45)
	case "beer":
		s.addWobble(waveSawtooth, 110, 80, 0.60, 14, 30, 0.20, filterLowpass, 500, 0)
		s.addNoise(0.50, 0.06, 600, 200, 0, 1.0)
	case "spider":
		for _, d := range []float64{0, 0.14} {
			s.addNoise(0.10, 0.20, 9000, 1200, d, 1.0)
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
		f0:        90 + rand.Float64()*40,
		f1:        45 + rand.Float64()*15,
		vol:       0.10,
		ampLfoHz:  22 + rand.Float64()*12,
		ampLfoDep: 0.08,
	})
	s.addNoise(0.60, 0.05, 400, 150, 0, 1.0)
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

func (s *Synth) addNoise(dur, vol, filt0, filt1, delay, gainScale float64) {
	s.pushVoice(voice{
		wave:     waveNoise,
		env:      envExpDecay,
		filter:   filterLowpass,
		startSec: s.nowSec + delay,
		durSec:   dur,
		vol:      vol * gainScale,
		filt0:    filt0,
		filt1:    filt1,
		noiseIdx: rand.IntN(len(s.noiseBuf)),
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

func (v *voice) sample(age, dt float64, noiseBuf []float64) float64 {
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
			if v.phase < 0.5 {
				raw = 1
			} else {
				raw = -1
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

func midiHz(n int) float64 {
	return 440.0 * math.Pow(2, float64(n-69)/12.0)
}
