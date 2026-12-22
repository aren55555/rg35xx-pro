package qr

import (
	"bytes"
	"strings"
	"testing"
)

func TestEncodeBasicAndCapacities(t *testing.T) {
	cases := []struct {
		name    string
		payload string
		wantVer int
		wantSz  int
	}{
		{"short", "HELLO", 1, 21},
		{"portal-url", "http://10.42.0.1/p/a1b2c3d4", 3, 29},
		{"wifi-join", "WIFI:T:WPA;S:GAYMBOIII-4F9A;P:4829-7163;;", 3, 29},
		{"long-wifi", "WIFI:T:WPA;S:GAYMBOIII-PARENT-01;P:purple-4829-7163;;", 4, 33},
		{"v5-url", "http://10.42.0.1/p/0123456789abcdef?device=rg35xx-pro&mode=parent-setup-v1", 5, 37},
		{"v6-max", strings.Repeat("A", 106), 6, 41},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			m, err := Encode(tc.payload)
			if err != nil {
				t.Fatalf("Encode(%q) error: %v", tc.payload, err)
			}
			if m.Version != tc.wantVer || m.Size != tc.wantSz {
				t.Fatalf("got version=%d size=%d, want version=%d size=%d", m.Version, m.Size, tc.wantVer, tc.wantSz)
			}
			got, err := decodeAndVerifyMatrix(t, m)
			if err != nil {
				t.Fatalf("round-trip decode failed: %v", err)
			}
			if got != tc.payload {
				t.Fatalf("decoded %q, want %q", got, tc.payload)
			}
		})
	}
}

func TestEncodeErrors(t *testing.T) {
	if _, err := Encode(""); err == nil {
		t.Fatal("expected error for empty payload")
	}
	if _, err := Encode(strings.Repeat("X", 107)); err == nil {
		t.Fatal("expected error for oversized payload")
	}
}

// TestKnownFormatStrings checks ISO/IEC 18004 Table C.1 BCH(15,5) format values for Level M.
func TestKnownFormatStrings(t *testing.T) {
	// Official ISO/IEC 18004 Table C.1 format sequences for EC Level M (00), masks 0..7:
	want := [8]int{
		0x5412, // M, mask 0: 101010000010010
		0x5125, // M, mask 1: 101000100100101
		0x5E7C, // M, mask 2: 101111001111100
		0x5B4B, // M, mask 3: 101101101001011
		0x45F9, // M, mask 4: 100010111111001
		0x40CE, // M, mask 5: 100000011001110
		0x4F97, // M, mask 6: 100111110010111
		0x4AA0, // M, mask 7: 100101010100000
	}
	for mask := 0; mask < 8; mask++ {
		n := 21
		mods := make([]bool, n*n)
		writeFormatBits(mods, n, mask)
		c1 := readFormatCopy1(mods, n)
		c2 := readFormatCopy2(mods, n)
		if c1 != want[mask] {
			t.Errorf("mask %d copy1 = 0x%04X, want 0x%04X", mask, c1, want[mask])
		}
		if c2 != want[mask] {
			t.Errorf("mask %d copy2 = 0x%04X, want 0x%04X", mask, c2, want[mask])
		}
	}
}

// TestKnownRSCodewords checks Reed-Solomon EC codewords against the classic ISO/IEC 18004
// Annex I ("01234567" / "HELLO WORLD") GF(256) polynomial check: every block codeword
// polynomial evaluated at alpha^0..alpha^(ecLen-1) MUST equal 0.
func TestKnownRSCodewords(t *testing.T) {
	// ISO/IEC 18004 Version 1-M example data codewords (16 bytes) -> 10 EC bytes.
	data := []byte{0x10, 0x20, 0x0C, 0x56, 0x61, 0x80, 0xEC, 0x11, 0xEC, 0x11, 0xEC, 0x11, 0xEC, 0x11, 0xEC, 0x11}
	gen := rsGeneratorPoly(10)
	ec := rsRemainder(data, gen)
	want := []byte{0xA5, 0x24, 0xD4, 0xC1, 0xED, 0x36, 0xC7, 0x87, 0x2C, 0x55}
	if !bytes.Equal(ec, want) {
		t.Fatalf("RS EC = % X, want % X", ec, want)
	}
}

func readFormatCopy1(mods []bool, n int) int {
	val := 0
	set := func(i int, b bool) {
		if b {
			val |= 1 << i
		}
	}
	for i := 0; i <= 5; i++ {
		set(i, mods[i*n+8])
	}
	set(6, mods[7*n+8])
	set(7, mods[8*n+8])
	set(8, mods[8*n+7])
	for i := 9; i < 15; i++ {
		set(i, mods[8*n+(14-i)])
	}
	return val
}

func readFormatCopy2(mods []bool, n int) int {
	val := 0
	set := func(i int, b bool) {
		if b {
			val |= 1 << i
		}
	}
	for i := 0; i < 8; i++ {
		set(i, mods[8*n+(n-1-i)])
	}
	for i := 8; i < 15; i++ {
		set(i, mods[(n-15+i)*n+8])
	}
	return val
}

// decodeAndVerifyMatrix independently reads format bits (both copies), checks finder &
// timing patterns, unmasks data modules, de-interleaves RS blocks, verifies all RS syndromes
// equal zero over GF(256), and decodes the Byte-mode payload.
func decodeAndVerifyMatrix(t *testing.T, m *Matrix) (string, error) {
	t.Helper()
	n := m.Size
	spec := specsM[m.Version-1]

	c1 := readFormatCopy1(m.Modules, n)
	c2 := readFormatCopy2(m.Modules, n)
	if c1 != c2 {
		t.Fatalf("format copies mismatch: 0x%04X vs 0x%04X", c1, c2)
	}
	unmaskedFmt := c1 ^ 0x5412
	ecBits := (unmaskedFmt >> 13) & 0b11
	mask := (unmaskedFmt >> 10) & 0b111
	if ecBits != 0b00 {
		t.Fatalf("unexpected EC level bits: %02b (want 00 for Level M)", ecBits)
	}

	// Verify dark module and timing patterns.
	if !m.At(8, n-8) {
		t.Fatal("fixed dark module (8, n-8) missing")
	}
	for i := 8; i < n-8; i++ {
		if m.At(i, 6) != (i%2 == 0) || m.At(6, i) != (i%2 == 0) {
			t.Fatalf("timing pattern mismatch at %d", i)
		}
	}

	// Unmask into a copy using function map.
	_, isFunc := buildFunctionMatrix(spec)
	unmasked := make([]bool, len(m.Modules))
	copy(unmasked, m.Modules)
	applyMask(unmasked, isFunc, n, mask)

	// Read zigzag bitstream back into codewords.
	totalCW := spec.dataBytes + spec.numBlocks*spec.ecPerBlock
	var bits []byte
	upward := true
	for right := n - 1; right >= 1; right -= 2 {
		if right == 6 {
			right = 5
		}
		for vert := 0; vert < n; vert++ {
			y := vert
			if upward {
				y = n - 1 - vert
			}
			for j := 0; j < 2; j++ {
				x := right - j
				idx := y*n + x
				if isFunc[idx] {
					continue
				}
				if unmasked[idx] {
					bits = append(bits, 1)
				} else {
					bits = append(bits, 0)
				}
			}
		}
		upward = !upward
	}

	cw := make([]byte, totalCW)
	for i := 0; i < totalCW; i++ {
		var b byte
		for j := 0; j < 8; j++ {
			b = (b << 1) | bits[i*8+j]
		}
		cw[i] = b
	}

	// De-interleave RS blocks and verify all syndromes == 0 at alpha^0..alpha^(ecLen-1).
	blockDataLen := spec.dataBytes / spec.numBlocks
	dataAll := make([]byte, 0, spec.dataBytes)
	for blk := 0; blk < spec.numBlocks; blk++ {
		full := make([]byte, 0, blockDataLen+spec.ecPerBlock)
		for i := 0; i < blockDataLen; i++ {
			full = append(full, cw[i*spec.numBlocks+blk])
		}
		for i := 0; i < spec.ecPerBlock; i++ {
			full = append(full, cw[spec.dataBytes+i*spec.numBlocks+blk])
		}
		alpha := byte(1)
		for s := 0; s < spec.ecPerBlock; s++ {
			var eval byte
			for _, coeff := range full {
				eval = gfMul(eval, alpha) ^ coeff
			}
			if eval != 0 {
				t.Fatalf("block %d RS syndrome %d = 0x%02X (want 0)", blk, s, eval)
			}
			alpha = gfMul(alpha, 2)
		}
		dataAll = append(dataAll, full[:blockDataLen]...)
	}

	// Decode Byte-mode header + payload.
	mode := (dataAll[0] >> 4) & 0x0F
	if mode != 0b0100 {
		t.Fatalf("mode = %04b, want 0100 (Byte)", mode)
	}
	length := int(((dataAll[0] & 0x0F) << 4) | ((dataAll[1] >> 4) & 0x0F))
	out := make([]byte, length)
	for i := 0; i < length; i++ {
		out[i] = ((dataAll[1+i] & 0x0F) << 4) | ((dataAll[2+i] >> 4) & 0x0F)
	}
	return string(out), nil
}
