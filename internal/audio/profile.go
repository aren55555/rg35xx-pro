package audio

// Profile identifies a master audio voicing / speaker-EQ profile for handheld playback
// and blind A/B listening tests.
type Profile uint8

const (
	// ProfileRaw is the unfiltered baseline synth (50% square, no master EQ).
	ProfileRaw Profile = iota
	// ProfileWarmEQ adds a 180 Hz high-pass (cuts tiny-speaker buzz) and 5.2 kHz low-pass
	// (tames harsh unfiltered square/sawtooth harmonics).
	ProfileWarmEQ
	// ProfileNES25 pairs a classic NES/GBC 25% duty-cycle pulse wave with handheld speaker EQ.
	ProfileNES25
	// ProfileSoftLoFi pairs 25% pulse with a gentler 3.8 kHz low-pass and softer saturation.
	ProfileSoftLoFi
)

// ProfileSpec describes the DSP parameters for one audio output profile.
type ProfileSpec struct {
	ID         Profile
	Code       string
	Name       string
	Desc       string
	PulseDuty  float64 // 0.50 = square, 0.25 = NES pulse
	HighpassHz float64 // 0 = disabled
	LowpassHz  float64 // 0 = disabled
	Drive      float64 // tanh soft-clip drive
	Gain       float64 // master gain (0..1)
}

var profileSpecs = [...]ProfileSpec{
	ProfileRaw: {
		ID:        ProfileRaw,
		Code:      "raw",
		Name:      "RAW BASELINE",
		Desc:      "50% SQUARE / UNFILTERED",
		PulseDuty: 0.50,
		Drive:     1.40,
		Gain:      0.45,
	},
	ProfileWarmEQ: {
		ID:         ProfileWarmEQ,
		Code:       "warm-eq",
		Name:       "WARM SPEAKER EQ",
		Desc:       "180HZ HPF + 5.2KHZ LPF",
		PulseDuty:  0.50,
		HighpassHz: 180,
		LowpassHz:  5200,
		Drive:      1.35,
		Gain:       0.48,
	},
	ProfileNES25: {
		ID:         ProfileNES25,
		Code:       "nes-25",
		Name:       "NES 25% PULSE + EQ",
		Desc:       "25% PULSE + 180HZ/5.8KHZ EQ",
		PulseDuty:  0.25,
		HighpassHz: 180,
		LowpassHz:  5800,
		Drive:      1.35,
		Gain:       0.50,
	},
	ProfileSoftLoFi: {
		ID:         ProfileSoftLoFi,
		Code:       "soft-lofi",
		Name:       "SOFT WARM RETRO",
		Desc:       "25% PULSE + 3.8KHZ WARM LPF",
		PulseDuty:  0.25,
		HighpassHz: 200,
		LowpassHz:  3800,
		Drive:      1.15,
		Gain:       0.52,
	},
}

// AllProfiles returns all available audio voicing profiles in canonical order.
func AllProfiles() []ProfileSpec {
	out := make([]ProfileSpec, len(profileSpecs))
	copy(out, profileSpecs[:])
	return out
}

// Spec returns the DSP parameters for p (falling back to ProfileRaw if out of range).
func (p Profile) Spec() ProfileSpec {
	if int(p) < 0 || int(p) >= len(profileSpecs) {
		return profileSpecs[ProfileRaw]
	}
	return profileSpecs[p]
}
