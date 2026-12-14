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
// checksum and the ant HRP of each invoice without using this Go code.
// The vectors were regenerated under the ant prefix and resigned
// with the vector key. This test pins the invoice strings so a
// future change to the vectors fails here.
func TestIndependentBech32Vectors(t *testing.T) {
	t.Parallel()

	want := []string{
		"antbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgqw46f94z3j9pnftfs06anknc557vmr7gnpraexmwlzj2csckjch5x3lpvgdwhgk24gsqgfe507wh2eln3z0s0a0pupql5x8lg95afgaspyap7sl",
		"antbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7enxv4jsxqzpu9qrsgqj8zalh7pjmy2g239zlu96gh7ls8da86qp88t8xwry3vslh25cztket6gmf2kwzmmkjw5v7443yjpgelt3d4u7394t4dn0thg403mxqqq4zsd26",
		"antbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpquwpc4curk03c9wlrswe78q4eyqc7d8d0xqzpu9qrsgq9z7jsltlhsgygwd4uhsz2en8w7tac6wl8dn2hvm92yc978pa3glnm4n5wmrqs7prqtxs88ruezlppt7xhkxhx6340xs3maz4suvjppgprwl9mq",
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
