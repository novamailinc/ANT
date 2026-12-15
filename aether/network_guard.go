package aether

import (
	"fmt"
	"os"
	"strings"
)

// MainnetAuthorizationEnv names the environment variable that a future
// authorized mainnet build will also require. Setting it in a default
// build changes nothing. It is an acknowledgement gate for a future
// operator decision. It is not a secret and it is not a substitute for
// a recorded operator authorization.
const MainnetAuthorizationEnv = "ANT_MAINNET_AUTHORIZATION"

// MainnetAuthorizationValue is the exact acknowledgement value that a
// future authorized mainnet build will require in
// MainnetAuthorizationEnv. The build gate and this acknowledgement must
// both be present. Either one alone still refuses mainnet.
const MainnetAuthorizationValue = "ANT MAINNET AUTHORIZED BY OPERATOR"

// MainnetAuthorized reports whether both future mainnet gates are
// present. The first gate is the explicit build tag named
// ant_mainnet_authorized. The second gate is the exact operator
// acknowledgement in MainnetAuthorizationEnv. A default build never
// passes the first gate, so a default build never authorizes mainnet.
func MainnetAuthorized(buildAuthorized bool, acknowledgement string) bool {
	return buildAuthorized &&
		acknowledgement == MainnetAuthorizationValue
}

// mainnetAuthorizedNow reads the current build gate and the current
// operator acknowledgement.
func mainnetAuthorizedNow() bool {
	return MainnetAuthorized(
		MainnetBuildAuthorized, os.Getenv(MainnetAuthorizationEnv),
	)
}

// ValidateNetworkName refuses every network except regtest. Mainnet is
// refused unless both future gates in MainnetAuthorized are present.
// Testnet, testnet4, simnet and signet are refused in every build,
// including a future authorized mainnet build, because no operator
// decision has ever approved those networks for ANT. An empty name is
// accepted here because the daemon treats no network flag as regtest.
// Callers that need a concrete name must apply that default first.
func ValidateNetworkName(name string) error {
	return validateNetworkName(name, mainnetAuthorizedNow())
}

func validateNetworkName(name string, mainnetAuthorized bool) error {
	switch strings.ToLower(strings.TrimSpace(name)) {
	case "", "regtest":
		return nil

	case "mainnet":
		if mainnetAuthorized {
			return nil
		}

		return fmt.Errorf("ANT is regtest only: mainnet is " +
			"refused, use --bitcoin.regtest")

	case "testnet", "testnet3":
		return fmt.Errorf("ANT is regtest only: testnet is " +
			"refused, use --bitcoin.regtest")

	case "testnet4":
		return fmt.Errorf("ANT is regtest only: testnet4 is " +
			"refused, use --bitcoin.regtest")

	case "simnet":
		return fmt.Errorf("ANT is regtest only: simnet is " +
			"refused, use --bitcoin.regtest")

	case "signet":
		return fmt.Errorf("ANT is regtest only: signet is " +
			"refused, use --bitcoin.regtest")

	default:
		return fmt.Errorf("unknown network: %v", name)
	}
}
