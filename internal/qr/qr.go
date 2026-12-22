package qr

import (
	"errors"
	"fmt"
)

// Matrix is a square QR code matrix of dark (true) and light (false) modules,
// excluding the surrounding 4-module white quiet zone.
type Matrix struct {
	Version int
	Size    int
	Modules []bool // row-major: Modules[y*Size+x]
}

// At reports whether module (x, y) is dark. Out-of-bounds coordinates return false.
func (m *Matrix) At(x, y int) bool {
	if m == nil || x < 0 || y < 0 || x >= m.Size || y >= m.Size {
		return false
	}
	return m.Modules[y*m.Size+x]
}

type versionSpec struct {
	version    int
	size       int
	dataBytes  int
	ecPerBlock int
	numBlocks  int
	alignPos   int // 0 for v1; single bottom-right alignment center (alignPos, alignPos) for v2..v6
}

// ISO/IEC 18004 Level M (15% error correction) specifications for Versions 1..6.
// All six versions use 8-bit Byte-mode length fields, uniform RS block sizes,
// no version information blocks, and at most one alignment pattern.
var specsM = []versionSpec{
	{version: 1, size: 21, dataBytes: 16, ecPerBlock: 10, numBlocks: 1, alignPos: 0},
	{version: 2, size: 25, dataBytes: 28, ecPerBlock: 16, numBlocks: 1, alignPos: 18},
	{version: 3, size: 29, dataBytes: 44, ecPerBlock: 26, numBlocks: 1, alignPos: 22},
	{version: 4, size: 33, dataBytes: 64, ecPerBlock: 18, numBlocks: 2, alignPos: 26},
	{version: 5, size: 37, dataBytes: 86, ecPerBlock: 24, numBlocks: 2, alignPos: 30},
	{version: 6, size: 41, dataBytes: 108, ecPerBlock: 16, numBlocks: 4, alignPos: 34},
}

// Encode encodes payload into the smallest ISO/IEC 18004 QR code (Version 1..6,
// Byte mode, Error Correction Level M) that fits it.
func Encode(payload string) (*Matrix, error) {
	data := []byte(payload)
	if len(data) == 0 {
		return nil, errors.New("qr: empty payload")
	}

	var spec *versionSpec
	for i := range specsM {
		// Byte mode uses 4-bit mode indicator + 8-bit char count = 2 bytes overhead.
		if len(data)+2 <= specsM[i].dataBytes {
			spec = &specsM[i]
			break
		}
	}
	if spec == nil {
		return nil, fmt.Errorf("qr: payload too large (%d bytes, max %d)", len(data), specsM[len(specsM)-1].dataBytes-2)
	}

	codewords := buildCodewords(data, *spec)
	base, isFunc := buildFunctionMatrix(*spec)
	placeDataBits(base, isFunc, spec.size, codewords)

	// Evaluate all 8 ISO/IEC 18004 mask patterns and pick the lowest penalty score.
	bestMask := 0
	bestPenalty := int(^uint(0) >> 1)
	var bestModules []bool

	for mask := 0; mask < 8; mask++ {
		cand := make([]bool, len(base))
		copy(cand, base)
		applyMask(cand, isFunc, spec.size, mask)
		writeFormatBits(cand, spec.size, mask)
		p := penaltyScore(cand, spec.size)
		if p < bestPenalty {
			bestPenalty = p
			bestMask = mask
			bestModules = cand
		}
	}
	_ = bestMask

	return &Matrix{
		Version: spec.version,
		Size:    spec.size,
		Modules: bestModules,
	}, nil
}

func buildCodewords(data []byte, spec versionSpec) []byte {
	// Pack bit stream: 0100 (Byte mode), 8-bit length, payload bytes, up to 4 zero terminator bits.
	bits := make([]byte, 0, spec.dataBytes*8)
	appendBits := func(val, n int) {
		for i := n - 1; i >= 0; i-- {
			bits = append(bits, byte((val>>i)&1))
		}
	}
	appendBits(0b0100, 4)
	appendBits(len(data), 8)
	for _, b := range data {
		appendBits(int(b), 8)
	}

	capBits := spec.dataBytes * 8
	term := capBits - len(bits)
	if term > 4 {
		term = 4
	}
	appendBits(0, term)
	for len(bits)%8 != 0 {
		bits = append(bits, 0)
	}

	dataCW := make([]byte, 0, spec.dataBytes)
	for i := 0; i < len(bits); i += 8 {
		var b byte
		for j := 0; j < 8; j++ {
			b = (b << 1) | bits[i+j]
		}
		dataCW = append(dataCW, b)
	}
	padBytes := [2]byte{0xEC, 0x11}
	for i := 0; len(dataCW) < spec.dataBytes; i++ {
		dataCW = append(dataCW, padBytes[i&1])
	}

	// Split into uniform Reed-Solomon blocks, compute EC codewords, and interleave.
	blockDataLen := spec.dataBytes / spec.numBlocks
	gen := rsGeneratorPoly(spec.ecPerBlock)
	dataBlocks := make([][]byte, spec.numBlocks)
	ecBlocks := make([][]byte, spec.numBlocks)
	for b := 0; b < spec.numBlocks; b++ {
		blk := dataCW[b*blockDataLen : (b+1)*blockDataLen]
		dataBlocks[b] = blk
		ecBlocks[b] = rsRemainder(blk, gen)
	}

	out := make([]byte, 0, spec.dataBytes+spec.numBlocks*spec.ecPerBlock)
	for i := 0; i < blockDataLen; i++ {
		for b := 0; b < spec.numBlocks; b++ {
			out = append(out, dataBlocks[b][i])
		}
	}
	for i := 0; i < spec.ecPerBlock; i++ {
		for b := 0; b < spec.numBlocks; b++ {
			out = append(out, ecBlocks[b][i])
		}
	}
	return out
}

// GF(256) multiplication modulo x^8 + x^4 + x^3 + x^2 + 1 (0x11D).
func gfMul(a, b byte) byte {
	var p byte
	for i := 0; i < 8; i++ {
		if b&1 != 0 {
			p ^= a
		}
		hi := a & 0x80
		a <<= 1
		if hi != 0 {
			a ^= 0x1D
		}
		b >>= 1
	}
	return p
}

// rsGeneratorPoly returns the Reed-Solomon generator polynomial coefficients
// (omitting the leading 1) for degree ecLen: prod_{i=0}^{ecLen-1}(x - 2^i).
func rsGeneratorPoly(ecLen int) []byte {
	poly := make([]byte, ecLen)
	poly[ecLen-1] = 1
	root := byte(1)
	for i := 0; i < ecLen; i++ {
		for j := 0; j < ecLen; j++ {
			poly[j] = gfMul(poly[j], root)
			if j+1 < ecLen {
				poly[j] ^= poly[j+1]
			}
		}
		root = gfMul(root, 2)
	}
	return poly
}

func rsRemainder(data, gen []byte) []byte {
	rem := make([]byte, len(gen))
	for _, b := range data {
		factor := b ^ rem[0]
		copy(rem, rem[1:])
		rem[len(rem)-1] = 0
		for i, g := range gen {
			rem[i] ^= gfMul(g, factor)
		}
	}
	return rem
}

func buildFunctionMatrix(spec versionSpec) (modules, isFunc []bool) {
	n := spec.size
	modules = make([]bool, n*n)
	isFunc = make([]bool, n*n)

	setFunc := func(x, y int, dark bool) {
		if x < 0 || y < 0 || x >= n || y >= n {
			return
		}
		modules[y*n+x] = dark
		isFunc[y*n+x] = true
	}

	// Timing patterns (row 6 and col 6).
	for i := 0; i < n; i++ {
		setFunc(i, 6, i%2 == 0)
		setFunc(6, i, i%2 == 0)
	}

	// Three 7x7 finder patterns + 1-module white separators.
	drawFinder := func(cx, cy int) {
		for dy := -4; dy <= 4; dy++ {
			for dx := -4; dx <= 4; dx++ {
				dist := absInt(dx)
				if ady := absInt(dy); ady > dist {
					dist = ady
				}
				dark := dist != 2 && dist != 4
				setFunc(cx+dx, cy+dy, dark)
			}
		}
	}
	drawFinder(3, 3)
	drawFinder(n-4, 3)
	drawFinder(3, n-4)

	// Single 5x5 alignment pattern for versions 2..6.
	if spec.alignPos > 0 {
		cx, cy := spec.alignPos, spec.alignPos
		for dy := -2; dy <= 2; dy++ {
			for dx := -2; dx <= 2; dx++ {
				dist := absInt(dx)
				if ady := absInt(dy); ady > dist {
					dist = ady
				}
				setFunc(cx+dx, cy+dy, dist != 1)
			}
		}
	}

	// Reserve format info areas (filled after masking) and dark module at (8, n-8).
	for i := 0; i <= 5; i++ {
		setFunc(8, i, false)
	}
	setFunc(8, 7, false)
	setFunc(8, 8, false)
	setFunc(7, 8, false)
	for i := 0; i <= 5; i++ {
		setFunc(i, 8, false)
	}
	for i := 0; i < 8; i++ {
		setFunc(n-1-i, 8, false)
	}
	for i := 0; i < 7; i++ {
		setFunc(8, n-1-i, false)
	}
	setFunc(8, n-8, true)

	return modules, isFunc
}

func placeDataBits(modules, isFunc []bool, n int, codewords []byte) {
	bitIdx := 0
	totalBits := len(codewords) * 8
	upward := true

	for right := n - 1; right >= 1; right -= 2 {
		if right == 6 {
			right = 5 // skip vertical timing column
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
				var dark bool
				if bitIdx < totalBits {
					dark = ((codewords[bitIdx>>3] >> (7 - (bitIdx & 7))) & 1) != 0
				}
				modules[idx] = dark
				bitIdx++
			}
		}
		upward = !upward
	}
}

func applyMask(modules, isFunc []bool, n, mask int) {
	for y := 0; y < n; y++ {
		for x := 0; x < n; x++ {
			idx := y*n + x
			if isFunc[idx] {
				continue
			}
			var invert bool
			switch mask {
			case 0:
				invert = (x+y)%2 == 0
			case 1:
				invert = y%2 == 0
			case 2:
				invert = x%3 == 0
			case 3:
				invert = (x+y)%3 == 0
			case 4:
				invert = (y/2+x/3)%2 == 0
			case 5:
				invert = (x*y)%2+(x*y)%3 == 0
			case 6:
				invert = ((x*y)%2+(x*y)%3)%2 == 0
			case 7:
				invert = ((x+y)%2+(x*y)%3)%2 == 0
			}
			if invert {
				modules[idx] = !modules[idx]
			}
		}
	}
}

func writeFormatBits(modules []bool, n, mask int) {
	// Error correction Level M indicator = 0b00.
	data := (0b00 << 3) | (mask & 0b111)
	rem := data
	for i := 0; i < 10; i++ {
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	}
	bits := ((data << 10) | rem) ^ 0x5412

	bit := func(i int) bool {
		return ((bits >> i) & 1) != 0
	}

	// Copy 1: around top-left finder (bit 0 at top-right of col 8, bit 14 at left of row 8).
	for i := 0; i <= 5; i++ {
		modules[i*n+8] = bit(i)
	}
	modules[7*n+8] = bit(6)
	modules[8*n+8] = bit(7)
	modules[8*n+7] = bit(8)
	for i := 9; i < 15; i++ {
		modules[8*n+(14-i)] = bit(i)
	}

	// Copy 2: right side of row 8 (bits 0..7) and bottom of col 8 (bits 8..14).
	for i := 0; i < 8; i++ {
		modules[8*n+(n-1-i)] = bit(i)
	}
	for i := 8; i < 15; i++ {
		modules[(n-15+i)*n+8] = bit(i)
	}
	modules[(n-8)*n+8] = true // fixed dark module
}

func penaltyScore(modules []bool, n int) int {
	score := 0

	// Rule 1: runs of >= 5 same-color modules in rows and columns.
	for y := 0; y < n; y++ {
		runCol := modules[y*n]
		runLen := 1
		for x := 1; x < n; x++ {
			if modules[y*n+x] == runCol {
				runLen++
			} else {
				if runLen >= 5 {
					score += 3 + (runLen - 5)
				}
				runCol = modules[y*n+x]
				runLen = 1
			}
		}
		if runLen >= 5 {
			score += 3 + (runLen - 5)
		}
	}
	for x := 0; x < n; x++ {
		runCol := modules[x]
		runLen := 1
		for y := 1; y < n; y++ {
			if modules[y*n+x] == runCol {
				runLen++
			} else {
				if runLen >= 5 {
					score += 3 + (runLen - 5)
				}
				runCol = modules[y*n+x]
				runLen = 1
			}
		}
		if runLen >= 5 {
			score += 3 + (runLen - 5)
		}
	}

	// Rule 2: 2x2 blocks of identical color.
	for y := 0; y < n-1; y++ {
		for x := 0; x < n-1; x++ {
			c := modules[y*n+x]
			if modules[y*n+x+1] == c && modules[(y+1)*n+x] == c && modules[(y+1)*n+x+1] == c {
				score += 3
			}
		}
	}

	// Rule 3: finder-like 1:1:3:1:1 patterns preceded or followed by 4 light modules.
	for y := 0; y < n; y++ {
		for x := 0; x <= n-11; x++ {
			if matchFinderLikeRow(modules, n, x, y) {
				score += 40
			}
		}
	}
	for x := 0; x < n; x++ {
		for y := 0; y <= n-11; y++ {
			if matchFinderLikeCol(modules, n, x, y) {
				score += 40
			}
		}
	}

	// Rule 4: dark/light balance.
	dark := 0
	for _, m := range modules {
		if m {
			dark++
		}
	}
	total := n * n
	k := absInt(dark*20-total*10) / total
	score += k * 10
	return score
}

var (
	patA = [11]bool{true, false, true, true, true, false, true, false, false, false, false}
	patB = [11]bool{false, false, false, false, true, false, true, true, true, false, true}
)

func matchFinderLikeRow(modules []bool, n, x, y int) bool {
	a, b := true, true
	for i := 0; i < 11; i++ {
		v := modules[y*n+x+i]
		if v != patA[i] {
			a = false
		}
		if v != patB[i] {
			b = false
		}
	}
	return a || b
}

func matchFinderLikeCol(modules []bool, n, x, y int) bool {
	a, b := true, true
	for i := 0; i < 11; i++ {
		v := modules[(y+i)*n+x]
		if v != patA[i] {
			a = false
		}
		if v != patB[i] {
			b = false
		}
	}
	return a || b
}

func absInt(v int) int {
	if v < 0 {
		return -v
	}
	return v
}
