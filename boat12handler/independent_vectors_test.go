package boat12handler

import (
	"encoding/hex"
	"testing"

	"github.com/novamailinc/ant/keychain"
	"github.com/stretchr/testify/require"
)

// TestIndependentPathIDKey asserts the BOAT 12 path id key against the
// value derived independently of this Go code by
// scripts/independent_vectors.py, Python standard library only. The
// script implements secp256k1 itself, derives the node secret point
// from tag "boat12/node-secret-point", runs ECDH with the test key
// seed bytes 01 through 20, hashes the compressed shared point with
// SHA256, and tagged hashes the result with tag "boat12/path-id".
// It prints shared secret
// f20605bc2fa5621c46cc4263ba41ec9573a2265af76b5b271c894e5bc83c2773
// and path id key
// d18919ce2a2bde660426583b03bbe5cf48939875afd79afda5d75154bead8999.
// This test pins those independent values.
func TestIndependentPathIDKey(t *testing.T) {
	t.Parallel()

	key, err := DerivePathIDKey(&keychain.PrivKeyECDH{PrivKey: testKey(t)})
	require.NoError(t, err)
	require.Equal(t,
		"d18919ce2a2bde660426583b03bbe5cf48939875afd79afda5d75154bead8999",
		hex.EncodeToString(key.key[:]),
		"independent path id key from scripts/independent_vectors.py")
}
