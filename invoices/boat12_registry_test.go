package invoices_test

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"sync/atomic"
	"testing"
	"time"

	"github.com/btcsuite/btcd/chainhash/v2"
	"github.com/novamailinc/ant/boat12handler/envelope"
	"github.com/novamailinc/ant/clock"
	"github.com/novamailinc/ant/fn/v2"
	invpkg "github.com/novamailinc/ant/invoices"
	"github.com/novamailinc/ant/lntypes"
	"github.com/novamailinc/ant/lnwire"
	"github.com/novamailinc/ant/record"
	"github.com/novamailinc/ant/sqldb"
	"github.com/novamailinc/ant/sqldb/sqlc"
	"github.com/stretchr/testify/mock"
	"github.com/stretchr/testify/require"
)

// boat12Features are the features of a rebuilt BOAT 12 invoice.
var boat12Features = lnwire.NewFeatureVector(
	lnwire.NewRawFeatureVector(
		lnwire.MPPOptional, lnwire.PaymentAddrRequired,
		lnwire.TLVOnionPayloadRequired,
	),
	lnwire.Features,
)

// errTestOfferDisabled stands in for the handler's disabled-offer error.
var errTestOfferDisabled = errors.New("offer is disabled")

// errTestInvoiceExpired stands in for the handler's expired-envelope error.
var errTestInvoiceExpired = errors.New("invoice expired")

// fakeReconstructor rebuilds a fixed BOAT 12 invoice, as the handler's
// reconstructor does from a valid envelope. It refuses the invoice when its
// offer is disabled or when the invoice expired.
type fakeReconstructor struct {
	invoice  *invpkg.Invoice
	disabled atomic.Bool
	clock    clock.Clock
}

// ReconstructInvoice returns a copy of the fixed invoice, or refuses it when
// the offer is disabled or the invoice expired after its last second.
func (f *fakeReconstructor) ReconstructInvoice(context.Context, []byte,
	chainhash.Hash, lntypes.Hash) (*invpkg.Invoice, error) {

	if f.disabled.Load() {
		return nil, errTestOfferDisabled
	}

	expiry := f.invoice.CreationDate.Add(f.invoice.Terms.Expiry)
	if f.clock.Now().Unix() > expiry.Unix() {
		return nil, errTestInvoiceExpired
	}

	invoice := *f.invoice

	return &invoice, nil
}

// newBoat12RegistryContext creates a registry over a BOAT 12 enabled SQLite
// store with one offer, and a reconstructor for an invoice of that offer. The
// options change the registry config.
func newBoat12RegistryContext(t *testing.T,
	opts ...func(*invpkg.RegistryConfig)) (*testContext, *fakeReconstructor,
	lntypes.Preimage, chainhash.Hash) {

	t.Helper()

	db := sqldb.NewTestSqliteDB(t).BaseDB
	testClock := clock.NewTestClock(testTime)

	offerHash := [32]byte{0xaa}
	offerID, err := db.Queries.InsertOffer(
		t.Context(), sqlc.InsertOfferParams{
			Hash:      offerHash[:],
			Encoded:   "lno1test",
			CreatedAt: testTime,
		},
	)
	require.NoError(t, err)

	preimage := lntypes.Preimage{0x01, 0x02}
	pathID := chainhash.Hash{0x03}
	payerID := make([]byte, 33)
	payerID[0] = 0x02

	data := testRegistryEnvelope(payerID)
	data.OfferHash = fn.Some(offerHash)
	encoded, err := envelope.Encode(data)
	require.NoError(t, err)

	reconstructor := &fakeReconstructor{
		invoice: &invpkg.Invoice{
			CreationDate: testTime,
			Terms: invpkg.ContractTerm{
				Expiry:          time.Hour,
				PaymentPreimage: &preimage,
				PaymentAddr:     pathID,
				Value:           testInvoiceAmount,
				Features:        boat12Features,
			},
			IsBoat12:       true,
			Boat12Envelope: encoded,
			OfferID:        fn.Some(offerID),
			OfferHash:      offerHash[:],
			InvreqPayerID:  payerID,
		},
	}

	reconstructor.clock = testClock

	cfg := defaultRegistryConfig()
	cfg.Boat12Reconstructor = reconstructor
	for _, opt := range opts {
		opt(&cfg)
	}

	makeDB := func(*testing.T) (invpkg.InvoiceDB, *clock.TestClock) {
		executor := sqldb.NewTransactionExecutor(
			db, func(tx *sql.Tx) invpkg.SQLInvoiceQueries {
				return db.WithTx(tx)
			},
		)

		store := invpkg.NewSQLStore(executor, testClock)

		return store, testClock
	}

	return newTestContext(t, &cfg, makeDB), reconstructor, preimage,
		pathID
}

// testRegistryEnvelope returns the envelope data of the test invoice, without
// an offer hash.
func testRegistryEnvelope(payerID []byte) *envelope.Data {
	return &envelope.Data{
		PayerID:   [33]byte(payerID),
		CreatedAt: uint64(testTime.Unix()),
		Amount:    uint64(testInvoiceAmount),
	}
}

// notifyBoat12Shard sends one MPP shard of half the invoice amount to the
// registry.
func notifyBoat12Shard(t *testing.T, ctx *testContext,
	preimage lntypes.Preimage, pathID chainhash.Hash,
	htlcID uint64) (invpkg.HtlcResolution, chan interface{}) {

	t.Helper()

	return notifyBoat12Payload(
		t, ctx, preimage, boat12Payload(pathID, testInvoiceAmount),
		htlcID,
	)
}

// boat12Payload returns the payload of a shard that pays through the BOAT 12
// blinded path, for an MPP set of the given total.
func boat12Payload(pathID chainhash.Hash,
	total lnwire.MilliSatoshi) *mockPayload {

	return &mockPayload{
		mpp:          record.NewMPP(total, pathID),
		pathID:       &pathID,
		envelope:     []byte{0x01},
		totalAmtMsat: total,
	}
}

// notifyBoat12Payload sends one HTLC of half the invoice amount with the given
// payload to the registry.
func notifyBoat12Payload(t *testing.T, ctx *testContext,
	preimage lntypes.Preimage, payload *mockPayload,
	htlcID uint64) (invpkg.HtlcResolution, chan interface{}) {

	t.Helper()

	hodlChan := make(chan interface{}, 1)
	resolution, err := ctx.registry.NotifyExitHopHtlc(
		preimage.Hash(), testInvoiceAmount/2, testHtlcExpiry,
		testCurrentHeight, getCircuitKey(htlcID), hodlChan, nil,
		payload,
	)
	require.NoError(t, err)

	return resolution, hodlChan
}

// requireNoInvoice checks that the registry has no invoice for the hash.
func requireNoInvoice(t *testing.T, ctx *testContext, hash lntypes.Hash) {
	t.Helper()

	_, err := ctx.registry.LookupInvoice(t.Context(), hash)
	require.ErrorIs(t, err, invpkg.ErrInvoiceNotFound)
}

// restartBoat12Registry starts a new registry on the store of ctx, as a node
// restart does. The new registry has no memory set. The old registry keeps
// running, but the test sends it nothing more.
func restartBoat12Registry(t *testing.T, ctx *testContext,
	reconstructor *fakeReconstructor) *testContext {

	t.Helper()

	cfg := defaultRegistryConfig()
	cfg.Boat12Reconstructor = reconstructor

	return newTestContext(
		t, &cfg, func(*testing.T) (invpkg.InvoiceDB, *clock.TestClock) {
			return ctx.idb, ctx.clock
		},
	)
}

// subscribeAll returns a subscription to all invoice events of the registry.
func subscribeAll(t *testing.T,
	ctx *testContext) *invpkg.InvoiceSubscription {

	t.Helper()

	subscription, err := ctx.registry.SubscribeNotifications(
		t.Context(), 0, 0,
	)
	require.NoError(t, err)
	t.Cleanup(subscription.Cancel)

	return subscription
}

// receiveEvent waits for the next invoice event and fails the test on timeout.
func receiveEvent(t *testing.T, events chan *invpkg.Invoice) *invpkg.Invoice {
	t.Helper()

	select {
	case invoice := <-events:
		return invoice

	case <-time.After(testTimeout):
		t.Fatal("no invoice event")

		return nil
	}
}

// requireNoBoat12OpenEvent checks that the subscription got no Open event for
// a BOAT 12 invoice. It adds a BOAT 11 invoice as a marker and checks that the
// event of the marker is the next event of the subscription. A test can call
// it only once, because the marker has a fixed payment hash.
func requireNoBoat12OpenEvent(t *testing.T, ctx *testContext,
	subscription *invpkg.InvoiceSubscription) {

	t.Helper()

	_, err := ctx.registry.AddInvoice(
		t.Context(), newInvoice(t, false, false),
		testInvoicePaymentHash,
	)
	require.NoError(t, err)
	require.False(t, receiveEvent(t, subscription.NewInvoices).IsBoat12)
}

// requireHeld checks that the registry did not resolve the HTLC of the hodl
// channel yet. It does not wait, so it proves only that the calls before it
// sent no resolution.
func requireHeld(t *testing.T, hodlChan chan interface{}) {
	t.Helper()

	select {
	case <-hodlChan:
		t.Fatal("held HTLC was resolved")

	default:
	}
}

// receiveResolution waits for the next resolution on the hodl channel and
// fails the test on timeout.
func receiveResolution(t *testing.T,
	hodlChan chan interface{}) invpkg.HtlcResolution {

	t.Helper()

	select {
	case res := <-hodlChan:
		resolution, ok := res.(invpkg.HtlcResolution)
		require.True(t, ok)

		return resolution

	case <-time.After(testTimeout):
		t.Fatal("no HTLC resolution")

		return nil
	}
}

// requirePendingSettleRow checks that the store has a BOAT 12 invoice for the
// hash in PendingSettle. The invoice has the full amount paid, and its HTLCs
// are exactly the given HTLCs, all in PendingSettle.
func requirePendingSettleRow(t *testing.T, ctx *testContext,
	hash lntypes.Hash, htlcIDs ...uint64) {

	t.Helper()

	invoice, err := ctx.registry.LookupInvoice(t.Context(), hash)
	require.NoError(t, err)
	require.True(t, invoice.IsBoat12)
	require.Equal(t, invpkg.ContractPendingSettle, invoice.State)
	require.Equal(t, testInvoiceAmount, invoice.AmtPaid)
	require.Len(t, invoice.Htlcs, len(htlcIDs))
	for _, id := range htlcIDs {
		htlc, ok := invoice.Htlcs[getCircuitKey(id)]
		require.True(t, ok)
		require.Equal(t, invpkg.HtlcStatePendingSettle, htlc.State)
	}
}

// TestBoat12SettlesWhileOfferActive verifies that the rebuilt invoice settles
// when both parts of an MPP payment arrive while the offer is active. The
// first part leaves no row, and the second part writes the row with both
// HTLCs.
func TestBoat12SettlesWhileOfferActive(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)

	// The link gives part 1 to the registry. The set holds it in memory
	// and has no row.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)
	requireNoInvoice(t, ctx, preimage.Hash())

	// Part 2 completes the set. Both parts get the preimage, part 1 on
	// its hodl channel.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)
	checkSettleResolution(t, receiveResolution(t, hodlChan), preimage)

	requirePendingSettleRow(t, ctx, preimage.Hash(), 1, 2)
}

// TestBoat12RefusesShardAfterOfferDisabled verifies that a later part is
// refused when the offer is disabled after the first part arrived. The refusal
// does not cancel the set. The first part stays held until its timer fires, so
// no part settles and the payment of the disabled offer never completes.
func TestBoat12RefusesShardAfterOfferDisabled(t *testing.T) {
	t.Parallel()

	ctx, reconstructor, preimage, pathID := newBoat12RegistryContext(t)

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// The operator disables the offer. The disabled flag makes the fake
	// reconstructor refuse each rebuild, as the handler does for a
	// disabled offer.
	reconstructor.disabled.Store(true)

	// Part 2 runs the rebuild, so the registry refuses it.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkFailResolution(t, resolution, invpkg.ResultInvoiceNotFound)

	// The first part stays held. Its timer cancels it later.
	requireHeld(t, hodlChan)
	requireNoInvoice(t, ctx, preimage.Hash())
}

// TestBoat12SettlesInvoiceWithoutOffer verifies that an invoice that answers
// an invoice request without an offer settles from its row. Such an invoice is
// stored when it is created, so it never goes through the reconstructor.
func TestBoat12SettlesInvoiceWithoutOffer(t *testing.T) {
	t.Parallel()

	ctx, reconstructor, preimage, pathID := newBoat12RegistryContext(t)

	// The disabled flag makes each rebuild of the fake reconstructor
	// fail. The invoice below has a row, so the registry must not rebuild
	// it. If it did, the parts would fail, so the settle proves that no
	// rebuild ran.
	reconstructor.disabled.Store(true)

	encoded, err := envelope.Encode(
		testRegistryEnvelope(reconstructor.invoice.InvreqPayerID),
	)
	require.NoError(t, err)

	invoice := *reconstructor.invoice
	invoice.OfferID = fn.None[int64]()
	invoice.OfferHash = nil
	invoice.Boat12Envelope = encoded
	_, err = ctx.registry.AddInvoice(t.Context(), &invoice, preimage.Hash())
	require.NoError(t, err)

	resolution, _ := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)
}

// TestBoat12RebuildNeedsEnvelopeAndPathID verifies that an HTLC for an unknown
// hash rebuilds no invoice unless it carries both the invoice envelope and the
// payment path id. A BOAT 11 blinded path has a path id and no envelope.
func TestBoat12RebuildNeedsEnvelopeAndPathID(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name       string
		noEnvelope bool
		noPathID   bool
	}{
		{
			name:       "no envelope",
			noEnvelope: true,
		},
		{
			name:     "no path id",
			noPathID: true,
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()

			ctx, _, preimage, pathID := newBoat12RegistryContext(t)

			payload := boat12Payload(pathID, testInvoiceAmount)
			if test.noEnvelope {
				payload.envelope = nil
			}
			if test.noPathID {
				payload.pathID = nil
			}

			resolution, _ := notifyBoat12Payload(
				t, ctx, preimage, payload, 1,
			)
			checkFailResolution(
				t, resolution, invpkg.ResultInvoiceNotFound,
			)

			requireNoInvoice(t, ctx, preimage.Hash())
		})
	}
}

// TestBoat12SendsOpenAtWrite verifies that a part of a set sends no event.
// The complete set sends one Open event with the add index of the new row.
// The Settled event carries a settle index and comes when both HTLCs are
// final. A BOAT 11 invoice that is added after it gets the next add index.
func TestBoat12SendsOpenAtWrite(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)
	subscription := subscribeAll(t, ctx)

	// Part 1 is held in a memory set. The set has no row, so it sends no
	// Open event.
	resolution, _ := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	select {
	case invoice := <-subscription.NewInvoices:
		t.Fatalf("unexpected Open event: %v", invoice)

	default:
	}

	// Part 2 completes the set, and the registry writes the row.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)

	stored, err := ctx.registry.LookupInvoice(
		t.Context(), preimage.Hash(),
	)
	require.NoError(t, err)

	// The Open event comes from the write and has the add index of the
	// row.
	opened := receiveEvent(t, subscription.NewInvoices)
	require.True(t, opened.IsBoat12)
	require.Equal(t, invpkg.ContractOpen, opened.State)
	require.NotZero(t, opened.AddIndex)
	require.Equal(t, stored.AddIndex, opened.AddIndex)

	// The settle moves the invoice to PendingSettle, which sends no
	// event. The Settled event comes when both parts have their final
	// outcome.
	ref := invpkg.InvoiceRefByHash(preimage.Hash())
	ctx.finalizeHtlc(ref, getCircuitKey(1), true)
	ctx.finalizeHtlc(ref, getCircuitKey(2), true)

	// The Settled event belongs to the same row and has a settle index.
	settled := receiveEvent(t, subscription.SettledInvoices)
	require.True(t, settled.IsBoat12)
	require.Equal(t, invpkg.ContractSettled, settled.State)
	require.Equal(t, stored.AddIndex, settled.AddIndex)
	require.NotZero(t, settled.SettleIndex)

	// The add index of the BOAT 11 invoice follows the add index of the
	// row, so the write took the next add index of the store.
	_, err = ctx.registry.AddInvoice(
		t.Context(), newInvoice(t, false, false),
		testInvoicePaymentHash,
	)
	require.NoError(t, err)

	boat11 := receiveEvent(t, subscription.NewInvoices)
	require.False(t, boat11.IsBoat12)
	require.Equal(t, stored.AddIndex+1, boat11.AddIndex)
}

// TestBoat12FailedFirstShardLeavesNoRow verifies that a first HTLC that fails
// the update leaves no row and sends no event.
func TestBoat12FailedFirstShardLeavesNoRow(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)
	subscription := subscribeAll(t, ctx)

	// The MPP total is below the invoice amount, so the update refuses
	// the part.
	payload := boat12Payload(pathID, testInvoiceAmount/2)
	resolution, _ := notifyBoat12Payload(t, ctx, preimage, payload, 1)
	checkFailResolution(t, resolution, invpkg.ResultHtlcSetTotalTooLow)

	// The refused part left no row and no Open event.
	requireNoInvoice(t, ctx, preimage.Hash())
	requireNoBoat12OpenEvent(t, ctx, subscription)
}

// TestBoat12MppTimeoutFreesSet verifies that a partial set that times out
// fails its part and leaves no row and no event, and that a later complete set
// settles.
func TestBoat12MppTimeoutFreesSet(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)
	subscription := subscribeAll(t, ctx)

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// The clock reaches the hold duration of 30 seconds. The timer of
	// part 1 fails it with an MPP timeout, and the set goes.
	ctx.clock.SetTime(testTime.Add(30 * time.Second))
	checkFailResolution(
		t, receiveResolution(t, hodlChan), invpkg.ResultMppTimeout,
	)

	// The timed out set left no row and no Open event.
	requireNoInvoice(t, ctx, preimage.Hash())
	requireNoBoat12OpenEvent(t, ctx, subscription)

	// Part 2 arrives after the timeout and starts a new set.
	resolution, hodlChan = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	require.Nil(t, resolution)

	// A second timer of part 1, for example from a replay, fires on the
	// new set. The new set does not hold part 1, so the timer does
	// nothing.
	ref := invpkg.InvoiceRefByHashAndAddr(preimage.Hash(), pathID)
	require.NoError(t, ctx.registry.CancelSingleHtlc(
		ref, getCircuitKey(1), invpkg.ResultMppTimeout,
	))
	requireHeld(t, hodlChan)

	// Part 3 completes the new set. The row holds parts 2 and 3 only.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 3)
	checkSettleResolution(t, resolution, preimage)

	requirePendingSettleRow(t, ctx, preimage.Hash(), 2, 3)
}

// TestBoat12CancelSetFreesSet verifies that a CancelSet answer of the HTLC
// interceptor fails the parts of a memory set and leaves no row.
func TestBoat12CancelSetFreesSet(t *testing.T) {
	t.Parallel()

	interceptor := &invpkg.MockHtlcModifier{}
	ctx, _, preimage, pathID := newBoat12RegistryContext(
		t, func(cfg *invpkg.RegistryConfig) {
			cfg.HtlcInterceptor = interceptor
		},
	)

	// The mock interceptor has no expectation yet, so it lets part 1
	// pass. The registry holds part 1 in a memory set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// From now on, the interceptor answers each request with CancelSet.
	interceptor.On("Intercept", mock.Anything, mock.Anything).Return(
		nil, invpkg.HtlcModifyResponse{CancelSet: true},
	)

	// The CancelSet answer for part 2 fails both parts.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkFailResolution(t, resolution, invpkg.ExternalValidationFailed)
	checkFailResolution(
		t, receiveResolution(t, hodlChan),
		invpkg.ExternalValidationFailed,
	)

	requireNoInvoice(t, ctx, preimage.Hash())

	// The hold timer of part 1 fires after the set is gone, and finds
	// nothing to cancel.
	ctx.clock.SetTime(testTime.Add(30 * time.Second))
	ref := invpkg.InvoiceRefByHashAndAddr(preimage.Hash(), pathID)
	require.NoError(t, ctx.registry.CancelSingleHtlc(
		ref, getCircuitKey(1), invpkg.ResultMppTimeout,
	))
}

// completeBoat12SetAfterForceClose holds part 1, notifies it again with a new
// hodl channel as the incoming contest resolver does after a force close, and
// completes the set with part 2. It returns the new hodl channel of part 1.
func completeBoat12SetAfterForceClose(t *testing.T, ctx *testContext,
	preimage lntypes.Preimage, pathID chainhash.Hash) chan interface{} {

	t.Helper()

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, _ := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// The channel of part 1 is force closed. The incoming contest resolver
	// gives the same HTLC to the registry again, with its own hodl
	// channel. The memory set holds the HTLC, so this is a replay, and the
	// set still has no row.
	resolution, resolverChan := notifyBoat12Shard(
		t, ctx, preimage, pathID, 1,
	)
	require.Nil(t, resolution)
	requireNoInvoice(t, ctx, preimage.Hash())

	// Part 2 arrives on another channel and completes the set. The row is
	// written with both parts.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)
	requirePendingSettleRow(t, ctx, preimage.Hash(), 1, 2)

	return resolverChan
}

// TestBoat12PartSettlesOnchain verifies that a set with a part that settles
// onchain gets the same outcome as a set that settles offchain. The contest
// resolver of the part gets the preimage when the set completes.
func TestBoat12PartSettlesOnchain(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)
	resolverChan := completeBoat12SetAfterForceClose(
		t, ctx, preimage, pathID,
	)

	// The resolver of part 1 gets the preimage from the completed set, so
	// it can sweep the HTLC onchain.
	checkSettleResolution(t, receiveResolution(t, resolverChan), preimage)

	// Part 1 settles onchain and part 2 settles offchain.
	ref := invpkg.InvoiceRefByHash(preimage.Hash())
	ctx.finalizeHtlcOutcome(ref, getCircuitKey(1), true, false)
	ctx.finalizeHtlc(ref, getCircuitKey(2), true)

	// The invoice is settled with the full amount, the same as for a set
	// that settles offchain.
	invoice, err := ctx.registry.LookupInvoice(t.Context(), preimage.Hash())
	require.NoError(t, err)
	require.Equal(t, invpkg.ContractSettled, invoice.State)
	require.Equal(t, testInvoiceAmount, invoice.AmtPaid)
	for _, id := range []uint64{1, 2} {
		htlc := invoice.Htlcs[getCircuitKey(id)]
		require.Equal(t, invpkg.HtlcStateSettled, htlc.State)
	}
}

// TestBoat12ReleasedPartLostOnchain verifies that a set with a released part
// that is lost onchain is canceled, and that the GC keeps its row.
func TestBoat12ReleasedPartLostOnchain(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)
	completeBoat12SetAfterForceClose(t, ctx, preimage, pathID)

	// The sweep of part 1 loses onchain, although the preimage was
	// released. Part 2 settles offchain.
	ref := invpkg.InvoiceRefByHash(preimage.Hash())
	ctx.finalizeHtlcOutcome(ref, getCircuitKey(1), false, false)
	ctx.finalizeHtlc(ref, getCircuitKey(2), true)

	// The invoice is canceled and not settled, because the full amount
	// was not received. Only part 2 counts as paid.
	requireLost := func() {
		t.Helper()

		invoice, err := ctx.registry.LookupInvoice(
			t.Context(), preimage.Hash(),
		)
		require.NoError(t, err)
		require.Equal(t, invpkg.ContractCanceled, invoice.State)
		require.Equal(t, testInvoiceAmount/2, invoice.AmtPaid)

		part1 := invoice.Htlcs[getCircuitKey(1)]
		require.Equal(t, invpkg.HtlcStateFailed, part1.State)
		part2 := invoice.Htlcs[getCircuitKey(2)]
		require.Equal(t, invpkg.HtlcStateSettled, part2.State)
	}
	requireLost()

	// The GC keeps the canceled row, because its HTLCs are settled or
	// failed, which shows that the preimage was released.
	require.NoError(t, ctx.idb.DeleteCanceledInvoices(t.Context()))
	requireLost()
}

// TestBoat12InterceptorSeesMemorySet verifies that the HTLC interceptor gets
// the invoice of a memory set. The request for a part carries the invoice with
// the parts that the set already holds, although the invoice has no row. The
// interceptor needs them to decide on the complete set.
func TestBoat12InterceptorSeesMemorySet(t *testing.T) {
	t.Parallel()

	interceptor := &invpkg.MockHtlcModifier{}
	ctx, _, preimage, pathID := newBoat12RegistryContext(
		t, func(cfg *invpkg.RegistryConfig) {
			cfg.HtlcInterceptor = interceptor
		},
	)

	// The interceptor records each request and changes nothing.
	var requests []invpkg.HtlcModifyRequest
	interceptor.On("Intercept", mock.Anything, mock.Anything).Run(
		func(args mock.Arguments) {
			req, ok := args.Get(0).(invpkg.HtlcModifyRequest)
			require.True(t, ok)
			requests = append(requests, req)
		},
	).Return(nil, invpkg.HtlcModifyResponse{})

	// Part 1 starts the set and is held.
	resolution, _ := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// Part 2 completes the set.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)

	// The request for part 1 has the rebuilt invoice without an HTLC. The
	// request for part 2 has the invoice of the memory set, which holds
	// part 1. A request does not list its own HTLC.
	require.Len(t, requests, 2)
	require.Empty(t, requests[0].Invoice.Htlcs)
	require.Len(t, requests[1].Invoice.Htlcs, 1)
	require.Contains(t, requests[1].Invoice.Htlcs, getCircuitKey(1))
}

// failingAddDB is an invoice store whose AddInvoice fails.
type failingAddDB struct {
	invpkg.InvoiceDB
}

// errAddInvoice is the error of failingAddDB.AddInvoice.
var errAddInvoice = errors.New("add invoice failed")

// AddInvoice fails.
func (f *failingAddDB) AddInvoice(context.Context, *invpkg.Invoice,
	lntypes.Hash) (uint64, error) {

	return 0, errAddInvoice
}

// TestBoat12WriteFailKeepsPreimage verifies that a complete set whose write
// fails settles no HTLC, so the preimage does not leave the registry.
func TestBoat12WriteFailKeepsPreimage(t *testing.T) {
	t.Parallel()

	// The registry under test uses the store of base through
	// failingAddDB, so each write of a row fails.
	base, reconstructor, preimage, pathID := newBoat12RegistryContext(t)
	cfg := defaultRegistryConfig()
	cfg.Boat12Reconstructor = reconstructor
	ctx := newTestContext(
		t, &cfg, func(*testing.T) (invpkg.InvoiceDB, *clock.TestClock) {
			return &failingAddDB{InvoiceDB: base.idb}, base.clock
		},
	)

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// Part 2 completes the set, but the write of the row fails. The
	// registry returns the error.
	_, err := ctx.registry.NotifyExitHopHtlc(
		preimage.Hash(), testInvoiceAmount/2, testHtlcExpiry,
		testCurrentHeight, getCircuitKey(2), nil, nil,
		boat12Payload(pathID, testInvoiceAmount),
	)
	require.ErrorIs(t, err, errAddInvoice)

	// Part 1 got no preimage, and no row exists. The memory set keeps
	// part 1, because a failed update does not change the set.
	requireHeld(t, hodlChan)
	requireNoInvoice(t, ctx, preimage.Hash())
}

// lostAckDB is an invoice store whose AddInvoice writes the row and then
// returns an error, as when the commit ack is lost.
type lostAckDB struct {
	invpkg.InvoiceDB
}

// AddInvoice writes the row and returns errAddInvoice.
func (l *lostAckDB) AddInvoice(ctx context.Context, invoice *invpkg.Invoice,
	hash lntypes.Hash) (uint64, error) {

	_, err := l.InvoiceDB.AddInvoice(ctx, invoice, hash)
	if err != nil {
		return 0, err
	}

	return 0, errAddInvoice
}

// TestBoat12LostWriteAckUsesRow verifies that the row wins over a stale memory
// set after a lost commit ack. Part 1 is held in a memory set. Part 2 completes
// the set, and i.idb.AddInvoice commits the PendingSettle row but returns an
// error. The memory set then stays next to the row. The MPP timer of part 1
// then fires before the link replays part 2. Without the row lookup, the timer
// cancels part 1 on the Open memory set, although the row says that the set
// paid.
func TestBoat12LostWriteAckUsesRow(t *testing.T) {
	t.Parallel()

	// The registry under test uses the store of base through lostAckDB,
	// so each write of a row commits and returns an error.
	base, reconstructor, preimage, pathID := newBoat12RegistryContext(t)
	cfg := defaultRegistryConfig()
	cfg.Boat12Reconstructor = reconstructor
	ctx := newTestContext(
		t, &cfg, func(*testing.T) (invpkg.InvoiceDB, *clock.TestClock) {
			return &lostAckDB{InvoiceDB: base.idb}, base.clock
		},
	)

	// Step 1: the link gives part 1, which the registry holds in a memory
	// set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// Step 2: part 2 completes the set and the write loses its ack. The
	// PendingSettle row exists, and the memory set stays.
	payload := boat12Payload(pathID, testInvoiceAmount)
	_, err := ctx.registry.NotifyExitHopHtlc(
		preimage.Hash(), testInvoiceAmount/2, testHtlcExpiry,
		testCurrentHeight, getCircuitKey(2), nil, nil, payload,
	)
	require.ErrorIs(t, err, errAddInvoice)
	requirePendingSettleRow(t, ctx, preimage.Hash(), 1, 2)

	// Step 3: the MPP timer of part 1 fires. cancelSingleHtlc reads the
	// PendingSettle row, and its callback changes nothing because the
	// invoice is not Open. Part 1 stays held.
	ref := invpkg.InvoiceRefByHashAndAddr(preimage.Hash(), pathID)
	require.NoError(t, ctx.registry.CancelSingleHtlc(
		ref, getCircuitKey(1), invpkg.ResultMppTimeout,
	))
	requireHeld(t, hodlChan)

	// Step 4: the link replays part 2, which settles from the row. The
	// replay also settles the held part 1 through its hodl channel.
	resolution, err = ctx.registry.NotifyExitHopHtlc(
		preimage.Hash(), testInvoiceAmount/2, testHtlcExpiry,
		testCurrentHeight, getCircuitKey(2), nil, nil, payload,
	)
	require.NoError(t, err)
	checkSettleResolution(t, resolution, preimage)
	checkSettleResolution(t, receiveResolution(t, hodlChan), preimage)
	requirePendingSettleRow(t, ctx, preimage.Hash(), 1, 2)
}

// TestBoat12RefusesHtlcWithoutPathID verifies that a memory set refuses a
// plain HTLC that does not pay through its blinded path, even when the HTLC
// pays the whole amount.
func TestBoat12RefusesHtlcWithoutPathID(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, pathID := newBoat12RegistryContext(t)

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// A plain HTLC for the same hash pays the whole amount. Its payload
	// has no path id and no envelope, so it cannot join the set.
	resolution, err := ctx.registry.NotifyExitHopHtlc(
		preimage.Hash(), testInvoiceAmount, testHtlcExpiry,
		testCurrentHeight, getCircuitKey(2), nil, nil, &mockPayload{},
	)
	require.NoError(t, err)
	checkFailResolution(t, resolution, invpkg.ResultInvoiceNotFound)

	// The refusal leaves part 1 held, and the set still has no row.
	requireHeld(t, hodlChan)
	requireNoInvoice(t, ctx, preimage.Hash())
}

// TestBoat12RestartDuringAccumulation verifies that a restart loses the
// memory set, and that the replay of the held part rebuilds it. The replay
// gets a hodl channel, and the next part settles both.
func TestBoat12RestartDuringAccumulation(t *testing.T) {
	t.Parallel()

	ctx, reconstructor, preimage, pathID := newBoat12RegistryContext(t)

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, _ := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// The restart creates a new registry over the same store. The memory
	// set is lost.
	ctx = restartBoat12Registry(t, ctx, reconstructor)

	// The link replays part 1 from the channel state. The rebuild starts
	// a new memory set with it, and the set still has no row.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)
	requireNoInvoice(t, ctx, preimage.Hash())

	// Part 2 completes the set. Both parts get the preimage, and the row
	// holds both.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)
	checkSettleResolution(t, receiveResolution(t, hodlChan), preimage)

	requirePendingSettleRow(t, ctx, preimage.Hash(), 1, 2)
}

// TestBoat12ReplayAfterWrite verifies that a replay of a part after the write
// and a restart finds the row and settles again, without a rebuild.
func TestBoat12ReplayAfterWrite(t *testing.T) {
	t.Parallel()

	ctx, reconstructor, preimage, pathID := newBoat12RegistryContext(t)

	// Parts 1 and 2 complete the set, and the registry writes the row.
	resolution, _ := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkSettleResolution(t, resolution, preimage)

	// The disabled flag makes each rebuild of the fake reconstructor
	// fail. The invoice has a row now, so the replay must use the row. If
	// it ran the rebuild, it would fail, so the settle proves that it
	// used the row.
	reconstructor.disabled.Store(true)
	ctx = restartBoat12Registry(t, ctx, reconstructor)

	// After the restart, the link replays part 1. The registry finds
	// the row in PendingSettle and settles the replay again.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	settle := checkSettleResolution(t, resolution, preimage)
	require.Equal(t, invpkg.ResultReplayToSettled, settle.Outcome)

	// The replay did not change the row.
	requirePendingSettleRow(t, ctx, preimage.Hash(), 1, 2)
}

// TestBoat12ReplayRefusedAfterRestart verifies that the replay of a held part
// after a restart fails when the offer is now disabled or the invoice expired.
func TestBoat12ReplayRefusedAfterRestart(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name   string
		change func(ctx *testContext, reconstructor *fakeReconstructor)
	}{
		{
			name: "disabled offer",
			// The operator disables the offer, so the fake
			// reconstructor refuses the rebuild.
			change: func(_ *testContext, r *fakeReconstructor) {
				r.disabled.Store(true)
			},
		},
		{
			name: "expired invoice",
			// The next rebuild has an expiry of 10 seconds, and
			// the clock is past it.
			change: func(ctx *testContext, r *fakeReconstructor) {
				r.invoice.Terms.Expiry = 10 * time.Second
				expired := testTime.Add(11 * time.Second)
				ctx.clock.SetTime(expired)
			},
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()

			ctx, reconstructor, preimage, pathID :=
				newBoat12RegistryContext(t)

			// The registry holds part 1 in a memory set.
			resolution, _ := notifyBoat12Shard(
				t, ctx, preimage, pathID, 1,
			)
			require.Nil(t, resolution)

			// The restart loses the memory set. The replay of
			// part 1 then runs the rebuild again, which now
			// refuses the invoice.
			ctx = restartBoat12Registry(t, ctx, reconstructor)
			test.change(ctx, reconstructor)

			resolution, _ = notifyBoat12Shard(
				t, ctx, preimage, pathID, 1,
			)
			checkFailResolution(
				t, resolution, invpkg.ResultInvoiceNotFound,
			)

			requireNoInvoice(t, ctx, preimage.Hash())
		})
	}
}

// TestBoat12ReplayAfterExpiry verifies that a replay of a held shard keeps
// its hold after the invoice expires or its offer is disabled. The rebuild
// checks only an HTLC that joins the set, not an HTLC that the set holds.
func TestBoat12ReplayAfterExpiry(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name   string
		refuse func(*testContext, *fakeReconstructor)
	}{{
		name: "expired invoice",
		refuse: func(ctx *testContext, _ *fakeReconstructor) {
			ctx.clock.SetTime(testTime.Add(11 * time.Second))
		},
	}, {
		name: "disabled offer",
		refuse: func(_ *testContext, r *fakeReconstructor) {
			r.disabled.Store(true)
		},
	}}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()

			ctx, reconstructor, preimage, pathID :=
				newBoat12RegistryContext(t)

			// The invoice expires before the MPP timeout, so the
			// shard is still held at the replay.
			reconstructor.invoice.Terms.Expiry = 10 * time.Second

			// The registry holds part 1 in a memory set.
			resolution, hodlChan := notifyBoat12Shard(
				t, ctx, preimage, pathID, 1,
			)
			require.Nil(t, resolution)

			// A rebuild would now fail. The set still holds
			// part 1, because there is no restart.
			test.refuse(ctx, reconstructor)

			// The link replays part 1. The set holds it, so
			// the replay runs no rebuild and keeps the hold.
			resolution, replayChan := notifyBoat12Shard(
				t, ctx, preimage, pathID, 1,
			)
			require.Nil(t, resolution)

			// Neither hodl channel got a resolution, and the
			// set has no row.
			requireHeld(t, hodlChan)
			requireHeld(t, replayChan)
			requireNoInvoice(t, ctx, preimage.Hash())
		})
	}
}

// TestBoat12CancelWritesCanceledRow verifies that CancelInvoice on a memory set
// writes a canceled row with canceled HTLCs, and fails the held HTLC. A client
// gets the Open event of the row and then its Canceled event, with the same
// add index. A later HTLC fails on the canceled row. With the on-the-fly GC,
// the canceled row stays, so no later HTLC can rebuild the invoice.
func TestBoat12CancelWritesCanceledRow(t *testing.T) {
	t.Parallel()

	// With gc, the registry tries to delete the invoice when it is
	// canceled.
	for _, gc := range []bool{false, true} {
		t.Run(fmt.Sprintf("gc=%v", gc), func(t *testing.T) {
			t.Parallel()

			ctx, _, preimage, pathID := newBoat12RegistryContext(
				t, func(cfg *invpkg.RegistryConfig) {
					cfg.GcCanceledInvoicesOnTheFly = gc
				},
			)
			testBoat12CancelWritesCanceledRow(
				t, ctx, preimage, pathID,
			)
		})
	}
}

// testBoat12CancelWritesCanceledRow runs TestBoat12CancelWritesCanceledRow on
// one registry.
func testBoat12CancelWritesCanceledRow(t *testing.T, ctx *testContext,
	preimage lntypes.Preimage, pathID chainhash.Hash) {

	hash := preimage.Hash()
	subscription := subscribeAll(t, ctx)
	single, err := ctx.registry.SubscribeSingleInvoice(t.Context(), hash)
	require.NoError(t, err)
	t.Cleanup(single.Cancel)

	// The link gives part 1 to the registry, which holds it in a memory
	// set.
	resolution, hodlChan := notifyBoat12Shard(t, ctx, preimage, pathID, 1)
	require.Nil(t, resolution)

	// The operator cancels the invoice. The held part fails.
	require.NoError(t, ctx.registry.CancelInvoice(t.Context(), hash))
	checkFailResolution(
		t, receiveResolution(t, hodlChan), invpkg.ResultCanceled,
	)

	// The store has a canceled BOAT 12 row with the canceled part 1. With
	// the GC, this also proves that the GC kept the row.
	stored, err := ctx.registry.LookupInvoice(t.Context(), hash)
	require.NoError(t, err)
	require.True(t, stored.IsBoat12)
	require.Equal(t, invpkg.ContractCanceled, stored.State)
	require.Len(t, stored.Htlcs, 1)
	htlc := stored.Htlcs[getCircuitKey(1)]
	require.NotNil(t, htlc)
	require.Equal(t, invpkg.HtlcStateCanceled, htlc.State)

	// The write of the row sends the Open event. The single invoice
	// subscription then gets the Canceled event with the same add index.
	opened := receiveEvent(t, subscription.NewInvoices)
	require.True(t, opened.IsBoat12)
	require.Equal(t, stored.AddIndex, opened.AddIndex)

	singleOpen := receiveEvent(t, single.Updates)
	require.Equal(t, invpkg.ContractOpen, singleOpen.State)
	require.Equal(t, stored.AddIndex, singleOpen.AddIndex)

	canceled := receiveEvent(t, single.Updates)
	require.Equal(t, invpkg.ContractCanceled, canceled.State)
	require.Equal(t, stored.AddIndex, canceled.AddIndex)

	// Part 2 finds the canceled row and fails. A rebuild would start a
	// new memory set and hold the part.
	resolution, _ = notifyBoat12Shard(t, ctx, preimage, pathID, 2)
	checkFailResolution(t, resolution, invpkg.ResultInvoiceNotOpen)
}

// TestBoat12CancelUnknownHash verifies that CancelInvoice for a hash without
// a row and without a memory set returns not found.
func TestBoat12CancelUnknownHash(t *testing.T) {
	t.Parallel()

	ctx, _, preimage, _ := newBoat12RegistryContext(t)

	err := ctx.registry.CancelInvoice(t.Context(), preimage.Hash())
	require.ErrorIs(t, err, invpkg.ErrInvoiceNotFound)
}
