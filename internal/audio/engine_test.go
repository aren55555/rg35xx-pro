package audio

import (
	"math"
	"testing"
)

func TestEngineSynthAllFourEnginesAndFeatures(t *testing.T) {
	rms := func(pcm []int16) float64 {
		if len(pcm) == 0 {
			return 0
		}
		var sum float64
		for _, v := range pcm {
			f := float64(v)
			sum += f * f
		}
		return math.Sqrt(sum / float64(len(pcm)))
	}

	engines := []string{"i4", "boxer", "v6", "v8", "v10sc", "w12", "f1"}
	waves := make([][]int16, len(engines))

	for i, eng := range engines {
		s := New(44100)
		s.SetEngineSynth(EngineSynthSpec{
			Enabled:  true,
			Engine:   eng,
			RPM:      3200,
			Throttle: 0.7,
			Boost:    0.6,
			Gain:     0.48,
		})
		_ = s.RenderFrame(2000) // warm past ramp & smoothing
		pcm := s.RenderFrame(4410)
		r := rms(pcm)
		if r < 1500 {
			t.Fatalf("engine %s produced too-quiet RMS=%.1f", eng, r)
		}
		waves[i] = append([]int16(nil), pcm...)
	}

	// Ensure every pair of engines produces genuinely distinct acoustic waveforms.
	for i := range engines {
		for j := i + 1; j < len(engines); j++ {
			diff := 0
			for k := range waves[i] {
				d := int(waves[i][k]) - int(waves[j][k])
				if d < 0 {
					d = -d
				}
				if d > 250 {
					diff++
				}
			}
			if diff < 1000 {
				t.Fatalf("expected %s and %s to differ substantially, only %d differing samples", engines[i], engines[j], diff)
			}
		}
	}

	// Verify JSON Bank registration, BOV flutter, limiter, cranking, and clean disable.
	s := New(44100)
	if err := s.RegisterBankJSON([]byte(`{
		"engine_synth": {
			"enabled": true,
			"engine": "boxer",
			"rpm": 5200,
			"throttle": 0.1,
			"boost": 0.75,
			"bov": 0.9,
			"pop": 0.6,
			"limiter": false,
			"cranking": false,
			"gain": 0.48
		}
	}`)); err != nil {
		t.Fatalf("RegisterBankJSON engine_synth: %v", err)
	}
	_ = s.RenderFrame(1500)
	if r := rms(s.RenderFrame(4410)); r < 1500 {
		t.Fatalf("expected strong boxer+BOV signal, got RMS=%.1f", r)
	}

	// Starter cranking produces non-zero sound even at RPM=0.
	s.SetEngineSynth(EngineSynthSpec{Enabled: true, Engine: "v8", RPM: 0, Cranking: true, Gain: 0.48})
	if r := rms(s.RenderFrame(4410)); r < 800 {
		t.Fatalf("expected audible starter cranking, got RMS=%.1f", r)
	}

	// Rev limiter produces audible output.
	s.SetEngineSynth(EngineSynthSpec{Enabled: true, Engine: "i4", RPM: 8500, Throttle: 1.0, Limiter: true, Gain: 0.48})
	if r := rms(s.RenderFrame(4410)); r < 1200 {
		t.Fatalf("expected audible rev-limiter bounce, got RMS=%.1f", r)
	}

	// Supercharged V10 whine & Veyron W12 twin-turbo + BOV produce strong distinct output.
	s.SetEngineSynth(EngineSynthSpec{Enabled: true, Engine: "v10sc", RPM: 8400, Throttle: 1.0, Boost: 0.9, Gain: 0.48})
	if r := rms(s.RenderFrame(4410)); r < 1500 {
		t.Fatalf("expected strong 8,400 RPM V10+Supercharger signal, got RMS=%.1f", r)
	}
	s.SetEngineSynth(EngineSynthSpec{Enabled: true, Engine: "w12", RPM: 6200, Throttle: 0.2, Boost: 0.85, BOV: 0.85, Gain: 0.48})
	if r := rms(s.RenderFrame(4410)); r < 1500 {
		t.Fatalf("expected strong W12 Twin-Turbo + BOV signal, got RMS=%.1f", r)
	}

	// High-RPM 2026 F1 15,000 RPM scream + MGU-K + limiter produces strong distinct output.
	s.SetEngineSynth(EngineSynthSpec{Enabled: true, Engine: "f1", RPM: 14800, Throttle: 1.0, Boost: 0.95, Limiter: true, Gain: 0.48})
	if r := rms(s.RenderFrame(4410)); r < 1500 {
		t.Fatalf("expected strong 14,800 RPM F1 V6T+MGU-K signal, got RMS=%.1f", r)
	}

	// Disabling EngineSynth ramps smoothly down to exact silence.
	s.SetEngineSynth(EngineSynthSpec{Enabled: false})
	_ = s.RenderFrame(1200)
	if hasSignal(s.RenderFrame(2205)) {
		t.Fatal("expected exact silence after disabling EngineSynth")
	}
}
