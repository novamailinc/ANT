package zpay32

import (
	"testing"

	"github.com/btcsuite/btcd/chaincfg/v2"
	"github.com/stretchr/testify/require"
)

// TestBOAT11PinnedAntVector pins the BOAT 11 invoice human readable
// part decision. ANT invoices use ant plus the network part, for
// example antbc on mainnet parameters and antbcrt on regtest. The
// pinned vector below is the first BOAT 11 vector, regenerated under
// the ant prefix and resigned with the vector key. It is recomputed
// independently by scripts/independent_vectors.py. An old ln style
// invoice with the same body must be refused.
func TestBOAT11PinnedAntVector(t *testing.T) {
	t.Parallel()

	pinned := "antbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgqw46f94z3j9pnftfs06anknc557vmr7gnpraexmwlzj2csckjch5x3lpvgdwhgk24gsqgfe507wh2eln3z0s0a0pupql5x8lg95afgaspyap7sl"
	invoice, err := Decode(pinned, &chaincfg.MainNetParams)
	require.NoError(t, err)
	require.NotNil(t, invoice.PaymentHash)

	oldStyle := "lnbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgq357wnc5r2ueh7ck6q93dj32dlqnls087fxdwk8qakdyafkq3yap9us6v52vjjsrvywa6rt52cm9r9zqt8r2t7mlcwspyetp5h2tztugp9lfyql"
	_, err = Decode(oldStyle, &chaincfg.MainNetParams)
	require.Error(t, err)
	require.Contains(t, err.Error(), "prefix should be")
}
