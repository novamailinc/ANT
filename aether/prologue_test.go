package aether

import (
	"bytes"
	"testing"
)

// TestNoisePrologueExactBytes pins the exact prologue bytes so the
// specification and the code cannot drift apart silently.
func TestNoisePrologueExactBytes(t *testing.T) {
	t.Parallel()

	want := []byte("aether\x00ANT_REGTEST_1\x00ANT\x01\x00ANT/1.0.0")
	if got := NoisePrologue(); !bytes.Equal(got, want) {
		t.Fatalf("NoisePrologue is %q, want %q", got, want)
	}
}

// TestNoisePrologueBindsEveryIdentityField proves that changing any
// single identity field changes the prologue, so no field is
// decorative.
func TestNoisePrologueBindsEveryIdentityField(t *testing.T) {
	t.Parallel()

	base := NoisePrologue()
	variants := map[string][]byte{
		"network identifier": PrologueFor(
			"ANT_REGTEST_2", PeerMagic, UserAgent,
		),
		"peer magic": PrologueFor(
			NetworkID, [4]byte{0x41, 0x4e, 0x54, 0x02}, UserAgent,
		),
		"user agent": PrologueFor(
			NetworkID, PeerMagic, "ANT/0.21.100",
		),
		"service only": []byte(NoisePrologueService),
	}
	for name, variant := range variants {
		if bytes.Equal(base, variant) {
			t.Fatalf("changing the %s must change the prologue", name)
		}
	}
}
