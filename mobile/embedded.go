// Package antmobile runs the ANT node inside the Android app process.
//
// The node is built with gomobile bind into an Android archive and the
// archive is packaged inside the APK, so the phone runs its own node.
// There is no pairing step and no credential for the person to paste.
// The daemon writes its own admin macaroon inside the private app data
// directory after wallet creation, and this package reads that file
// only to attach it to loopback requests inside the same process. The
// macaroon value never crosses this package boundary, never reaches
// Dart, and is never shown or logged.
//
// The chain backend is neutrino, the light client, so the phone does
// not store the full chain. The network is regtest in this build. The
// generated configuration names regtest explicitly and names every
// other network as off, and the daemon network guard refuses mainnet
// and every other network before any listener starts. A regtest peer
// address can be supplied by the harness that launches the app. That
// address is configuration for the node only and is never rendered in
// the wallet interface.
//
// Every exported function uses only the types gomobile can bind:
// strings, booleans, 64 bit integers and errors. Call it from a
// background thread in Kotlin and forward the JSON text to Flutter
// through a platform channel. Nothing in this package logs request
// bodies or responses, because wallet creation bodies carry the
// password and the recovery words.
package antmobile

import (
	"bytes"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/novamailinc/ant"
	"github.com/novamailinc/ant/signal"
)

const (
	networkName = "regtest"
	backendName = "neutrino"

	maxBodyBytes     = 1 << 20
	maxResponseBytes = 4 << 20

	startTimeout = 120 * time.Second
	stopTimeout  = 60 * time.Second
	callTimeout  = 180 * time.Second
)

// nodeState is the one running node. Android runs one wallet, so this
// package is a singleton by design.
type nodeState struct {
	dataDir     string
	restAddr    string
	interceptor signal.Interceptor
	done        chan error
}

var (
	mu      sync.Mutex
	current *nodeState
)

// Version returns the embedded node API version as JSON text.
func Version() string {
	return `{"api":1,"network":"regtest","backend":"neutrino"}`
}

// IsRunning reports whether the embedded node is running.
func IsRunning() bool {
	mu.Lock()
	defer mu.Unlock()
	return current != nil
}

// Start starts the embedded node in dataDir and waits until the
// loopback REST service answers the wallet state route.
//
// dataDir must be an absolute path inside private app storage, for
// example the directory returned by getFilesDir in Android.
// neutrinoPeer is an optional regtest chain peer in host and port
// form, supplied by the test harness. Pass an empty string when no
// chain peer is known yet. The node still starts, the wallet can be
// created, and identity, balance and address routes answer. Chain
// sync, channel funding and payments need a reachable peer.
//
// Start blocks, so call it from a background thread. Calling Start
// while the node is already running returns the current status.
func Start(dataDir string, neutrinoPeer string) (string, error) {
	mu.Lock()
	defer mu.Unlock()

	if current != nil {
		return statusJSONLocked()
	}

	if err := validateDataDir(dataDir); err != nil {
		return "", err
	}
	if err := validateNeutrinoPeer(neutrinoPeer); err != nil {
		return "", err
	}
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return "", fmt.Errorf("create node data directory: %w", err)
	}

	rpcPort, err := freeLoopbackPort()
	if err != nil {
		return "", err
	}
	restPort, err := freeLoopbackPort()
	if err != nil {
		return "", err
	}

	configPath := filepath.Join(dataDir, "ant.conf")
	configText := buildConfig(dataDir, rpcPort, restPort, neutrinoPeer)
	if err := os.WriteFile(configPath, []byte(configText), 0o600); err != nil {
		return "", fmt.Errorf("write node configuration: %w", err)
	}

	interceptor, err := signal.Intercept()
	if err != nil {
		return "", fmt.Errorf("start node signal handling: %w", err)
	}

	// LoadConfig reads the process arguments. Point it at the
	// generated configuration and nothing else, so no caller supplied
	// flag can select another network or another backend.
	savedArgs := os.Args
	os.Args = []string{"ant", "--configfile=" + configPath}
	loadedConfig, err := ant.LoadConfig(interceptor)
	os.Args = savedArgs
	if err != nil {
		interceptor.RequestShutdown()
		return "", fmt.Errorf("load node configuration: %w", err)
	}

	state := &nodeState{
		dataDir:     dataDir,
		restAddr:    net.JoinHostPort("127.0.0.1", strconv.Itoa(restPort)),
		interceptor: interceptor,
		done:        make(chan error, 1),
	}
	implCfg := loadedConfig.ImplementationConfig(interceptor)
	go func() {
		state.done <- ant.Main(
			loadedConfig, ant.ListenerCfg{}, implCfg, interceptor,
		)
	}()
	current = state

	if err := waitForWalletStateLocked(state); err != nil {
		interceptor.RequestShutdown()
		select {
		case <-state.done:
		case <-time.After(stopTimeout):
		}
		current = nil
		return "", err
	}

	return statusJSONLocked()
}

// Stop shuts the embedded node down gracefully and waits for the
// daemon to finish writing its databases. Starting again in the same
// process is attempted by Start, but the supported Android lifecycle
// is one node start per app process. After Stop, recycle the process
// before the next Start so every daemon subsystem begins clean.
func Stop() error {
	mu.Lock()
	defer mu.Unlock()

	if current == nil {
		return nil
	}
	state := current
	state.interceptor.RequestShutdown()
	select {
	case err := <-state.done:
		current = nil
		if err != nil {
			return fmt.Errorf("node stopped with error: %w", err)
		}
		return nil
	case <-time.After(stopTimeout):
		return errors.New("node did not stop in time")
	}
}

// Status returns running state plus wallet state as JSON text. It
// contains no credential and no recovery material.
func Status() (string, error) {
	mu.Lock()
	defer mu.Unlock()
	return statusJSONLocked()
}

func statusJSONLocked() (string, error) {
	status := map[string]any{
		"running":      current != nil,
		"network":      networkName,
		"backend":      backendName,
		"restLoopback": "",
		"walletState":  "",
	}
	if current != nil {
		status["restLoopback"] = current.restAddr
		if body, err := callLocked("GET", "/v1/state", ""); err == nil {
			var parsed map[string]any
			if json.Unmarshal([]byte(body), &parsed) == nil {
				if value, ok := parsed["state"].(string); ok {
					status["walletState"] = value
				}
			}
		}
	}
	encoded, err := json.Marshal(status)
	if err != nil {
		return "", err
	}
	return string(encoded), nil
}

// Call sends one allowlisted loopback REST request to the embedded
// node and returns the JSON response text. The admin macaroon is read
// from private storage and attached here, inside Go, for every route
// except the wallet creation and unlock routes that run before a
// macaroon exists. Routes outside the wallet surface are refused, so
// this bridge can never bake a macaroon, stop the daemon, or reach an
// arbitrary local service. Bodies and responses are never logged.
func Call(method string, path string, bodyJSON string) (string, error) {
	mu.Lock()
	defer mu.Unlock()
	return callLocked(method, path, bodyJSON)
}

func callLocked(method string, path string, bodyJSON string) (string, error) {
	if current == nil {
		return "", errors.New("node is not running")
	}
	method = strings.ToUpper(strings.TrimSpace(method))
	if len(bodyJSON) > maxBodyBytes {
		return "", errors.New("request body is too large")
	}
	needsMacaroon, err := routeAllowed(method, path)
	if err != nil {
		return "", err
	}

	client, err := loopbackClient(current.dataDir)
	if err != nil {
		return "", err
	}

	var body io.Reader
	if bodyJSON != "" {
		if !json.Valid([]byte(bodyJSON)) {
			return "", errors.New("request body is not valid JSON")
		}
		body = bytes.NewReader([]byte(bodyJSON))
	}

	requestURL := "https://" + current.restAddr + path
	request, err := http.NewRequest(method, requestURL, body)
	if err != nil {
		return "", errors.New("build node request failed")
	}
	request.Header.Set("Content-Type", "application/json")

	if needsMacaroon {
		macaroonHex, err := readAdminMacaroonHex(current.dataDir)
		if err != nil {
			return "", err
		}
		request.Header.Set("Grpc-Metadata-macaroon", macaroonHex)
	}

	response, err := client.Do(request)
	if err != nil {
		return "", errors.New("node did not answer on loopback")
	}
	defer response.Body.Close()

	payload, err := io.ReadAll(io.LimitReader(response.Body, maxResponseBytes))
	if err != nil {
		return "", errors.New("read node response failed")
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return "", fmt.Errorf("node refused the request with status %d: %s",
			response.StatusCode, safeErrorMessage(payload))
	}
	if len(payload) == 0 {
		return "{}", nil
	}
	return string(payload), nil
}

// safeErrorMessage extracts the daemon message field for display. It
// never echoes a request body, so a password or recovery words in a
// refused wallet request cannot come back through an error.
func safeErrorMessage(payload []byte) string {
	var parsed map[string]any
	if json.Unmarshal(payload, &parsed) == nil {
		for _, key := range []string{"message", "error"} {
			if value, ok := parsed[key].(string); ok && value != "" {
				if len(value) > 300 {
					value = value[:300]
				}
				return value
			}
		}
	}
	return "no detail from node"
}

// routeAllowed is the complete wallet surface exposed to Flutter. The
// boolean result says whether the route needs the internal macaroon.
func routeAllowed(method string, path string) (bool, error) {
	if path == "" || strings.ContainsAny(path, "\\\r\n\t ") ||
		strings.Contains(path, "..") {
		return false, errors.New("node route is not allowed")
	}
	parsed, err := url.Parse(path)
	if err != nil || parsed.Scheme != "" || parsed.Host != "" ||
		!strings.HasPrefix(parsed.Path, "/v1/") &&
			!strings.HasPrefix(parsed.Path, "/v2/") {
		return false, errors.New("node route is not allowed")
	}
	route := method + " " + parsed.Path

	// Wallet creation and unlock run before any macaroon exists.
	openRoutes := map[string]bool{
		"GET /v1/state":         true,
		"GET /v1/genseed":       true,
		"POST /v1/initwallet":   true,
		"POST /v1/unlockwallet": true,
	}
	if openRoutes[route] {
		return false, nil
	}

	authedRoutes := map[string]bool{
		"GET /v1/getinfo":            true,
		"GET /v1/balance/blockchain": true,
		"GET /v1/balance/channels":   true,
		"GET /v1/newaddress":         true,
		"GET /v1/peers":              true,
		"POST /v1/peers":             true,
		"GET /v1/channels":           true,
		"POST /v1/channels":          true,
		"GET /v1/channels/pending":   true,
		"GET /v1/channels/backup":    true,
		"POST /v1/invoices":          true,
		"GET /v1/invoices":           true,
		"POST /v2/router/send":       true,
		"GET /v1/transactions":       true,
		"POST /v1/transactions":      true,
		"POST /v1/transactions/fee":  true,
		"GET /v1/payments":           true,
		"GET /v2/watchtower/client":  true,
	}
	if authedRoutes[route] {
		return true, nil
	}

	// Channel close and invoice decode carry one identifier in the
	// path. Accept only the exact shapes the wallet uses.
	if method == "DELETE" && strings.HasPrefix(parsed.Path, "/v1/channels/") {
		parts := strings.Split(strings.TrimPrefix(parsed.Path, "/v1/channels/"), "/")
		if len(parts) == 2 && isHex(parts[0], 64) && isDecimal(parts[1]) {
			return true, nil
		}
	}
	if method == "GET" && strings.HasPrefix(parsed.Path, "/v1/payreq/") {
		invoice := strings.TrimPrefix(parsed.Path, "/v1/payreq/")
		if invoice != "" && !strings.Contains(invoice, "/") {
			return true, nil
		}
	}

	return false, errors.New("node route is not allowed")
}

func isHex(value string, length int) bool {
	if len(value) != length {
		return false
	}
	_, err := hex.DecodeString(value)
	return err == nil
}

func isDecimal(value string) bool {
	if value == "" {
		return false
	}
	_, err := strconv.ParseUint(value, 10, 32)
	return err == nil
}

// loopbackClient trusts only the certificate the daemon generated in
// private storage. There is no option to skip verification.
func loopbackClient(dataDir string) (*http.Client, error) {
	certPath := filepath.Join(dataDir, "tls.cert")
	certPEM, err := os.ReadFile(certPath)
	if err != nil {
		return nil, errors.New("node certificate is not ready yet")
	}
	pool := x509.NewCertPool()
	if !pool.AppendCertsFromPEM(certPEM) {
		return nil, errors.New("node certificate could not be read")
	}
	transport := &http.Transport{
		TLSClientConfig: &tls.Config{
			RootCAs:    pool,
			ServerName: "127.0.0.1",
			MinVersion: tls.VersionTLS12,
		},
		DisableKeepAlives: true,
	}
	return &http.Client{Transport: transport, Timeout: callTimeout}, nil
}

// readAdminMacaroonHex reads the macaroon the daemon generated inside
// private storage. The value is used for one loopback header and is
// never returned, stored in Dart, shown, or logged.
func readAdminMacaroonHex(dataDir string) (string, error) {
	path := filepath.Join(
		dataDir, "data", "chain", "bitcoin", networkName, "admin.macaroon",
	)
	raw, err := os.ReadFile(path)
	if err != nil || len(raw) == 0 {
		return "", errors.New("wallet is not ready yet")
	}
	return hex.EncodeToString(raw), nil
}

func waitForWalletStateLocked(state *nodeState) error {
	deadline := time.Now().Add(startTimeout)
	for time.Now().Before(deadline) {
		select {
		case err := <-state.done:
			// Put the result back so Stop and diagnostics see the
			// same outcome, then report the startup failure.
			state.done <- err
			if err != nil {
				return fmt.Errorf("node exited during start: %w", err)
			}
			return errors.New("node exited during start")
		default:
		}
		if body, err := callLocked("GET", "/v1/state", ""); err == nil {
			var parsed map[string]any
			if json.Unmarshal([]byte(body), &parsed) == nil {
				if value, ok := parsed["state"].(string); ok &&
					value != "" && value != "WAITING_TO_START" {
					return nil
				}
			}
		}
		time.Sleep(250 * time.Millisecond)
	}
	return errors.New("node did not become ready in time")
}

func freeLoopbackPort() (int, error) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, fmt.Errorf("reserve loopback port: %w", err)
	}
	defer listener.Close()
	return listener.Addr().(*net.TCPAddr).Port, nil
}

func validateDataDir(dataDir string) error {
	if dataDir == "" || !filepath.IsAbs(dataDir) ||
		strings.ContainsAny(dataDir, "\r\n\x00") {
		return errors.New("node data directory must be an absolute private path")
	}
	return nil
}

func validateNeutrinoPeer(peer string) error {
	if peer == "" {
		return nil
	}
	if strings.ContainsAny(peer, " \t\r\n\x00") {
		return errors.New("chain peer address is not valid")
	}
	host, portText, err := net.SplitHostPort(peer)
	if err != nil || host == "" {
		return errors.New("chain peer address is not valid")
	}
	port, err := strconv.Atoi(portText)
	if err != nil || port < 1 || port > 65535 {
		return errors.New("chain peer address is not valid")
	}
	return nil
}

// buildConfig writes the whole node configuration. It lives in
// private storage, is regenerated on every start, and is never shown
// in the interface. Every network except regtest is named as off, so
// flipping one value by hand trips the daemon network guard instead
// of quietly moving the wallet to another network.
func buildConfig(dataDir string, rpcPort int, restPort int, neutrinoPeer string) string {
	var b strings.Builder
	b.WriteString("; ANT embedded node configuration. Written automatically.\n")
	b.WriteString("[Application Options]\n")
	fmt.Fprintf(&b, "antdir=%s\n", dataDir)
	b.WriteString("alias=ANTAndroid\n")
	b.WriteString("nolisten=1\n")
	b.WriteString("nobootstrap=true\n")
	fmt.Fprintf(&b, "rpclisten=127.0.0.1:%d\n", rpcPort)
	fmt.Fprintf(&b, "restlisten=127.0.0.1:%d\n", restPort)
	b.WriteString("noseedbackup=false\n")
	b.WriteString("debuglevel=info\n")
	b.WriteString("maxbackoff=2s\n")
	b.WriteString("\n[Bitcoin]\n")
	b.WriteString("bitcoin.regtest=true\n")
	b.WriteString("bitcoin.mainnet=false\n")
	b.WriteString("bitcoin.testnet=false\n")
	b.WriteString("bitcoin.testnet4=false\n")
	b.WriteString("bitcoin.simnet=false\n")
	b.WriteString("bitcoin.signet=false\n")
	b.WriteString("bitcoin.node=neutrino\n")
	b.WriteString("\n[Neutrino]\n")
	if neutrinoPeer != "" {
		fmt.Fprintf(&b, "neutrino.connect=%s\n", neutrinoPeer)
	}
	b.WriteString("neutrino.persistfilters=true\n")
	b.WriteString("\n[Autopilot]\n")
	b.WriteString("autopilot.active=false\n")
	return b.String()
}

// The typed wrappers below are the wallet API surface for Flutter.
// Each one returns the daemon JSON text. Amounts are satoshis.

// WalletState returns the wallet state before or after unlock.
func WalletState() (string, error) {
	return Call("GET", "/v1/state", "")
}

// GenSeed asks the node for fresh recovery words. The words return to
// the caller for the one secure backup screen only. This package
// never logs them and never stores a copy.
func GenSeed() (string, error) {
	return Call("GET", "/v1/genseed", "")
}

// InitWallet creates the wallet from the password and the recovery
// words as a JSON array of strings. Neither value is logged.
func InitWallet(password string, wordsJSON string) (string, error) {
	var words []string
	if err := json.Unmarshal([]byte(wordsJSON), &words); err != nil ||
		len(words) != 24 {
		return "", errors.New("recovery words are not complete")
	}
	body, err := json.Marshal(map[string]any{
		"wallet_password":      base64.StdEncoding.EncodeToString([]byte(password)),
		"cipher_seed_mnemonic": words,
		"stateless_init":       false,
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/initwallet", string(body))
}

// UnlockWallet unlocks an existing wallet. The password is not logged.
func UnlockWallet(password string) (string, error) {
	body, err := json.Marshal(map[string]any{
		"wallet_password": base64.StdEncoding.EncodeToString([]byte(password)),
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/unlockwallet", string(body))
}

// GetInfo returns identity, alias, chain height and peer counts.
func GetInfo() (string, error) {
	return Call("GET", "/v1/getinfo", "")
}

// WalletBalance returns the on chain wallet balance.
func WalletBalance() (string, error) {
	return Call("GET", "/v1/balance/blockchain", "")
}

// ChannelBalance returns the balance held in channels.
func ChannelBalance() (string, error) {
	return Call("GET", "/v1/balance/channels", "")
}

// NewAddress returns a fresh receive address.
func NewAddress() (string, error) {
	return Call("GET", "/v1/newaddress?type=WITNESS_PUBKEY_HASH", "")
}

// AddInvoice creates a payment request for amountSat satoshis.
func AddInvoice(amountSat int64, memo string) (string, error) {
	if amountSat <= 0 {
		return "", errors.New("amount must be above zero")
	}
	body, err := json.Marshal(map[string]any{
		"value":   strconv.FormatInt(amountSat, 10),
		"memo":    memo,
		"expiry":  "3600",
		"private": false,
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/invoices", string(body))
}

// DecodeInvoice decodes a payment request for the review screen.
func DecodeInvoice(invoice string) (string, error) {
	if invoice == "" || strings.ContainsAny(invoice, "/\\ \t\r\n") {
		return "", errors.New("payment request is not valid")
	}
	return Call("GET", "/v1/payreq/"+url.PathEscape(invoice), "")
}

// PayInvoice pays a payment request with a fee ceiling in satoshis.
func PayInvoice(invoice string, feeLimitSat int64) (string, error) {
	if invoice == "" || feeLimitSat < 0 {
		return "", errors.New("payment request is not valid")
	}
	body, err := json.Marshal(map[string]any{
		"payment_request":     invoice,
		"timeout_seconds":     60,
		"fee_limit_sat":       strconv.FormatInt(feeLimitSat, 10),
		"allow_self_payment":  false,
		"no_inflight_updates": true,
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v2/router/send", string(body))
}

// SendCoins sends an on chain payment and returns the transaction id.
func SendCoins(address string, amountSat int64) (string, error) {
	if address == "" || amountSat <= 0 {
		return "", errors.New("address and amount are required")
	}
	body, err := json.Marshal(map[string]any{
		"addr":     address,
		"amount":   strconv.FormatInt(amountSat, 10),
		"send_all": false,
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/transactions", string(body))
}

// ConnectPeer connects to an ANT peer by identity key and host.
func ConnectPeer(pubkey string, host string) (string, error) {
	if !isHex(pubkey, 66) || host == "" ||
		strings.ContainsAny(host, " \t\r\n") {
		return "", errors.New("peer identity and host are required")
	}
	body, err := json.Marshal(map[string]any{
		"addr":    map[string]any{"pubkey": pubkey, "host": host},
		"perm":    true,
		"timeout": "30",
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/peers", string(body))
}

// ListPeers returns connected ANT peers.
func ListPeers() (string, error) {
	return Call("GET", "/v1/peers", "")
}

// ListChannels returns open channels.
func ListChannels() (string, error) {
	return Call("GET", "/v1/channels", "")
}

// OpenChannel opens a channel to a connected peer. The amount and
// fee review happens on the native screen before this is called.
func OpenChannel(pubkey string, amountSat int64) (string, error) {
	if !isHex(pubkey, 66) || amountSat <= 0 {
		return "", errors.New("peer identity and amount are required")
	}
	body, err := json.Marshal(map[string]any{
		"node_pubkey_string":   pubkey,
		"local_funding_amount": strconv.FormatInt(amountSat, 10),
		"push_sat":             "0",
		"private":              false,
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/channels", string(body))
}

// CloseChannel closes one channel by funding transaction and output.
func CloseChannel(fundingTxid string, outputIndex int64, force bool) (string, error) {
	if !isHex(fundingTxid, 64) || outputIndex < 0 {
		return "", errors.New("channel point is not valid")
	}
	path := fmt.Sprintf("/v1/channels/%s/%d?force=%t",
		fundingTxid, outputIndex, force)
	return Call("DELETE", path, "")
}

// EstimateFee returns the fee estimate for an on chain payment.
func EstimateFee(address string, amountSat int64) (string, error) {
	if address == "" || amountSat <= 0 {
		return "", errors.New("address and amount are required")
	}
	body, err := json.Marshal(map[string]any{
		"addr":   address,
		"amount": strconv.FormatInt(amountSat, 10),
	})
	if err != nil {
		return "", err
	}
	return Call("POST", "/v1/transactions/fee", string(body))
}

// Watchtower reports whether a watchtower is registered.
func Watchtower() (string, error) {
	body, err := Call("GET", "/v2/watchtower/client", "")
	if err != nil {
		return `{"registered":false}`, nil
	}
	var parsed struct {
		Towers []json.RawMessage `json:"towers"`
	}
	registered := json.Unmarshal([]byte(body), &parsed) == nil &&
		len(parsed.Towers) > 0
	encoded, _ := json.Marshal(map[string]any{"registered": registered})
	return string(encoded), nil
}

// ChannelBackup reports whether a channel backup exists. The backup
// payload itself never crosses this boundary.
func ChannelBackup() (string, error) {
	body, err := Call("GET", "/v1/channels/backup", "")
	if err != nil {
		return `{"available":false}`, nil
	}
	var parsed struct {
		Backup struct {
			Payload string `json:"multi_chan_backup"`
		} `json:"multi_chan_backup"`
	}
	available := json.Unmarshal([]byte(body), &parsed) == nil &&
		parsed.Backup.Payload != ""
	encoded, _ := json.Marshal(map[string]any{"available": available})
	return string(encoded), nil
}

// Activity merges chain transactions, payments and settled invoices
// into one newest first list for the wallet interface.
func Activity() (string, error) {
	type item struct {
		Title          string `json:"title"`
		AmountSats     int64  `json:"amountSats"`
		TimeMs         int64  `json:"timeMs"`
		Status         string `json:"status"`
		IsChannelEvent bool   `json:"isChannelEvent"`
	}
	items := []item{}

	txBody, err := Call("GET", "/v1/transactions", "")
	if err != nil {
		return "", err
	}
	var txs struct {
		Transactions []struct {
			Amount        json.Number `json:"amount"`
			Confirmations json.Number `json:"num_confirmations"`
			TimeStamp     json.Number `json:"time_stamp"`
		} `json:"transactions"`
	}
	if json.Unmarshal([]byte(txBody), &txs) == nil {
		for _, tx := range txs.Transactions {
			amount, _ := tx.Amount.Int64()
			confirmations, _ := tx.Confirmations.Int64()
			stamp, _ := tx.TimeStamp.Int64()
			title := "Received"
			if amount < 0 {
				title = "Sent"
			}
			status := "Pending"
			if confirmations > 0 {
				status = "Confirmed"
			}
			items = append(items, item{title, amount, stamp * 1000, status, false})
		}
	}

	if payBody, err := Call(
		"GET", "/v1/payments?include_incomplete=true&max_payments=100&reversed=true", "",
	); err == nil {
		var payments struct {
			Payments []struct {
				Status         string      `json:"status"`
				ValueSat       json.Number `json:"value_sat"`
				CreationTimeNs json.Number `json:"creation_time_ns"`
			} `json:"payments"`
		}
		if json.Unmarshal([]byte(payBody), &payments) == nil {
			for _, payment := range payments.Payments {
				if payment.Status != "SUCCEEDED" {
					continue
				}
				value, _ := payment.ValueSat.Int64()
				created, _ := payment.CreationTimeNs.Int64()
				items = append(items, item{
					"Sent", -value, created / 1000000, "Instant", false,
				})
			}
		}
	}

	if invBody, err := Call(
		"GET", "/v1/invoices?num_max_invoices=100&reversed=true", "",
	); err == nil {
		var invoices struct {
			Invoices []struct {
				Settled    bool        `json:"settled"`
				AmtPaidSat json.Number `json:"amt_paid_sat"`
				SettleDate json.Number `json:"settle_date"`
			} `json:"invoices"`
		}
		if json.Unmarshal([]byte(invBody), &invoices) == nil {
			for _, invoice := range invoices.Invoices {
				if !invoice.Settled {
					continue
				}
				value, _ := invoice.AmtPaidSat.Int64()
				settled, _ := invoice.SettleDate.Int64()
				items = append(items, item{
					"Received", value, settled * 1000, "Instant", false,
				})
			}
		}
	}

	sort.Slice(items, func(i, j int) bool { return items[i].TimeMs > items[j].TimeMs })
	encoded, err := json.Marshal(map[string]any{"items": items})
	if err != nil {
		return "", err
	}
	return string(encoded), nil
}

var longHexPattern = regexp.MustCompile(`[0-9a-fA-F]{40,}`)

// NodeLogs returns the newest scrubbed daemon log lines for the
// Advanced screen. Lines that mention credentials are dropped and
// long hex values are redacted, so identity keys, transaction ids
// and any credential shaped text stay out of the interface.
func NodeLogs(maxLines int64) (string, error) {
	mu.Lock()
	defer mu.Unlock()
	if current == nil {
		return `{"lines":[]}`, nil
	}
	if maxLines < 1 {
		maxLines = 120
	}
	if maxLines > 500 {
		maxLines = 500
	}
	path := filepath.Join(
		current.dataDir, "logs", "bitcoin", networkName, "ant.log",
	)
	raw, err := os.ReadFile(path)
	if err != nil {
		return `{"lines":[]}`, nil
	}
	all := strings.Split(string(raw), "\n")
	lines := []string{}
	for _, line := range all {
		lower := strings.ToLower(line)
		if strings.Contains(lower, "macaroon") ||
			strings.Contains(lower, "mnemonic") ||
			strings.Contains(lower, "password") ||
			strings.Contains(lower, "seed") {
			continue
		}
		line = strings.TrimSpace(longHexPattern.ReplaceAllString(line, "[redacted]"))
		if line != "" {
			lines = append(lines, line)
		}
	}
	if int64(len(lines)) > maxLines {
		lines = lines[int64(len(lines))-maxLines:]
	}
	encoded, err := json.Marshal(map[string]any{"lines": lines})
	if err != nil {
		return "", err
	}
	return string(encoded), nil
}
