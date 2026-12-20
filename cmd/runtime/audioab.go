package main

import (
	"fmt"
	"math/rand/v2"
	"os"
	"sort"
	"strings"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/audio"
	"github.com/aren55555/rg35xx-pro/internal/elmhost"
	"github.com/aren55555/rg35xx-pro/internal/fb"
	"github.com/aren55555/rg35xx-pro/internal/sdl"
)

type abRound struct {
	profA  audio.Profile
	profB  audio.Profile
	choice int // 0 = undecided, 1 = A won, 2 = B won, 3 = tie
}

type abStanding struct {
	spec   audio.ProfileSpec
	wins   int
	ties   int
	losses int
}

type abSession struct {
	rounds        []abRound
	idx           int
	listeningB    bool // false = Clip A, true = Clip B
	sourceIdx     int  // 0=climb, 1=boss, 2=title, 3=sfx showcase
	done          bool
	resultsSaved  bool
	nextSFXAt     time.Time
	sfxCueIdx     int
	lastVoteLabel string

	prevLeft  bool
	prevRight bool
	prevL1    bool
	prevR1    bool
	prevA     bool
	prevB     bool
	prevX     bool
	prevStart bool
}

var abSources = []struct {
	name  string
	track string
	sfx   bool
}{
	{"CLIMB MUSIC", "climb", false},
	{"BOSS MUSIC", "boss", false},
	{"TITLE MUSIC", "title", false},
	{"SFX SHOWCASE", "none", true},
}

var abSFXCues = []string{"jump", "coin", "sword", "punch", "diamond", "boom", "laser", "clear"}

func newABSession() *abSession {
	profiles := audio.AllProfiles()
	rounds := make([]abRound, 0, len(profiles)*(len(profiles)-1)/2)
	for i := 0; i < len(profiles); i++ {
		for j := i + 1; j < len(profiles); j++ {
			a, b := profiles[i].ID, profiles[j].ID
			if rand.IntN(2) == 1 {
				a, b = b, a
			}
			rounds = append(rounds, abRound{profA: a, profB: b})
		}
	}
	rand.Shuffle(len(rounds), func(i, j int) {
		rounds[i], rounds[j] = rounds[j], rounds[i]
	})
	return &abSession{
		rounds: rounds,
	}
}

func (s *abSession) activeProfile() audio.Profile {
	if s.done || s.idx >= len(s.rounds) {
		standings := s.standings()
		if len(standings) > 0 {
			return standings[0].spec.ID
		}
		return audio.ProfileRaw
	}
	r := s.rounds[s.idx]
	if s.listeningB {
		return r.profB
	}
	return r.profA
}

func (s *abSession) standings() []abStanding {
	profiles := audio.AllProfiles()
	byID := make(map[audio.Profile]*abStanding, len(profiles))
	out := make([]abStanding, len(profiles))
	for i, p := range profiles {
		out[i] = abStanding{spec: p}
		byID[p.ID] = &out[i]
	}
	for _, r := range s.rounds {
		switch r.choice {
		case 1:
			byID[r.profA].wins++
			byID[r.profB].losses++
		case 2:
			byID[r.profB].wins++
			byID[r.profA].losses++
		case 3:
			byID[r.profA].ties++
			byID[r.profB].ties++
		}
	}
	sort.SliceStable(out, func(i, j int) bool {
		pi := out[i].wins*2 + out[i].ties
		pj := out[j].wins*2 + out[j].ties
		if pi != pj {
			return pi > pj
		}
		return out[i].wins > out[j].wins
	})
	return out
}

func (s *abSession) formatReport() string {
	var sb strings.Builder
	sb.WriteString("=== GAYMBOIII Blind A/B Audio Test Results ===\n")
	for rank, st := range s.standings() {
		fmt.Fprintf(&sb, "#%d  %-18s (%s)  W:%d T:%d L:%d\n",
			rank+1, st.spec.Name, st.spec.Code, st.wins, st.ties, st.losses)
	}
	sb.WriteString("--- Round Breakdown ---\n")
	for i, r := range s.rounds {
		res := "UNDECIDED"
		switch r.choice {
		case 1:
			res = "A (" + r.profA.Spec().Code + ")"
		case 2:
			res = "B (" + r.profB.Spec().Code + ")"
		case 3:
			res = "TIE"
		}
		fmt.Fprintf(&sb, "Round %d: A=%-9s vs B=%-9s -> %s\n",
			i+1, r.profA.Spec().Code, r.profB.Spec().Code, res)
	}
	return sb.String()
}

func (s *abSession) handleInput(in sdl.InputState, synth *audio.Synth, now time.Time) (restart bool) {
	leftEdge := (in.Left && !s.prevLeft) || (in.L1 && !s.prevL1)
	rightEdge := (in.Right && !s.prevRight) || (in.R1 && !s.prevR1)
	aEdge := in.A && !s.prevA
	bEdge := in.B && !s.prevB
	xEdge := in.X && !s.prevX
	startEdge := in.Start && !s.prevStart

	defer func() {
		s.prevLeft = in.Left
		s.prevRight = in.Right
		s.prevL1 = in.L1
		s.prevR1 = in.R1
		s.prevA = in.A
		s.prevB = in.B
		s.prevX = in.X
		s.prevStart = in.Start
	}()

	if xEdge {
		s.sourceIdx = (s.sourceIdx + 1) % len(abSources)
		src := abSources[s.sourceIdx]
		synth.SetTrack(src.track)
		s.nextSFXAt = now
	}

	if s.done {
		return startEdge
	}

	if leftEdge {
		s.listeningB = false
	} else if rightEdge {
		s.listeningB = true
	}

	if aEdge {
		if s.listeningB {
			s.rounds[s.idx].choice = 2
			s.lastVoteLabel = "VOTED CLIP B"
		} else {
			s.rounds[s.idx].choice = 1
			s.lastVoteLabel = "VOTED CLIP A"
		}
		s.advance()
	} else if bEdge {
		s.rounds[s.idx].choice = 3
		s.lastVoteLabel = "VOTED TIE"
		s.advance()
	}

	return false
}

func (s *abSession) advance() {
	s.idx++
	s.listeningB = false
	if s.idx >= len(s.rounds) {
		s.done = true
	}
}

func (s *abSession) stepSFX(synth *audio.Synth, now time.Time) {
	src := abSources[s.sourceIdx]
	if !src.sfx {
		return
	}
	if now.Before(s.nextSFXAt) {
		return
	}
	cue := abSFXCues[s.sfxCueIdx%len(abSFXCues)]
	s.sfxCueIdx++
	synth.Play(cue)
	s.nextSFXAt = now.Add(650 * time.Millisecond)
}

func (s *abSession) draw(c *fb.Canvas) {
	c.Alpha = 255
	c.Clear(fb.RGB(12, 7, 26))

	// Top header band.
	c.FillRect(0, 0, c.Width, 26, fb.RGB(26, 15, 56))
	c.FillRect(0, 26, c.Width, 1, fb.RGB(122, 70, 224))
	c.DrawText(10, 9, "GAYMBOIII BLIND AUDIO TEST", fb.RGB(238, 228, 255), 1)
	srcLabel := abSources[s.sourceIdx].name
	sw := len(srcLabel)*6 - 1
	c.DrawText(c.Width-10-sw, 9, srcLabel, fb.RGB(184, 148, 255), 1)

	if s.done {
		s.drawResults(c)
		return
	}

	// Progress badge.
	prog := fmt.Sprintf("ROUND %d OF %d", s.idx+1, len(s.rounds))
	pw := len(prog)*6 - 1
	c.DrawText((c.Width-pw)/2, 40, prog, fb.RGB(196, 178, 238), 1)

	// Two big A / B listening cards.
	drawCard := func(x int, label string, active bool) {
		const cw, ch = 148, 86
		bg := fb.RGB(22, 13, 46)
		border := fb.RGB(76, 46, 138)
		titleCol := fb.RGB(154, 136, 198)
		sub := "TAP < / >"
		if active {
			bg = fb.RGB(78, 36, 166)
			border = fb.RGB(214, 184, 255)
			titleCol = fb.RGB(255, 252, 255)
			sub = "NOW PLAYING"
		}
		c.FillRect(x, 64, cw, ch, bg)
		c.DrawRect(x, 64, cw, ch, border)
		if active {
			c.FillRect(x+2, 66, cw-4, 2, fb.RGB(238, 224, 255))
		}
		lw := (len(label)*6 - 1) * 2
		c.DrawText(x+(cw-lw)/2, 86, label, titleCol, 2)
		subW := len(sub)*6 - 1
		c.DrawText(x+(cw-subW)/2, 122, sub, titleCol, 1)
	}

	drawCard(32, "CLIP A", !s.listeningB)
	drawCard(204, "CLIP B", s.listeningB)

	// Instruction block.
	prompt := "WHICH SOUNDS CLEANER ON THIS SPEAKER?"
	prW := len(prompt)*6 - 1
	c.DrawText((c.Width-prW)/2, 166, prompt, fb.RGB(232, 224, 252), 1)

	h1 := "[< >] SWITCH A/B   [A] PICK ACTIVE"
	h2 := "[B] TIE   [X] CHANGE TRACK/SFX   [SEL+START] EXIT"
	c.DrawText((c.Width-(len(h1)*6-1))/2, 190, h1, fb.RGB(178, 148, 242), 1)
	c.DrawText((c.Width-(len(h2)*6-1))/2, 206, h2, fb.RGB(132, 110, 188), 1)

	if s.lastVoteLabel != "" {
		vw := len(s.lastVoteLabel)*6 - 1
		c.DrawText((c.Width-vw)/2, 224, s.lastVoteLabel, fb.RGB(138, 228, 174), 1)
	}
}

func (s *abSession) drawResults(c *fb.Canvas) {
	title := "BLIND REVEAL - YOUR RANKING"
	c.DrawText((c.Width-(len(title)*6-1))/2, 38, title, fb.RGB(246, 238, 255), 1)

	standings := s.standings()
	for i, st := range standings {
		ry := 58 + i*32
		bg := fb.RGB(24, 14, 50)
		border := fb.RGB(84, 52, 148)
		nameCol := fb.RGB(218, 208, 244)
		if i == 0 {
			bg = fb.RGB(74, 34, 158)
			border = fb.RGB(216, 186, 255)
			nameCol = fb.RGB(255, 252, 255)
		}
		c.FillRect(20, ry, c.Width-40, 26, bg)
		c.DrawRect(20, ry, c.Width-40, 26, border)

		line1 := fmt.Sprintf("#%d %s", i+1, st.spec.Name)
		score := fmt.Sprintf("%dW %dT %dL", st.wins, st.ties, st.losses)
		c.DrawText(28, ry+5, line1, nameCol, 1)
		c.DrawText(c.Width-28-(len(score)*6-1), ry+5, score, fb.RGB(176, 236, 198), 1)
		c.DrawText(28, ry+15, st.spec.Desc, fb.RGB(164, 144, 214), 1)
	}

	foot := "[START] NEW TEST   [X] AUDITION WINNER   [SEL+START] EXIT"
	c.DrawText((c.Width-(len(foot)*6-1))/2, 206, foot, fb.RGB(176, 152, 234), 1)
	saved := "SAVED TO MUOS/LOG/AUDIO-AB-RESULTS.TXT"
	c.DrawText((c.Width-(len(saved)*6-1))/2, 222, saved, fb.RGB(122, 102, 174), 1)
}

func runAudioAB(maxFrames int, windowed, mute bool, simAddr string) error {
	host, isSim, err := openHost(simAddr, sdl.Config{
		Title:         "GAYMBOIII — Blind Audio A/B Test",
		WindowWidth:   640,
		WindowHeight:  480,
		LogicalWidth:  elmhost.LogicalWidth,
		LogicalHeight: elmhost.LogicalHeight,
		Fullscreen:    !windowed,
		SampleRate:    44100,
		AudioEnabled:  !mute,
	})
	if err != nil {
		return err
	}
	defer host.Close()

	volHUD := newVolumeHUD(host)
	defer volHUD.Close()

	canvas := fb.New(elmhost.LogicalWidth, elmhost.LogicalHeight)
	synth := audio.New(host.SampleRate())
	sess := newABSession()
	synth.SetTrack(abSources[sess.sourceIdx].track)
	synth.SetProfile(sess.activeProfile())

	const targetFrameDuration = time.Second / 60
	samplesPerFrame := host.SampleRate() / 60
	targetQueuedBytes := uint32(host.SampleRate() * 2 * 80 / 1000)

	if host.AudioReady() && !isSim {
		_ = host.QueueAudio(synth.RenderFrame(int(targetQueuedBytes / 2)))
	}

	totalFrames := 0
	for {
		frameStart := time.Now()
		in := host.PollInput()
		volHUD.Update(in, frameStart)
		if in.QuitRequested() {
			break
		}

		if sess.handleInput(in, synth, frameStart) {
			sess = newABSession()
			synth.SetTrack(abSources[sess.sourceIdx].track)
		}
		synth.SetProfile(sess.activeProfile())
		sess.stepSFX(synth, frameStart)

		if sess.done && !sess.resultsSaved {
			sess.resultsSaved = true
			report := sess.formatReport()
			fmt.Print(report)
			if _, statErr := os.Stat("/mnt/mmc/MUOS/log"); statErr == nil {
				_ = os.WriteFile("/mnt/mmc/MUOS/log/audio-ab-results.txt", []byte(report), 0o644)
			}
		}

		sess.draw(canvas)
		volHUD.Draw(canvas, frameStart)
		if err := host.Present(canvas.Pix); err != nil {
			return err
		}

		if host.AudioReady() {
			if isSim {
				if err := host.QueueAudio(synth.RenderFrame(samplesPerFrame)); err != nil {
					return err
				}
			} else if queued := host.QueuedAudioBytes(); queued < targetQueuedBytes {
				needSamples := int((targetQueuedBytes - queued) / 2)
				if needSamples < samplesPerFrame/2 {
					needSamples = samplesPerFrame / 2
				}
				if needSamples > samplesPerFrame*4 {
					needSamples = samplesPerFrame * 4
				}
				if err := host.QueueAudio(synth.RenderFrame(needSamples)); err != nil {
					return err
				}
			}
		} else {
			_ = synth.RenderFrame(samplesPerFrame)
		}

		totalFrames++
		if maxFrames > 0 && totalFrames >= maxFrames {
			break
		}
		paceFrame(frameStart, targetFrameDuration, isSim)
	}
	return nil
}
