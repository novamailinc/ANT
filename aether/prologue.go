package aether

import "github.com/novamailinc/ant/aether/netid"

// NoisePrologueService is the wire service name bound into every
// peer handshake. The value lives in the netid leaf package so the
// transport can use it without an import cycle.
const NoisePrologueService = netid.NoisePrologueService

// PrologueFor builds the Noise handshake prologue for one network
// identity. See netid.PrologueFor for the exact byte layout and the
// separation it provides.
func PrologueFor(networkID string, magic [4]byte, userAgent string) []byte {
	return netid.PrologueFor(networkID, magic, userAgent)
}

// NoisePrologue returns the prologue for this network identity. The
// brontide handshake uses exactly these bytes for every peer
// connection, including watchtower client and server connections,
// because both dial and listen through the same brontide machine.
// Changing the network identifier, the peer magic or the user agent
// therefore partitions the peer network by design.
func NoisePrologue() []byte {
	return netid.NoisePrologue()
}
