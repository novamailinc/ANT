package commands

import (
	"flag"
	"strings"
	"testing"

	"github.com/novamailinc/ant/aether"
	"github.com/stretchr/testify/require"
	"github.com/urfave/cli"
)

// networkGuardContext builds a command context whose global network
// flag carries the given value, plus the path flags extractPathArgs
// reads after the guard.
func networkGuardContext(network string) *cli.Context {
	globalSet := flag.NewFlagSet("antcli", flag.ContinueOnError)
	globalSet.String("network", network, "")
	globalSet.String("antdir", DefaultAntDir, "")
	globalSet.String("macaroonpath", "", "")
	globalSet.String("tlscertpath", defaultTLSCertPath, "")

	app := cli.NewApp()
	parent := cli.NewContext(app, globalSet, nil)
	set := flag.NewFlagSet("command", flag.ContinueOnError)

	return cli.NewContext(app, set, parent)
}

// TestCLINetworkGuardRefusesEveryNonRegtestNetwork proves the command
// line client refuses mainnet, testnet, testnet4, simnet and signet in
// both places that read the network flag, and accepts regtest.
func TestCLINetworkGuardRefusesEveryNonRegtestNetwork(t *testing.T) {
	t.Setenv(aether.MainnetAuthorizationEnv, "")

	for _, network := range []string{
		"mainnet", "testnet", "testnet4", "simnet", "signet",
	} {
		ctx := networkGuardContext(network)

		_, _, err := extractPathArgs(ctx)
		require.Error(t, err, network)
		require.Contains(t, err.Error(), "ANT is regtest only:")
		require.Contains(t, err.Error(), "is refused")

		_, err = networkParams(ctx)
		require.Error(t, err, network)
		require.Contains(t, err.Error(), "ANT is regtest only:")
	}

	ctx := networkGuardContext("regtest")
	_, macPath, err := extractPathArgs(ctx)
	require.NoError(t, err)
	require.True(t, strings.Contains(macPath, "regtest"))

	params, err := networkParams(ctx)
	require.NoError(t, err)
	require.Equal(t, "regtest", params.Name)
}
