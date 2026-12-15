package aether

import (
	"testing"

	"github.com/btcsuite/btcd/chaincfg/v2"
)

// TestMainnetParametersAreBitcoinParameters pins the current mainnet
// parameter set as review evidence. ANT settlement is Bitcoin, so the
// mainnet parameters are the Bitcoin mainnet parameters unchanged.
// That means the genesis block, the chain peer port and the address
// prefixes are Bitcoin values, while the ANT peer port and the antbc
// invoice prefix are the AETHER layer values. Any future change to
// this set must update this test in the same change, with the reason
// recorded, so the parameter set can never drift silently.
func TestMainnetParametersAreBitcoinParameters(t *testing.T) {
	params := chaincfg.MainNetParams

	if params.Name != "mainnet" {
		t.Fatalf("mainnet name %q, want mainnet", params.Name)
	}
	if params.GenesisHash.String() !=
		"000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f" {
		t.Fatalf("mainnet genesis %s", params.GenesisHash)
	}
	if params.DefaultPort != "8333" {
		t.Fatalf("mainnet chain port %q, want 8333", params.DefaultPort)
	}
	if params.Bech32HRPSegwit != "bc" {
		t.Fatalf("mainnet bech32 part %q, want bc",
			params.Bech32HRPSegwit)
	}
	if "ant"+params.Bech32HRPSegwit != "antbc" {
		t.Fatalf("mainnet invoice prefix %q, want antbc",
			"ant"+params.Bech32HRPSegwit)
	}
	if params.PubKeyHashAddrID != 0x00 {
		t.Fatalf("mainnet pubkey address byte %#x, want 0x00",
			params.PubKeyHashAddrID)
	}
	if params.ScriptHashAddrID != 0x05 {
		t.Fatalf("mainnet script address byte %#x, want 0x05",
			params.ScriptHashAddrID)
	}
	if params.PrivateKeyID != 0x80 {
		t.Fatalf("mainnet private key byte %#x, want 0x80",
			params.PrivateKeyID)
	}
	if DefaultPeerPort != 19735 {
		t.Fatalf("ANT peer port %d, want 19735", DefaultPeerPort)
	}
	if len(params.DNSSeeds) == 0 {
		t.Fatal("mainnet chain parameters carry no DNS seeds")
	}
}

// TestRegtestParametersPinTheDefaultNetwork pins the network ANT
// actually runs today, including the antbcrt invoice prefix.
func TestRegtestParametersPinTheDefaultNetwork(t *testing.T) {
	params := chaincfg.RegressionNetParams

	if params.Name != "regtest" {
		t.Fatalf("regtest name %q, want regtest", params.Name)
	}
	if params.GenesisHash.String() !=
		"0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206" {
		t.Fatalf("regtest genesis %s", params.GenesisHash)
	}
	if params.DefaultPort != "18444" {
		t.Fatalf("regtest chain port %q, want 18444", params.DefaultPort)
	}
	if params.Bech32HRPSegwit != "bcrt" {
		t.Fatalf("regtest bech32 part %q, want bcrt",
			params.Bech32HRPSegwit)
	}
	if "ant"+params.Bech32HRPSegwit != "antbcrt" {
		t.Fatalf("regtest invoice prefix %q, want antbcrt",
			"ant"+params.Bech32HRPSegwit)
	}
	if params.PubKeyHashAddrID != 111 {
		t.Fatalf("regtest pubkey address byte %d, want 111",
			params.PubKeyHashAddrID)
	}
	if params.ScriptHashAddrID != 196 {
		t.Fatalf("regtest script address byte %d, want 196",
			params.ScriptHashAddrID)
	}
}
