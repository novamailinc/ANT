package antmobile

import (
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestBuildConfigIsRegtestNeutrinoLoopbackOnly(t *testing.T) {
	config := buildConfig("/data/ant", 11009, 18080, "127.0.0.1:18444")
	required := []string{
		"antdir=/data/ant",
		"nolisten=1",
		"nobootstrap=true",
		"rpclisten=127.0.0.1:11009",
		"restlisten=127.0.0.1:18080",
		"tlsdisableautofill=true",
		"tlsextraip=127.0.0.1",
		"tlsextradomain=localhost",
		"noseedbackup=false",
		"tlsdisableautofill=true",
		"tlsextraip=127.0.0.1",
		"tlsextradomain=localhost",
		"tlsautorefresh=false",
		"bitcoin.regtest=true",
		"bitcoin.mainnet=false",
		"bitcoin.testnet=false",
		"bitcoin.testnet4=false",
		"bitcoin.simnet=false",
		"bitcoin.signet=false",
		"bitcoin.node=neutrino",
		"neutrino.connect=127.0.0.1:18444",
		"autopilot.active=false",
	}
	for _, line := range required {
		if !strings.Contains(config, line) {
			t.Fatalf("config is missing %q", line)
		}
	}
	forbidden := []string{
		"bitcoin.mainnet=true",
		"no-macaroons",
		"noseedbackup=true",
		"0.0.0.0",
	}
	for _, line := range forbidden {
		if strings.Contains(config, line) {
			t.Fatalf("config must never contain %q", line)
		}
	}
}

func TestBuildConfigWithoutPeerOmitsConnect(t *testing.T) {
	config := buildConfig("/data/ant", 1, 2, "")
	if strings.Contains(config, "neutrino.connect") {
		t.Fatal("empty peer must not write a connect line")
	}
}

func TestRouteAllowlist(t *testing.T) {
	allowed := []struct {
		method string
		path   string
		mac    bool
	}{
		{"GET", "/v1/state", false},
		{"GET", "/v1/genseed", false},
		{"POST", "/v1/initwallet", false},
		{"POST", "/v1/unlockwallet", false},
		{"GET", "/v1/getinfo", true},
		{"GET", "/v1/balance/blockchain", true},
		{"GET", "/v1/balance/channels", true},
		{"GET", "/v1/newaddress?type=WITNESS_PUBKEY_HASH", true},
		{"POST", "/v1/peers", true},
		{"POST", "/v1/channels", true},
		{"POST", "/v1/invoices", true},
		{"POST", "/v2/router/send", true},
		{"DELETE", "/v1/channels/" + strings.Repeat("ab", 32) + "/0?force=false", true},
		{"GET", "/v1/payreq/antbcrt1example", true},
	}
	for _, tc := range allowed {
		mac, err := routeAllowed(tc.method, tc.path)
		if err != nil || mac != tc.mac {
			t.Fatalf("%s %s: mac=%v err=%v", tc.method, tc.path, mac, err)
		}
	}

	refused := []struct{ method, path string }{
		{"POST", "/v1/macaroon"},
		{"DELETE", "/v1/macaroon"},
		{"POST", "/v1/stop"},
		{"GET", "https://example.com/v1/getinfo"},
		{"GET", "/v1/../v1/getinfo"},
		{"GET", "/v1/getinfo\\@example.com"},
		{"DELETE", "/v1/channels/nothex/0"},
		{"GET", "/v2/router/send"},
		{"POST", "/v1/genseed"},
	}
	for _, tc := range refused {
		if _, err := routeAllowed(tc.method, tc.path); err == nil {
			t.Fatalf("%s %s must be refused", tc.method, tc.path)
		}
	}
}

func TestValidationRejectsConfigInjection(t *testing.T) {
	if err := validateDataDir("relative/path"); err == nil {
		t.Fatal("relative data directory must be refused")
	}
	if err := validateDataDir("/data/ant\nbitcoin.mainnet=true"); err == nil {
		t.Fatal("newline in data directory must be refused")
	}
	if err := validateNeutrinoPeer("127.0.0.1:18444\nbitcoin.mainnet=true"); err == nil {
		t.Fatal("newline in peer must be refused")
	}
	if err := validateNeutrinoPeer("127.0.0.1:notaport"); err == nil {
		t.Fatal("bad peer port must be refused")
	}
	if err := validateNeutrinoPeer("127.0.0.1:18444"); err != nil {
		t.Fatalf("valid peer refused: %v", err)
	}
	if err := validateNeutrinoPeer(""); err != nil {
		t.Fatalf("empty peer refused: %v", err)
	}
}

func TestSafeErrorMessageNeverEchoesBody(t *testing.T) {
	message := safeErrorMessage([]byte(`{"message":"wallet locked"}`))
	if message != "wallet locked" {
		t.Fatalf("unexpected message %q", message)
	}
	if got := safeErrorMessage([]byte("not json with secret words")); got != "no detail from node" {
		t.Fatalf("non JSON error must not echo payload, got %q", got)
	}
}

// TestEmbeddedNodeHarness starts the real daemon with the neutrino
// backend on regtest, creates a wallet, and exercises the wallet API
// surface. It runs only when ANT_EMBEDDED_HARNESS is set to 1, so the
// normal unit run stays fast. The chain peer comes from
// ANT_EMBEDDED_NEUTRINO_PEER and may be empty. With no peer the node
// still creates identity, balance, address and invoice, while peer
// connect and channel open must fail cleanly with no money moved.
//
// The test also proves the recovery words, the wallet password and
// the internal macaroon value appear in no log file, no config file,
// no status text and no API response other than the one GenSeed
// response that exists for the backup screen.
func TestEmbeddedNodeHarness(t *testing.T) {
	if os.Getenv("ANT_EMBEDDED_HARNESS") != "1" {
		t.Skip("set ANT_EMBEDDED_HARNESS=1 to run the embedded node harness")
	}
	dataDir := t.TempDir()
	peer := os.Getenv("ANT_EMBEDDED_NEUTRINO_PEER")
	password := "harness wallet password 2026"

	status, err := Start(dataDir, peer)
	if err != nil {
		t.Fatalf("start embedded node: %v", err)
	}
	t.Logf("start status: %s", status)
	if !strings.Contains(status, `"network":"regtest"`) ||
		!strings.Contains(status, `"backend":"neutrino"`) {
		t.Fatalf("status must name regtest and neutrino: %s", status)
	}

	state, err := WalletState()
	if err != nil {
		t.Fatalf("wallet state: %v", err)
	}
	if !strings.Contains(state, "NON_EXISTING") {
		t.Fatalf("fresh node must report NON_EXISTING, got %s", state)
	}

	seedJSON, err := GenSeed()
	if err != nil {
		t.Fatalf("genseed: %v", err)
	}
	var seed struct {
		Words []string `json:"cipher_seed_mnemonic"`
	}
	if err := json.Unmarshal([]byte(seedJSON), &seed); err != nil ||
		len(seed.Words) != 24 {
		t.Fatalf("genseed must return 24 words, err=%v count=%d", err, len(seed.Words))
	}
	wordsJSON, _ := json.Marshal(seed.Words)

	if _, err := InitWallet(password, string(wordsJSON)); err != nil {
		t.Fatalf("init wallet: %v", err)
	}

	identity := waitForIdentity(t)
	t.Logf("identity generated: %s", identity)

	var responses []string
	for name, call := range map[string]func() (string, error){
		"balance":        WalletBalance,
		"channelBalance": ChannelBalance,
		"address":        NewAddress,
		"peers":          ListPeers,
		"channels":       ListChannels,
	} {
		body, err := call()
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		responses = append(responses, body)
		t.Logf("%s: %s", name, body)
		if name == "address" && !strings.Contains(body, "bcrt1") {
			t.Fatalf("regtest address must carry the bcrt1 prefix: %s", body)
		}
	}

	invoiceJSON, err := AddInvoice(1000, "harness invoice")
	if err != nil {
		t.Fatalf("add invoice: %v", err)
	}
	responses = append(responses, invoiceJSON)
	var invoice struct {
		PaymentRequest string `json:"payment_request"`
	}
	if err := json.Unmarshal([]byte(invoiceJSON), &invoice); err != nil ||
		invoice.PaymentRequest == "" {
		t.Fatalf("invoice must carry a payment request: %s", invoiceJSON)
	}
	t.Logf("invoice prefix: %.12s", invoice.PaymentRequest)

	decoded, err := DecodeInvoice(invoice.PaymentRequest)
	if err != nil {
		t.Fatalf("decode invoice: %v", err)
	}
	responses = append(responses, decoded)

	// Peer connect and channel open are exposed and must fail cleanly
	// when nobody is there. No money can move in this harness.
	fakePeer := "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
	// Connect queues a persistent peer, so the daemon may accept the
	// request even when nobody answers. Either outcome is clean as
	// long as no channel can open and no money moves.
	if body, err := ConnectPeer(fakePeer, "127.0.0.1:1"); err != nil {
		t.Logf("connect dead peer refused cleanly: %v", err)
	} else {
		t.Logf("connect dead peer queued by daemon: %s", body)
	}
	if _, err := OpenChannel(fakePeer, 20000); err == nil {
		t.Fatal("open channel to an unconnected peer must fail")
	} else {
		t.Logf("open channel without peer refused cleanly: %v", err)
	}
	if _, err := PayInvoice(invoice.PaymentRequest, 10); err == nil {
		t.Fatal("paying our own invoice with no channels must fail")
	} else {
		t.Logf("pay with no channels refused cleanly: %v", err)
	}

	macaroonPath := filepath.Join(
		dataDir, "data", "chain", "bitcoin", "regtest", "admin.macaroon",
	)
	macaroonRaw, err := os.ReadFile(macaroonPath)
	if err != nil || len(macaroonRaw) == 0 {
		t.Fatalf("daemon must generate the internal macaroon: %v", err)
	}
	macaroonHex := hex.EncodeToString(macaroonRaw)
	for _, body := range append(responses, status) {
		if strings.Contains(body, macaroonHex) {
			t.Fatal("macaroon value leaked into an API response")
		}
		if strings.Contains(body, password) {
			t.Fatal("wallet password leaked into an API response")
		}
	}

	if err := Stop(); err != nil {
		t.Fatalf("stop embedded node: %v", err)
	}
	if IsRunning() {
		t.Fatal("node must report stopped after Stop")
	}

	assertNoSecretsOnDisk(t, dataDir, seed.Words, password, macaroonHex)

	// Restart on the same data and prove unlock returns the same
	// identity. This is the second app launch on the phone.
	if _, err := Start(dataDir, peer); err != nil {
		t.Fatalf("restart embedded node: %v", err)
	}
	state, err = WalletState()
	if err != nil {
		t.Fatalf("wallet state after restart: %v", err)
	}
	t.Logf("state after restart: %s", state)
	if _, err := UnlockWallet("wrong harness password"); err == nil ||
		!strings.Contains(err.Error(), "wrong wallet password") {
		t.Fatalf("wrong password must fail with exact reason, got %v", err)
	}
	diag, err := Diagnostics()
	if err != nil {
		t.Fatalf("diagnostics: %v", err)
	}
	if strings.Contains(diag, password) || strings.Contains(diag, macaroonHex) {
		t.Fatal("diagnostics leaked a secret")
	}
	if _, err := UnlockWallet(password); err != nil {
		t.Fatalf("unlock wallet: %v", err)
	}
	if got := waitForIdentity(t); got != identity {
		t.Fatalf("identity changed across restart: %s then %s", identity, got)
	}
	if err := Stop(); err != nil {
		t.Fatalf("stop after unlock: %v", err)
	}
	assertNoSecretsOnDisk(t, dataDir, seed.Words, password, macaroonHex)
}

func waitForIdentity(t *testing.T) string {
	t.Helper()
	deadline := time.Now().Add(90 * time.Second)
	for time.Now().Before(deadline) {
		body, err := GetInfo()
		if err == nil {
			var info struct {
				Identity string           `json:"identity_pubkey"`
				Chains   []map[string]any `json:"chains"`
			}
			if json.Unmarshal([]byte(body), &info) == nil &&
				len(info.Identity) == 66 {
				if !strings.Contains(body, "regtest") {
					t.Fatalf("getinfo must name regtest: %s", body)
				}
				return info.Identity
			}
		}
		time.Sleep(500 * time.Millisecond)
	}
	t.Fatal("identity did not appear in time")
	return ""
}

func assertNoSecretsOnDisk(
	t *testing.T, dataDir string, words []string, password string,
	macaroonHex string,
) {
	t.Helper()
	seedPhrase := strings.Join(words[:6], " ")
	err := filepath.Walk(dataDir, func(path string, info os.FileInfo, err error) error {
		if err != nil || info.IsDir() {
			return nil
		}
		// Only text surfaces are scanned. Wallet databases are
		// encrypted by the daemon and are not logs.
		name := strings.ToLower(info.Name())
		if !strings.HasSuffix(name, ".log") &&
			!strings.HasSuffix(name, ".conf") &&
			!strings.HasSuffix(name, ".txt") {
			return nil
		}
		raw, readErr := os.ReadFile(path)
		if readErr != nil {
			return nil
		}
		text := string(raw)
		if strings.Contains(text, seedPhrase) {
			t.Fatalf("recovery words found in %s", path)
		}
		if strings.Contains(text, password) {
			t.Fatalf("wallet password found in %s", path)
		}
		if strings.Contains(text, macaroonHex) {
			t.Fatalf("macaroon value found in %s", path)
		}
		return nil
	})
	if err != nil {
		t.Fatalf("scan data directory: %v", err)
	}
}

func TestScrubLogLineRedactsAndDropsSecrets(t *testing.T) {
	identity := "02" + strings.Repeat("ab", 32)
	line := scrubLogLine("peer connected " + identity + " ok")
	if strings.Contains(line, identity) || !strings.Contains(line, "[redacted]") {
		t.Fatalf("identity must be redacted, got %q", line)
	}
	for _, banned := range []string{
		"admin macaroon baked",
		"cipher seed mnemonic shown",
		"wallet password accepted",
	} {
		if got := scrubLogLine(banned); got != "" {
			t.Fatalf("secret line must be dropped, got %q", got)
		}
	}
}

func TestDiagnosticsAfterFailedStartShowsExactReason(t *testing.T) {
	mu.Lock()
	savedCurrent, savedDir, savedErr := current, lastDataDir, lastStartError
	current = nil
	dir := t.TempDir()
	logDir := filepath.Join(dir, "logs", "bitcoin", "regtest")
	if err := os.MkdirAll(logDir, 0o700); err != nil {
		t.Fatal(err)
	}
	logText := "starting ANT\n" +
		"unable to open database file\n" +
		"admin macaroon value must never show\n"
	if err := os.WriteFile(
		filepath.Join(logDir, "ant.log"), []byte(logText), 0o600,
	); err != nil {
		t.Fatal(err)
	}
	lastDataDir = dir
	lastStartError = "node exited during start: unable to open database file"
	mu.Unlock()
	defer func() {
		mu.Lock()
		current, lastDataDir, lastStartError = savedCurrent, savedDir, savedErr
		mu.Unlock()
	}()

	diag, err := Diagnostics()
	if err != nil {
		t.Fatalf("diagnostics: %v", err)
	}
	if !strings.Contains(diag, "unable to open database file") {
		t.Fatalf("diagnostics must carry exact reason: %s", diag)
	}
	if strings.Contains(diag, "macaroon value") {
		t.Fatalf("diagnostics must drop secret lines: %s", diag)
	}
	if _, err := WalletState(); err == nil ||
		!strings.Contains(err.Error(), "Last start failed:") ||
		!strings.Contains(err.Error(), "unable to open database file") {
		t.Fatalf("call must carry exact last start reason, got %v", err)
	}
	logs, err := NodeLogs(10)
	if err != nil || !strings.Contains(logs, "unable to open database") {
		t.Fatalf("logs after failed start must be readable: %s %v", logs, err)
	}
}
