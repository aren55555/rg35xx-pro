//go:build !linux

package parentconn

type platformAP struct{}

func startPlatformAP(_, _, _ string, _ func(clientIP string)) (*platformAP, bool, error) {
	// Non-Linux hosts (macOS local simulator) run the Parent Portal directly on a local LAN port.
	return nil, false, nil
}

func startPlatformHomeWiFi(_, _ string) (*platformAP, string, error) {
	return nil, "", nil
}

func (a *platformAP) Close() {}

func applySystemClock(_ int64) error {
	// Never mutate developer macOS system clock; Session tracks the synced offset in memory.
	return nil
}
