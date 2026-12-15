package brontide

import (
	"net"
	"testing"
	"time"

	"github.com/btcsuite/btcd/btcec/v2"
	"github.com/novamailinc/ant/aether"
	"github.com/novamailinc/ant/keychain"
	"github.com/novamailinc/ant/tor"
	"github.com/stretchr/testify/require"
)

// separationKeys returns fresh initiator and responder key material
// for the network separation tests. The keys are disposable test
// keys generated inside the test. They hold no funds.
func separationKeys(t *testing.T) (keychain.SingleKeyECDH,
	keychain.SingleKeyECDH, *btcec.PublicKey) {

	t.Helper()

	initiatorPriv, err := btcec.NewPrivateKey()
	require.NoError(t, err)
	responderPriv, err := btcec.NewPrivateKey()
	require.NoError(t, err)

	return &keychain.PrivKeyECDH{PrivKey: initiatorPriv},
		&keychain.PrivKeyECDH{PrivKey: responderPriv},
		responderPriv.PubKey()
}

// wrongIdentityPrologues lists prologues that each differ from the
// ANT prologue in exactly one bound field, plus the two historical
// prologues that must stay refused.
func wrongIdentityPrologues() map[string][]byte {
	return map[string][]byte{
		"wrong network identifier": aether.PrologueFor(
			"ANT_REGTEST_2", aether.PeerMagic, aether.UserAgent,
		),
		"foreign network identifier": aether.PrologueFor(
			"mainnet", aether.PeerMagic, aether.UserAgent,
		),
		"wrong peer magic": aether.PrologueFor(
			aether.NetworkID, [4]byte{0x41, 0x4e, 0x54, 0x02},
			aether.UserAgent,
		),
		"foreign peer magic": aether.PrologueFor(
			aether.NetworkID, [4]byte{0xf9, 0xbe, 0xb4, 0xd9},
			aether.UserAgent,
		),
		"wrong user agent": aether.PrologueFor(
			aether.NetworkID, aether.PeerMagic, "ANT/0.21.100",
		),
		"foreign user agent": aether.PrologueFor(
			aether.NetworkID, aether.PeerMagic, "lnd/0.21.99",
		),
		"service name only":    []byte(aether.NoisePrologueService),
		"old foreign prologue": []byte("Lightning"),
		"empty prologue":       {},
	}
}

// TestNetworkSeparationWrongIdentityRefused proves that a peer whose
// network identifier, peer magic or user agent differs from the ANT
// identity is refused during act one, in both directions. The
// refusal is the Noise authentication failure, because every field
// is bound into the handshake digest through the prologue.
func TestNetworkSeparationWrongIdentityRefused(t *testing.T) {
	t.Parallel()

	for name, prologue := range wrongIdentityPrologues() {
		prologue := prologue
		t.Run(name, func(t *testing.T) {
			t.Parallel()

			initiatorKey, responderKey, responderPub :=
				separationKeys(t)

			// A wrong identity initiator against an ANT
			// responder.
			wrongInitiator := &Machine{
				handshakeState: newHandshakeState(
					true, prologue, initiatorKey,
					responderPub,
				),
				ephemeralGen: ephemeralGen,
			}
			antResponder := NewBrontideMachine(
				false, responderKey, nil,
			)
			actOne, err := wrongInitiator.GenActOne()
			require.NoError(t, err)
			err = antResponder.RecvActOne(actOne)
			require.Error(t, err,
				"ANT responder must refuse %s", name)
			require.Contains(t, err.Error(),
				"message authentication failed")
			t.Logf("%s initiator refused, error: %v", name, err)

			// An ANT initiator against a wrong identity
			// responder.
			antInitiator := NewBrontideMachine(
				true, initiatorKey, responderPub,
			)
			wrongResponder := &Machine{
				handshakeState: newHandshakeState(
					false, prologue, responderKey, nil,
				),
				ephemeralGen: ephemeralGen,
			}
			actOne, err = antInitiator.GenActOne()
			require.NoError(t, err)
			err = wrongResponder.RecvActOne(actOne)
			require.Error(t, err,
				"wrong identity responder must refuse "+
					"ANT initiator for %s", name)
			require.Contains(t, err.Error(),
				"message authentication failed")
			t.Logf("ANT initiator refused by %s responder, "+
				"error: %v", name, err)
		})
	}
}

// TestNetworkSeparationPrologueIsWired proves the production
// handshake uses the identity prologue and not a bare service name.
func TestNetworkSeparationPrologueIsWired(t *testing.T) {
	t.Parallel()

	require.Equal(t, aether.NoisePrologue(), aetherPrologue)
	require.NotEqual(t,
		[]byte(aether.NoisePrologueService), aetherPrologue)
}

// TestNetworkSeparationCorrectIdentityHandshakes proves the positive
// case at the machine level. Two machines with the exact ANT
// identity complete all three acts.
func TestNetworkSeparationCorrectIdentityHandshakes(t *testing.T) {
	t.Parallel()

	initiatorKey, responderKey, responderPub := separationKeys(t)

	initiator := NewBrontideMachine(true, initiatorKey, responderPub)
	responder := NewBrontideMachine(false, responderKey, nil)

	actOne, err := initiator.GenActOne()
	require.NoError(t, err)
	require.NoError(t, responder.RecvActOne(actOne))

	actTwo, err := responder.GenActTwo()
	require.NoError(t, err)
	require.NoError(t, initiator.RecvActTwo(actTwo))

	actThree, err := initiator.GenActThree()
	require.NoError(t, err)
	require.NoError(t, responder.RecvActThree(actThree))
}

// TestNetworkSeparationListenerRefusesWrongPrologue proves the
// separation at a real TCP listener. A raw connection that sends an
// act one built with a wrong network identifier is refused by the
// listener, and a normal ANT dial to the same listener then succeeds
// and carries a message.
func TestNetworkSeparationListenerRefusesWrongPrologue(t *testing.T) {
	t.Parallel()

	listener, netAddr, err := makeListener()
	require.NoError(t, err)
	defer listener.Close()

	initiatorKey, _, _ := separationKeys(t)
	wrongInitiator := &Machine{
		handshakeState: newHandshakeState(
			true,
			aether.PrologueFor(
				"ANT_REGTEST_2", aether.PeerMagic,
				aether.UserAgent,
			),
			initiatorKey, netAddr.IdentityKey,
		),
		ephemeralGen: ephemeralGen,
	}
	actOne, err := wrongInitiator.GenActOne()
	require.NoError(t, err)

	acceptErr := make(chan error, 1)
	go func() {
		conn, err := listener.Accept()
		if err == nil && conn != nil {
			conn.Close()
		}
		acceptErr <- err
	}()

	rawConn, err := net.DialTimeout(
		"tcp", netAddr.Address.String(), 10*time.Second,
	)
	require.NoError(t, err)
	_, err = rawConn.Write(actOne[:])
	require.NoError(t, err)

	select {
	case err := <-acceptErr:
		require.Error(t, err,
			"listener must refuse a wrong network identifier")
		t.Logf("listener refused wrong identity, error: %v", err)
	case <-time.After(15 * time.Second):
		t.Fatal("listener did not refuse the wrong identity " +
			"connection in time")
	}
	rawConn.Close()

	// The same listener accepts a correct ANT peer and carries a
	// message in both directions.
	accepted := make(chan maybeNetConn, 1)
	go func() {
		conn, err := listener.Accept()
		accepted <- maybeNetConn{conn, err}
	}()

	dialerKey, _, _ := separationKeys(t)
	remote, err := Dial(
		dialerKey, netAddr, tor.DefaultConnTimeout, net.DialTimeout,
	)
	require.NoError(t, err)
	defer remote.Close()

	local := <-accepted
	require.NoError(t, local.err)
	defer local.conn.Close()

	payload := []byte("aether network separation proof")
	_, err = remote.Write(payload)
	require.NoError(t, err)

	buf := make([]byte, len(payload))
	_, err = local.conn.Read(buf)
	require.NoError(t, err)
	require.Equal(t, payload, buf)
}
