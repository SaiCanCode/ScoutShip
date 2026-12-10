// Package phash wraps perceptual image hashing. Used to catch users
// resubmitting the same screenshot (often with a text tweak to dodge
// the fingerprint check) before we spend a Gemini call on it.
package phash

import (
	"bytes"
	"fmt"
	"image"
	"strings"

	// Register decoders for the formats screenshots actually arrive
	// in. goimagehash calls image.Decode internally but does not
	// import any codecs itself — without these, Compute fails with
	// "image: unknown format" for every input.
	_ "image/gif"
	_ "image/jpeg"
	_ "image/png"

	"github.com/corona10/goimagehash"
)

// Compute returns a perceptual hash of the image as a 16-char hex
// string (a 64-bit pHash), or an error if the bytes aren't decodable
// as an image.
func Compute(imageBytes []byte) (string, error) {
	img, _, err := image.Decode(bytes.NewReader(imageBytes))
	if err != nil {
		return "", fmt.Errorf("decoding image for phash: %w", err)
	}
	hash, err := goimagehash.PerceptionHash(img)
	if err != nil {
		return "", fmt.Errorf("computing perception hash: %w", err)
	}
	// Plain 16-char hex of the 64-bit hash. Deliberately NOT
	// hash.ToString(), which prefixes a kind letter ("p:...") — the
	// DB column and Distance() both expect bare hex.
	return fmt.Sprintf("%016x", hash.GetHash()), nil
}

// Distance returns the Hamming distance between two phash hex strings.
// Under ~10 (tune empirically against real submissions) means
// likely-duplicate. Errors if either string isn't valid hex — callers
// should treat that as "cannot compare" rather than "not a duplicate".
func Distance(hashA, hashB string) (int, error) {
	a, err := parseHexHash(hashA)
	if err != nil {
		return 0, fmt.Errorf("hash A: %w", err)
	}
	b, err := parseHexHash(hashB)
	if err != nil {
		return 0, fmt.Errorf("hash B: %w", err)
	}
	// XOR sets a bit wherever the two hashes differ; popcount of that
	// is the Hamming distance.
	x := a ^ b
	dist := 0
	for x != 0 {
		x &= x - 1 // clear lowest set bit
		dist++
	}
	return dist, nil
}

// parseHexHash converts a hex pHash string (any length <= 16, i.e. up
// to 64 bits) into an aligned uint64. Shorter strings are treated as
// low-order values so hashes produced by different bit widths stay
// comparable at the low bits.
func parseHexHash(h string) (uint64, error) {
	h = strings.ToLower(strings.TrimSpace(h))
	if h == "" || len(h) > 16 {
		return 0, fmt.Errorf("invalid phash %q: must be 1-16 hex chars", h)
	}
	var v uint64
	for _, c := range h {
		v <<= 4
		switch {
		case c >= '0' && c <= '9':
			v |= uint64(c - '0')
		case c >= 'a' && c <= 'f':
			v |= uint64(c - 'a' + 10)
		default:
			return 0, fmt.Errorf("invalid phash %q: non-hex character %q", h, c)
		}
	}
	return v, nil
}
