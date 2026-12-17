package auth

import (
	"crypto/rand"
	"math/big"
	"strings"
	"time"

	"golang.org/x/crypto/bcrypt"
)

const (
	// OTPCodeLength is the total length of the generated code.
	OTPCodeLength = 6

	// OTPNumDigits is the number of digits (0-9) in each code.
	OTPNumDigits = 4

	// OTPNumLetters is the number of uppercase letters (A-Z) in each code.
	OTPNumLetters = 2

	// OTPExpiry is how long a code remains valid after creation.
	OTPExpiry = 15 * time.Minute

	// OTPMaxAttempts is the number of failed verify attempts before lockout.
	OTPMaxAttempts = 5

	// OTPLockout is how long an email is locked after max attempts.
	OTPLockout = 1 * time.Hour

	digits = "0123456789"
	letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
)

// GenerateCode returns a 6-character alphanumeric code: exactly 4 digits
// and 2 uppercase letters in random positions.
func GenerateCode() (string, error) {
	positions := make([]int, OTPCodeLength)
	for i := range positions {
		positions[i] = i
	}

	// Shuffle positions to decide which are letters vs digits.
	for i := len(positions) - 1; i > 0; i-- {
		j, err := randInt(i + 1)
		if err != nil {
			return "", err
		}
		positions[i], positions[j] = positions[j], positions[i]
	}

	letterPos := make(map[int]bool)
	for i := 0; i < OTPNumLetters; i++ {
		letterPos[positions[i]] = true
	}

	var buf strings.Builder
	buf.Grow(OTPCodeLength)
	for i := 0; i < OTPCodeLength; i++ {
		if letterPos[i] {
			n, err := randInt(len(letters))
			if err != nil {
				return "", err
			}
			buf.WriteByte(letters[n])
		} else {
			n, err := randInt(len(digits))
			if err != nil {
				return "", err
			}
			buf.WriteByte(digits[n])
		}
	}
	return buf.String(), nil
}

// randInt returns a random integer in [0, n).
func randInt(n int) (int, error) {
	max := big.NewInt(int64(n))
	v, err := rand.Int(rand.Reader, max)
	if err != nil {
		return 0, err
	}
	return int(v.Int64()), nil
}

// HashCode returns the bcrypt hash of the code.
func HashCode(code string) (string, error) {
	hash, err := bcrypt.GenerateFromPassword([]byte(code), bcrypt.DefaultCost)
	if err != nil {
		return "", err
	}
	return string(hash), nil
}

// CompareCode compares a plaintext code against a bcrypt hash in constant
// time. Returns true if they match.
func CompareCode(code, hash string) bool {
	err := bcrypt.CompareHashAndPassword([]byte(hash), []byte(code))
	return err == nil
}

// ValidateCodeFormat checks that s is exactly OTPCodeLength characters,
// contains at least OTPNumDigits digits and OTPNumLetters uppercase letters,
// and only uses the allowed alphabet.
func ValidateCodeFormat(s string) bool {
	if len(s) != OTPCodeLength {
		return false
	}
	digitCount := 0
	letterCount := 0
	for _, r := range s {
		switch {
		case r >= '0' && r <= '9':
			digitCount++
		case r >= 'A' && r <= 'Z':
			letterCount++
		default:
			return false
		}
	}
	return digitCount >= OTPNumDigits && letterCount >= OTPNumLetters
}
