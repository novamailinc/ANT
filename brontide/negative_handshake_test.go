package brontide

import (
	"encoding/hex"
	"testing"

	"github.com/btcsuite/btcd/btcec/v2"
	"github.com/novamailinc/ant/keychain"
	"github.com/stretchr/testify/require"
)

// TestNegativeHandshakeOldLightningPrologueRefused is the live Noise
// level negative handshake test. The old Lightning wire used the
// Noise prologue string "Lightning". ANT uses the identity prologue
// from the netid package, which binds the wire service name, the
// network identifier, the peer magic and the user agent.
// An initiator speaking the old Lightning prologue must fail the
// handshake against an ANT responder, and the reverse direction must
// fail too. The exact error is recorded by the test run log.
func TestNegativeHandshakeOldLightningPrologueRefused(t *testing.T) {
	t.Parallel()

	initiatorKeyBytes, err := hex.DecodeString("1111111111111111111111" +
		"111111111111111111111111111111111111111111")
	require.NoError(t, err)
	initiatorPriv, _ := btcec.PrivKeyFromBytes(initiatorKeyBytes)
	initiatorKeyECDH := &keychain.PrivKeyECDH{PrivKey: initiatorPriv}

	responderKeyBytes, err := hex.DecodeString("212121212121212121212121" +
		"2121212121212121212121212121212121212121")
	require.NoError(t, err)
	responderPriv, responderPub := btcec.PrivKeyFromBytes(responderKeyBytes)
	responderKeyECDH := &keychain.PrivKeyECDH{PrivKey: responderPriv}

	// Old Lightning initiator against an ANT responder.
	oldInitiator := &Machine{
		handshakeState: newHandshakeState(
			true, []byte("Lightning"), initiatorKeyECDH, responderPub,
		),
		ephemeralGen: ephemeralGen,
	}
	antResponder := NewBrontideMachine(
		false, responderKeyECDH, nil,
	)
	actOne, err := oldInitiator.GenActOne()
	require.NoError(t, err, "old Lightning initiator must still produce act one bytes")
	err = antResponder.RecvActOne(actOne)
	if err == nil {
		t.Fatal("ANT responder must refuse act one from an old Lightning prologue initiator, got nil error")
	}
	t.Logf("old Lightning initiator refused by ANT responder, error: %v", err)

	// ANT initiator against an old Lightning responder.
	antInitiator := NewBrontideMachine(
		true, initiatorKeyECDH, responderPub,
	)
	oldResponder := &Machine{
		handshakeState: newHandshakeState(
			false, []byte("Lightning"), responderKeyECDH, nil,
		),
		ephemeralGen: ephemeralGen,
	}
	actOne, err = antInitiator.GenActOne()
	require.NoError(t, err, "ANT initiator must still produce act one bytes")
	err = oldResponder.RecvActOne(actOne)
	if err == nil {
		t.Fatal("old Lightning responder must refuse act one from an ANT initiator, got nil error")
	}
	t.Logf("ANT initiator refused by old Lightning responder, error: %v", err)
}
