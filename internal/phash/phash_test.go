package phash

import (
	"bytes"
	"image"
	"image/color"
	"image/png"
	"math/rand"
	"testing"
)

// makePNG encodes an image as PNG bytes, like an uploaded screenshot.
func makePNG(t *testing.T, img image.Image) []byte {
	t.Helper()
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("encoding png: %v", err)
	}
	return buf.Bytes()
}

func gradient(seed int) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, 64, 64))
	rng := rand.New(rand.NewSource(int64(seed)))
	for y := 0; y < 64; y++ {
		for x := 0; x < 64; x++ {
			img.Set(x, y, color.RGBA{
				R: uint8(rng.Intn(256)),
				G: uint8(rng.Intn(256)),
				B: uint8(rng.Intn(256)),
				A: 255,
			})
		}
	}
	return img
}

func TestComputeDeterministicAndHex(t *testing.T) {
	img := gradient(1)
	b := makePNG(t, img)

	h1, err := Compute(b)
	if err != nil {
		t.Fatalf("Compute: %v", err)
	}
	h2, err := Compute(b)
	if err != nil {
		t.Fatalf("Compute (repeat): %v", err)
	}
	if h1 != h2 {
		t.Fatalf("same input, different hashes: %q vs %q", h1, h2)
	}
	if len(h1) != 16 {
		t.Fatalf("expected 16-char hex, got %q (len %d)", h1, len(h1))
	}
	for _, c := range h1 {
		if !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) {
			t.Fatalf("hash %q contains non-lowercase-hex char %q", h1, c)
		}
	}
}

func TestComputeIdenticalImagesSameHash(t *testing.T) {
	a, err := Compute(makePNG(t, gradient(7)))
	if err != nil {
		t.Fatalf("Compute a: %v", err)
	}
	b, err := Compute(makePNG(t, gradient(7)))
	if err != nil {
		t.Fatalf("Compute b: %v", err)
	}
	if a != b {
		t.Fatalf("identical images produced different hashes: %q vs %q", a, b)
	}
}

func TestComputeInvalidBytes(t *testing.T) {
	if _, err := Compute([]byte("this is not an image")); err == nil {
		t.Fatal("expected error for non-image bytes, got nil")
	}
}

func TestDistanceIdentical(t *testing.T) {
	d, err := Distance("0123456789abcdef", "0123456789abcdef")
	if err != nil {
		t.Fatalf("Distance: %v", err)
	}
	if d != 0 {
		t.Fatalf("identical hashes distance = %d, want 0", d)
	}
}

func TestDistanceSingleBit(t *testing.T) {
	d, err := Distance("0000000000000000", "0000000000000001")
	if err != nil {
		t.Fatalf("Distance: %v", err)
	}
	if d != 1 {
		t.Fatalf("distance = %d, want 1", d)
	}
}

func TestDistanceAllBits(t *testing.T) {
	d, err := Distance("0000000000000000", "ffffffffffffffff")
	if err != nil {
		t.Fatalf("Distance: %v", err)
	}
	if d != 64 {
		t.Fatalf("distance = %d, want 64", d)
	}
}

func TestDistanceCaseAndSpaceInsensitive(t *testing.T) {
	d, err := Distance("ABCDEF0123456789", "abcdef0123456789 ")
	if err != nil {
		t.Fatalf("Distance: %v", err)
	}
	if d != 0 {
		t.Fatalf("case/space-insensitive distance = %d, want 0", d)
	}
}

func TestDistanceInvalidHex(t *testing.T) {
	if _, err := Distance("zzzz", "0000000000000000"); err == nil {
		t.Fatal("expected error for non-hex input, got nil")
	}
	if _, err := Distance("", "0000000000000000"); err == nil {
		t.Fatal("expected error for empty input, got nil")
	}
	if _, err := Distance("0123456789abcdef0", "0000000000000000"); err == nil {
		t.Fatal("expected error for over-long input, got nil")
	}
}

func TestDistanceSymmetric(t *testing.T) {
	a, b := "0f0f0f0f0f0f0f0f", "f0f0f0f0f0f0f0f0"
	d1, err := Distance(a, b)
	if err != nil {
		t.Fatalf("Distance: %v", err)
	}
	d2, err := Distance(b, a)
	if err != nil {
		t.Fatalf("Distance: %v", err)
	}
	if d1 != d2 {
		t.Fatalf("asymmetric distance: %d vs %d", d1, d2)
	}
	if d1 != 64 {
		t.Fatalf("inverted masks distance = %d, want 64", d1)
	}
}
