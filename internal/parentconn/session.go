// Package parentconn implements the ephemeral SoftAP / Home Wi-Fi Parent Connect portal and Connect RPC service.
package parentconn

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"math/big"
	"net"
	"net/http"
	"sync"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

// State represents the lifecycle stage of a Parent Connect session.
type State uint8

// Parent Connect session lifecycle states.
const (
	StateStopped State = iota
	StateStarting
	StateWaitingPhone
	StatePhoneJoined
	StatePortalActive
	StateError
)

func (st State) String() string {
	switch st {
	case StateStarting:
		return "STARTING"
	case StateWaitingPhone:
		return "WAITING"
	case StatePhoneJoined:
		return "JOINED"
	case StatePortalActive:
		return "PORTAL"
	case StateError:
		return "ERROR"
	default:
		return "STOPPED"
	}
}

// Hooks connects the Parent Connect web portal to live runtime controls.
type Hooks struct {
	Settings            *settings.Store
	Cartridges          *cartridge.Store
	BuildSHA            string
	Battery             func() (pct int, charging bool)
	Theme               func() string
	SetTheme            func(id string)
	OnSettingsApplied   func(ds *settingspb.DeviceSettings)
	OnCartridgesChanged func()
	OnPing              func()
	OnClockSync         func(unixSec int64, tz string) error
	OnSessionUpdate     func(remaining time.Duration)
	OnDisconnect        func()
}

// Snapshot is an immutable view of the active session safe to render at 60 FPS.
type Snapshot struct {
	State            State
	IsLocalDev       bool
	IsHomeWiFi       bool
	HomeSSID         string
	SSID             string
	Password         string
	WiFiPayload      string
	PortalURL        string
	ClientIP         string
	LastEvent        string
	ErrorMsg         string
	ClockSynced      bool
	ConsoleTime      string
	Timezone         string
	SessionRemaining time.Duration
	IdleRemaining    time.Duration
}

const (
	defaultGatewayIP = "10.42.0.1"
	idleTimeout      = 5 * time.Minute
)

// Session manages an ephemeral SoftAP (or local dev HTTP) parent connection.
type Session struct {
	hooks Hooks

	ssid      string
	password  string
	token     string
	gatewayIP string

	mu                 sync.RWMutex
	state              State
	isLocalDev         bool
	isHomeWiFi         bool
	homeSSID           string
	portalURL          string
	clientIP           string
	lastEvent          string
	errorMsg           string
	clockSynced        bool
	clockOffsetSec     int64
	tzOffsetMin        int
	timezone           string
	sessionEnd         time.Time
	lastActivity       time.Time
	unlockTokens       map[string]struct{}
	failedPassAttempts uint32
	lockoutUntil       time.Time

	httpSrv  *http.Server
	httpLn   net.Listener
	dnsSrv   *wildcardDNS
	apState  *platformAP
	stopCh   chan struct{}
	stopOnce sync.Once
	wg       sync.WaitGroup
}

// NewSession allocates a fresh session with cryptographically random ephemeral credentials.
func NewSession(hooks Hooks) *Session {
	if hooks.Settings == nil {
		hooks.Settings = settings.Open("")
	}
	ssid := "GAYMBOIII-" + randomHexUpper(2)
	pass := fmt.Sprintf("%04d-%04d", randomInt(10000), randomInt(10000))
	token := randomHexLower(4)
	s := &Session{
		hooks:        hooks,
		ssid:         ssid,
		password:     pass,
		token:        token,
		gatewayIP:    defaultGatewayIP,
		state:        StateStopped,
		lastActivity: time.Now(),
		unlockTokens: make(map[string]struct{}),
		stopCh:       make(chan struct{}),
	}
	// Seed clock/session display from persisted protobuf settings if present.
	snap := hooks.Settings.Snapshot()
	if snap.Clock != nil && snap.Clock.LastSyncedUnixSec > 0 {
		s.timezone = snap.Clock.Timezone
		s.tzOffsetMin = int(snap.Clock.TzOffsetMinutes)
	}
	if snap.PlayTime != nil && snap.PlayTime.ActiveSession != nil && snap.PlayTime.ActiveSession.ExpiresUnixSec > 0 {
		exp := time.Unix(snap.PlayTime.ActiveSession.ExpiresUnixSec, 0)
		if exp.After(time.Now()) {
			s.sessionEnd = exp
		}
	}
	return s
}

// Start brings up the ephemeral SoftAP (on RG35XX Pro Linux hardware) or a local
// LAN HTTP portal (on macOS / simulator containers without Wi-Fi hardware) asynchronously.
func (s *Session) Start() {
	s.mu.Lock()
	if s.state != StateStopped {
		s.mu.Unlock()
		return
	}
	s.state = StateStarting
	s.errorMsg = ""
	s.lastEvent = "STARTING AP..."
	s.lastActivity = time.Now()
	s.mu.Unlock()

	s.wg.Go(func() {
		s.runLifecycle()
	})
}

// StartLocalForTest starts only the pure-Go HTTP server (on an ephemeral loopback port)
// without touching system Wi-Fi or privileged ports. Used by unit tests.
func (s *Session) StartLocalForTest() (string, error) {
	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return "", err
	}
	srv := &http.Server{
		Handler:           s.newHTTPHandler(),
		ReadHeaderTimeout: 5 * time.Second,
	}
	baseURL := "http://" + ln.Addr().String()
	s.mu.Lock()
	s.httpLn = ln
	s.httpSrv = srv
	s.isLocalDev = true
	s.portalURL = baseURL + "/p/" + s.token
	s.state = StateWaitingPhone
	s.lastEvent = "READY"
	s.lastActivity = time.Now()
	s.mu.Unlock()

	s.wg.Go(func() {
		_ = srv.Serve(ln)
	})
	return baseURL, nil
}

// Token returns the session's ephemeral URL token.
func (s *Session) Token() string {
	return s.token
}

// Stop tears down HTTP, DNS, SoftAP, and unloads the Wi-Fi kernel module cleanly.
// Safe to call multiple times from any goroutine.
func (s *Session) Stop() {
	s.stopOnce.Do(func() {
		close(s.stopCh)

		s.mu.Lock()
		srv := s.httpSrv
		dns := s.dnsSrv
		ap := s.apState
		s.httpSrv = nil
		s.dnsSrv = nil
		s.apState = nil
		s.state = StateStopped
		s.mu.Unlock()

		if srv != nil {
			ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
			_ = srv.Shutdown(ctx)
			cancel()
		}
		if dns != nil {
			dns.Close()
		}
		if ap != nil {
			ap.Close()
		}
		s.wg.Wait()
	})
}

// Snapshot returns a thread-safe snapshot for rendering the handheld UI.
func (s *Session) Snapshot() Snapshot {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var rem time.Duration
	if !s.sessionEnd.IsZero() {
		if d := time.Until(s.sessionEnd); d > 0 {
			rem = d
		}
	}
	return Snapshot{
		State:            s.state,
		IsLocalDev:       s.isLocalDev,
		IsHomeWiFi:       s.isHomeWiFi,
		HomeSSID:         s.homeSSID,
		SSID:             s.ssid,
		Password:         s.password,
		WiFiPayload:      fmt.Sprintf("WIFI:T:WPA;S:%s;P:%s;;", s.ssid, s.password),
		PortalURL:        s.portalURL,
		ClientIP:         s.clientIP,
		LastEvent:        s.lastEvent,
		ErrorMsg:         s.errorMsg,
		ClockSynced:      s.clockSynced,
		ConsoleTime:      s.formattedConsoleTimeLocked(),
		Timezone:         s.timezone,
		SessionRemaining: rem,
		IdleRemaining:    s.idleRemainingLocked(),
	}
}

func (s *Session) idleRemaining() time.Duration {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.idleRemainingLocked()
}

func (s *Session) idleRemainingLocked() time.Duration {
	d := idleTimeout - time.Since(s.lastActivity)
	if d < 0 {
		return 0
	}
	return d
}

func (s *Session) passcodeConfigured() bool {
	ds := s.hooks.Settings.Snapshot()
	return ds.ParentSecurity != nil && ds.ParentSecurity.PinEnabled && ds.ParentSecurity.PinHash != ""
}

func (s *Session) isUnlockedToken(tok string) bool {
	if !s.passcodeConfigured() {
		return true
	}
	if tok == "" {
		return false
	}
	s.mu.RLock()
	defer s.mu.RUnlock()
	_, ok := s.unlockTokens[tok]
	return ok
}

func (s *Session) issueUnlockToken() string {
	tok := randomHexLower(16)
	s.mu.Lock()
	if s.unlockTokens == nil {
		s.unlockTokens = make(map[string]struct{})
	}
	s.unlockTokens[tok] = struct{}{}
	s.mu.Unlock()
	return tok
}

func (s *Session) invalidateUnlockTokens() {
	s.mu.Lock()
	s.unlockTokens = make(map[string]struct{})
	s.mu.Unlock()
}

func (s *Session) lockoutStatus() (remaining time.Duration, failed uint32) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	failed = s.failedPassAttempts
	if !s.lockoutUntil.IsZero() {
		if d := time.Until(s.lockoutUntil); d > 0 {
			remaining = d
		}
	}
	return remaining, failed
}

func (s *Session) recordPasscodeFailure() (lockout time.Duration, failed uint32) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.failedPassAttempts++
	failed = s.failedPassAttempts
	switch {
	case failed >= 8:
		lockout = 300 * time.Second
	case failed == 7:
		lockout = 120 * time.Second
	case failed == 6:
		lockout = 60 * time.Second
	case failed == 5:
		lockout = 30 * time.Second
	}
	if lockout > 0 {
		s.lockoutUntil = time.Now().Add(lockout)
	}
	return lockout, failed
}

func (s *Session) resetPasscodeFailures() {
	s.mu.Lock()
	s.failedPassAttempts = 0
	s.lockoutUntil = time.Time{}
	s.mu.Unlock()
}

func (s *Session) formattedConsoleTime() string {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.formattedConsoleTimeLocked()
}

func (s *Session) formattedConsoleTimeLocked() string {
	t := time.Now()
	if s.clockSynced {
		// Apply browser timezone offset (minutes behind UTC) for consistent display even
		// when Linux /etc/localtime is UTC/AEST.
		t = t.Add(time.Duration(s.clockOffsetSec) * time.Second).UTC().Add(-time.Duration(s.tzOffsetMin) * time.Minute)
		return t.Format("15:04:05")
	}
	return t.Format("15:04:05")
}

func (s *Session) noteClientContact(clientIP string, portalOpened bool, event string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.state == StateStopped || s.state == StateError {
		return
	}
	if clientIP != "" {
		s.clientIP = clientIP
	}
	s.lastActivity = time.Now()
	if portalOpened {
		s.state = StatePortalActive
	} else if s.state == StateWaitingPhone {
		s.state = StatePhoneJoined
	}
	if event != "" {
		s.lastEvent = event
	} else if !portalOpened && s.lastEvent == "" {
		s.lastEvent = "PHONE JOINED WIFI"
	}
}

func (s *Session) runLifecycle() {
	if s.isStopped() {
		return
	}

	var (
		ap            *platformAP
		useHardwareAP bool
		isHomeWiFi    bool
		homeSSID      string
		listenHTTP    string
		portalHost    string
		isLocalDev    bool
		err           error
	)

	// When Parent OTA mode is enabled with saved home Wi-Fi credentials, join home Wi-Fi first
	// so the parent can browse remote catalogs while staying connected on the LAN.
	// Falls back automatically to the ephemeral SoftAP if home Wi-Fi is unreachable.
	ds := s.hooks.Settings.Snapshot()
	if ds.Network != nil &&
		ds.Network.Mode == settingspb.NetworkMode_NETWORK_MODE_PARENT_OTA &&
		ds.Network.HomeWifi != nil &&
		ds.Network.HomeWifi.Ssid != "" {
		s.mu.Lock()
		s.lastEvent = "JOINING HOME WIFI..."
		s.mu.Unlock()
		if staAP, lanIP, staErr := startPlatformHomeWiFi(ds.Network.HomeWifi.Ssid, ds.Network.HomeWifi.Psk); staErr == nil && staAP != nil && lanIP != "" {
			ap = staAP
			isHomeWiFi = true
			homeSSID = ds.Network.HomeWifi.Ssid
			listenHTTP = lanIP + ":80"
			portalHost = lanIP
		}
	}

	if !isHomeWiFi {
		ap, useHardwareAP, err = startPlatformAP(s.ssid, s.password, s.gatewayIP, func(clientIP string) {
			s.noteClientContact(clientIP, false, "PHONE JOINED WIFI")
		})
		if err != nil {
			s.setError(err.Error())
			return
		}
	}
	if s.isStopped() {
		if ap != nil {
			ap.Close()
		}
		return
	}

	if !isHomeWiFi {
		if useHardwareAP {
			listenHTTP = s.gatewayIP + ":80"
			portalHost = s.gatewayIP

			dns, dnsErr := startWildcardDNS(s.gatewayIP+":53", net.ParseIP(s.gatewayIP), func(clientIP, _ string) {
				s.noteClientContact(clientIP, false, "PHONE JOINED WIFI")
			})
			if dnsErr != nil {
				if ap != nil {
					ap.Close()
				}
				s.setError("DNS: " + dnsErr.Error())
				return
			}
			s.mu.Lock()
			s.dnsSrv = dns
			s.mu.Unlock()
		} else {
			isLocalDev = true
			listenHTTP = "0.0.0.0:0"
			portalHost = detectLocalLANIP()
		}
	}

	ln, err := net.Listen("tcp4", listenHTTP)
	if err != nil {
		if ap != nil {
			ap.Close()
		}
		s.setError("HTTP: " + err.Error())
		return
	}

	port := 80
	if tcpAddr, ok := ln.Addr().(*net.TCPAddr); ok {
		port = tcpAddr.Port
	}
	portalURL := fmt.Sprintf("http://%s/p/%s", portalHost, s.token)
	if port != 80 {
		portalURL = fmt.Sprintf("http://%s:%d/p/%s", portalHost, port, s.token)
	}

	srv := &http.Server{
		Handler:           s.newHTTPHandler(),
		ReadHeaderTimeout: 5 * time.Second,
	}

	s.mu.Lock()
	s.apState = ap
	s.httpLn = ln
	s.httpSrv = srv
	s.isLocalDev = isLocalDev
	s.isHomeWiFi = isHomeWiFi
	s.homeSSID = homeSSID
	s.portalURL = portalURL
	s.state = StateWaitingPhone
	s.lastEvent = ""
	s.lastActivity = time.Now()
	s.mu.Unlock()

	go func() {
		_ = srv.Serve(ln)
	}()

	// Watch for idle timeout or stop signal.
	ticker := time.NewTicker(5 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-s.stopCh:
			return
		case <-ticker.C:
			if s.idleRemaining() <= 0 {
				go func() {
					s.Stop()
					if s.hooks.OnDisconnect != nil {
						s.hooks.OnDisconnect()
					}
				}()
				return
			}
		}
	}
}

func (s *Session) isStopped() bool {
	select {
	case <-s.stopCh:
		return true
	default:
		return false
	}
}

func (s *Session) setError(msg string) {
	s.mu.Lock()
	s.state = StateError
	s.errorMsg = msg
	s.mu.Unlock()
}

func detectLocalLANIP() string {
	conn, err := net.Dial("udp4", "1.1.1.1:80")
	if err == nil {
		defer func() { _ = conn.Close() }()
		if addr, ok := conn.LocalAddr().(*net.UDPAddr); ok && addr.IP != nil && !addr.IP.IsLoopback() {
			return addr.IP.String()
		}
	}
	ifaces, err := net.Interfaces()
	if err == nil {
		for _, iface := range ifaces {
			if iface.Flags&net.FlagUp == 0 || iface.Flags&net.FlagLoopback != 0 {
				continue
			}
			addrs, _ := iface.Addrs()
			for _, a := range addrs {
				if ipNet, ok := a.(*net.IPNet); ok && ipNet.IP != nil {
					if ip4 := ipNet.IP.To4(); ip4 != nil && !ip4.IsLoopback() {
						return ip4.String()
					}
				}
			}
		}
	}
	return "127.0.0.1"
}

func randomHexUpper(nBytes int) string {
	b := make([]byte, nBytes)
	_, _ = rand.Read(b)
	return fmt.Sprintf("%X", b)
}

func randomHexLower(nBytes int) string {
	b := make([]byte, nBytes)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func randomInt(limit int64) int64 {
	n, err := rand.Int(rand.Reader, big.NewInt(limit))
	if err != nil {
		return 4242
	}
	return n.Int64()
}
