//go:build live

package brontide

import (
	"encoding/hex"
	"net"
	"os"
	"testing"
	"time"

	"github.com/btcsuite/btcd/btcec/v2"
	"github.com/novamailinc/ant/keychain"
	"github.com/stretchr/testify/require"
)

// TestNegativeHandshakeLive dials a running ANT node and sends it an act
// one built with the old Lightning Noise prologue "Lightning". The live
// node must refuse the handshake and close the connection. The node
// address comes from ANT_LIVE_PEER_ADDR, for example 127.0.0.1:19735.
// Run with: go test -tags=live -run TestNegativeHandshakeLive ./brontide/
func TestNegativeHandshakeLive(t *testing.T) {
	addr := os.Getenv("ANT_LIVE_PEER_ADDR")
	if addr == "" {
		t.Fatal("ANT_LIVE_PEER_ADDR is not set")
	}

	initiatorKeyBytes, err := hex.DecodeString("1111111111111111111111" +
		"111111111111111111111111111111111111111111")
	require.NoError(t, err)
	initiatorPriv, _ := btcec.PrivKeyFromBytes(initiatorKeyBytes)
	initiatorKeyECDH := &keychain.PrivKeyECDH{PrivKey: initiatorPriv}

	responderKeyBytes, err := hex.DecodeString("212121212121212121212121" +
		"2121212121212121212121212121212121212121")
	require.NoError(t, err)
	_, responderPub := btcec.PrivKeyFromBytes(responderKeyBytes)

	oldInitiator := &Machine{
		handshakeState: newHandshakeState(
			true, []byte("Lightning"), initiatorKeyECDH, responderPub,
		),
		ephemeralGen: ephemeralGen,
	}
	actOne, err := oldInitiator.GenActOne()
	require.NoError(t, err, "old Lightning initiator must produce act one bytes")
	t.Logf("sending old Lightning act one, %d bytes, to %s", len(actOne), addr)

	conn, err := net.DialTimeout("tcp", addr, 10*time.Second)
	require.NoError(t, err, "must be able to dial the live ANT peer port")
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(15 * time.Second))

	_, err = conn.Write(actOne[:])
	require.NoError(t, err, "must be able to write act one")

	buf := make([]byte, 1024)
	n, err := conn.Read(buf)
	if err == nil {
		t.Fatalf("live node answered the old Lightning handshake with %d bytes, it must refuse it", n)
	}
	t.Logf("live node refused the old Lightning handshake, read error: %v", err)
}
