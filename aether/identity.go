// Package aether defines the AETHER NETWORK identity for ANT.
//
// ANT is a template fork of LND for AETHER NETWORK, repo name ANT.
// The original ANT code keeps its MIT license and copyright notices.
// This file is new AETHER code, written for ANT. The identity fields
// that are bound into the peer handshake live in the netid leaf
// package so the transport can use them without an import cycle, and
// this package reexports them under the same names.
//
// An ANT node only talks to another ANT node. The network
// identifier, the peer magic and the user agent are bound into the
// Noise handshake prologue, so a peer that differs in any of them is
// refused during act one. No connection to the public Lightning
// Network is permitted in any test. Settlement is Bitcoin Core,
// regtest only. No mainnet funds.
package aether

import "github.com/novamailinc/ant/aether/netid"

// NetworkName is the full name of this network.
const NetworkName = "AETHER NETWORK"

// NetworkShort is the short name used in user facing text.
const NetworkShort = "AETHER"

// BinaryName is the daemon binary name.
const BinaryName = "ant"

// CLIName is the command line client binary name.
const CLIName = "antcli"

// NetworkID is the AETHER network identifier. It is bound into the
// Noise handshake prologue, so a peer with any other identifier is
// refused during act one. The value lives in the netid leaf package.
const NetworkID = netid.NetworkID

// PeerMagic is the four byte AETHER peer magic. It is bound into the
// Noise handshake prologue, so a peer with any other magic is
// refused during act one. The value lives in the netid leaf package.
// This name is a copy taken at startup and must be treated as read
// only. The handshake reads the netid value itself.
var PeerMagic = netid.PeerMagic

// DefaultPeerPort is the AETHER peer port. ANT used 9735.
const DefaultPeerPort = 19735

// DefaultRPCPort is the AETHER RPC port. ANT used 10009.
const DefaultRPCPort = 11009

// DefaultRESTPort is the AETHER REST port. ANT used 8080.
const DefaultRESTPort = 18080

// DefaultDataDir is the AETHER data directory name.
const DefaultDataDir = ".ant"

// DefaultLogFile is the AETHER log file name.
const DefaultLogFile = "ant.log"

// DefaultConfigFile is the AETHER config file name.
const DefaultConfigFile = "ant.conf"

// UserAgent is the AETHER user agent string. It is bound into the
// Noise handshake prologue, so a peer with any other user agent is
// refused during act one and changing it partitions the network by
// design. The value lives in the netid leaf package.
const UserAgent = netid.UserAgent

// Settlement is the settlement foundation for ANT.
const Settlement = "Bitcoin Core regtest"

// MainnetAllowed is false. ANT is regtest only in a default build.
// The live gate is MainnetBuildAuthorized plus the operator
// acknowledgement in network_guard.go. Both must be present before a
// future build could start on mainnet, and neither is enabled here.
const MainnetAllowed = false

// ValidatePeer returns true only when the peer presents the exact
// AETHER network identifier. Any other value, including an empty
// value and any AETHER network identifier, is refused.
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
