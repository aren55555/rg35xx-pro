package audio

import (
	"math"
	"strings"
)

// EngineKind identifies one of the seven physically-modeled internal combustion engines.
type EngineKind uint8

const (
	// EngineI4 is a 2.0L high-revving DOHC inline-4 with even 180-degree firing and high-cam lift.
	EngineI4 EngineKind = iota
	// EngineBoxer is a 2.5L flat-4 turbo (WRX/STI) with unequal-length headers, turbo spool, and BOV flutter.
	EngineBoxer
	// EngineV6 is a 3.5L 60-degree DOHC V6 with even 120-degree firing and harmonic exhaust howl.
	EngineV6
	// EngineV8 is a 5.0L 90-degree cross-plane muscle V8 with dual-bank asymmetric burble.
	EngineV8
	// EngineV10SC is a 5.2L 90-degree V10 with a belt-driven twin-screw supercharger whine.
	EngineV10SC
	// EngineW12 is a 6.0L Bugatti Veyron W12 with 4-bank twin-VR6 turbine smoothness and twin turbos.
	EngineW12
	// EngineF1 is a 2026-spec 1.6L 90-degree V6 Turbo-Hybrid (15,000 RPM) with 350kW MGU-K electric whine.
	EngineF1
)

// EngineSynthSpec drives the continuous real-time engine synthesizer via Bank JSON ("engine_synth").
type EngineSynthSpec struct {
	Enabled  bool    `json:"enabled"`
	Engine   string  `json:"engine"`             // "i4" | "boxer" | "v6" | "v8" | "v10sc" | "w12" | "f1"
	RPM      float64 `json:"rpm"`                // 0..16000
	Throttle float64 `json:"throttle"`           // 0..1
	Boost    float64 `json:"boost,omitempty"`    // 0..1 (turbo spool / F1 ERS deploy)
	BOV      float64 `json:"bov,omitempty"`      // 0..1 (blow-off valve flutter intensity)
	Pop      float64 `json:"pop,omitempty"`      // 0..1 (exhaust overrun crackle/pop)
	Limiter  bool    `json:"limiter,omitempty"`  // true when bouncing off rev limiter
	Cranking bool    `json:"cranking,omitempty"` // true while starter motor is cranking
	Gain     float64 `json:"gain,omitempty"`     // linear output gain (default 0.48, clamped 0..0.75)
}

type svfState struct {
	low  float64
	band float64
}

func (f *svfState) process(in, freq, q, dt float64) (low, band, high float64) {
	// Chamberlin state-variable filter with stability clamp.
	c := 2.0 * math.Sin(math.Pi*min(freq, 9000.0)*dt)
	if c > 0.85 {
		c = 0.85
	}
	damp := 1.0 / max(q, 0.5)
	f.low += c * f.band
	high = in - f.low - damp*f.band
	f.band += c * high
	return f.low, f.band, high
}

type engineSynthState struct {
	enabled     bool
	kind        EngineKind
	targetRPM   float64
	curRPM      float64
	targetThr   float64
	curThr      float64
	targetBoost float64
	curBoost    float64
	targetBOV   float64
	curBOV      float64
	targetPop   float64
	curPop      float64
	limiter     bool
	cranking    bool
	gainTarget  float64
	gainCur     float64

	crankPhase  float64 // [0, 1) over a full 720-degree 4-stroke cycle
	turboPhase  float64 // compressor turbine blade whine oscillator
	mgukPhase   float64 // F1 350kW MGU-K electric inverter/stator whine oscillator
	bovLfoPhase float64 // 18 Hz turbo flutter LFO
	limPhase    float64 // ~15 Hz hard-cut rev-limiter oscillator
	crankLfo    float64 // starter compression modulation
	noiseIdx    int
	popEnv      float64
	popCooldown float64
	rngState    uint32

	// Exhaust & intake resonators
	bankL     svfState
	bankR     svfState
	formant   svfState
	intakeSVF svfState
	bovSVF    svfState
	popSVF    svfState
	dcPrevIn  float64
	dcState   float64
}

func parseEngineKind(name string) EngineKind {
	switch strings.ToLower(strings.TrimSpace(name)) {
	case "boxer", "wrx", "sti", "flat4":
		return EngineBoxer
	case "v6":
		return EngineV6
	case "v8":
		return EngineV8
	case "v10", "v10sc", "v10+sc":
		return EngineV10SC
	case "w12", "w12tt", "veyron", "bugatti":
		return EngineW12
	case "f1", "v6t", "f1v6t":
		return EngineF1
	default:
		return EngineI4
	}
}

// SetEngineSynth configures the continuous physically-modeled 7-engine synthesizer.
func (s *Synth) SetEngineSynth(spec EngineSynthSpec) {
	e := &s.eng
	e.enabled = spec.Enabled
	e.kind = parseEngineKind(spec.Engine)
	rpm := max(0.0, min(16000.0, spec.RPM))
	if !spec.Enabled {
		e.gainTarget = 0
		return
	}
	e.targetRPM = rpm
	if e.curRPM <= 0 && rpm > 0 {
		e.curRPM = rpm
	}
	e.targetThr = max(0.0, min(1.0, spec.Throttle))
	e.targetBoost = max(0.0, min(1.0, spec.Boost))
	e.targetBOV = max(0.0, min(1.0, spec.BOV))
	e.targetPop = max(0.0, min(1.0, spec.Pop))
	e.limiter = spec.Limiter
	e.cranking = spec.Cranking
	if e.rngState == 0 {
		e.rngState = 0x5EED1234
	}

	g := spec.Gain
	if g <= 0 {
		g = 0.48
	}
	e.gainTarget = min(0.75, g)
}

func (e *engineSynthState) nextRand() float64 {
	// Fast xorshift32 for deterministic, zero-alloc overrun crackle timing.
	x := e.rngState
	if x == 0 {
		x = 0x13579BDF
	}
	x ^= x << 13
	x ^= x >> 17
	x ^= x << 5
	e.rngState = x
	return float64(x&0xFFFF) / 65535.0
}

// cylPulse evaluates one smooth, zero-alias exhaust combustion blowdown pulse
// at wrapped 720-degree cycle distance d in [0, 1).
func cylPulse(d, sharpness, ring float64) float64 {
	// Rapid exhaust-valve opening rise followed by exponential blowdown decay.
	rise := 1.0 - math.Exp(-d*sharpness*5.5)
	decay := math.Exp(-d * sharpness)
	// Slight harmonic pressure oscillation inside the runner gives meaty exhaust character.
	osc := 0.68 + 0.32*math.Sin(d*ring*2.0*math.Pi)
	return rise * decay * osc
}

func wrapUnit(x float64) float64 {
	x -= math.Floor(x)
	if x < 0 {
		x += 1.0
	}
	return x
}

func (s *Synth) sampleEngineSynth(dt float64) float64 {
	e := &s.eng

	// Smooth control parameters (~15ms time constant) so 60Hz updates never zipper or click.
	smooth := 1.0 - math.Exp(-dt/0.014)
	e.curRPM += (e.targetRPM - e.curRPM) * smooth
	e.curThr += (e.targetThr - e.curThr) * smooth
	e.curBoost += (e.targetBoost - e.curBoost) * smooth
	e.curBOV += (e.targetBOV - e.curBOV) * (1.0 - math.Exp(-dt/0.008))
	e.curPop += (e.targetPop - e.curPop) * smooth

	// White-ish noise sample from precomputed buffer (fast, deterministic).
	noise := s.noiseBuf[e.noiseIdx]
	e.noiseIdx += 3 // stride > 1 avoids the 4-sample 8-bit hold stair-stepping for smoother air/turbo hiss
	if e.noiseIdx >= len(s.noiseBuf) {
		e.noiseIdx -= len(s.noiseBuf)
	}

	// Starter motor cranking synthesis (whirring gear drive + compression chugs).
	if e.cranking {
		e.crankLfo = wrapUnit(e.crankLfo + 4.8*dt)
		comp := 0.55 + 0.45*math.Sin(e.crankLfo*2.0*math.Pi)
		e.turboPhase = wrapUnit(e.turboPhase + (215.0+35.0*comp)*dt)
		e.crankPhase = wrapUnit(e.crankPhase + (48.0+12.0*comp)*dt)
		whir := math.Sin(e.turboPhase*2.0*math.Pi)*0.22 + (2.0*e.turboPhase-1.0)*0.10
		chug := math.Sin(e.crankPhase*2.0*math.Pi) * comp * 0.35
		_, air, _ := e.intakeSVF.process(noise, 720.0, 1.4, dt)
		return math.Tanh((whir+chug+air*0.14)*1.6) * 0.85
	}

	rpm := max(0.0, e.curRPM)
	if rpm < 120.0 {
		return 0
	}

	// Advance 4-stroke 720-degree cycle phase (RPM / 120 cycles per second).
	cycleHz := rpm / 120.0
	e.crankPhase = wrapUnit(e.crankPhase + cycleHz*dt)
	thr := e.curThr
	rpmNorm := max(0.0, min(1.0, (rpm-650.0)/7850.0))

	// Hard-cut rev limiter (~15.5 Hz street, ~22 Hz razor-sharp F1 cut at 15,000 RPM).
	ignGate := 1.0
	if e.limiter {
		limHz := 15.5
		if e.kind == EngineF1 {
			limHz = 22.0
		}
		e.limPhase = wrapUnit(e.limPhase + limHz*dt)
		if e.limPhase > 0.48 {
			ignGate = 0.08 // fuel/spark cut -> dramatic bap-bap-bap!
		}
	} else {
		e.limPhase = 0
	}

	var rawL, rawR, exhaustMix, intakeMix float64

	switch e.kind {
	case EngineI4:
		// 2.0L DOHC I4: even 180-degree firing (1-3-4-2), crisp 2nd-order + VTEC high-cam snarl > 5400 RPM.
		sharp := 10.0 + thr*6.0 + rpmNorm*4.0
		ring := 6.0 + thr*4.0
		p0 := cylPulse(wrapUnit(e.crankPhase-0.00), sharp, ring) * 1.00
		p1 := cylPulse(wrapUnit(e.crankPhase-0.25), sharp, ring) * 0.96
		p2 := cylPulse(wrapUnit(e.crankPhase-0.50), sharp, ring) * 1.03
		p3 := cylPulse(wrapUnit(e.crankPhase-0.75), sharp, ring) * 0.97
		rawL = (p0 + p1 + p2 + p3 - 0.55) * ignGate

		// VTEC / high-cam crossover kicks in smoothly above 5,400 RPM.
		vtec := max(0.0, min(1.0, (rpm-5400.0)/1300.0))
		// Brighter 2nd & 4th harmonics on high cam.
		camBite := math.Sin(e.crankPhase*4.0*2.0*math.Pi)*0.22 +
			math.Sin(e.crankPhase*8.0*2.0*math.Pi)*(0.12+0.24*vtec)*thr
		rawL += camBite * ignGate

		fRes := 185.0 + rpm*0.085 + thr*140.0 + vtec*260.0
		lp, bp, _ := e.bankL.process(rawL, fRes, 1.8+vtec*0.9, dt)
		_, fmtBP, _ := e.formant.process(rawL, 520.0+rpm*0.14+vtec*380.0, 2.2, dt)
		exhaustMix = lp*0.62 + bp*(0.55+thr*0.35) + fmtBP*(0.24+vtec*0.42)*thr

		// Crisp induction snarl.
		_, inBP, _ := e.intakeSVF.process(noise+camBite*0.5, 900.0+rpm*0.22, 1.5, dt)
		intakeMix = inBP * (0.06 + thr*0.22 + vtec*thr*0.20)

	case EngineBoxer:
		// 2.5L Flat-4 Boxer + Turbo (WRX/STI) with iconic Unequal-Length (UEL) Headers!
		// Firing order 1-3-2-4 at 0, 180, 360, 540 deg; Bank 2 (cyl 2 & 4) has a LONGER runner (+58 deg delay):
		// Collector arrivals: 0.000, 0.250 (Bank R short), 0.580, 0.830 (Bank L long) -> uneven thump-thump rumble!
		sharp := 8.5 + thr*5.0 + rpmNorm*2.5
		ring := 4.5 + thr*3.0
		p1 := cylPulse(wrapUnit(e.crankPhase-0.000), sharp, ring) * 1.12
		p3 := cylPulse(wrapUnit(e.crankPhase-0.250), sharp, ring) * 1.06
		p2 := cylPulse(wrapUnit(e.crankPhase-0.580), sharp*0.92, ring*0.88) * 0.98
		p4 := cylPulse(wrapUnit(e.crankPhase-0.830), sharp*0.92, ring*0.88) * 0.94

		rawR = (p1 + p3 - 0.30) * ignGate
		rawL = (p2 + p4 - 0.28) * ignGate

		// Sub-harmonic 1x cycle pulse reinforces the unmistakable boxer lope on small speakers.
		lope := math.Sin(e.crankPhase*2.0*math.Pi)*0.24 + math.Sin(e.crankPhase*2.0*2.0*math.Pi)*0.18
		lpR, bpR, _ := e.bankR.process(rawR+lope*0.4, 150.0+rpm*0.055+thr*95.0, 1.7, dt)
		lpL, bpL, _ := e.bankL.process(rawL-lope*0.2, 118.0+rpm*0.045+thr*70.0, 1.9, dt)
		_, fmtBP, _ := e.formant.process(rawR+rawL, 280.0+rpm*0.08+thr*150.0, 2.0, dt)
		exhaustMix = (lpR+lpL)*0.56 + (bpR+bpL)*(0.44+thr*0.30) + fmtBP*(0.20+thr*0.26)

		// Turbocharger compressor spool whine + pressurized air rush!
		boost := e.curBoost
		if boost > 0.01 {
			turboHz := 1150.0 + boost*3750.0
			e.turboPhase = wrapUnit(e.turboPhase + turboHz*dt)
			whine := math.Sin(e.turboPhase*2.0*math.Pi)*0.75 +
				math.Sin(e.turboPhase*4.0*math.Pi)*0.25
			_, airRush, _ := e.intakeSVF.process(noise, 1700.0+boost*2100.0, 1.8, dt)
			intakeMix += (whine*0.18 + airRush*0.22) * math.Pow(boost, 1.15)
		}

		// Blow-Off Valve (BOV) + turbo flutter ("psshh-tu-tu-tu!") on throttle lift!
		if e.curBOV > 0.01 {
			e.bovLfoPhase = wrapUnit(e.bovLfoPhase + (16.0+e.curBOV*7.0)*dt)
			flutter := 0.42 + 0.58*math.Max(0, math.Sin(e.bovLfoPhase*2.0*math.Pi))
			bovFreq := 950.0 + e.curBOV*2200.0
			_, bovBP, _ := e.bovSVF.process(noise, bovFreq, 2.6, dt)
			intakeMix += bovBP * e.curBOV * flutter * 0.78
		}

	case EngineV6:
		// 3.5L 60-degree DOHC V6: even 120-degree firing (6 pulses per 720 deg -> musical 3rd order!).
		sharp := 11.5 + thr*5.5 + rpmNorm*3.5
		ring := 7.0 + thr*3.5
		var sum float64
		v6Amps := [6]float64{1.02, 0.96, 1.03, 0.97, 1.01, 0.98}
		for k := range 6 {
			ph := float64(k) / 6.0
			sum += cylPulse(wrapUnit(e.crankPhase-ph), sharp, ring) * v6Amps[k]
		}
		rawL = (sum - 0.72) * ignGate

		// Musical V6 harmonic blend (1.5x, 3x, 6x crank orders = trumpet/VQ howl!).
		howl := math.Sin(e.crankPhase*3.0*2.0*math.Pi)*0.26 +
			math.Sin(e.crankPhase*6.0*2.0*math.Pi)*(0.18+0.18*thr) +
			math.Sin(e.crankPhase*9.0*2.0*math.Pi)*0.11*thr
		rawL += howl * ignGate

		// Dual-formant singing exhaust pipe resonance.
		lp, bp, _ := e.bankL.process(rawL, 210.0+rpm*0.095+thr*130.0, 2.3, dt)
		_, fmtBP, _ := e.formant.process(rawL, 480.0+rpm*0.16+thr*220.0, 2.8, dt)
		exhaustMix = lp*0.52 + bp*(0.52+thr*0.36) + fmtBP*(0.34+thr*0.34)

		_, inBP, _ := e.intakeSVF.process(noise+howl*0.35, 800.0+rpm*0.18, 1.6, dt)
		intakeMix = inBP * (0.05 + thr*0.18)

	case EngineV8:
		// 5.0L 90-degree Cross-Plane Muscle V8 (1-8-4-3-6-5-7-2):
		// Bank L (1,3,5,7): 0, 270, 450, 630 deg -> [0.000, 0.375, 0.625, 0.875] (90-deg double-hit!)
		// Bank R (8,4,6,2): 90, 180, 360, 540 deg -> [0.125, 0.250, 0.500, 0.750] (mirrored 90-deg double-hit!)
		sharp := 9.0 + thr*5.5 + rpmNorm*3.0
		ring := 4.0 + thr*3.2
		bankLPh := [4]float64{0.000, 0.375, 0.625, 0.875}
		bankRPh := [4]float64{0.125, 0.250, 0.500, 0.750}
		for k := range 4 {
			rawL += cylPulse(wrapUnit(e.crankPhase-bankLPh[k]), sharp, ring)
			rawR += cylPulse(wrapUnit(e.crankPhase-bankRPh[k]), sharp*0.95, ring*1.06)
		}
		rawL = (rawL - 0.55) * ignGate
		rawR = (rawR - 0.55) * ignGate

		// Asymmetric dual-exhaust banks + deep 0.5x/2x muscle burble so the cross-plane lope shines!
		burble := math.Sin(e.crankPhase*2.0*math.Pi)*0.22 +
			math.Sin(e.crankPhase*2.0*2.0*math.Pi)*0.20 +
			math.Sin(e.crankPhase*4.0*2.0*math.Pi)*(0.15+0.15*thr)
		lpL, bpL, _ := e.bankL.process(rawL*1.12+burble*0.35, 115.0+rpm*0.052+thr*110.0, 1.9, dt)
		lpR, bpR, _ := e.bankR.process(rawR*0.86-burble*0.18, 148.0+rpm*0.064+thr*140.0, 1.7, dt)
		_, fmtBP, _ := e.formant.process(rawL+rawR*0.75, 290.0+rpm*0.095+thr*200.0, 2.0, dt)
		exhaustMix = (lpL+lpR)*0.62 + (bpL+bpR)*(0.46+thr*0.36) + fmtBP*(0.22+thr*0.32)

		// Big V8 intake gulping roar under throttle.
		_, inBP, _ := e.intakeSVF.process(noise+burble*0.4, 520.0+rpm*0.14, 1.4, dt)
		intakeMix = inBP * (0.06 + thr*0.26)

	case EngineV10SC:
		// 5.2L 90-degree V10 + Belt-Driven Twin-Screw Supercharger:
		// 10 even 72-degree firing pulses -> exotic 5th-order shriek + linear RPM-locked supercharger whine!
		sharp := 12.5 + thr*6.0 + rpmNorm*4.5
		ring := 8.0 + thr*4.0
		var sum float64
		v10Amps := [10]float64{1.03, 0.97, 1.01, 0.98, 1.02, 0.96, 1.03, 0.98, 1.00, 0.97}
		for k := range 10 {
			ph := float64(k) / 10.0
			sum += cylPulse(wrapUnit(e.crankPhase-ph), sharp, ring) * v10Amps[k]
		}
		rawL = (sum - 1.05) * ignGate

		// Iconic exotic V10 odd-even 5th-order wail + 10th/15th titanium overtones.
		wail := math.Sin(e.crankPhase*5.0*2.0*math.Pi)*0.30 +
			math.Sin(e.crankPhase*10.0*2.0*math.Pi)*(0.20+0.18*thr) +
			math.Sin(e.crankPhase*15.0*2.0*math.Pi)*0.12*thr +
			math.Sin(e.crankPhase*2.5*2.0*math.Pi)*0.11
		rawL += wail * ignGate

		lp, bp, _ := e.bankL.process(rawL, 250.0+rpm*0.105+thr*165.0, 2.4, dt)
		_, fmtBP, _ := e.formant.process(rawL, 590.0+rpm*0.175+thr*280.0, 2.9, dt)
		exhaustMix = lp*0.44 + bp*(0.55+thr*0.36) + fmtBP*(0.38+thr*0.36)

		// Belt-driven positive-displacement supercharger: ZERO lag, pitch strictly locked to RPM!
		scHz := 440.0 + rpm*0.44
		e.turboPhase = wrapUnit(e.turboPhase + scHz*dt)
		e.mgukPhase = wrapUnit(e.mgukPhase + scHz*2.0*dt)
		scWhine := math.Sin(e.turboPhase*2.0*math.Pi)*0.72 +
			math.Sin(e.mgukPhase*2.0*math.Pi)*0.28
		scAmt := 0.08 + thr*0.22 + e.curBoost*0.30
		_, airRush, _ := e.intakeSVF.process(noise+wail*0.25, 1450.0+rpm*0.28, 1.9, dt)
		intakeMix = scWhine*scAmt + airRush*(0.06+thr*0.18+e.curBoost*0.14)

	case EngineW12:
		// 6.0L Bugatti Veyron W12 Twin-Turbo:
		// 12 overlapping 60-degree pulses across twin VR6 banks -> silky 6th-order turbine wall + twin turbos!
		sharp := 10.5 + thr*5.0 + rpmNorm*3.0
		ring := 6.0 + thr*3.2
		for k := range 6 {
			phL := float64(k*2) / 12.0
			phR := float64(k*2+1) / 12.0
			rawL += cylPulse(wrapUnit(e.crankPhase-phL), sharp, ring)
			rawR += cylPulse(wrapUnit(e.crankPhase-phR), sharp*0.97, ring*1.03)
		}
		rawL = (rawL - 0.78) * ignGate
		rawR = (rawR - 0.78) * ignGate

		// Deep twin-VR6 baritone thrust (1.5x/3x) layered beneath velvety 6th & 12th W12 harmonics.
		turbine := math.Sin(e.crankPhase*6.0*2.0*math.Pi)*0.28 +
			math.Sin(e.crankPhase*12.0*2.0*math.Pi)*(0.18+0.16*thr) +
			math.Sin(e.crankPhase*3.0*2.0*math.Pi)*0.22 +
			math.Sin(e.crankPhase*1.5*2.0*math.Pi)*0.16
		lpL, bpL, _ := e.bankL.process(rawL+turbine*0.42, 145.0+rpm*0.068+thr*115.0, 1.9, dt)
		lpR, bpR, _ := e.bankR.process(rawR+turbine*0.34, 175.0+rpm*0.078+thr*130.0, 2.0, dt)
		_, fmtBP, _ := e.formant.process(rawL+rawR, 380.0+rpm*0.13+thr*210.0, 2.2, dt)
		exhaustMix = (lpL+lpR)*0.56 + (bpL+bpR)*(0.48+thr*0.34) + fmtBP*(0.28+thr*0.30)

		// Twin-turbocharger stereo-beating compressor spool + pressurized rush!
		boost := e.curBoost
		if boost > 0.01 {
			turbo1Hz := 1250.0 + boost*3900.0
			turbo2Hz := turbo1Hz * 1.045
			e.turboPhase = wrapUnit(e.turboPhase + turbo1Hz*dt)
			e.mgukPhase = wrapUnit(e.mgukPhase + turbo2Hz*dt)
			twinWhine := (math.Sin(e.turboPhase*2.0*math.Pi)+math.Sin(e.mgukPhase*2.0*math.Pi))*0.42 +
				math.Sin(e.turboPhase*4.0*math.Pi)*0.16
			_, airRush, _ := e.intakeSVF.process(noise, 1850.0+boost*2350.0, 1.9, dt)
			intakeMix += (twinWhine*0.22 + airRush*0.26) * math.Pow(boost, 1.08)
		}

		// Dual Blow-Off Valves venting huge W12 charge pressure on throttle lift!
		if e.curBOV > 0.01 {
			e.bovLfoPhase = wrapUnit(e.bovLfoPhase + (14.0+e.curBOV*6.0)*dt)
			flutter := 0.45 + 0.55*math.Max(0, math.Sin(e.bovLfoPhase*2.0*math.Pi))
			bovFreq := 880.0 + e.curBOV*2100.0
			_, bovBP, _ := e.bovSVF.process(noise, bovFreq, 2.4, dt)
			intakeMix += bovBP * e.curBOV * flutter * 0.84
		}

	case EngineF1:
		// 2026 F1 Spec 1.6L 90-degree V6 Single Turbo + 350kW MGU-K (2,800..15,000 RPM)!
		// Crisp high-frequency 6-cylinder titanium scream (3rd, 6th, 9th crank orders) + free-spooling turbo + electric MGU-K whine!
		f1Norm := max(0.0, min(1.0, (rpm-2600.0)/12400.0))
		sharp := 14.0 + thr*7.0 + f1Norm*6.0
		ring := 9.0 + thr*4.5
		var sum float64
		f1Amps := [6]float64{1.02, 0.98, 1.01, 0.99, 1.03, 0.97}
		for k := range 6 {
			ph := float64(k) / 6.0
			sum += cylPulse(wrapUnit(e.crankPhase-ph), sharp, ring) * f1Amps[k]
		}
		rawL = (sum - 0.68) * ignGate

		// Screaming F1 V6 harmonic core (3x fundamental + piercing 6x & 9x titanium overtones).
		scream := math.Sin(e.crankPhase*3.0*2.0*math.Pi)*0.30 +
			math.Sin(e.crankPhase*6.0*2.0*math.Pi)*(0.24+0.20*thr) +
			math.Sin(e.crankPhase*9.0*2.0*math.Pi)*(0.12+0.18*f1Norm)*thr
		rawL += scream * ignGate

		// Tight, dry Formula 1 titanium exhaust pipe & scream formant.
		lp, bp, _ := e.bankL.process(rawL, 320.0+rpm*0.12+thr*220.0, 2.6, dt)
		_, fmtBP, _ := e.formant.process(rawL, 760.0+rpm*0.19+thr*360.0, 3.0, dt)
		exhaustMix = lp*0.36 + bp*(0.56+thr*0.36) + fmtBP*(0.42+thr*0.38)

		// 2026 F1 single turbocharger (no MGU-H -> bold high-pitched turbine whistle!).
		boost := e.curBoost
		if boost > 0.01 {
			turboHz := 1950.0 + boost*4200.0
			e.turboPhase = wrapUnit(e.turboPhase + turboHz*dt)
			whine := math.Sin(e.turboPhase*2.0*math.Pi)*0.78 + math.Sin(e.turboPhase*4.0*math.Pi)*0.22
			_, airRush, _ := e.intakeSVF.process(noise, 2400.0+boost*2600.0, 2.0, dt)
			intakeMix += (whine*0.16 + airRush*0.16) * math.Pow(boost, 1.1)
		}

		// 350kW MGU-K electric hybrid whine (bright deploy whine under gas, descending harvest regen whine on decel!).
		mgukHz := 680.0 + rpm*0.175 + boost*320.0
		e.mgukPhase = wrapUnit(e.mgukPhase + mgukHz*dt)
		mgukWave := math.Sin(e.mgukPhase*2.0*math.Pi)*0.72 + math.Sin(e.mgukPhase*3.0*2.0*math.Pi)*0.28
		// Active both under throttle (deploy) and during high-RPM lift-off (ERS harvest!).
		deployAmt := thr * (0.35 + 0.65*boost)
		harvestAmt := (1.0 - thr) * f1Norm * 0.55
		intakeMix += mgukWave * (deployAmt*0.24 + harvestAmt*0.18)

		// Crisp wastegate/dump chirp on high-RPM upshifts & lift-off.
		if e.curBOV > 0.01 {
			e.bovLfoPhase = wrapUnit(e.bovLfoPhase + 24.0*dt)
			flutter := 0.50 + 0.50*math.Max(0, math.Sin(e.bovLfoPhase*2.0*math.Pi))
			_, bovBP, _ := e.bovSVF.process(noise, 1800.0+e.curBOV*2600.0, 3.0, dt)
			intakeMix += bovBP * e.curBOV * flutter * 0.52
		}
	}

	// Exhaust overrun crackles & pops on decel / downshift / limiter re-light!
	popSig := 0.0
	if e.popCooldown > 0 {
		e.popCooldown -= dt
	}
	if (e.curPop > 0.05 || (e.limiter && e.limPhase < 0.06)) && e.popCooldown <= 0 {
		prob := (e.curPop*14.0 + 2.0) * dt
		if e.nextRand() < prob {
			e.popEnv = 0.65 + 0.35*e.nextRand()
			e.popCooldown = 0.045 + 0.075*e.nextRand()
		}
	}
	if e.popEnv > 0.001 {
		e.popEnv *= math.Exp(-dt / 0.018)
		_, popBP, _ := e.popSVF.process(noise*e.popEnv*2.2, 340.0+e.popEnv*480.0, 1.6, dt)
		popSig = popBP * 0.95
	}

	// Combine exhaust, intake, and pops with load-dependent dynamics & warm analog saturation.
	loadGain := 0.58 + thr*0.52 + rpmNorm*0.24
	total := (exhaustMix*loadGain + intakeMix + popSig) * 1.15
	saturated := math.Tanh(total * (1.25 + thr*0.55))

	// Gentle 25 Hz DC-blocker so asymmetric pulses never drift DC offset.
	const dcR = 0.996
	e.dcState = saturated - e.dcPrevIn + dcR*e.dcState
	e.dcPrevIn = saturated
	return e.dcState
}
