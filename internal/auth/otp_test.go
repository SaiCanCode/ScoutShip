package auth

import (
	"testing"
)

func TestGenerateCodeFormat(t *testing.T) {
	for i := 0; i < 100; i++ {
		code, err := GenerateCode()
		if err != nil {
			t.Fatalf("GenerateCode: %v", err)
		}
		if !ValidateCodeFormat(code) {
			t.Fatalf("code %q failed format validation", code)
		}
		if len(code) != OTPCodeLength {
			t.Fatalf("code %q length = %d, want %d", code, len(code), OTPCodeLength)
		}
	}
}

func TestGenerateCodeUniqueness(t *testing.T) {
	seen := make(map[string]bool)
	for i := 0; i < 1000; i++ {
		code, err := GenerateCode()
		if err != nil {
			t.Fatalf("GenerateCode: %v", err)
		}
		if seen[code] {
			t.Fatalf("duplicate code generated: %q", code)
		}
		seen[code] = true
	}
}

func TestHashAndCompare(t *testing.T) {
	code := "9K4JV2"
	hash, err := HashCode(code)
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}
	if hash == code {
		t.Fatal("hash should not equal plaintext code")
	}
	if !CompareCode(code, hash) {
		t.Fatal("CompareCode should return true for matching code")
	}
	if CompareCode("wrong", hash) {
		t.Fatal("CompareCode should return false for non-matching code")
	}
}

func TestValidateCodeFormat(t *testing.T) {
	valid := []string{"1234AB", "9K4J21", "94V2K1", "0000AA", "11AA22"}
	for _, c := range valid {
		if !ValidateCodeFormat(c) {
			t.Fatalf("code %q should be valid", c)
		}
	}

	invalid := []string{
		"",               // too short
		"9K4JV",          // too short
		"9K4JV22",        // too long
		"9k4jv2",         // lowercase letters
		"9K4JV!",         // invalid char
		"999999",         // no letters
		"ABCDEF",         // no digits
		"99K4JV",         // only 1 letter (need 2)
		"AAAAAB",         // only 1 digit (need 4)
	}
	for _, c := range invalid {
		if ValidateCodeFormat(c) {
			t.Fatalf("code %q should be invalid", c)
		}
	}
}
