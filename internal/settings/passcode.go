package settings

import (
	"crypto/pbkdf2"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"errors"
	"fmt"
	"strconv"
	"strings"
)

const (
	passcodeScheme     = "pbkdf2-sha256" //nolint:gosec // KDF scheme identifier, not a credential
	passcodeIterations = 210000
	passcodeSaltBytes  = 16
	passcodeKeyBytes   = 32
	minPasscodeLen     = 4
	maxPasscodeLen     = 64
)

// HashPasscode derives a salted PBKDF2-HMAC-SHA256 hash string suitable for
// storing in DeviceSettings.ParentSecurity.PinHash.
func HashPasscode(passcode string) (string, error) {
	p := strings.TrimSpace(passcode)
	if len(p) < minPasscodeLen || len(p) > maxPasscodeLen {
		return "", fmt.Errorf("passcode must be %d..%d characters", minPasscodeLen, maxPasscodeLen)
	}
	salt := make([]byte, passcodeSaltBytes)
	if _, err := rand.Read(salt); err != nil {
		return "", fmt.Errorf("generate passcode salt: %w", err)
	}
	dk, err := pbkdf2.Key(sha256.New, p, salt, passcodeIterations, passcodeKeyBytes)
	if err != nil {
		return "", fmt.Errorf("derive passcode key: %w", err)
	}
	return fmt.Sprintf("%s$%d$%s$%s",
		passcodeScheme,
		passcodeIterations,
		hex.EncodeToString(salt),
		hex.EncodeToString(dk),
	), nil
}

// VerifyPasscode performs a constant-time verification of passcode against an
// encoded hash produced by HashPasscode.
func VerifyPasscode(passcode, encodedHash string) bool {
	p := strings.TrimSpace(passcode)
	if p == "" || encodedHash == "" {
		return false
	}
	parts := strings.Split(encodedHash, "$")
	if len(parts) != 4 || parts[0] != passcodeScheme {
		return false
	}
	iters, err := strconv.Atoi(parts[1])
	if err != nil || iters < 10000 || iters > 5000000 {
		return false
	}
	salt, err := hex.DecodeString(parts[2])
	if err != nil || len(salt) < 8 {
		return false
	}
	wantDK, err := hex.DecodeString(parts[3])
	if err != nil || len(wantDK) != passcodeKeyBytes {
		return false
	}
	gotDK, err := pbkdf2.Key(sha256.New, p, salt, iters, len(wantDK))
	if err != nil {
		return false
	}
	return subtle.ConstantTimeCompare(gotDK, wantDK) == 1
}

// ValidatePasscodeFormat checks length constraints before hashing.
func ValidatePasscodeFormat(passcode string) error {
	p := strings.TrimSpace(passcode)
	if len(p) < minPasscodeLen || len(p) > maxPasscodeLen {
		return errors.New("passcode must be 4 to 64 characters")
	}
	return nil
}
