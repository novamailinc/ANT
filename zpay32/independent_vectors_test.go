package zpay32

import (
	"encoding/json"
	"os"
	"testing"

	"github.com/btcsuite/btcd/chaincfg/v2"
	"github.com/stretchr/testify/require"
)

// TestIndependentBech32Vectors pins the first three valid invoices
// from test-vectors/invoice-test.json exactly as checked independently
// by scripts/independent_vectors.py, Python standard library only.
// That script implements bech32 from BIP 173 itself and verifies the
// checksum and the ln HRP of each invoice without using this Go code.
// The independent check also established that these are the original
// BOLT 11 vectors, decoded by the test, not values recomputed under a
// BOAT tag. This test pins the invoice strings so a future change to
// the vectors fails here.
func TestIndependentBech32Vectors(t *testing.T) {
	t.Parallel()

	want := []string{
		"lnbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgq357wnc5r2ueh7ck6q93dj32dlqnls087fxdwk8qakdyafkq3yap9us6v52vjjsrvywa6rt52cm9r9zqt8r2t7mlcwspyetp5h2tztugp9lfyql",
		"lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7enxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh8nhedh8w27kyke0lp53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh",
		"lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpquwpc4curk03c9wlrswe78q4eyqc7d8d0xqzpu9qrsgqhtjpauu9ur7fw2thcl4y9vfvh4m9wlfyz2gem29g5ghe2aak2pm3ps8fdhtceqsaagty2vph7utlgj48u0ged6a337aewvraedendscp573dxr",
	}
	jsonData, err := os.ReadFile(boat11VectorFile)
	require.NoError(t, err)
	var vectors []boat11Vector
	require.NoError(t, json.Unmarshal(jsonData, &vectors))
	require.Len(t, vectors, 31)
	valid := 0
	for _, v := range vectors {
		if v.Valid {
			valid++
		}
	}
	require.Equal(t, 16, valid)
	for i, inv := range want {
		require.Equal(t, inv, vectors[i].Invoice)
		_, err := Decode(vectors[i].Invoice, &chaincfg.MainNetParams)
		require.NoError(t, err, "invoice %d must decode", i)
	}
}
