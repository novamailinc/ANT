package boat12

import (
	"encoding/hex"
	"testing"

	"github.com/stretchr/testify/require"
)

// TestIndependentSignatureDigest asserts the BOAT 12 signature digest
// against the value derived independently of this Go code by
// scripts/independent_vectors.py, Python standard library only. The
// script computes the tagged hash of tag
// "aetherinvoice_requestsignature" over the merkle root bytes
// 59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b
// and prints digest
// cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3.
// This test pins that independent value, not only the value the Go
// code produced.
func TestIndependentSignatureDigest(t *testing.T) {
	t.Parallel()

	merkle, err := hex.DecodeString("59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b")
	require.NoError(t, err)
	digest := taggedHash("aetherinvoice_requestsignature", merkle)
	require.Equal(t,
		"cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3",
		hex.EncodeToString(digest[:]),
		"independent digest from scripts/independent_vectors.py")

	oldDigest := taggedHash("lightninginvoice_requestsignature", merkle)
	require.NotEqual(t, digest, oldDigest,
		"old Lightning tag must give a different digest")
}
