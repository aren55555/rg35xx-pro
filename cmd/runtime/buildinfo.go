package main

import (
	"runtime/debug"
	"strings"
)

// buildGitSHA is injected at build time via -ldflags "-X main.buildGitSHA=...".
// When unset (e.g. local `go run`), shortBuildSHA falls back to Go's embedded vcs.revision.
var buildGitSHA = ""

// shortBuildSHA returns the 7-character lowercase git short SHA (or "dev" when unavailable).
func shortBuildSHA() string {
	if s := strings.TrimSpace(buildGitSHA); s != "" {
		return s
	}
	if bi, ok := debug.ReadBuildInfo(); ok {
		var rev string
		var dirty bool
		for _, kv := range bi.Settings {
			switch kv.Key {
			case "vcs.revision":
				rev = strings.TrimSpace(kv.Value)
			case "vcs.modified":
				dirty = kv.Value == "true"
			}
		}
		if len(rev) > 7 {
			rev = rev[:7]
		}
		if rev != "" {
			if dirty {
				return rev + "*"
			}
			return rev
		}
	}
	return "dev"
}
