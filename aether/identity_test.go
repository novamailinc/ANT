package aether

import "testing"

func TestNetworkIDIsSet(t *testing.T) {
	if NetworkID == "" {
		t.Fatal("NetworkID must not be empty")
	}
	if NetworkID != "ANT_REGTEST_1" {
		t.Fatalf("NetworkID is %q, want ANT_REGTEST_1", NetworkID)
	}
}

func TestValidatePeerAcceptsOnlyAETHER(t *testing.T) {
	if !ValidatePeer("ANT_REGTEST_1") {
		t.Fatal("ValidatePeer must accept ANT_REGTEST_1")
	}
	for _, bad := range []string{"", "LND", "Lightning", "Lightning Network", "mainnet", "ANT_MAINNET_1", "ant_regtest_1"} {
		if ValidatePeer(bad) {
			t.Fatalf("ValidatePeer must refuse %q", bad)
		}
	}
}

func TestValidateMagic(t *testing.T) {
	if !ValidateMagic([4]byte{0x41, 0x4e, 0x54, 0x01}) {
		t.Fatal("ValidateMagic must accept the AETHER peer magic")
	}
	if ValidateMagic([4]byte{0x00, 0x00, 0x00, 0x00}) {
		t.Fatal("ValidateMagic must refuse zero magic")
	}
}

func TestPortsAreDistinctFromLND(t *testing.T) {
	if DefaultPeerPort == 9735 {
		t.Fatal("DefaultPeerPort must not be the LND peer port 9735")
	}
	if DefaultRPCPort == 10009 {
		t.Fatal("DefaultRPCPort must not be the LND RPC port 10009")
	}
	if DefaultRESTPort == 8080 {
		t.Fatal("DefaultRESTPort must not be the LND REST port 8080")
	}
	if DefaultPeerPort != 19735 || DefaultRPCPort != 11009 || DefaultRESTPort != 18080 {
		t.Fatalf("ports are %d %d %d, want 19735 11009 18080", DefaultPeerPort, DefaultRPCPort, DefaultRESTPort)
	}
	if !IsAETHERPort(19735) || !IsAETHERPort(11009) || !IsAETHERPort(18080) {
		t.Fatal("IsAETHERPort must accept all three AETHER ports")
	}
	if IsAETHERPort(9735) || IsAETHERPort(10009) || IsAETHERPort(8080) {
		t.Fatal("IsAETHERPort must refuse LND ports")
	}
}

func TestNamesAndFiles(t *testing.T) {
	if BinaryName != "ant" || CLIName != "antcli" {
		t.Fatalf("binary names are %q and %q, want ant and antcli", BinaryName, CLIName)
	}
	if DefaultDataDir != ".ant" || DefaultLogFile != "ant.log" || DefaultConfigFile != "ant.conf" {
		t.Fatalf("data names are %q %q %q", DefaultDataDir, DefaultLogFile, DefaultConfigFile)
	}
	if MainnetAllowed {
		t.Fatal("MainnetAllowed must be false, ANT is regtest only")
	}
	if Settlement != "Bitcoin Core regtest" {
		t.Fatalf("Settlement is %q", Settlement)
	}
}
