package ant

import (
	"fmt"

	"github.com/novamailinc/ant/aether"
	"github.com/novamailinc/ant/lncfg"
)

// validateNetworkSelection refuses every daemon network selection
// except regtest. No flag at all is accepted because ValidateConfig
// defaults that case to regtest. Mainnet, testnet, testnet4, simnet
// and signet are refused here, before any directory is created and
// before any listener or chain backend is started. The exact mainnet
// refusal message is preserved from the earlier guard. The future
// mainnet path needs both gates described in the aether package, and
// neither gate is enabled in a default build.
func validateNetworkSelection(chain *lncfg.Chain) error {
	if chain == nil {
		return fmt.Errorf("ANT is regtest only: missing chain " +
			"configuration, use --bitcoin.regtest")
	}

	selected := []struct {
		name string
		on   bool
	}{
		{"mainnet", chain.MainNet},
		{"testnet", chain.TestNet3},
		{"testnet4", chain.TestNet4},
		{"simnet", chain.SimNet},
		{"signet", chain.SigNet},
	}

	for _, network := range selected {
		if !network.on {
			continue
		}

		if err := aether.ValidateNetworkName(network.name); err != nil {
			return err
		}
	}

	return nil
}
