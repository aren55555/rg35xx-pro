package sim

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/simproto"
	"github.com/aren55555/rg35xx-pro/internal/simws"
)

const (
	wsFrameVideo byte = 0x01
	wsFrameAudio byte = 0x02
	wsFrameInput byte = 0x04

	maxLogHistory = 400
)

// Config configures the RG35XX Pro simulator supervisor.
type Config struct {
	RepoRoot       string
	AppName        string
	Mode           string
	GamePath       string
	Seed           int
	FlagsJSON      string
	CustomCmd      string
	DisableSDLShim bool
	InitialBackend BackendID
	ColimaProfile  string
	// ContainerCLI selects the container runtime for the linux-arm64 and
	// muos-rootfs backends: "podman" or "colima". Empty means auto-detect
	// (RG_SIM_CONTAINER env, else podman on Linux and colima elsewhere).
	ContainerCLI string
	BuilderImage string
	CrossImage   string
	MuOSImage    string
	StaticFS     fs.FS
}

type wsClient struct {
	conn *simws.Conn

	textCh  chan []byte
	audioCh chan []byte

	frameMu      sync.Mutex
	pendingFrame []byte
	frameSignal  chan struct{}

	done chan struct{}
	once sync.Once
}

func newWSClient(conn *simws.Conn) *wsClient {
	return &wsClient{
		conn:        conn,
		textCh:      make(chan []byte, 64),
		audioCh:     make(chan []byte, 8),
		frameSignal: make(chan struct{}, 1),
		done:        make(chan struct{}),
	}
}

func (c *wsClient) sendText(b []byte) {
	select {
	case c.textCh <- b:
	default:
	}
}

func (c *wsClient) sendAudio(b []byte) {
	select {
	case c.audioCh <- b:
	default:
	}
}

func (c *wsClient) sendVideo(b []byte) {
	c.frameMu.Lock()
	c.pendingFrame = b
	c.frameMu.Unlock()
	select {
	case c.frameSignal <- struct{}{}:
	default:
	}
}

func (c *wsClient) close() {
	c.once.Do(func() {
		close(c.done)
		_ = c.conn.Close()
	})
}

func (c *wsClient) writeLoop() {
	defer c.close()
	for {
		select {
		case <-c.done:
			return
		case msg := <-c.textCh:
			if err := c.conn.WriteText(msg); err != nil {
				return
			}
		case audio := <-c.audioCh:
			if err := c.conn.WriteBinary(audio); err != nil {
				return
			}
		case <-c.frameSignal:
			c.frameMu.Lock()
			frame := c.pendingFrame
			c.pendingFrame = nil
			c.frameMu.Unlock()
			if len(frame) > 0 {
				if err := c.conn.WriteBinary(frame); err != nil {
					return
				}
			}
		}
	}
}

type guestSession struct {
	id            uint64
	backend       BackendID
	containerName string
	cancel        context.CancelFunc
	done          chan struct{}

	connMu sync.Mutex
	conn   net.Conn
}

func (g *guestSession) sendInput(pkt simproto.InputPacket) {
	g.connMu.Lock()
	conn := g.conn
	g.connMu.Unlock()
	if conn == nil {
		return
	}
	_ = simproto.WriteMessage(conn, simproto.MsgInput, simproto.EncodeInput(pkt))
}

// Supervisor coordinates the guest runtime (Native, or Linux ARM64 / muOS Rootfs containers under Podman or Colima),
// virtual SD/sysfs state, and WebSocket/HTTP streaming to the simulator UI.
type Supervisor struct {
	cfg            Config
	sdRoot         string
	sysfsRoot      string
	shimDir        string
	bootlogoPath   string
	screenshotsDir string

	guestLn   net.Listener
	guestPort int

	mu           sync.Mutex
	backend      BackendID
	power        PowerState
	bootHoldTill time.Time
	guestHello   simproto.Hello
	fps          float64
	frameNum     uint64
	frameTimeUs  uint32
	lastErr      string
	hardware     simproto.HardwareState
	lastInput    simproto.InputPacket
	lastRGBA     []byte
	lastW        int
	lastH        int
	backends     []BackendStatus
	logs         []LogEntry
	activeGuest  *guestSession
	sessionSeq   atomic.Uint64

	clientsMu sync.RWMutex
	clients   map[*wsClient]struct{}

	stopOnce sync.Once
	stopCh   chan struct{}
}

// NewSupervisor creates and initializes a simulator supervisor.
func NewSupervisor(cfg Config) (*Supervisor, error) {
	if cfg.RepoRoot == "" {
		wd, err := os.Getwd()
		if err != nil {
			return nil, err
		}
		cfg.RepoRoot = wd
	}
	if cfg.FlagsJSON != "" {
		var parsed map[string]any
		if err := json.Unmarshal([]byte(cfg.FlagsJSON), &parsed); err != nil || parsed == nil {
			return nil, fmt.Errorf("invalid --flags-json: must be a JSON object: %w", err)
		}
	}

	explicitGame := cfg.GamePath != ""
	resolvedGame := resolveGamePath(cfg.RepoRoot, cfg.GamePath)
	gameInfo, gameErr := os.Stat(resolvedGame)
	gameExists := gameErr == nil && !gameInfo.IsDir()

	if explicitGame && cfg.Mode != "smoke" {
		if gameErr != nil {
			return nil, fmt.Errorf("game bundle %q not found: %w", resolvedGame, gameErr)
		}
		if gameInfo.IsDir() {
			return nil, fmt.Errorf("game bundle %q is a directory, expected elm.js file", resolvedGame)
		}
	}

	if cfg.Mode == "" {
		if gameExists {
			cfg.Mode = "elm"
		} else {
			cfg.Mode = "smoke"
		}
	}
	if cfg.Mode == "elm" {
		cfg.GamePath = resolvedGame
	} else {
		cfg.GamePath = ""
	}
	if cfg.AppName == "" {
		if cfg.Mode == "elm" {
			cfg.AppName = deriveAppName(cfg.RepoRoot, cfg.GamePath)
		} else {
			cfg.AppName = "Hello Pixels"
		}
	}
	if cfg.InitialBackend == "" {
		cfg.InitialBackend = BackendNative
	}
	if cfg.ColimaProfile == "" {
		cfg.ColimaProfile = "rg35xx-pro"
	}
	if cfg.ContainerCLI == "" {
		cfg.ContainerCLI = defaultContainerCLI()
	}
	if cfg.BuilderImage == "" {
		cfg.BuilderImage = "rg35xx-pro-arm64-builder:local"
	}
	if cfg.CrossImage == "" {
		cfg.CrossImage = "rg35xx-pro-arm64-cross:local"
	}
	if cfg.MuOSImage == "" {
		cfg.MuOSImage = "rg35xx-pro-muos-rootfs:local"
	}

	sdRoot := filepath.Join(cfg.RepoRoot, ".build", "sim-sd")
	sysfsRoot := filepath.Join(cfg.RepoRoot, ".build", "sim-sysfs")
	shimDir := filepath.Join(cfg.RepoRoot, ".build", "sim-shim")
	bootlogoPath := filepath.Join(cfg.RepoRoot, ".build", "sim", "bootlogo.bmp")
	screenshotsDir := filepath.Join(cfg.RepoRoot, ".build", "screenshots")

	if err := EnsureVirtualSD(sdRoot); err != nil {
		return nil, err
	}

	hw := simproto.HardwareState{
		BatteryPct: 92,
		Brightness: 235,
		VolumePct:  80,
	}
	if err := WriteVirtualSysfs(sysfsRoot, hw); err != nil {
		return nil, err
	}

	s := &Supervisor{
		cfg:            cfg,
		sdRoot:         sdRoot,
		sysfsRoot:      sysfsRoot,
		shimDir:        shimDir,
		bootlogoPath:   bootlogoPath,
		screenshotsDir: screenshotsDir,
		backend:        cfg.InitialBackend,
		power:          PowerOff,
		hardware:       hw,
		clients:        make(map[*wsClient]struct{}),
		stopCh:         make(chan struct{}),
	}
	s.refreshBackends()
	return s, nil
}

// StartGuestListener opens the TCP listener that guests (native and Podman/Colima containers) connect to.
func (s *Supervisor) StartGuestListener() error {
	ln, err := net.Listen("tcp", ":0")
	if err != nil {
		return fmt.Errorf("listen guest tcp: %w", err)
	}
	tcpAddr, ok := ln.Addr().(*net.TCPAddr)
	if !ok {
		_ = ln.Close()
		return errors.New("unexpected non-TCP guest listener")
	}
	s.guestLn = ln
	s.guestPort = tcpAddr.Port
	go s.acceptGuestLoop()
	s.appendLog("sim", fmt.Sprintf("Guest stream listening on :%d", s.guestPort))
	return nil
}

// Close shuts down the active guest, guest listener, and connected WebSocket clients.
func (s *Supervisor) Close() {
	s.stopOnce.Do(func() {
		close(s.stopCh)
		s.stopActiveGuest()
		if s.guestLn != nil {
			_ = s.guestLn.Close()
		}
		s.clientsMu.Lock()
		for c := range s.clients {
			c.close()
			delete(s.clients, c)
		}
		s.clientsMu.Unlock()
	})
}

// Handler returns the HTTP mux serving the Simulator UI, WebSocket stream, and JSON control APIs.
func (s *Supervisor) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", s.handleWS)
	mux.HandleFunc("/api/status", s.handleStatus)
	mux.HandleFunc("/api/action", s.handleAction)
	mux.HandleFunc("/api/hardware", s.handleHardware)
	mux.HandleFunc("/api/sd", s.handleSD)
	mux.HandleFunc("/api/bootlogo.bmp", s.handleBootlogo)
	mux.HandleFunc("/api/screenshot.png", s.handleScreenshotPNG)
	if s.cfg.StaticFS != nil {
		mux.Handle("/", http.FileServer(http.FS(s.cfg.StaticFS)))
	}
	return mux
}

// Boot starts (or cold-boots) the selected backend.
func (s *Supervisor) Boot(backend BackendID, coldBoot bool) error {
	if backend == "" {
		s.mu.Lock()
		backend = s.backend
		s.mu.Unlock()
	}

	s.stopActiveGuest()
	s.refreshBackends()

	s.mu.Lock()
	s.backend = backend
	s.lastErr = ""
	s.frameNum = 0
	s.fps = 0
	s.frameTimeUs = 0
	s.hardware.Sleep = false
	if coldBoot {
		s.power = PowerBooting
		s.bootHoldTill = time.Now().Add(1100 * time.Millisecond)
	} else {
		s.power = PowerBooting
		s.bootHoldTill = time.Now().Add(200 * time.Millisecond)
	}
	hw := s.hardware
	s.mu.Unlock()

	_ = WriteVirtualSysfs(s.sysfsRoot, hw)
	s.broadcastStatus()

	ctx, cancel := context.WithCancel(context.Background())
	seq := s.sessionSeq.Add(1)
	sess := &guestSession{
		id:      seq,
		backend: backend,
		cancel:  cancel,
		done:    make(chan struct{}),
	}

	s.mu.Lock()
	s.activeGuest = sess
	s.mu.Unlock()

	go s.runGuestSession(ctx, sess, coldBoot)
	return nil
}

func (s *Supervisor) runGuestSession(ctx context.Context, sess *guestSession, coldBoot bool) {
	defer close(sess.done)
	modeLabel := "restart"
	if coldBoot {
		modeLabel = "cold boot"
	}
	s.appendLog("sim", fmt.Sprintf("Starting %s (%s)...", sess.backend, modeLabel))

	var cmd *exec.Cmd
	switch sess.backend {
	case BackendNative:
		binPath, err := s.ensureNativeBinary(ctx)
		if err != nil {
			s.failSession(sess, err)
			return
		}
		args := []string{"--mode=" + s.cfg.Mode}
		if s.cfg.Mode == "elm" {
			args = append(args, "--game="+s.cfg.GamePath)
			args = append(args, s.elmFlagArgs()...)
		}
		cmd = exec.CommandContext(ctx, binPath, args...)
		cmd.Dir = s.cfg.RepoRoot
		cmd.Env = append(os.Environ(), fmt.Sprintf("RG_SIM_ADDR=127.0.0.1:%d", s.guestPort))

	case BackendLinuxARM64:
		if s.cfg.CustomCmd == "" {
			if err := s.ensureARM64BinaryAndSD(ctx); err != nil {
				s.failSession(sess, err)
				return
			}
		}
		sess.containerName = fmt.Sprintf("rgsim-linux-%d-%d", os.Getpid(), sess.id)
		appDir := fmt.Sprintf("/mnt/mmc/MUOS/application/%s", s.cfg.AppName)
		containerArgs := []string{
			"run", "--rm",
			"--name", sess.containerName,
			"--platform", "linux/arm64",
			"--cpus=4",
			"--memory=1g",
			"--memory-swap=1g",
			"-v", fmt.Sprintf("%s:/mnt/mmc", s.sdRoot),
			"-v", fmt.Sprintf("%s:/run/sim-sysfs:ro", s.sysfsRoot),
		}
		containerArgs = append(containerArgs, s.sdlShimContainerArgs()...)
		containerArgs = append(containerArgs, s.cfg.BuilderImage)
		if s.cfg.CustomCmd != "" {
			containerArgs = append(containerArgs, "sh", "-c", s.cfg.CustomCmd)
		} else {
			launchArgs := []string{"sh", appDir + "/mux_launch.sh", appDir, "--mode=" + s.cfg.Mode}
			if s.cfg.Mode == "elm" {
				launchArgs = append(launchArgs, s.elmFlagArgs()...)
			}
			containerArgs = append(containerArgs, launchArgs...)
		}
		cmd = s.containerCmd(ctx, containerArgs...)
		cmd.Dir = s.cfg.RepoRoot

	case BackendMuOSRootfs:
		if s.cfg.CustomCmd == "" {
			if err := s.ensureARM64BinaryAndSD(ctx); err != nil {
				s.failSession(sess, err)
				return
			}
		}
		if !s.containerImageExists(s.cfg.MuOSImage) {
			s.failSession(sess, fmt.Errorf("muOS rootfs image %q not built yet — run 'just sim-build-muos'", s.cfg.MuOSImage))
			return
		}
		sess.containerName = fmt.Sprintf("rgsim-muos-%d-%d", os.Getpid(), sess.id)
		bootScript := filepath.Join(s.cfg.RepoRoot, "containers", "muos-sim-boot.sh")
		containerArgs := []string{
			"run", "--rm",
			"--name", sess.containerName,
			"--platform", "linux/arm64",
			"--cpus=4",
			"--memory=1g",
			"--memory-swap=1g",
			"-v", fmt.Sprintf("%s:/mnt/mmc", s.sdRoot),
			"-v", fmt.Sprintf("%s:/run/sim-sysfs:ro", s.sysfsRoot),
			"-v", fmt.Sprintf("%s:/opt/sim-boot.sh:ro", bootScript),
			"-e", fmt.Sprintf("RG_APP_NAME=%s", s.cfg.AppName),
		}
		if s.cfg.CustomCmd != "" {
			containerArgs = append(containerArgs, "-e", fmt.Sprintf("RG_CUSTOM_CMD=%s", s.cfg.CustomCmd))
		}
		containerArgs = append(containerArgs, s.sdlShimContainerArgs()...)
		containerArgs = append(containerArgs, s.cfg.MuOSImage, "/bin/sh", "/opt/sim-boot.sh", "--mode="+s.cfg.Mode)
		if s.cfg.Mode == "elm" {
			containerArgs = append(containerArgs, s.elmFlagArgs()...)
		}
		cmd = s.containerCmd(ctx, containerArgs...)
		cmd.Dir = s.cfg.RepoRoot

	default:
		s.failSession(sess, fmt.Errorf("unknown backend %q", sess.backend))
		return
	}

	stdout, err := cmd.StdoutPipe()
	if err != nil {
		s.failSession(sess, err)
		return
	}
	stderr, err := cmd.StderrPipe()
	if err != nil {
		s.failSession(sess, err)
		return
	}
	if err := cmd.Start(); err != nil {
		s.failSession(sess, fmt.Errorf("start %s: %w", sess.backend, err))
		return
	}

	var pipeWG sync.WaitGroup
	pipeWG.Add(2)
	go func() {
		defer pipeWG.Done()
		s.streamLines(string(sess.backend), stdout)
	}()
	go func() {
		defer pipeWG.Done()
		s.streamLines(string(sess.backend)+":err", stderr)
	}()

	waitErr := cmd.Wait()
	pipeWG.Wait()

	if sess.containerName != "" && ctx.Err() != nil {
		_ = s.containerCmd(context.Background(), "rm", "-f", sess.containerName).Run()
	}

	s.mu.Lock()
	stillActive := s.activeGuest == sess
	if stillActive {
		s.activeGuest = nil
		if ctx.Err() == nil {
			s.power = PowerOff
			if waitErr != nil {
				s.lastErr = fmt.Sprintf("%s exited: %v", sess.backend, waitErr)
			}
		}
	}
	s.mu.Unlock()

	if stillActive {
		if waitErr != nil && ctx.Err() == nil {
			s.appendLog("sim", fmt.Sprintf("Guest exited with error: %v", waitErr))
		} else {
			s.appendLog("sim", "Guest stopped cleanly.")
		}
		s.broadcastStatus()
	}
}

func (s *Supervisor) ensureNativeBinary(ctx context.Context) (string, error) {
	binDir := filepath.Join(s.cfg.RepoRoot, ".build", "bin")
	if err := os.MkdirAll(binDir, 0o755); err != nil {
		return "", err
	}
	binName := "rg-runtime-native"
	if runtime.GOOS == "windows" {
		binName += ".exe"
	}
	binPath := filepath.Join(binDir, binName)
	s.appendLog("build", "Building native runtime (go build ./cmd/runtime)...")
	buildEnv := append(os.Environ(), "CGO_ENABLED=1")
	buildCmd := exec.CommandContext(ctx, "go", "build", "-o", binPath, "./cmd/runtime")
	buildCmd.Dir = s.cfg.RepoRoot
	buildCmd.Env = buildEnv
	out, err := buildCmd.CombinedOutput()
	if err != nil && strings.Contains(string(out), "SDL.h") {
		s.appendLog("build", "Host SDL2 headers not found; rebuilding native runtime with -tags nosdl2 (simhost mode)...")
		fallbackCmd := exec.CommandContext(ctx, "go", "build", "-tags", "nosdl2", "-o", binPath, "./cmd/runtime")
		fallbackCmd.Dir = s.cfg.RepoRoot
		fallbackCmd.Env = buildEnv
		out, err = fallbackCmd.CombinedOutput()
	}
	if len(out) > 0 {
		for line := range strings.SplitSeq(strings.TrimSpace(string(out)), "\n") {
			s.appendLog("build", line)
		}
	}
	if err != nil {
		return "", fmt.Errorf("native build failed: %w", err)
	}
	return binPath, nil
}

func (s *Supervisor) sdlShimAvailable() bool {
	if s.cfg.DisableSDLShim {
		return false
	}
	if _, err := os.Stat(filepath.Join(s.shimDir, "librgsim_sdl2.so")); err != nil {
		return false
	}
	if _, err := os.Stat(filepath.Join(s.shimDir, "libSDL2-2.0.so.0")); err != nil {
		return false
	}
	return true
}

func (s *Supervisor) sdlShimContainerArgs() []string {
	if s.sdlShimAvailable() {
		s.appendLog("sim", "Using LD_PRELOAD libSDL2 simulator bridge (/opt/rgsim/librgsim_sdl2.so)")
		return []string{
			"-v", fmt.Sprintf("%s:/opt/rgsim:ro", s.shimDir),
			"-e", "LD_LIBRARY_PATH=/opt/rgsim",
			"-e", "LD_PRELOAD=/opt/rgsim/librgsim_sdl2.so",
			"-e", "SDL_VIDEODRIVER=dummy",
			"-e", "SDL_AUDIODRIVER=dummy",
			"-e", fmt.Sprintf("RG_SDL_SIM_ADDR=%s:%d", s.containerHostAddr(), s.guestPort),
		}
	}
	return []string{
		"-e", fmt.Sprintf("RG_SIM_ADDR=%s:%d", s.containerHostAddr(), s.guestPort),
	}
}

func (s *Supervisor) ensureARM64BinaryAndSD(ctx context.Context) error {
	arm64Bin := filepath.Join(s.cfg.RepoRoot, ".build", "bin", "rg-runtime-linux-arm64")
	if _, err := os.Stat(arm64Bin); err != nil {
		// On x86_64 Linux prefer the native cross-compiler image (no QEMU) when built.
		image, platform := s.cfg.BuilderImage, "linux/arm64"
		if s.usePodman() && runtime.GOARCH == "amd64" && s.containerImageExists(s.cfg.CrossImage) {
			image, platform = s.cfg.CrossImage, "linux/amd64"
		}
		s.appendLog("build", fmt.Sprintf("Building linux/arm64 runtime in %s (%s)...", s.containerRuntimeLabel(), image))
		args := []string{
			"run", "--rm",
			"--platform", platform,
			"-v", fmt.Sprintf("%s:/src", s.cfg.RepoRoot),
			"-w", "/src",
			"-e", "CGO_ENABLED=1",
			"-e", "GOCACHE=/tmp/go-build",
		}
		if outMod, modErr := exec.CommandContext(ctx, "go", "env", "GOMODCACHE").Output(); modErr == nil {
			if modCache := strings.TrimSpace(string(outMod)); modCache != "" {
				args = append(args,
					"-v", fmt.Sprintf("%s:/go/pkg/mod:ro", modCache),
					"-e", "GOMODCACHE=/go/pkg/mod",
					"-e", "GOPROXY=off",
				)
			}
		}
		args = append(args,
			image,
			"go", "build", "-buildvcs=false", "-trimpath", "-o", ".build/bin/rg-runtime-linux-arm64", "./cmd/runtime",
		)
		buildCmd := s.containerCmd(ctx, args...)
		buildCmd.Dir = s.cfg.RepoRoot
		out, buildErr := buildCmd.CombinedOutput()
		if len(out) > 0 {
			for line := range strings.SplitSeq(strings.TrimSpace(string(out)), "\n") {
				s.appendLog("build", line)
			}
		}
		if buildErr != nil {
			return fmt.Errorf("linux/arm64 build failed: %w", buildErr)
		}
	}
	if err := DeployToVirtualSD(s.cfg.RepoRoot, s.sdRoot, s.cfg.AppName, s.cfg.GamePath); err != nil {
		return err
	}
	s.appendLog("sd", fmt.Sprintf("Synced %s to virtual /mnt/mmc/MUOS/application/%s", s.cfg.AppName, s.cfg.AppName))
	return nil
}

func (s *Supervisor) elmFlagArgs() []string {
	var args []string
	if s.cfg.Seed > 0 {
		args = append(args, fmt.Sprintf("--seed=%d", s.cfg.Seed))
	}
	if s.cfg.FlagsJSON != "" {
		args = append(args, "--flags-json="+s.cfg.FlagsJSON)
	}
	return args
}

func deriveAppName(repoRoot, gamePath string) string {
	if gamePath != "" {
		manifestPath := filepath.Join(filepath.Dir(gamePath), "manifest.json")
		if raw, err := os.ReadFile(manifestPath); err == nil {
			var m struct {
				Title string `json:"title"`
			}
			if json.Unmarshal(raw, &m) == nil {
				title := sanitizeAppName(m.Title)
				if title != "" {
					return title
				}
			}
		}
	}
	defaultPath := resolveGamePath(repoRoot, "")
	if gamePath == "" || filepath.Clean(gamePath) == filepath.Clean(defaultPath) {
		return "Mount Diablo"
	}
	parent := strings.ToLower(filepath.Base(filepath.Dir(gamePath)))
	switch parent {
	case "", ".", "/", "dist", "build", "out", "target", "public", "game", "games":
		return "Elm Game"
	default:
		if clean := sanitizeAppName(filepath.Base(filepath.Dir(gamePath))); clean != "" {
			return clean
		}
		return "Elm Game"
	}
}

func sanitizeAppName(s string) string {
	s = strings.TrimSpace(s)
	s = strings.ReplaceAll(s, "/", "-")
	s = strings.ReplaceAll(s, "\\", "-")
	s = strings.ReplaceAll(s, "..", "")
	return strings.TrimSpace(s)
}

func (s *Supervisor) failSession(sess *guestSession, err error) {
	s.appendLog("error", err.Error())
	s.mu.Lock()
	if s.activeGuest == sess {
		s.activeGuest = nil
		s.power = PowerOff
		s.lastErr = err.Error()
	}
	s.mu.Unlock()
	s.broadcastStatus()
}

func (s *Supervisor) stopActiveGuest() {
	s.mu.Lock()
	sess := s.activeGuest
	s.activeGuest = nil
	s.mu.Unlock()
	if sess == nil {
		return
	}

	// Politely request quit before killing process/container.
	sess.sendInput(simproto.InputPacket{Buttons: simproto.BtnQuit})
	time.Sleep(40 * time.Millisecond)

	sess.connMu.Lock()
	if sess.conn != nil {
		_ = sess.conn.Close()
	}
	sess.connMu.Unlock()

	sess.cancel()
	if sess.containerName != "" {
		_ = s.containerCmd(context.Background(), "rm", "-f", sess.containerName).Run()
	}
	select {
	case <-sess.done:
	case <-time.After(2 * time.Second):
	}
}

func (s *Supervisor) acceptGuestLoop() {
	for {
		conn, err := s.guestLn.Accept()
		if err != nil {
			select {
			case <-s.stopCh:
				return
			default:
				continue
			}
		}
		if tc, ok := conn.(*net.TCPConn); ok {
			_ = tc.SetNoDelay(true)
		}
		go s.handleGuestConn(conn)
	}
}

func (s *Supervisor) handleGuestConn(conn net.Conn) {
	defer func() { _ = conn.Close() }()

	s.mu.Lock()
	sess := s.activeGuest
	hw := s.hardware
	lastIn := s.lastInput
	s.mu.Unlock()

	if sess == nil {
		return
	}
	sess.connMu.Lock()
	sess.conn = conn
	sess.connMu.Unlock()

	// Push current hardware + input state immediately.
	lastIn = s.applyHardwareToInput(lastIn, hw)
	sess.sendInput(lastIn)

	reader := bufio.NewReaderSize(conn, 512*1024)
	lastStatusPush := time.Now()

	for {
		mt, payload, err := simproto.ReadMessage(reader)
		if err != nil {
			return
		}
		switch mt {
		case simproto.MsgHello:
			hello, err := simproto.DecodeHello(payload)
			if err != nil {
				continue
			}
			s.mu.Lock()
			s.guestHello = hello
			holdRemaining := time.Until(s.bootHoldTill)
			s.mu.Unlock()
			s.appendLog("guest", fmt.Sprintf("Connected: %s (%s/%s pid=%d %dx%d @ %dHz)",
				hello.AppName, hello.GOOS, hello.GOARCH, hello.PID, hello.Width, hello.Height, hello.SampleRate))
			if holdRemaining > 0 {
				time.Sleep(holdRemaining)
			}
			s.mu.Lock()
			if s.activeGuest == sess && s.power == PowerBooting {
				s.power = PowerRunning
			}
			s.mu.Unlock()
			s.broadcastStatus()

		case simproto.MsgFrame:
			f, err := simproto.DecodeFrame(payload)
			if err != nil {
				continue
			}
			s.mu.Lock()
			sleeping := s.power == PowerSleeping
			booting := s.power == PowerBooting
			if booting && time.Now().After(s.bootHoldTill) {
				s.power = PowerRunning
				booting = false
			}
			s.frameNum = f.FrameNum
			s.frameTimeUs = f.FrameTimeUs
			s.fps = float64(f.FPSx10) / 10.0
			s.lastW = int(f.Width)
			s.lastH = int(f.Height)
			if len(s.lastRGBA) != len(f.RGBA) {
				s.lastRGBA = make([]byte, len(f.RGBA))
			}
			copy(s.lastRGBA, f.RGBA)
			s.mu.Unlock()

			if !sleeping && !booting {
				wsMsg := make([]byte, 1+len(payload))
				wsMsg[0] = wsFrameVideo
				copy(wsMsg[1:], payload)
				s.broadcastVideo(wsMsg)
			}

			if time.Since(lastStatusPush) >= 250*time.Millisecond {
				lastStatusPush = time.Now()
				s.broadcastStatus()
			}

		case simproto.MsgAudio:
			s.mu.Lock()
			muted := s.hardware.Muted || s.power != PowerRunning
			s.mu.Unlock()
			if !muted {
				wsMsg := make([]byte, 1+len(payload))
				wsMsg[0] = wsFrameAudio
				copy(wsMsg[1:], payload)
				s.broadcastAudio(wsMsg)
			}
		}
	}
}

func (s *Supervisor) streamLines(source string, r io.Reader) {
	sc := bufio.NewScanner(r)
	sc.Buffer(make([]byte, 0, 64*1024), 512*1024)
	for sc.Scan() {
		s.appendLog(source, sc.Text())
	}
}

func (s *Supervisor) appendLog(source, text string) {
	entry := LogEntry{
		Time:   time.Now().Format("15:04:05.000"),
		Source: source,
		Text:   text,
	}
	s.mu.Lock()
	s.logs = append(s.logs, entry)
	if len(s.logs) > maxLogHistory {
		s.logs = s.logs[len(s.logs)-maxLogHistory:]
	}
	s.mu.Unlock()

	b, err := json.Marshal(map[string]any{
		"type":  "log",
		"entry": entry,
	})
	if err == nil {
		s.broadcastText(b)
	}
}

// Status returns a thread-safe snapshot of the simulator state.
func (s *Supervisor) Status() Status {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, bootErr := os.Stat(s.bootlogoPath)
	backendsCopy := make([]BackendStatus, len(s.backends))
	copy(backendsCopy, s.backends)
	return Status{
		Backend:           s.backend,
		Power:             s.power,
		AppName:           s.cfg.AppName,
		Mode:              s.cfg.Mode,
		GamePath:          s.cfg.GamePath,
		GuestGOOS:         s.guestHello.GOOS,
		GuestGOARCH:       s.guestHello.GOARCH,
		GuestPID:          s.guestHello.PID,
		Width:             s.guestHello.Width,
		Height:            s.guestHello.Height,
		SampleRate:        s.guestHello.SampleRate,
		FPS:               s.fps,
		FrameNum:          s.frameNum,
		FrameTimeUs:       s.frameTimeUs,
		BootlogoAvailable: bootErr == nil,
		SDLShimAvailable:  s.sdlShimAvailable(),
		Hardware:          s.hardware,
		Backends:          backendsCopy,
		Error:             s.lastErr,
	}
}

func (s *Supervisor) broadcastStatus() {
	b, err := json.Marshal(map[string]any{
		"type":   "status",
		"status": s.Status(),
	})
	if err == nil {
		s.broadcastText(b)
	}
}

func (s *Supervisor) broadcastText(b []byte) {
	s.clientsMu.RLock()
	defer s.clientsMu.RUnlock()
	for c := range s.clients {
		c.sendText(b)
	}
}

func (s *Supervisor) broadcastVideo(b []byte) {
	s.clientsMu.RLock()
	defer s.clientsMu.RUnlock()
	for c := range s.clients {
		c.sendVideo(b)
	}
}

func (s *Supervisor) broadcastAudio(b []byte) {
	s.clientsMu.RLock()
	defer s.clientsMu.RUnlock()
	for c := range s.clients {
		c.sendAudio(b)
	}
}

func (s *Supervisor) refreshBackends() {
	runtimeOK := s.containerRuntimeReady()
	builderOK := runtimeOK && s.containerImageExists(s.cfg.BuilderImage)
	muosOK := runtimeOK && s.containerImageExists(s.cfg.MuOSImage)

	linuxDetail := "1 GB RAM / 4-core Debian Bookworm ARM64 container"
	if s.sdlShimAvailable() {
		linuxDetail += " + LD_PRELOAD libSDL2 shim"
	}
	if !runtimeOK {
		linuxDetail = s.containerUnavailableDetail()
	} else if !builderOK {
		linuxDetail = "Run 'just build-builder-arm64'"
	}

	muosDetail := "Real extracted MustardOS 2606.0 rootfs + user_init.sh + mux_launch.sh"
	if s.sdlShimAvailable() {
		muosDetail += " + LD_PRELOAD libSDL2 shim"
	}
	if !runtimeOK {
		muosDetail = s.containerUnavailableDetail()
	} else if !muosOK {
		muosDetail = "Run 'just sim-build-muos' to extract rootfs"
	}

	list := []BackendStatus{
		{
			ID:        BackendNative,
			Label:     fmt.Sprintf("Native Go (%s/%s)", runtime.GOOS, runtime.GOARCH),
			Available: true,
			Detail:    "Sub-second rebuilds, native speed, zero container overhead",
		},
		{
			ID:        BackendLinuxARM64,
			Label:     fmt.Sprintf("Linux ARM64 (%s)", s.containerRuntimeLabel()),
			Available: builderOK,
			Detail:    linuxDetail,
		},
		{
			ID:        BackendMuOSRootfs,
			Label:     fmt.Sprintf("muOS 2606.0 Rootfs (%s)", s.containerRuntimeLabel()),
			Available: muosOK,
			Detail:    muosDetail,
		},
	}

	s.mu.Lock()
	s.backends = list
	s.mu.Unlock()
}

// defaultContainerCLI mirrors the justfile: native rootless Podman on Linux,
// Colima (containerd + nerdctl) everywhere else. RG_SIM_CONTAINER overrides.
func defaultContainerCLI() string {
	if v := strings.TrimSpace(os.Getenv("RG_SIM_CONTAINER")); v != "" {
		return v
	}
	if runtime.GOOS == "linux" {
		return "podman"
	}
	return "colima"
}

func (s *Supervisor) usePodman() bool { return s.cfg.ContainerCLI == "podman" }

// containerRuntimeLabel is the human-readable runtime name shown in the UI.
func (s *Supervisor) containerRuntimeLabel() string {
	if s.usePodman() {
		return "Podman"
	}
	return "Colima"
}

// containerHostAddr is the hostname guests use to reach the host's guest listener.
func (s *Supervisor) containerHostAddr() string {
	if s.usePodman() {
		return "host.containers.internal"
	}
	return "host.lima.internal"
}

func (s *Supervisor) containerCmd(ctx context.Context, args ...string) *exec.Cmd {
	if s.usePodman() {
		return exec.CommandContext(ctx, "podman", args...)
	}
	full := make([]string, 0, len(args)+4)
	full = append(full, "--profile", s.cfg.ColimaProfile, "nerdctl", "--")
	full = append(full, args...)
	return exec.CommandContext(ctx, "colima", full...)
}

func (s *Supervisor) containerRuntimeReady() bool {
	bin := "colima"
	if s.usePodman() {
		bin = "podman"
	}
	if _, err := exec.LookPath(bin); err != nil {
		return false
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	// nerdctl exposes .ID; podman info has no such field, so probe .Host.Arch instead.
	probe := "{{.ID}}"
	if s.usePodman() {
		probe = "{{.Host.Arch}}"
	}
	return s.containerCmd(ctx, "info", "--format", probe).Run() == nil
}

func (s *Supervisor) containerUnavailableDetail() string {
	if s.usePodman() {
		return "Install podman (and qemu-user-static-binfmt for arm64 emulation)"
	}
	return "Run 'just vm-up' to start Colima"
}

func (s *Supervisor) containerImageExists(tag string) bool {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return s.containerCmd(ctx, "image", "inspect", tag).Run() == nil
}

func (s *Supervisor) applyHardwareToInput(pkt simproto.InputPacket, hw simproto.HardwareState) simproto.InputPacket {
	var flags uint8
	if hw.HDMIConnected {
		flags |= simproto.HWHdmiConnected
	}
	if hw.Charging {
		flags |= simproto.HWCharging
	}
	if hw.Muted {
		flags |= simproto.HWMuted
	}
	if hw.Sleep {
		flags |= simproto.HWSleep
	}
	pkt.HWFlags = flags
	pkt.BatteryPct = hw.BatteryPct
	pkt.Brightness = hw.Brightness
	pkt.VolumePct = hw.VolumePct
	return pkt
}

func (s *Supervisor) handleWS(w http.ResponseWriter, r *http.Request) {
	conn, err := simws.Upgrade(w, r)
	if err != nil {
		return
	}
	client := newWSClient(conn)

	s.clientsMu.Lock()
	s.clients[client] = struct{}{}
	s.clientsMu.Unlock()

	defer func() {
		s.clientsMu.Lock()
		delete(s.clients, client)
		s.clientsMu.Unlock()
		client.close()
	}()

	go client.writeLoop()

	// Send initial status + log history snapshot.
	if b, err := json.Marshal(map[string]any{"type": "status", "status": s.Status()}); err == nil {
		client.sendText(b)
	}
	s.mu.Lock()
	logsCopy := make([]LogEntry, len(s.logs))
	copy(logsCopy, s.logs)
	s.mu.Unlock()
	if b, err := json.Marshal(map[string]any{"type": "logs_snapshot", "entries": logsCopy}); err == nil {
		client.sendText(b)
	}

	for {
		op, payload, err := conn.ReadMessage()
		if err != nil {
			return
		}
		if op == simws.OpBinary && len(payload) > 1 && payload[0] == wsFrameInput {
			pkt, err := simproto.DecodeInput(payload[1:])
			if err != nil {
				continue
			}
			s.mu.Lock()
			pkt = s.applyHardwareToInput(pkt, s.hardware)
			s.lastInput = pkt
			sess := s.activeGuest
			s.mu.Unlock()
			if sess != nil {
				sess.sendInput(pkt)
			}
		}
	}
}

func (s *Supervisor) handleStatus(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, s.Status())
}

func (s *Supervisor) handleSD(w http.ResponseWriter, _ *http.Request) {
	entries, err := ListVirtualSD(s.sdRoot)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	writeJSON(w, map[string]any{
		"root":    s.sdRoot,
		"entries": entries,
	})
}

func (s *Supervisor) handleBootlogo(w http.ResponseWriter, r *http.Request) {
	if _, err := os.Stat(s.bootlogoPath); err != nil {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", "image/bmp")
	http.ServeFile(w, r, s.bootlogoPath)
}

func (s *Supervisor) handleScreenshotPNG(w http.ResponseWriter, _ *http.Request) {
	s.mu.Lock()
	wPx, hPx := s.lastW, s.lastH
	rgba := make([]byte, len(s.lastRGBA))
	copy(rgba, s.lastRGBA)
	s.mu.Unlock()

	if len(rgba) == 0 {
		http.Error(w, "no frame rendered yet", http.StatusServiceUnavailable)
		return
	}
	pngBytes, err := EncodeRGBAPNG(wPx, hPx, rgba)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "image/png")
	w.Header().Set("Content-Disposition", `attachment; filename="rg35xx-pro-screenshot.png"`)
	_, _ = w.Write(pngBytes)
}

func (s *Supervisor) handleHardware(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	var hw simproto.HardwareState
	if err := json.NewDecoder(r.Body).Decode(&hw); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	if hw.BatteryPct > 100 {
		hw.BatteryPct = 100
	}
	if hw.VolumePct > 100 {
		hw.VolumePct = 100
	}

	s.mu.Lock()
	hw.Sleep = s.power == PowerSleeping
	s.hardware = hw
	pkt := s.applyHardwareToInput(s.lastInput, hw)
	s.lastInput = pkt
	sess := s.activeGuest
	s.mu.Unlock()

	_ = WriteVirtualSysfs(s.sysfsRoot, hw)
	if sess != nil {
		sess.sendInput(pkt)
	}
	s.broadcastStatus()
	writeJSON(w, s.Status())
}

func (s *Supervisor) handleAction(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	var req struct {
		Action  string    `json:"action"`
		Backend BackendID `json:"backend,omitempty"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	switch req.Action {
	case "cold-boot":
		if err := s.Boot(req.Backend, true); err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
	case "restart":
		if err := s.Boot(req.Backend, false); err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
	case "switch-backend":
		if req.Backend == "" {
			http.Error(w, "missing backend", http.StatusBadRequest)
			return
		}
		if err := s.Boot(req.Backend, true); err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
	case "sleep":
		s.mu.Lock()
		switch s.power {
		case PowerRunning:
			s.power = PowerSleeping
			s.hardware.Sleep = true
		case PowerSleeping:
			s.power = PowerRunning
			s.hardware.Sleep = false
		}
		hw := s.hardware
		pkt := s.applyHardwareToInput(s.lastInput, hw)
		s.lastInput = pkt
		sess := s.activeGuest
		s.mu.Unlock()
		_ = WriteVirtualSysfs(s.sysfsRoot, hw)
		if sess != nil {
			sess.sendInput(pkt)
		}
		s.broadcastStatus()
	case "power-off":
		s.stopActiveGuest()
		s.mu.Lock()
		s.power = PowerOff
		s.hardware.Sleep = false
		s.lastErr = ""
		s.mu.Unlock()
		s.broadcastStatus()
	case "deploy-sd":
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
		defer cancel()
		if err := s.ensureARM64BinaryAndSD(ctx); err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
	case "screenshot":
		s.mu.Lock()
		wPx, hPx := s.lastW, s.lastH
		rgba := make([]byte, len(s.lastRGBA))
		copy(rgba, s.lastRGBA)
		s.mu.Unlock()
		if len(rgba) == 0 {
			http.Error(w, "no frame rendered yet", http.StatusServiceUnavailable)
			return
		}
		outPath, _, err := SaveScreenshot(s.screenshotsDir, wPx, hPx, rgba)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		rel, _ := filepath.Rel(s.cfg.RepoRoot, outPath)
		s.appendLog("sim", fmt.Sprintf("Saved screenshot: %s", rel))
		if b, err := json.Marshal(map[string]any{"type": "screenshot_saved", "path": rel}); err == nil {
			s.broadcastText(b)
		}
		writeJSON(w, map[string]any{"path": rel})
		return
	case "rumble":
		if b, err := json.Marshal(map[string]any{"type": "rumble", "duration_ms": 220}); err == nil {
			s.broadcastText(b)
		}
	case "clear-logs":
		s.mu.Lock()
		s.logs = nil
		s.mu.Unlock()
		if b, err := json.Marshal(map[string]any{"type": "logs_snapshot", "entries": []LogEntry{}}); err == nil {
			s.broadcastText(b)
		}
	default:
		http.Error(w, fmt.Sprintf("unknown action %q", req.Action), http.StatusBadRequest)
		return
	}

	writeJSON(w, s.Status())
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(v)
}
