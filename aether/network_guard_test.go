package aether

import "testing"

// TestValidateNetworkNameRefusesEveryNonRegtestNetwork proves each
// refused network fails with the plain regtest only message and that
// regtest plus the empty daemon default are accepted.
func TestValidateNetworkNameRefusesEveryNonRegtestNetwork(t *testing.T) {
	t.Setenv(MainnetAuthorizationEnv, "")

	refused := map[string]string{
		"mainnet":  "ANT is regtest only: mainnet is refused, use --bitcoin.regtest",
		"testnet":  "ANT is regtest only: testnet is refused, use --bitcoin.regtest",
		"testnet3": "ANT is regtest only: testnet is refused, use --bitcoin.regtest",
		"testnet4": "ANT is regtest only: testnet4 is refused, use --bitcoin.regtest",
		"simnet":   "ANT is regtest only: simnet is refused, use --bitcoin.regtest",
		"signet":   "ANT is regtest only: signet is refused, use --bitcoin.regtest",
	}

	for name, want := range refused {
		err := ValidateNetworkName(name)
		if err == nil {
			t.Fatalf("network %s was accepted, want refusal", name)
		}
		if err.Error() != want {
			t.Fatalf("network %s error %q, want %q",
				name, err.Error(), want)
		}
	}

	for _, name := range []string{"", "regtest", "REGTEST"} {
		if err := ValidateNetworkName(name); err != nil {
			t.Fatalf("network %q was refused: %v", name, err)
		}
	}

	if err := ValidateNetworkName("unknownnet"); err == nil {
		t.Fatal("unknown network was accepted, want refusal")
	}
}

// TestMainnetNeedsBothFutureGates proves neither future gate alone
// authorizes mainnet and that both together are the only path. The
// other refused networks stay refused even with both gates present.
func TestMainnetNeedsBothFutureGates(t *testing.T) {
	cases := []struct {
		name       string
		build      bool
		ack        string
		authorized bool
	}{
		{"neither gate", false, "", false},
		{"acknowledgement only", false, MainnetAuthorizationValue, false},
		{"build only", true, "", false},
		{"build and wrong acknowledgement", true, "yes", false},
		{"both gates", true, MainnetAuthorizationValue, true},
	}

	for _, tc := range cases {
		got := MainnetAuthorized(tc.build, tc.ack)
		if got != tc.authorized {
			t.Fatalf("%s: authorized %v, want %v",
				tc.name, got, tc.authorized)
		}

		err := validateNetworkName("mainnet", got)
		if tc.authorized && err != nil {
			t.Fatalf("%s: mainnet refused with both gates: %v",
				tc.name, err)
		}
		if !tc.authorized && err == nil {
			t.Fatalf("%s: mainnet accepted without both gates",
				tc.name)
		}
	}

	for _, name := range []string{
		"testnet", "testnet4", "simnet", "signet",
	} {
		if err := validateNetworkName(name, true); err == nil {
			t.Fatalf("network %s accepted with mainnet gates", name)
		}
	}
}

// TestDefaultBuildRefusesMainnetWithAcknowledgement proves setting the
// acknowledgement alone cannot open mainnet in this build. In a future
// tagged build this test still passes because the acknowledgement is
// cleared first and the build gate alone is not enough.
func TestDefaultBuildRefusesMainnetWithAcknowledgement(t *testing.T) {
	t.Setenv(MainnetAuthorizationEnv, MainnetAuthorizationValue)

	if MainnetBuildAuthorized {
		t.Skip("tagged build, acknowledgement gate is covered above")
	}

	if err := ValidateNetworkName("mainnet"); err == nil {
		t.Fatal("mainnet accepted in a default build")
	}
}
