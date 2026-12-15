package ant

import (
	"testing"

	"github.com/novamailinc/ant/aether"
	"github.com/novamailinc/ant/chainreg"
	"github.com/novamailinc/ant/lncfg"
	"github.com/novamailinc/ant/signal"
	"github.com/stretchr/testify/require"
)

// TestValidateNetworkSelectionRefusesEveryNonRegtestNetwork proves the
// daemon guard refuses mainnet, testnet, testnet4, simnet and signet
// with the exact plain messages, and accepts regtest plus the empty
// selection that defaults to regtest.
func TestValidateNetworkSelectionRefusesEveryNonRegtestNetwork(t *testing.T) {
	t.Setenv(aether.MainnetAuthorizationEnv, "")

	refused := []struct {
		name  string
		chain *lncfg.Chain
		want  string
	}{
		{
			"mainnet", &lncfg.Chain{MainNet: true},
			"ANT is regtest only: mainnet is refused, use --bitcoin.regtest",
		},
		{
			"testnet", &lncfg.Chain{TestNet3: true},
			"ANT is regtest only: testnet is refused, use --bitcoin.regtest",
		},
		{
			"testnet4", &lncfg.Chain{TestNet4: true},
			"ANT is regtest only: testnet4 is refused, use --bitcoin.regtest",
		},
		{
			"simnet", &lncfg.Chain{SimNet: true},
			"ANT is regtest only: simnet is refused, use --bitcoin.regtest",
		},
		{
			"signet", &lncfg.Chain{SigNet: true},
			"ANT is regtest only: signet is refused, use --bitcoin.regtest",
		},
		{
			"mainnet with regtest",
			&lncfg.Chain{MainNet: true, RegTest: true},
			"ANT is regtest only: mainnet is refused, use --bitcoin.regtest",
		},
	}

	for _, tc := range refused {
		t.Run(tc.name, func(t *testing.T) {
			err := validateNetworkSelection(tc.chain)
			require.Error(t, err)
			require.Equal(t, tc.want, err.Error())
		})
	}

	require.NoError(t, validateNetworkSelection(
		&lncfg.Chain{RegTest: true},
	))
	require.NoError(t, validateNetworkSelection(&lncfg.Chain{}))
	require.Error(t, validateNetworkSelection(nil))
}

// TestValidateConfigRefusesNonRegtestBeforeSideEffects proves the real
// config entry point refuses each network. The guard runs first in
// ValidateConfig, so these calls need no parsers and create nothing.
func TestValidateConfigRefusesNonRegtestBeforeSideEffects(t *testing.T) {
	t.Setenv(aether.MainnetAuthorizationEnv, "")

	for _, mutate := range []func(*lncfg.Chain){
		func(c *lncfg.Chain) { c.MainNet = true },
		func(c *lncfg.Chain) { c.TestNet3 = true },
		func(c *lncfg.Chain) { c.TestNet4 = true },
		func(c *lncfg.Chain) { c.SimNet = true },
		func(c *lncfg.Chain) { c.SigNet = true },
	} {
		cfg := DefaultConfig()
		mutate(cfg.Bitcoin)

		_, err := ValidateConfig(
			cfg, signal.Interceptor{}, nil, nil,
		)
		require.Error(t, err)
		require.Contains(t, err.Error(), "ANT is regtest only:")
		require.Contains(t, err.Error(), "is refused")
	}
}

// TestDefaultConfigIsRegtest proves the preserved default. No network
// flag means regtest parameters, and the default chain selection has
// no refused network switched on.
func TestDefaultConfigIsRegtest(t *testing.T) {
	cfg := DefaultConfig()

	require.False(t, cfg.Bitcoin.MainNet)
	require.False(t, cfg.Bitcoin.TestNet3)
	require.False(t, cfg.Bitcoin.TestNet4)
	require.False(t, cfg.Bitcoin.SimNet)
	require.False(t, cfg.Bitcoin.SigNet)
	require.Equal(
		t, chainreg.BitcoinRegTestNetParams.Name,
		cfg.ActiveNetParams.Name,
	)
	require.NoError(t, validateNetworkSelection(cfg.Bitcoin))
}
