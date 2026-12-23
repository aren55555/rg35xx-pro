package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strings"
)

// buildGitSHA can be injected at build time via -ldflags "-X main.buildGitSHA=...".
var buildGitSHA = ""

// resolveToolCommit returns the git commit SHA of the gaymboiii-tool binary itself:
// explicit flag -> build-time ldflag -> Go BuildInfo vcs.revision / module pseudo-version
// -> git HEAD of the gaymboiii-tool source tree (for `go run`).
func resolveToolCommit(override string) string {
	if s := strings.TrimSpace(override); s != "" {
		return s
	}
	if s := strings.TrimSpace(buildGitSHA); s != "" {
		return s
	}
	if bi, ok := debug.ReadBuildInfo(); ok {
		for _, kv := range bi.Settings {
			if kv.Key == "vcs.revision" {
				if rev := strings.TrimSpace(kv.Value); rev != "" {
					return rev
				}
			}
		}
		if rev := pseudoVersionCommit(bi.Main.Version); rev != "" {
			return rev
		}
	}
	if _, file, _, ok := runtime.Caller(0); ok {
		if sha := gitHeadSHA(filepath.Dir(file)); sha != "" {
			return sha
		}
	}
	return ""
}

// resolveSourceCommit returns the git commit SHA of the library source repository:
// explicit flag -> git HEAD of repoDir (or working directory) -> GITHUB_SHA env var.
func resolveSourceCommit(override, repoDir string) string {
	if s := strings.TrimSpace(override); s != "" {
		return s
	}
	dir := strings.TrimSpace(repoDir)
	if dir == "" {
		dir = "."
	}
	if sha := gitHeadSHA(dir); sha != "" {
		return sha
	}
	if sha := strings.TrimSpace(os.Getenv("GITHUB_SHA")); sha != "" {
		return sha
	}
	return ""
}

func gitHeadSHA(dir string) string {
	cmd := exec.Command("git", "-C", dir, "rev-parse", "HEAD")
	out, err := cmd.Output()
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(out))
}

// pseudoVersionCommit extracts the 12-char commit suffix from a Go module pseudo-version
// such as "v0.0.0-20261223000000-149d048abcde".
func pseudoVersionCommit(ver string) string {
	parts := strings.Split(strings.TrimSpace(ver), "-")
	if len(parts) < 3 {
		return ""
	}
	cand := parts[len(parts)-1]
	if len(cand) < 7 || len(cand) > 40 {
		return ""
	}
	for _, r := range cand {
		if (r < '0' || r > '9') && (r < 'a' || r > 'f') {
			return ""
		}
	}
	return cand
}

func shortCommitSHA(sha string) string {
	sha = strings.TrimSpace(sha)
	if len(sha) > 7 {
		return sha[:7]
	}
	return sha
}
