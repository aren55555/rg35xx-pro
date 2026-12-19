package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"runtime"
	"syscall"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/sim"
	"github.com/aren55555/rg35xx-pro/internal/simui"
)

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "rgsim error: %v\n", err)
		os.Exit(1)
	}
}

func run() error {
	addr := flag.String("addr", "127.0.0.1:3555", "HTTP listen address for the simulator UI")
	backend := flag.String("backend", string(sim.BackendNative), "initial guest backend (native, linux-arm64, muos-rootfs)")
	mode := flag.String("mode", "", "runtime mode: elm | smoke (defaults to elm when --game or Mount Diablo exists)")
	gamePath := flag.String("game", "", "path to compiled Elm JS bundle (defaults to .build/games/mount-diablo/elm.js)")
	seed := flag.Int("seed", 0, "optional positive integer seed flag passed to Elm init")
	flagsJSON := flag.String("flags-json", "", "optional JSON object of extra Elm init flags (merged with {debug, titleBoss})")
	appName := flag.String("app", "", "application name on virtual SD (defaults to manifest title, Mount Diablo, Elm Game, or Hello Pixels)")
	customCmd := flag.String("cmd", "", "optional custom command to launch inside linux-arm64 or muos-rootfs via libSDL2 shim")
	noSDLShim := flag.Bool("no-sdl-shim", false, "disable LD_PRELOAD libSDL2 shim and fall back to RG_SIM_ADDR")
	noOpen := flag.Bool("no-open", false, "do not automatically open the browser")
	noBoot := flag.Bool("no-boot", false, "start powered off instead of auto cold-booting")
	flag.Parse()

	staticFS, err := simui.FS()
	if err != nil {
		return fmt.Errorf("load embedded simulator UI: %w", err)
	}

	sup, err := sim.NewSupervisor(sim.Config{
		AppName:        *appName,
		Mode:           *mode,
		GamePath:       *gamePath,
		Seed:           *seed,
		FlagsJSON:      *flagsJSON,
		CustomCmd:      *customCmd,
		DisableSDLShim: *noSDLShim,
		InitialBackend: sim.BackendID(*backend),
		StaticFS:       staticFS,
	})
	if err != nil {
		return err
	}
	defer sup.Close()

	if err := sup.StartGuestListener(); err != nil {
		return err
	}

	ln, err := net.Listen("tcp", *addr)
	if err != nil {
		return fmt.Errorf("listen %s: %w", *addr, err)
	}
	url := fmt.Sprintf("http://%s", ln.Addr().String())

	srv := &http.Server{
		Handler:           sup.Handler(),
		ReadHeaderTimeout: 5 * time.Second,
	}

	errCh := make(chan error, 1)
	go func() {
		if err := srv.Serve(ln); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	fmt.Printf("RG35XX Pro Simulator ready at %s (backend=%s)\n", url, *backend)
	fmt.Println("Press Ctrl+C to stop.")

	if !*noBoot {
		if err := sup.Boot(sim.BackendID(*backend), true); err != nil {
			fmt.Fprintf(os.Stderr, "initial boot warning: %v\n", err)
		}
	}

	if !*noOpen {
		openBrowser(url)
	}

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, os.Interrupt, syscall.SIGTERM)

	select {
	case <-sigCh:
		fmt.Println("\nShutting down RG35XX Pro Simulator...")
	case err := <-errCh:
		if err != nil {
			return err
		}
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	_ = srv.Shutdown(ctx)
	return nil
}

func openBrowser(url string) {
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "darwin":
		cmd = exec.Command("open", url)
	case "linux":
		cmd = exec.Command("xdg-open", url)
	case "windows":
		cmd = exec.Command("rundll32", "url.dll,FileProtocolHandler", url)
	default:
		return
	}
	_ = cmd.Start()
}
