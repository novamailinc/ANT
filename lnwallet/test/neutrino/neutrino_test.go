package neutrino_test

import (
	"testing"

	lnwallettest "github.com/novamailinc/ant/lnwallet/test"
)

// TestAetherWallet tests AetherWallet powered by neutrino against our
// suite of interface tests.
func TestAetherWallet(t *testing.T) {
	lnwallettest.TestAetherWallet(t, "neutrino")
}
