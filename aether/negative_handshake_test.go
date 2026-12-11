package aether

import "testing"

// TestNegativeHandshakeRefusesForeignNetworkIDs is the negative
// handshake test at the identity layer. A peer that presents any
// network identifier other than the exact AETHER network identifier
// ANT_REGTEST_1 is refused. This covers the other Bitcoin networks a
// foreign peer could claim: testnet, signet and simnet, plus mainnet
// and the old Lightning network identifiers.
func TestNegativeHandshakeRefusesForeignNetworkIDs(t *testing.T) {
	t.Parallel()

	foreignIDs := []string{
		"testnet",
		"signet",
		"simnet",
		"mainnet",
		"lightning",
		"LIGHTNING",
		"Bitcoin",
		"ANT_MAINNET_1",
		"ANT_TESTNET_1",
		"ant_regtest_1",
		"",
	}
	for _, id := range foreignIDs {
		if ValidatePeer(id) {
			t.Fatalf("ValidatePeer must refuse foreign network id %q", id)
		}
	}
	if !ValidatePeer("ANT_REGTEST_1") {
		t.Fatal("ValidatePeer must accept ANT_REGTEST_1")
	}
}

// TestNegativeHandshakeRefusesOldLightningMagic is the negative
// handshake test at the peer magic layer. The exact peer magic used
// is the four byte AETHER peer prefix 0x41 0x4e 0x54 0x01, the ASCII
// bytes for ANT plus 0x01. A peer speaking the old Lightning wire is
// refused. The old wire markers tested here are the Bitcoin mainnet
// network magic 0xf9 0xbe 0xb4 0xd9, the Bitcoin testnet magic
// 0x0b 0x11 0x09 0x07, the Bitcoin signet magic 0x0a 0x03 0xcf 0x40,
// the first four ASCII bytes of the old Lightning Noise prologue
// string "Lightning", and the zero magic.
func TestNegativeHandshakeRefusesOldLightningMagic(t *testing.T) {
	t.Parallel()

	if !ValidateMagic([4]byte{0x41, 0x4e, 0x54, 0x01}) {
		t.Fatal("ValidateMagic must accept the AETHER peer magic 0x41 0x4e 0x54 0x01")
	}
	wrongMagics := [][4]byte{
		{0xf9, 0xbe, 0xb4, 0xd9},
		{0x0b, 0x11, 0x09, 0x07},
		{0x0a, 0x03, 0xcf, 0x40},
		{0x4c, 0x69, 0x67, 0x68},
		{0x00, 0x00, 0x00, 0x00},
	}
	for _, magic := range wrongMagics {
		if ValidateMagic(magic) {
			t.Fatalf("ValidateMagic must refuse foreign peer magic %x", magic)
		}
	}
}
