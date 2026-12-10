package postings

import "testing"

// Fingerprint test vectors computed from the OLD scraper-internal
// fingerprint() function (same logic: ToLower, join with "|",
// collapse whitespace via strings.Fields, SHA-256, hex-encode).
// These are hardcoded to catch any drift in postings.Fingerprint()
// from the original implementation.
//
// Test cases cover: normal input, mixed case (ToLower normalization),
// extra whitespace, empty location, unicode in company name.
var fingerprintVectors = []struct {
	company, title, location, want string
}{
	{"Google", "Software Engineer", "Mountain View", "c4390a95d4f9f407e8d6881dbfb58514d0391132f4f2e5e9fed694568756f2a5"},
	{"GOOGLE", "SOFTWARE ENGINEER", "MOUNTAIN VIEW", "c4390a95d4f9f407e8d6881dbfb58514d0391132f4f2e5e9fed694568756f2a5"},
	{"  Google  ", "  Software  Engineer  ", "  Mountain  View  ", "c4390a95d4f9f407e8d6881dbfb58514d0391132f4f2e5e9fed694568756f2a5"},
	{"Google", "Software Engineer", "", "4d6b4af12fb32bbfbd9dad5ae5504c1dfd47387fa4e1392dae160e52beb10326"},
	{"München Tech", "Software Engineer", "München", "bb52fe75e5cb87d9acff8d735d65695bb5cf1f78cdffba082da95a481dd2223e"},
}

func TestFingerprintMatchesOriginal(t *testing.T) {
	for _, v := range fingerprintVectors {
		got := Fingerprint(v.company, v.title, v.location)
		if got != v.want {
			t.Errorf("Fingerprint(%q, %q, %q) = %q, want %q",
				v.company, v.title, v.location, got, v.want)
		}
	}
}

func TestFingerprintDeterministic(t *testing.T) {
	a := Fingerprint("Google", "Software Engineer", "Mountain View")
	b := Fingerprint("Google", "Software Engineer", "Mountain View")
	if a != b {
		t.Errorf("Fingerprint not deterministic: %q vs %q", a, b)
	}
}
