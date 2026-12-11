package bitcoind_test

import (
	"testing"

	lnwallettest "github.com/novamailinc/ant/lnwallet/test"
)

// TestAetherWalletBitcoindZMQ tests AetherWallet powered by bitcoind,
// using its ZMQ interface, against our suite of interface tests.
func TestAetherWalletBitcoindZMQ(t *testing.T) {
	lnwallettest.TestAetherWallet(t, "bitcoind")
}

// TestAetherWalletBitcoindRPCPolling tests AetherWallet powered by
// bitcoind, using its RPC interface, against our suite of interface tests.
func TestAetherWalletBitcoindRPCPolling(t *testing.T) {
	lnwallettest.TestAetherWallet(t, "bitcoind-rpc-polling")
}
