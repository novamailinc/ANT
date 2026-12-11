package btcd_test

import (
	"testing"

	lnwallettest "github.com/novamailinc/ant/lnwallet/test"
)

// TestAetherWallet tests AetherWallet powered by btcd against our suite
// of interface tests.
func TestAetherWallet(t *testing.T) {
	lnwallettest.TestAetherWallet(t, "btcd")
}
