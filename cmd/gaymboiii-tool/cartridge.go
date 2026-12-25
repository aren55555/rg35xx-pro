package main

import (
	"crypto/ed25519"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/aren55555/rg35xx-pro/internal/builder"
	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/config"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
)

func runCartridgeCmd(args []string, stdout, stderr io.Writer) error {
	if len(args) == 0 || isHelpFlag(args[0]) {
		_, _ = fmt.Fprintln(stdout, "Usage:")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge keygen  [--out ~/.config/gaymboiii/publisher.ed25519] [--force]")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge pack    [--config-dir config] [--games-dir .build/games] [--out-dir .build/cartridges] [--key path] [--id slug]")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge inspect <file.gbcart.tar.gz>")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge verify  [--pubkey hex] <file.gbcart.tar.gz>")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge install [--data-dir .build/gaymboiii] [--pubkey hex] <file.gbcart.tar.gz>...")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge catalog [--dir .build/cartridges] [--base-url https://...] [--key path] [--out-dir .build/catalog]")
		_, _ = fmt.Fprintln(stdout, "  gaymboiii-tool cartridge serve   [--dir .build/cartridges] [--addr :8090] [--key path]")
		if len(args) == 0 {
			return errors.New("missing cartridge subcommand (expected: keygen, pack, inspect, verify, install, catalog, serve)")
		}
		return nil
	}

	switch args[0] {
	case "keygen":
		return runCartridgeKeygen(args[1:], stdout, stderr)
	case "pack":
		return runCartridgePack(args[1:], stdout, stderr)
	case "inspect":
		return runCartridgeInspect(args[1:], stdout, stderr)
	case "verify":
		return runCartridgeVerify(args[1:], stdout, stderr)
	case "install":
		return runCartridgeInstall(args[1:], stdout, stderr)
	case "catalog":
		return runCartridgeCatalog(args[1:], stdout, stderr)
	case "serve":
		return runCartridgeServe(args[1:], stdout, stderr)
	default:
		return fmt.Errorf("unknown cartridge subcommand %q", args[0])
	}
}

func runCartridgeKeygen(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge keygen", flag.ContinueOnError)
	fs.SetOutput(stderr)
	outPath := fs.String("out", cartridge.DefaultSigningKeyPath(), "path to write Ed25519 private signing key (0600)")
	force := fs.Bool("force", false, "overwrite existing key file if present")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if !*force {
		if _, err := os.Stat(*outPath); err == nil {
			return fmt.Errorf("signing key already exists at %s (pass --force to overwrite)", *outPath)
		}
	}
	pub, priv, err := cartridge.GenerateKeypair()
	if err != nil {
		return err
	}
	if err := cartridge.SavePrivateKey(*outPath, priv); err != nil {
		return err
	}
	_, _ = fmt.Fprintf(stdout, "Generated Ed25519 publisher keypair:\n")
	_, _ = fmt.Fprintf(stdout, "  Private key (keep secret): %s\n", *outPath)
	_, _ = fmt.Fprintf(stdout, "  Public key hex:            %s\n", cartridge.PublicKeyHex(pub))
	return nil
}

func runCartridgePack(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge pack", flag.ContinueOnError)
	fs.SetOutput(stderr)
	configDir := fs.String("config-dir", "config", "path to configuration directory")
	gamesDir := fs.String("games-dir", ".build/games", "directory containing built game bundles")
	reposDir := fs.String("repos-dir", ".build/repos", "directory containing cached external game repos")
	outDir := fs.String("out-dir", ".build/cartridges", "output directory for signed .gbcart.tar.gz archives")
	keyPath := fs.String("key", cartridge.DefaultSigningKeyPath(), "path to Ed25519 publisher private key")
	publisherID := fs.String("publisher-id", cartridge.BuiltinPublisherID, "publisher ID embedded in cartridge.pb")
	onlyID := fs.String("id", "", "optional single game ID to pack")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() != 0 {
		return fmt.Errorf("unexpected arguments: %s", strings.Join(fs.Args(), " "))
	}

	priv, err := cartridge.LoadPrivateKey(*keyPath)
	if err != nil {
		return fmt.Errorf("load signing key %s (run 'gaymboiii-tool cartridge keygen' first): %w", *keyPath, err)
	}
	gamesCfg, err := config.LoadGames(filepath.Join(*configDir, "games.toml"))
	if err != nil {
		return err
	}
	_, err = builder.PackCartridges(gamesCfg, builder.PackOptions{
		ConfigDir:   *configDir,
		GamesDir:    *gamesDir,
		ReposDir:    *reposDir,
		OutDir:      *outDir,
		OnlyID:      *onlyID,
		PublisherID: *publisherID,
		PrivateKey:  priv,
		Out:         stdout,
	})
	return err
}

func runCartridgeInspect(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge inspect", flag.ContinueOnError)
	fs.SetOutput(stderr)
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() != 1 {
		return errors.New("usage: gaymboiii-tool cartridge inspect <file.gbcart.tar.gz>")
	}
	arcPath := fs.Arg(0)
	manifest, manifestRaw, sigRaw, err := cartridge.InspectArchive(arcPath)
	if err != nil {
		return err
	}
	_, _ = fmt.Fprintf(stdout, "Cartridge: %s (%s)\n", manifest.Title, manifest.Id)
	_, _ = fmt.Fprintf(stdout, "  Version:    %s (code=%d, format=%d, min_os_api=%d)\n", manifest.Version, manifest.VersionCode, manifest.FormatVersion, manifest.MinOsApi)
	_, _ = fmt.Fprintf(stdout, "  Runtime:    %s (entrypoint=%s, cover=%s)\n", cartridge.RuntimeString(manifest.Runtime), manifest.Entrypoint, manifest.CoverPath)
	_, _ = fmt.Fprintf(stdout, "  Category:   %s  ESRB: %s  SortWeight: %d\n", cartridge.CategoryString(manifest.Category), cartridge.ESRBRatingString(manifest.EsrbRating), manifest.SortWeight)
	if len(manifest.ContentDescriptors) > 0 {
		_, _ = fmt.Fprintf(stdout, "  Content:    %s\n", strings.Join(manifest.ContentDescriptors, ", "))
	}
	if manifest.Summary != "" {
		_, _ = fmt.Fprintf(stdout, "  Summary:    %s\n", manifest.Summary)
	}
	_, _ = fmt.Fprintf(stdout, "  Publisher:  %s (%s)\n", manifest.PublisherId, manifest.PublisherPubkeyHex)
	if pub, err := cartridge.ParsePublicKeyHex(manifest.PublisherPubkeyHex); err == nil && len(sigRaw) == ed25519.SignatureSize {
		_, _ = fmt.Fprintf(stdout, "  Self-Sig:   valid=%t\n", cartridge.VerifyManifest(manifestRaw, sigRaw, pub))
	}
	_, _ = fmt.Fprintf(stdout, "  Files (%d):\n", len(manifest.Files))
	for _, f := range manifest.Files {
		execTag := ""
		if f.Executable {
			execTag = " [exec]"
		}
		_, _ = fmt.Fprintf(stdout, "    - %-28s %8d B  sha256=%s...%s\n", f.Path, f.SizeBytes, f.Sha256[:12], execTag)
	}
	return nil
}

func runCartridgeVerify(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge verify", flag.ContinueOnError)
	fs.SetOutput(stderr)
	pubkeyHex := fs.String("pubkey", "", "expected Ed25519 public key hex (defaults to built-in official key)")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() != 1 {
		return errors.New("usage: gaymboiii-tool cartridge verify [--pubkey hex] <file.gbcart.tar.gz>")
	}
	kr := cliKeyring(*pubkeyHex)
	tmp, err := os.MkdirTemp("", "gaymboiii-tool-verify-*")
	if err != nil {
		return err
	}
	defer func() { _ = os.RemoveAll(tmp) }()

	f, err := os.Open(fs.Arg(0))
	if err != nil {
		return err
	}
	defer func() { _ = f.Close() }()

	manifest, pub, err := cartridge.ExtractAndVerify(f, tmp, kr, cartridge.VerifyOptions{})
	if err != nil {
		return err
	}
	_, _ = fmt.Fprintf(stdout, "VERIFIED %s v%s (%d files) signed by %s (%s...)\n",
		manifest.Id, manifest.Version, len(manifest.Files), pub.Name, pub.Ed25519PubkeyHex[:12])
	return nil
}

func runCartridgeInstall(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge install", flag.ContinueOnError)
	fs.SetOutput(stderr)
	dataDir := fs.String("data-dir", ".build/gaymboiii", "GAYMBOIII data directory containing cartridges/ and saves/")
	pubkeyHex := fs.String("pubkey", "", "optional trusted Ed25519 public key hex (in addition to built-in key)")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() == 0 {
		return errors.New("usage: gaymboiii-tool cartridge install [--data-dir path] [--pubkey hex] <file.gbcart.tar.gz> [more files]")
	}
	kr := cliKeyring(*pubkeyHex)
	store := cartridge.OpenStore(*dataDir)
	for _, arcPath := range fs.Args() {
		inst, pub, err := store.InstallArchiveFile(arcPath, kr, cartridge.VerifyOptions{})
		if err != nil {
			return fmt.Errorf("install %s: %w", arcPath, err)
		}
		_, _ = fmt.Fprintf(stdout, "Installed %s v%s -> %s (verified by %s)\n",
			inst.Manifest.Id, inst.Manifest.Version, inst.Dir, pub.Name)
	}
	return nil
}

func runCartridgeCatalog(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge catalog", flag.ContinueOnError)
	fs.SetOutput(stderr)
	dir := fs.String("dir", ".build/cartridges", "directory containing signed .gbcart.tar.gz archives")
	baseURL := fs.String("base-url", "", "base HTTPS download URL for .gbcart.tar.gz release assets")
	coverBaseURL := fs.String("cover-base-url", "", "optional base HTTPS URL for covers/<id>.png")
	siteURL := fs.String("site-url", config.DefaultCatalog().SiteURL(), "optional public page URL for RSS <channel><link> (defaults to config/catalog.toml)")
	keyPath := fs.String("key", cartridge.DefaultSigningKeyPath(), "path to Ed25519 publisher private key")
	publisherID := fs.String("publisher-id", cartridge.BuiltinPublisherID, "publisher ID")
	publisherName := fs.String("publisher-name", cartridge.BuiltinPublisherName, "publisher display name")
	toolSHA := fs.String("tool-sha", "", "git commit SHA of gaymboiii-tool (auto-detected if omitted)")
	sourceSHA := fs.String("source-sha", "", "git commit SHA of the game library source repo (auto-detected if omitted)")
	outDir := fs.String("out-dir", ".build/catalog", "output directory for RSS 2.0 feed.xml, covers/, and index.html")
	if err := fs.Parse(args); err != nil {
		return err
	}

	priv, err := cartridge.LoadPrivateKey(*keyPath)
	if err != nil {
		return fmt.Errorf("load signing key %s: %w", *keyPath, err)
	}
	matches, err := filepath.Glob(filepath.Join(*dir, "*.gbcart.tar.gz"))
	if err != nil {
		return err
	}
	sort.Strings(matches)
	if len(matches) == 0 {
		return fmt.Errorf("no *.gbcart.tar.gz archives found in %s", *dir)
	}

	resolvedTool := resolveToolCommit(*toolSHA)
	resolvedSource := resolveSourceCommit(*sourceSHA, ".")

	cat, err := cartridge.BuildCatalog(cartridge.CatalogOptions{
		ArchivePaths:  matches,
		BaseURL:       *baseURL,
		CoverBaseURL:  *coverBaseURL,
		SiteURL:       *siteURL,
		PublisherID:   *publisherID,
		PublisherName: *publisherName,
		ToolCommit:    resolvedTool,
		SourceCommit:  resolvedSource,
		PrivateKey:    priv,
		OutDir:        *outDir,
	})
	if err != nil {
		return err
	}
	_, _ = fmt.Fprintf(stdout, "Generated signed RSS 2.0 game feed (%s, %d cartridges, tool=%s, source=%s) in %s\n",
		cartridge.RSSFeedFilename, len(cat.Entries), shortCommitSHA(resolvedTool), shortCommitSHA(resolvedSource), *outDir)
	return nil
}

func runCartridgeServe(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("cartridge serve", flag.ContinueOnError)
	fs.SetOutput(stderr)
	dir := fs.String("dir", ".build/cartridges", "directory containing signed .gbcart.tar.gz archives")
	addr := fs.String("addr", ":8090", "HTTP listen address")
	keyPath := fs.String("key", cartridge.DefaultSigningKeyPath(), "path to Ed25519 publisher private key")
	publisherID := fs.String("publisher-id", cartridge.BuiltinPublisherID, "publisher ID")
	publisherName := fs.String("publisher-name", cartridge.BuiltinPublisherName, "publisher display name")
	if err := fs.Parse(args); err != nil {
		return err
	}

	priv, err := cartridge.LoadPrivateKey(*keyPath)
	if err != nil {
		return fmt.Errorf("load signing key %s: %w", *keyPath, err)
	}
	matches, err := filepath.Glob(filepath.Join(*dir, "*.gbcart.tar.gz"))
	if err != nil {
		return err
	}
	sort.Strings(matches)
	if len(matches) == 0 {
		return fmt.Errorf("no *.gbcart.tar.gz archives found in %s (run 'just pack-cartridges' first)", *dir)
	}

	stageDir, err := os.MkdirTemp("", "gaymboiii-tool-catalog-serve-*")
	if err != nil {
		return err
	}
	defer func() { _ = os.RemoveAll(stageDir) }()

	// Link/copy archives into stageDir so relative catalog URLs resolve directly.
	stagedArcs := make([]string, 0, len(matches))
	for _, src := range matches {
		dst := filepath.Join(stageDir, filepath.Base(src))
		raw, err := os.ReadFile(src)
		if err != nil {
			return err
		}
		if err := os.WriteFile(dst, raw, 0o644); err != nil {
			return err
		}
		stagedArcs = append(stagedArcs, dst)
	}

	cat, err := cartridge.BuildCatalog(cartridge.CatalogOptions{
		ArchivePaths:  stagedArcs,
		PublisherID:   *publisherID,
		PublisherName: *publisherName,
		ToolCommit:    resolveToolCommit(""),
		SourceCommit:  resolveSourceCommit("", "."),
		PrivateKey:    priv,
		OutDir:        stageDir,
	})
	if err != nil {
		return err
	}

	ln, err := net.Listen("tcp4", *addr)
	if err != nil {
		return err
	}
	defer func() { _ = ln.Close() }()

	port := 8090
	if tcpAddr, ok := ln.Addr().(*net.TCPAddr); ok {
		port = tcpAddr.Port
	}
	lanIP := detectServeLANIP()
	_, _ = fmt.Fprintf(stdout, "Serving signed GAYMBOIII RSS 2.0 game feed (%d cartridges):\n", len(cat.Entries))
	_, _ = fmt.Fprintf(stdout, "  RSS Feed URL: http://%s:%d/%s\n", lanIP, port, cartridge.RSSFeedFilename)
	_, _ = fmt.Fprintf(stdout, "  Publisher:    %s (%s)\n", cat.PublisherName, cat.PublisherPubkeyHex)
	_, _ = fmt.Fprintln(stdout, "  Paste the RSS Feed URL into Console Setup -> Safety -> Advanced -> Custom Game RSS Feed URL.")

	fsHandler := http.FileServer(http.Dir(stageDir))
	srv := &http.Server{
		Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Cache-Control", "no-store")
			w.Header().Set("Access-Control-Allow-Origin", "*")
			if strings.HasSuffix(r.URL.Path, ".xml") || strings.HasSuffix(r.URL.Path, ".rss") {
				w.Header().Set("Content-Type", "application/rss+xml; charset=utf-8")
			}
			fsHandler.ServeHTTP(w, r)
		}),
		ReadHeaderTimeout: 5 * time.Second,
	}
	return srv.Serve(ln)
}

func detectServeLANIP() string {
	conn, err := net.Dial("udp4", "1.1.1.1:80")
	if err == nil {
		defer func() { _ = conn.Close() }()
		if addr, ok := conn.LocalAddr().(*net.UDPAddr); ok && addr.IP != nil && !addr.IP.IsLoopback() {
			return addr.IP.String()
		}
	}
	return "127.0.0.1"
}

func cliKeyring(extraPubHex string) cartridge.Keyring {
	kr := cartridge.KeyringFromSettings(nil)
	if h := strings.ToLower(strings.TrimSpace(extraPubHex)); h != "" {
		kr.Publishers = append(kr.Publishers, &settingspb.TrustedPublisher{
			Id:               "cli-pubkey",
			Name:             "CLI Public Key",
			Ed25519PubkeyHex: h,
			Enabled:          true,
		})
	}
	return kr
}
