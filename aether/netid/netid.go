// Package netid holds the AETHER network identity fields that are
// bound into every peer handshake. It is a leaf package with no
// imports from the rest of the tree, so the transport package and
// the aether package can both use it without an import cycle. The
// aether package reexports these values under its own names. This
// package is the single source of truth for the values themselves.
package netid

// NetworkID is the AETHER network identifier. A peer whose handshake
// carries any other identifier is refused.
const NetworkID = "ANT_REGTEST_1"

// PeerMagic is the four byte AETHER peer magic. A peer whose
// handshake carries any other magic is refused.
var PeerMagic = [4]byte{0x41, 0x4e, 0x54, 0x01}

// UserAgent is the AETHER user agent string. A peer whose handshake
// carries any other user agent is refused, so changing this value
// partitions the peer network by design and must ship to every
// operator at once.
const UserAgent = "ANT/1.0.0"

// NoisePrologueService is the wire service name bound into every
// peer handshake. It is the first field of the Noise prologue.
const NoisePrologueService = "aether"

// PrologueFor builds the Noise handshake prologue for one network
// identity. The layout is the wire service name, a zero byte, the
// network identifier, a zero byte, the four peer magic bytes, a zero
// byte and the user agent string. Every field is mixed into the
// handshake digest before act one is authenticated, so a peer that
// differs in any field cannot produce an act one that an ANT
// responder accepts, and an ANT initiator cannot complete a handshake
// with a responder that differs in any field. The separation is
// cryptographic. No field is sent in clear text and no field can be
// stripped or rewritten by a third party on the path.
func PrologueFor(networkID string, magic [4]byte, userAgent string) []byte {
	prologue := make([]byte, 0, len(NoisePrologueService)+
		len(networkID)+len(magic)+len(userAgent)+3)
	prologue = append(prologue, NoisePrologueService...)
	prologue = append(prologue, 0)
	prologue = append(prologue, networkID...)
	prologue = append(prologue, 0)
	prologue = append(prologue, magic[:]...)
	prologue = append(prologue, 0)
	prologue = append(prologue, userAgent...)
	return prologue
}

// NoisePrologue returns the prologue for this network identity. The
// brontide handshake uses exactly these bytes for every peer
// connection, including watchtower client and server connections,
// because both dial and listen through the same brontide machine.
func NoisePrologue() []byte {
	return PrologueFor(NetworkID, PeerMagic, UserAgent)
}
