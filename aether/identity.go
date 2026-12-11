// Package aether defines the AETHER NETWORK identity for ANT.
//
// ANT is a template fork of LND for AETHER NETWORK, repo name ANT.
// The original LND code keeps its MIT license and copyright notices.
// This file is new AETHER code, written for ANT, and it is the single
// place where the AETHER network identity is defined.
//
// An ANT node only talks to another ANT node. A peer that does not
// present the AETHER network identifier is refused. No connection
// to the public Lightning Network is permitted in any test.
// Settlement is Bitcoin Core, regtest only. No mainnet funds.
package aether

// NetworkName is the full name of this network.
const NetworkName = "AETHER NETWORK"

// NetworkShort is the short name used in user facing text.
const NetworkShort = "AETHER"

// BinaryName is the daemon binary name.
const BinaryName = "ant"

// CLIName is the command line client binary name.
const CLIName = "antcli"

// NetworkID is the AETHER network identifier. A peer must present
// exactly this value or the connection is refused.
const NetworkID = "ANT_REGTEST_1"

// PeerMagic is the four byte AETHER peer prefix. It is distinct
// from any Lightning peer prefix and it marks AETHER traffic.
var PeerMagic = [4]byte{0x41, 0x4e, 0x54, 0x01}

// DefaultPeerPort is the AETHER peer port. LND used 9735.
const DefaultPeerPort = 19735

// DefaultRPCPort is the AETHER RPC port. LND used 10009.
const DefaultRPCPort = 11009

// DefaultRESTPort is the AETHER REST port. LND used 8080.
const DefaultRESTPort = 18080

// DefaultDataDir is the AETHER data directory name.
const DefaultDataDir = ".ant"

// DefaultLogFile is the AETHER log file name.
const DefaultLogFile = "ant.log"

// DefaultConfigFile is the AETHER config file name.
const DefaultConfigFile = "ant.conf"

// UserAgent is the AETHER user agent string.
const UserAgent = "ANT/0.21.99"

// Settlement is the settlement foundation for ANT.
const Settlement = "Bitcoin Core regtest"

// MainnetAllowed is false. ANT is regtest only.
const MainnetAllowed = false

// ValidatePeer returns true only when the peer presents the exact
// AETHER network identifier. Any other value, including an empty
// value and any Lightning network identifier, is refused.
func ValidatePeer(presentedID string) bool {
	return presentedID == NetworkID
}

// ValidateMagic returns true only when the peer magic matches the
// AETHER peer magic exactly.
func ValidateMagic(magic [4]byte) bool {
	return magic == PeerMagic
}

// IsAETHERPort returns true when a port is one of the AETHER
// default ports.
func IsAETHERPort(port int) bool {
	return port == DefaultPeerPort || port == DefaultRPCPort || port == DefaultRESTPort
}
