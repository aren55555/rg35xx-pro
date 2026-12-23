//go:build linux

package parentconn

import (
	"context"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

const (
	apIface      = "wlan0"
	apCtrlDir    = "/tmp/gaymboiii-wpa-ctrl"
	apWpaConf    = "/tmp/gaymboiii-ap.conf" //nolint:gosec // ephemeral runtime wpa_supplicant config path, not a credential
	apWpaLog     = "/tmp/gaymboiii-ap.log"  //nolint:gosec // ephemeral runtime wpa_supplicant log path, not a credential
	apDhcpConf   = "/tmp/gaymboiii-udhcpd.conf"
	apDhcpLeases = "/tmp/gaymboiii-udhcpd.leases"
	rtl8821Mod   = "/lib/modules/4.9.170/kernel/drivers/net/wireless/rtl8821cs/8821cs.ko"
)

type platformAP struct {
	dhcpCmd   *exec.Cmd
	stopCh    chan struct{}
	closeOnce sync.Once
	wg        sync.WaitGroup
}

func hasHardwareWiFi() bool {
	if os.Geteuid() != 0 {
		return false
	}
	if _, err := os.Stat(rtl8821Mod); err == nil {
		return true
	}
	if _, err := os.Stat("/sys/class/net/" + apIface); err == nil {
		return true
	}
	return false
}

func startPlatformAP(ssid, password, gatewayIP string, onStation func(clientIP string)) (*platformAP, bool, error) {
	if !hasHardwareWiFi() {
		// Running inside Colima container / Linux desktop without RG35XX Pro Wi-Fi hardware.
		return nil, false, nil
	}

	// Clean up any stale prior run first.
	cleanupStaleAP()

	// Wake SDIO, unblock Wi-Fi rfkill, and load 8821cs driver.
	if matches, err := filepath.Glob("/sys/bus/sdio/devices/*/power/control"); err == nil {
		for _, p := range matches {
			_ = os.WriteFile(p, []byte("on\n"), 0o644)
		}
	}
	_ = runShellCmd(3*time.Second, "rfkill", "unblock", "wifi")
	if err := runShellCmd(6*time.Second, "modprobe", "8821cs"); err != nil {
		// Retry with explicit insmod fallback if depmod/alias differs.
		if insErr := runShellCmd(6*time.Second, "insmod", rtl8821Mod); insErr != nil {
			return nil, true, fmt.Errorf("load 8821cs: %w", err)
		}
	}

	if !waitForFile("/sys/class/net/"+apIface, 5*time.Second) {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("wlan0 did not appear after modprobe")
	}

	_ = runShellCmd(3*time.Second, "ip", "addr", "flush", "dev", apIface)
	if err := runShellCmd(3*time.Second, "ip", "link", "set", apIface, "up"); err != nil {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("ip link up: %w", err)
	}
	if err := runShellCmd(3*time.Second, "ip", "addr", "add", gatewayIP+"/24", "dev", apIface); err != nil {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("ip addr add: %w", err)
	}

	// Configure wpa_supplicant in native nl80211 AP mode (WPA2-PSK CCMP, Ch 6 / 2437 MHz).
	wpaCfg := fmt.Sprintf(`ctrl_interface=%s
ap_scan=2
network={
    ssid=%q
    mode=2
    frequency=2437
    key_mgmt=WPA-PSK
    proto=RSN
    pairwise=CCMP
    group=CCMP
    psk=%q
}
`, apCtrlDir, ssid, password)
	if err := os.WriteFile(apWpaConf, []byte(wpaCfg), 0o600); err != nil {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("write wpa conf: %w", err)
	}

	if err := runShellCmd(5*time.Second, "wpa_supplicant", "-B", "-i", apIface, "-D", "nl80211", "-c", apWpaConf, "-f", apWpaLog); err != nil {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("start wpa_supplicant AP: %w", err)
	}

	if !waitForAPReady(6 * time.Second) {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("AP did not reach AP-ENABLED")
	}

	// Start BusyBox udhcpd to assign 10.42.0.20..50 with gateway + DNS = 10.42.0.1.
	_ = os.WriteFile(apDhcpLeases, nil, 0o644)
	dhcpCfg := fmt.Sprintf(`start 10.42.0.20
end 10.42.0.50
interface %s
lease_file %s
opt subnet 255.255.255.0
opt router %s
opt dns %s
opt lease 3600
`, apIface, apDhcpLeases, gatewayIP, gatewayIP)
	if err := os.WriteFile(apDhcpConf, []byte(dhcpCfg), 0o644); err != nil {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("write udhcpd conf: %w", err)
	}

	dhcpCmd := exec.Command("udhcpd", "-f", apDhcpConf)
	if err := dhcpCmd.Start(); err != nil {
		cleanupStaleAP()
		return nil, true, fmt.Errorf("start udhcpd: %w", err)
	}

	ap := &platformAP{
		dhcpCmd: dhcpCmd,
		stopCh:  make(chan struct{}),
	}

	// Poll Wi-Fi station association every 1s so the handheld reacts the instant a phone joins.
	if onStation != nil {
		ap.wg.Go(func() {
			ticker := time.NewTicker(1 * time.Second)
			defer ticker.Stop()
			announced := false
			for {
				select {
				case <-ap.stopCh:
					return
				case <-ticker.C:
					if announced {
						continue
					}
					if hasAssociatedStation() {
						announced = true
						onStation("10.42.0.x")
					}
				}
			}
		})
	}

	return ap, true, nil
}

// startPlatformHomeWiFi joins a saved home Wi-Fi network in station mode so the parent
// can access the Parent Portal on the LAN while the handheld reaches remote cartridge catalogs.
func startPlatformHomeWiFi(ssid, psk string) (*platformAP, string, error) {
	if !hasHardwareWiFi() {
		return nil, "", nil
	}
	cleanupStaleAP()

	if matches, err := filepath.Glob("/sys/bus/sdio/devices/*/power/control"); err == nil {
		for _, p := range matches {
			_ = os.WriteFile(p, []byte("on\n"), 0o644)
		}
	}
	_ = runShellCmd(3*time.Second, "rfkill", "unblock", "wifi")
	if err := runShellCmd(6*time.Second, "modprobe", "8821cs"); err != nil {
		if insErr := runShellCmd(6*time.Second, "insmod", rtl8821Mod); insErr != nil {
			return nil, "", fmt.Errorf("load 8821cs: %w", insErr)
		}
	}
	if !waitForFile("/sys/class/net/"+apIface, 5*time.Second) {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("wlan0 did not appear")
	}
	_ = runShellCmd(3*time.Second, "ip", "addr", "flush", "dev", apIface)
	if err := runShellCmd(3*time.Second, "ip", "link", "set", apIface, "up"); err != nil {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("ip link up: %w", err)
	}

	var wpaCfg string
	if psk == "" {
		wpaCfg = fmt.Sprintf("ctrl_interface=%s\nnetwork={\n    ssid=%q\n    key_mgmt=NONE\n}\n", apCtrlDir, ssid)
	} else {
		wpaCfg = fmt.Sprintf("ctrl_interface=%s\nnetwork={\n    ssid=%q\n    psk=%q\n}\n", apCtrlDir, ssid, psk)
	}
	if err := os.WriteFile(apWpaConf, []byte(wpaCfg), 0o600); err != nil {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("write station wpa conf: %w", err)
	}
	if err := runShellCmd(5*time.Second, "wpa_supplicant", "-B", "-i", apIface, "-D", "nl80211", "-c", apWpaConf, "-f", apWpaLog); err != nil {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("start wpa_supplicant station: %w", err)
	}
	if !waitForStationCompleted(10 * time.Second) {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("did not associate to %q", ssid)
	}

	// Obtain IPv4 + gateway + DNS via BusyBox udhcpc.
	if err := runShellCmd(12*time.Second, "udhcpc", "-i", apIface, "-n", "-q", "-t", "6", "-T", "2", "-s", "/usr/share/udhcpc/default.script"); err != nil {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("dhcp lease failed on %q: %w", ssid, err)
	}
	lanIP := ifaceIPv4(apIface)
	if lanIP == "" {
		cleanupStaleAP()
		return nil, "", fmt.Errorf("no IPv4 address assigned on %s", apIface)
	}

	return &platformAP{stopCh: make(chan struct{})}, lanIP, nil
}

func waitForStationCompleted(timeout time.Duration) bool {
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
		out, err := exec.CommandContext(ctx, "wpa_cli", "-p", apCtrlDir, "-i", apIface, "status").Output()
		cancel()
		if err == nil && strings.Contains(string(out), "wpa_state=COMPLETED") {
			return true
		}
		time.Sleep(250 * time.Millisecond)
	}
	return false
}

func ifaceIPv4(name string) string {
	iface, err := net.InterfaceByName(name)
	if err != nil {
		return ""
	}
	addrs, err := iface.Addrs()
	if err != nil {
		return ""
	}
	for _, a := range addrs {
		if ipNet, ok := a.(*net.IPNet); ok && ipNet.IP != nil {
			if ip4 := ipNet.IP.To4(); ip4 != nil && !ip4.IsLoopback() {
				return ip4.String()
			}
		}
	}
	return ""
}

func (a *platformAP) Close() {
	if a == nil {
		return
	}
	a.closeOnce.Do(func() {
		close(a.stopCh)
		if a.dhcpCmd != nil && a.dhcpCmd.Process != nil {
			_ = a.dhcpCmd.Process.Kill()
			_ = a.dhcpCmd.Wait()
		}
		cleanupStaleAP()
		a.wg.Wait()
	})
}

func cleanupStaleAP() {
	_ = runShellCmd(2*time.Second, "wpa_cli", "-p", apCtrlDir, "-i", apIface, "terminate")
	_ = runShellCmd(2*time.Second, "pkill", "-f", apWpaConf)
	_ = runShellCmd(2*time.Second, "pkill", "-f", apDhcpConf)
	_ = runShellCmd(2*time.Second, "pkill", "-f", "udhcpc.*"+apIface)
	time.Sleep(250 * time.Millisecond)
	_ = runShellCmd(2*time.Second, "ip", "addr", "flush", "dev", apIface)
	_ = runShellCmd(2*time.Second, "ip", "link", "set", apIface, "down")
	_ = runShellCmd(3*time.Second, "rmmod", "8821cs")
	_ = runShellCmd(2*time.Second, "rfkill", "block", "wifi")
	_ = os.RemoveAll(apCtrlDir)
	_ = os.Remove(apWpaConf)
	_ = os.Remove(apWpaLog)
	_ = os.Remove(apDhcpConf)
	_ = os.Remove(apDhcpLeases)
}

func waitForFile(path string, timeout time.Duration) bool {
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if _, err := os.Stat(path); err == nil {
			return true
		}
		time.Sleep(150 * time.Millisecond)
	}
	return false
}

func waitForAPReady(timeout time.Duration) bool {
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
		out, err := exec.CommandContext(ctx, "wpa_cli", "-p", apCtrlDir, "-i", apIface, "status").Output()
		cancel()
		if err == nil && strings.Contains(string(out), "mode=AP") && strings.Contains(string(out), "wpa_state=COMPLETED") {
			return true
		}
		time.Sleep(200 * time.Millisecond)
	}
	return false
}

func hasAssociatedStation() bool {
	ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
	defer cancel()
	out, err := exec.CommandContext(ctx, "iw", "dev", apIface, "station", "dump").Output()
	return err == nil && strings.Contains(string(out), "Station ")
}

func runShellCmd(timeout time.Duration, name string, args ...string) error {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	return exec.CommandContext(ctx, name, args...).Run()
}

func applySystemClock(unixSec int64) error {
	if os.Geteuid() != 0 {
		return nil
	}
	// BusyBox date supports `date -u -s @<epoch>`.
	if err := runShellCmd(3*time.Second, "date", "-u", "-s", fmt.Sprintf("@%d", unixSec)); err != nil {
		return err
	}
	// Persist to battery-backed RTC if available (best-effort).
	_ = runShellCmd(3*time.Second, "hwclock", "-w")
	return nil
}
