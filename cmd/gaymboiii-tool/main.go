package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/aren55555/rg35xx-pro/internal/builder"
	"github.com/aren55555/rg35xx-pro/internal/config"
	"github.com/aren55555/rg35xx-pro/internal/disk"
	"github.com/aren55555/rg35xx-pro/internal/overlay"
)

type deps struct {
	runner     disk.Runner
	httpClient *http.Client
	writer     disk.ImageWriter
}

func main() {
	os.Exit(runMain())
}

func runMain() int {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	return run(ctx, os.Args[1:], deps{runner: disk.ExecRunner{}}, os.Stdout, os.Stderr)
}

func run(ctx context.Context, args []string, d deps, stdout, stderr io.Writer) int {
	if len(args) == 0 || isHelpFlag(args[0]) {
		printRootUsage(stdout)
		if len(args) == 0 {
			return 2
		}
		return 0
	}

	var err error
	switch args[0] {
	case "config":
		err = runConfigCmd(args[1:], stdout, stderr)
	case "cartridge":
		err = runCartridgeCmd(args[1:], stdout, stderr)
	case "games":
		err = runGamesCmd(ctx, args[1:], stdout, stderr)
	case "overlay":
		err = runOverlayCmd(args[1:], stdout, stderr)
	case "sd":
		err = runSDCmd(ctx, args[1:], d, stdout, stderr)
	default:
		printRootUsage(stderr)
		err = fmt.Errorf("unknown command %q", args[0])
	}

	if err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return 0
		}
		_, _ = fmt.Fprintf(stderr, "error: %v\n", err)
		return 1
	}
	return 0
}

func runConfigCmd(args []string, stdout, stderr io.Writer) error {
	if len(args) == 0 || isHelpFlag(args[0]) {
		_, _ = fmt.Fprintln(stdout, "Usage: gaymboiii-tool config validate [--config-dir config]")
		if len(args) == 0 {
			return errors.New("missing config subcommand (expected: validate)")
		}
		return nil
	}

	switch args[0] {
	case "validate":
		fs := flag.NewFlagSet("config validate", flag.ContinueOnError)
		fs.SetOutput(stderr)
		configDir := fs.String("config-dir", "config", "path to configuration directory")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		if fs.NArg() != 0 {
			return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
		}
		dev, games, err := config.LoadAll(*configDir)
		if err != nil {
			return err
		}
		catPath := filepath.Join(*configDir, "catalog.toml")
		if _, statErr := os.Stat(catPath); statErr == nil {
			catCfg, catErr := config.LoadCatalog(catPath)
			if catErr != nil {
				return catErr
			}
			printConfigSummary(stdout, dev, games)
			_, _ = fmt.Fprintf(stdout, "  Catalog: %s (feed: %s)\n", catCfg.Catalog.Domain, catCfg.Catalog.FeedURL())
			return nil
		}
		printConfigSummary(stdout, dev, games)
		return nil
	default:
		return fmt.Errorf("unknown config subcommand %q (expected: validate)", args[0])
	}
}

func runGamesCmd(ctx context.Context, args []string, stdout, stderr io.Writer) error {
	if len(args) == 0 || isHelpFlag(args[0]) {
		_, _ = fmt.Fprintln(stdout, "Usage: gaymboiii-tool games build [--config-dir config] [--repos-dir .build/repos] [--out-dir .build/games] [--offline]")
		if len(args) == 0 {
			return errors.New("missing games subcommand (expected: build)")
		}
		return nil
	}

	switch args[0] {
	case "build":
		fs := flag.NewFlagSet("games build", flag.ContinueOnError)
		fs.SetOutput(stderr)
		configDir := fs.String("config-dir", "config", "path to configuration directory")
		reposDir := fs.String("repos-dir", ".build/repos", "directory for cached game git repos")
		outDir := fs.String("out-dir", ".build/games", "directory for built game bundles")
		offline := fs.Bool("offline", false, "skip git fetch/clone and build from local cached repos")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		if fs.NArg() != 0 {
			return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
		}
		gamesCfg, err := config.LoadGames(*configDir + "/games.toml")
		if err != nil {
			return err
		}
		b := &builder.Builder{Out: stdout}
		_, err = b.BuildAll(ctx, gamesCfg, builder.Options{
			ReposDir: *reposDir,
			OutDir:   *outDir,
			Offline:  *offline,
		})
		return err
	default:
		return fmt.Errorf("unknown games subcommand %q (expected: build)", args[0])
	}
}

func runOverlayCmd(args []string, stdout, stderr io.Writer) error {
	if len(args) == 0 || isHelpFlag(args[0]) {
		_, _ = fmt.Fprintln(stdout, "Usage: gaymboiii-tool overlay build [--config-dir config] [--out-dir .build/overlay] [--app \"Mount Diablo\"] [--title \"GaymBoiii\"] [--subtitle \"BOOTING...\"] [--direct-boot=true] [--dev-adb=false]")
		if len(args) == 0 {
			return errors.New("missing overlay subcommand (expected: build)")
		}
		return nil
	}

	switch args[0] {
	case "build":
		fs := flag.NewFlagSet("overlay build", flag.ContinueOnError)
		fs.SetOutput(stderr)
		configDir := fs.String("config-dir", "config", "path to configuration directory")
		outDir := fs.String("out-dir", ".build/overlay", "directory to emit Stage 5 overlay bundle")
		appName := fs.String("app", "", "target app title (defaults to first enabled game)")
		splashTitle := fs.String("title", "GaymBoiii", "bootlogo.bmp title text")
		subtitle := fs.String("subtitle", "BOOTING...", "bootlogo.bmp subtitle text")
		directBoot := fs.Bool("direct-boot", true, "enable direct boot into the target game on power-on")
		devADB := fs.Bool("dev-adb", false, "enable muOS USB ADB gadget mode (dev cards only; keep false on gift cards)")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		if fs.NArg() != 0 {
			return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
		}
		dev, games, err := config.LoadAll(*configDir)
		if err != nil {
			return err
		}
		art, err := overlay.Generate(dev, games, overlay.Options{
			OutDir:      *outDir,
			AppName:     *appName,
			SplashTitle: *splashTitle,
			SplashSub:   *subtitle,
			DirectBoot:  *directBoot,
			EnableADB:   *devADB,
		})
		if err != nil {
			return err
		}
		_, _ = fmt.Fprintf(stdout, "Stage 5 overlay generated in %s\n", art.OutDir)
		_, _ = fmt.Fprintf(stdout, "  bootlogo.bmp: %d bytes (sha256=%s...)\n", art.BootLogoBytes, art.BootLogoSHA256[:12])
		_, _ = fmt.Fprintf(stdout, "  wifi=%t bluetooth=%t direct_boot=%t dev_adb=%t\n", dev.Network.WifiEnabled, dev.Network.BluetoothEnabled, *directBoot, *devADB)
		return nil
	default:
		return fmt.Errorf("unknown overlay subcommand %q (expected: build)", args[0])
	}
}

func runSDCmd(ctx context.Context, args []string, d deps, stdout, stderr io.Writer) error {
	if len(args) == 0 || isHelpFlag(args[0]) {
		_, _ = fmt.Fprintln(stdout, "Usage:")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool sd detect [--config-dir config] [--all] [--json]")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool sd flash  [--config-dir config] [--disk diskN] [--confirm diskN] [--dry-run] [--image path] [--sha256 hex] [--cache-dir .build/cache]")
		if len(args) == 0 {
			return errors.New("missing sd subcommand (expected: detect, flash)")
		}
		return nil
	}

	switch args[0] {
	case "detect":
		return runSDDetect(ctx, args[1:], d, stdout, stderr)
	case "flash":
		return runSDFlash(ctx, args[1:], d, stdout, stderr)
	default:
		return fmt.Errorf("unknown sd subcommand %q (expected: detect, flash)", args[0])
	}
}

func runSDDetect(ctx context.Context, args []string, d deps, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("sd detect", flag.ContinueOnError)
	fs.SetOutput(stderr)
	configDir := fs.String("config-dir", "config", "path to configuration directory")
	showAll := fs.Bool("all", false, "also display rejected disks and refusal reasons")
	asJSON := fs.Bool("json", false, "output JSON")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() != 0 {
		return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
	}

	dev, err := config.LoadDevice(*configDir + "/device.toml")
	if err != nil {
		return err
	}

	runner := d.runner
	if runner == nil {
		runner = disk.ExecRunner{}
	}

	assessments, err := disk.Detect(ctx, runner, disk.PolicyFromConfig(dev.Safety))
	if err != nil {
		return err
	}

	if *asJSON {
		enc := json.NewEncoder(stdout)
		enc.SetIndent("", "  ")
		return enc.Encode(assessments)
	}

	printDetectionReport(stdout, assessments, *showAll)
	return nil
}

func runSDFlash(ctx context.Context, args []string, d deps, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("sd flash", flag.ContinueOnError)
	fs.SetOutput(stderr)
	configDir := fs.String("config-dir", "config", "path to configuration directory")
	targetDisk := fs.String("disk", "", "whole target disk ID (e.g. disk4); optional if exactly one eligible card is attached")
	confirmDisk := fs.String("confirm", "", "explicit confirmation matching target disk ID (e.g. --confirm=disk4); omitted runs dry-run")
	dryRun := fs.Bool("dry-run", false, "explicitly force dry-run mode (default when --confirm is omitted)")
	imagePath := fs.String("image", "", "path to local .img or .img.gz file (overrides os.image_url)")
	sha256Hex := fs.String("sha256", "", "expected SHA-256 hex checksum (defaults to os.image_sha256)")
	cacheDir := fs.String("cache-dir", ".build/cache", "directory for downloaded OS images")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() != 0 {
		return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
	}
	if *dryRun && *confirmDisk != "" {
		return errors.New("cannot combine --dry-run and --confirm")
	}

	dev, err := config.LoadDevice(*configDir + "/device.toml")
	if err != nil {
		return err
	}

	expectedSHA := dev.OS.ImageSHA256
	if strings.TrimSpace(*sha256Hex) != "" {
		expectedSHA = *sha256Hex
	}

	flasher := &disk.Flasher{
		Runner:     d.runner,
		HTTPClient: d.httpClient,
		Writer:     d.writer,
		Out:        stdout,
	}

	_, err = flasher.Flash(ctx, disk.FlashOptions{
		TargetDisk:     *targetDisk,
		ConfirmDisk:    *confirmDisk,
		ImageFilename:  dev.OS.ImageFilename,
		ImageURL:       dev.OS.ImageURL,
		ImagePath:      *imagePath,
		ExpectedSHA256: expectedSHA,
		CacheDir:       *cacheDir,
		Policy:         disk.PolicyFromConfig(dev.Safety),
	})
	return err
}

func printConfigSummary(out io.Writer, dev config.DeviceConfig, games config.GamesConfig) {
	osPin := "unpinned (set image_url + image_sha256 in Stage 1)"
	if dev.OS.IsPinned() {
		osPin = fmt.Sprintf("pinned (%s, sha256=%s...)", dev.OS.ImageURL, dev.OS.ImageSHA256[:12])
	}
	enabled := games.EnabledGames()
	names := make([]string, len(enabled))
	for i, g := range enabled {
		names[i] = fmt.Sprintf("%s (%s)", g.ID, g.Runtime)
	}

	_, _ = fmt.Fprintf(out, "Config valid.\n")
	_, _ = fmt.Fprintf(out, "  Device:  %s (%s, %dx%d)\n", dev.Device.Name, dev.Device.Arch, dev.Device.ScreenWidth, dev.Device.ScreenHeight)
	_, _ = fmt.Fprintf(out, "  OS:      %s — %s\n", dev.OS.Name, osPin)
	_, _ = fmt.Fprintf(out, "  Network: wifi=%t bluetooth=%t\n", dev.Network.WifiEnabled, dev.Network.BluetoothEnabled)
	_, _ = fmt.Fprintf(out, "  Safety:  max_disk_size_gb=%d require_removable=%t require_external=%t\n",
		dev.Safety.MaxDiskSizeGB, dev.Safety.RequireRemovable, dev.Safety.RequireExternal)
	_, _ = fmt.Fprintf(out, "  Games:   %d enabled / %d total [%s]\n", len(enabled), len(games.Games), strings.Join(names, ", "))
}

func printDetectionReport(out io.Writer, assessments []disk.Assessment, showAll bool) {
	var eligible, rejected []disk.Assessment
	for _, a := range assessments {
		if a.Eligible {
			eligible = append(eligible, a)
		} else {
			rejected = append(rejected, a)
		}
	}

	_, _ = fmt.Fprintf(out, "Eligible removable microSD targets (%d):\n", len(eligible))
	if len(eligible) == 0 {
		_, _ = fmt.Fprintln(out, "  (none) — insert a spare Kingston 64GB microSD card and re-run")
	}
	for _, a := range eligible {
		_, _ = fmt.Fprintf(out, "  [ELIGIBLE] %s (%s)  %s  bus=%s  media=%q\n",
			a.DeviceID, a.RawDeviceNode, disk.FormatBytes(a.SizeBytes), a.BusProtocol, a.MediaName)
		if len(a.Partitions) > 0 {
			parts := make([]string, 0, len(a.Partitions))
			for _, p := range a.Partitions {
				label := p.VolumeName
				if label == "" {
					label = "(unnamed)"
				}
				parts = append(parts, fmt.Sprintf("%s:%s", p.DeviceIdentifier, label))
			}
			_, _ = fmt.Fprintf(out, "             partitions: %s\n", strings.Join(parts, ", "))
		}
	}

	if showAll {
		_, _ = fmt.Fprintf(out, "\nRejected disks (%d):\n", len(rejected))
		for _, a := range rejected {
			tag := "REJECTED"
			if a.IsStockOEM {
				tag = "STOCK OEM"
			}
			_, _ = fmt.Fprintf(out, "  [%s] %s  %s  media=%q\n",
				tag, a.DeviceID, disk.FormatBytes(a.SizeBytes), a.MediaName)
			for _, r := range a.Reasons {
				_, _ = fmt.Fprintf(out, "             - %s\n", r)
			}
		}
	} else if len(rejected) > 0 {
		_, _ = fmt.Fprintf(out, "\n(%d non-eligible disks hidden; pass --all to inspect refusal reasons)\n", len(rejected))
	}
}

func printRootUsage(out io.Writer) {
	_, _ = fmt.Fprintln(out, "gaymboiii-tool — safe configuration, SD detection, and flashing CLI for rg35xx-pro")
	_, _ = fmt.Fprintln(out, "")
	_, _ = fmt.Fprintln(out, "Usage:")
	_, _ = fmt.Fprintln(out, "  gaymboiii-tool config validate [--config-dir config]")
	_, _ = fmt.Fprintln(out, "  gaymboiii-tool games build     [--config-dir config] [--repos-dir .build/repos] [--out-dir .build/games] [--offline]")
	_, _ = fmt.Fprintln(out, "  gaymboiii-tool cartridge       <keygen|pack|inspect|verify|install|catalog> ...")
	_, _ = fmt.Fprintln(out, "  gaymboiii-tool overlay build   [--config-dir config] [--out-dir .build/overlay]")
	_, _ = fmt.Fprintln(out, "  gaymboiii-tool sd detect       [--config-dir config] [--all] [--json]")
	_, _ = fmt.Fprintln(out, "  gaymboiii-tool sd flash        [--config-dir config] [--disk diskN] [--confirm diskN] [--dry-run] [--image path] [--sha256 hex]")
}

func isHelpFlag(s string) bool {
	return s == "-h" || s == "--help" || s == "help"
}
