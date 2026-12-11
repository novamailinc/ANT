package ant

import (
	"github.com/btcsuite/btcd/chainhash/v2"
	"github.com/novamailinc/ant/lnwallet"
)

// sweeperWallet is a wrapper around the AetherWallet that implements the
// sweeper's Wallet interface.
type sweeperWallet struct {
	*lnwallet.AetherWallet
}

// newSweeperWallet creates a new sweeper wallet from the given
// AetherWallet.
func newSweeperWallet(w *lnwallet.AetherWallet) *sweeperWallet {
	return &sweeperWallet{
		AetherWallet: w,
	}
}

// CancelRebroadcast cancels the rebroadcast of the given transaction.
func (s *sweeperWallet) CancelRebroadcast(txid chainhash.Hash) {
	// For neutrino, we don't config the rebroadcaster for the wallet as it
	// manages the rebroadcasting logic in neutrino itself.
	if s.Cfg.Rebroadcaster != nil {
		s.Cfg.Rebroadcaster.MarkAsConfirmed(txid)
	}
}
