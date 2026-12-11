package invoices_test

import (
	"context"
	"crypto/rand"
	"database/sql"
	"errors"
	"testing"
	"time"

	"github.com/novamailinc/ant/boat12handler/envelope"
	"github.com/novamailinc/ant/clock"
	"github.com/novamailinc/ant/fn/v2"
	"github.com/novamailinc/ant/graph/db/models"
	invpkg "github.com/novamailinc/ant/invoices"
	"github.com/novamailinc/ant/lntypes"
	"github.com/novamailinc/ant/lnwire"
	"github.com/novamailinc/ant/sqldb"
	"github.com/novamailinc/ant/sqldb/sqlc"
	"github.com/stretchr/testify/require"
)

// boat12TestDB bundles an invoice store with the raw queries the tests use to
// set up offers and to look into the BOAT 12 side table.
type boat12TestDB struct {
	store   invpkg.InvoiceDB
	queries *sqlc.Queries
	base    *sqldb.BaseDB
}

// boat12DBMaker creates an invoice store on one SQL backend.
type boat12DBMaker func(t *testing.T) *boat12TestDB

// newBoat12TestDB creates an invoice store on the given database.
func newBoat12TestDB(db *sqldb.BaseDB) *boat12TestDB {
	executor := sqldb.NewTransactionExecutor(
		db,
		func(tx *sql.Tx) invpkg.SQLInvoiceQueries {
			return db.WithTx(tx)
		},
	)

	testClock := clock.NewTestClock(time.Unix(1, 0))

	return &boat12TestDB{
		store:   invpkg.NewSQLStore(executor, testClock),
		queries: db.Queries,
		base:    db,
	}
}

// TestBoat12SQLStore runs the BOAT 12 store tests on SQLite and on Postgres.
func TestBoat12SQLStore(t *testing.T) {
	backends := []struct {
		name  string
		setup func(t *testing.T) boat12DBMaker
	}{
		{
			name: "SQLite",
			setup: func(*testing.T) boat12DBMaker {
				return sqliteBoat12DB
			},
		},
		{
			name:  "Postgres",
			setup: postgresBoat12DBMaker,
		},
	}

	tests := []struct {
		name string
		test func(t *testing.T, newDB boat12DBMaker)
	}{
		{"RoundTrip", testBoat12InvoiceRoundTrip},
		{"Boat11Invoice", testBoat11InvoiceInStore},
		{"DeleteCascades", testBoat12InvoiceDeleteCascades},
		{"RejectsAMP", testBoat12InvoiceRejectsAMP},
		{"EnvelopeChecks", testBoat12InvoiceEnvelopeChecks},
		{"ListPaths", testBoat12InvoiceListPaths},
		{"AddWithHtlcs", testBoat12InvoiceAddWithHtlcs},
		{"AddHtlcRollback", testBoat12InvoiceAddHtlcRollback},
		{"DeleteCanceledKeepsBoat12", testDeleteCanceledKeepsBoat12},
	}

	for _, backend := range backends {
		t.Run(backend.name, func(t *testing.T) {
			newDB := backend.setup(t)
			for _, tc := range tests {
				t.Run(tc.name, func(t *testing.T) {
					tc.test(t, newDB)
				})
			}
		})
	}
}

// sqliteBoat12DB creates an invoice store on a new SQLite database.
func sqliteBoat12DB(t *testing.T) *boat12TestDB {
	return newBoat12TestDB(sqldb.NewTestSqliteDB(t).BaseDB)
}

// postgresBoat12DBMaker starts one Postgres instance for all tests of the
// calling test, so no test spawns its own docker container. The instance stops
// when the calling test ends.
func postgresBoat12DBMaker(t *testing.T) boat12DBMaker {
	fixture := sqldb.NewTestPgFixture(
		t, sqldb.DefaultPostgresFixtureLifetime,
	)
	t.Cleanup(func() {
		fixture.TearDown(t)
	})

	return func(t *testing.T) *boat12TestDB {
		db := sqldb.NewTestPostgresDB(t, fixture)

		return newBoat12TestDB(db.BaseDB)
	}
}

// insertTestOffer stores an offer and returns its database ID and hash.
func insertTestOffer(t *testing.T, db *boat12TestDB) (int64, [32]byte) {
	t.Helper()

	var hash [32]byte
	_, err := rand.Read(hash[:])
	require.NoError(t, err)

	id, err := db.queries.InsertOffer(t.Context(), sqlc.InsertOfferParams{
		Hash:      hash[:],
		Encoded:   "lno1test",
		CreatedAt: time.Unix(1, 0),
	})
	require.NoError(t, err)

	return id, hash
}

// testEnvelope returns the envelope data of a BOAT 12 invoice for the offer
// with the given hash, or for no offer when the hash is None.
func testEnvelope(offerHash fn.Option[[32]byte]) *envelope.Data {
	var payerID [33]byte
	payerID[0] = 0x03
	for i := 1; i < 33; i++ {
		payerID[i] = byte(i + 50)
	}

	return &envelope.Data{
		OfferHash: offerHash,
		PayerID:   payerID,
		CreatedAt: 1,
		Amount:    10000,
		Quantity:  3,
		PayerNote: []byte("tip"),
	}
}

// newBoat12Invoice returns a BOAT 12 invoice for the offer with the given ID
// that carries the given envelope, in the form that HTLC settlement rebuilds.
// It has no payment request.
func newBoat12Invoice(t *testing.T, offerID fn.Option[int64],
	data *envelope.Data) (*invpkg.Invoice, lntypes.Hash) {

	t.Helper()

	var (
		preimage lntypes.Preimage
		payAddr  [32]byte
	)
	_, err := rand.Read(preimage[:])
	require.NoError(t, err)
	_, err = rand.Read(payAddr[:])
	require.NoError(t, err)

	encoded, err := envelope.Encode(data)
	require.NoError(t, err)

	invoice := &invpkg.Invoice{
		CreationDate: time.Unix(1, 0),
		Terms: invpkg.ContractTerm{
			Expiry:          7200 * time.Second,
			PaymentPreimage: &preimage,
			PaymentAddr:     payAddr,
			Value:           lnwire.MilliSatoshi(10000),
			Features:        emptyFeatures,
		},
		IsBoat12:       true,
		OfferID:        offerID,
		Boat12Envelope: encoded,
	}

	return invoice, preimage.Hash()
}

// requireEnvelopeFields asserts that the invoice carries the typed fields of
// the envelope data.
func requireEnvelopeFields(t *testing.T, invoice invpkg.Invoice,
	data *envelope.Data) {

	t.Helper()

	require.True(t, invoice.IsBoat12)
	require.NotEmpty(t, invoice.Boat12Envelope)
	require.Equal(t, data.PayerID[:], invoice.InvreqPayerID)
	require.Equal(t, data.Quantity, invoice.InvreqQuantity)
	require.Equal(t, data.PayerNote, invoice.InvreqPayerNote)

	var offerHash []byte
	data.OfferHash.WhenSome(func(hash [32]byte) {
		offerHash = hash[:]
	})
	require.Equal(t, offerHash, invoice.OfferHash)
}

// testBoat12InvoiceRoundTrip verifies that the store writes the envelope and
// fills the typed BOAT 12 fields from it on read. An envelope without an offer
// hash gives an empty offer hash. A request without a quantity or a payer note
// gives a zero quantity and no note.
func testBoat12InvoiceRoundTrip(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	tests := []struct {
		name      string
		withOffer bool
		modify    func(data *envelope.Data)
	}{
		{
			name:      "with offer",
			withOffer: true,
			modify:    func(*envelope.Data) {},
		},
		{
			name:   "without offer",
			modify: func(*envelope.Data) {},
		},
		{
			name:      "without quantity and payer note",
			withOffer: true,
			modify: func(data *envelope.Data) {
				data.Quantity = 0
				data.PayerNote = nil
			},
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()

			db := newDB(t)
			ctx := t.Context()

			offerID := fn.None[int64]()
			offerHash := fn.None[[32]byte]()
			if tc.withOffer {
				id, hash := insertTestOffer(t, db)
				offerID, offerHash = fn.Some(id), fn.Some(hash)
			}
			data := testEnvelope(offerHash)
			tc.modify(data)
			invoice, payHash := newBoat12Invoice(t, offerID, data)

			_, err := db.store.AddInvoice(ctx, invoice, payHash)
			require.NoError(t, err)

			ref := invpkg.InvoiceRefByHash(payHash)
			got, err := db.store.LookupInvoice(ctx, ref)
			require.NoError(t, err)

			require.Equal(t, offerID, got.OfferID)
			require.Equal(
				t, invoice.Boat12Envelope, got.Boat12Envelope,
			)
			requireEnvelopeFields(t, got, data)
		})
	}
}

// testBoat11InvoiceInStore verifies that a BOAT 11 invoice has no side
// table row and reads back without BOAT 12 data.
func testBoat11InvoiceInStore(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	db := newDB(t)
	ctx := t.Context()

	invoice, err := randInvoice(lnwire.MilliSatoshi(5000))
	require.NoError(t, err)

	payHash := invoice.Terms.PaymentPreimage.Hash()

	addIndex, err := db.store.AddInvoice(ctx, invoice, payHash)
	require.NoError(t, err)

	ref := invpkg.InvoiceRefByHash(payHash)
	got, err := db.store.LookupInvoice(ctx, ref)
	require.NoError(t, err)

	require.False(t, got.IsBoat12)
	require.Zero(t, got.InvreqQuantity)
	require.True(t, got.OfferID.IsNone())
	require.Nil(t, got.OfferHash)
	require.Nil(t, got.InvreqPayerID)
	require.Nil(t, got.InvreqPayerNote)
	require.Nil(t, got.Boat12Envelope)

	_, err = db.queries.FetchBoat12Invoice(ctx, int64(addIndex))
	require.ErrorIs(t, err, sql.ErrNoRows)
}

// testBoat12InvoiceDeleteCascades verifies that deleting a BOAT 12 invoice also
// deletes its side table row. The registry does this when it deletes a
// canceled invoice on the fly.
func testBoat12InvoiceDeleteCascades(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	db := newDB(t)
	ctx := t.Context()

	offerID, offerHash := insertTestOffer(t, db)
	invoice, payHash := newBoat12Invoice(
		t, fn.Some(offerID), testEnvelope(fn.Some(offerHash)),
	)

	addIndex, err := db.store.AddInvoice(ctx, invoice, payHash)
	require.NoError(t, err)

	_, err = db.queries.FetchBoat12Invoice(ctx, int64(addIndex))
	require.NoError(t, err)

	payAddr := invoice.Terms.PaymentAddr
	err = db.store.DeleteInvoice(ctx, []invpkg.InvoiceDeleteRef{{
		PayHash:  payHash,
		PayAddr:  &payAddr,
		AddIndex: addIndex,
	}})
	require.NoError(t, err)

	_, err = db.queries.FetchBoat12Invoice(ctx, int64(addIndex))
	require.ErrorIs(t, err, sql.ErrNoRows)
}

// testBoat12InvoiceRejectsAMP verifies that the store refuses an invoice that
// is both a BOAT 12 and an AMP invoice, because the read path does not load
// the BOAT 12 data of an AMP invoice.
func testBoat12InvoiceRejectsAMP(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	db := newDB(t)
	ctx := t.Context()

	invoice, payHash := newBoat12Invoice(
		t, fn.None[int64](), testEnvelope(fn.None[[32]byte]()),
	)
	invoice.Terms.Features = ampFeatures
	invoice.Terms.PaymentPreimage = nil

	_, err := db.store.AddInvoice(ctx, invoice, payHash)
	require.ErrorIs(t, err, invpkg.ErrBoat12AMP)
}

// testBoat12InvoiceEnvelopeChecks verifies that the store refuses a BOAT 12
// invoice without an envelope or with one that does not decode, so that every
// later read of the invoice can decode its envelope.
func testBoat12InvoiceEnvelopeChecks(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	tests := []struct {
		name     string
		envelope []byte
		wantErr  error
	}{
		{
			name:    "no envelope",
			wantErr: invpkg.ErrBoat12NoEnvelope,
		},
		{
			name:     "envelope that does not decode",
			envelope: []byte{0x02, 0x21, 0x01},
			wantErr:  invpkg.ErrBoat12BadEnvelope,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()

			db := newDB(t)
			invoice, payHash := newBoat12Invoice(
				t, fn.None[int64](),
				testEnvelope(fn.None[[32]byte]()),
			)
			invoice.Boat12Envelope = tc.envelope

			_, err := db.store.AddInvoice(
				t.Context(), invoice, payHash,
			)
			require.ErrorIs(t, err, tc.wantErr)
		})
	}
}

// testBoat12InvoiceListPaths verifies that every list call returns the BOAT 12
// data of a BOAT 12 invoice.
func testBoat12InvoiceListPaths(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	db := newDB(t)
	ctx := t.Context()

	// The calls with an index return the invoices after it, so a BOAT 11
	// invoice takes the first add and settle index.
	boat11, err := randInvoice(lnwire.MilliSatoshi(5000))
	require.NoError(t, err)
	boat11Hash := boat11.Terms.PaymentPreimage.Hash()
	_, err = db.store.AddInvoice(ctx, boat11, boat11Hash)
	require.NoError(t, err)
	_, err = settleInvoice(
		db.store, invpkg.InvoiceRefByHash(boat11Hash), 0,
		boat11.Terms.Value,
	)
	require.NoError(t, err)

	offerID, offerHash := insertTestOffer(t, db)
	data := testEnvelope(fn.Some(offerHash))
	invoice, payHash := newBoat12Invoice(t, fn.Some(offerID), data)

	_, err = db.store.AddInvoice(ctx, invoice, payHash)
	require.NoError(t, err)

	requireFields := func(invoice invpkg.Invoice) {
		t.Helper()

		require.Equal(t, fn.Some(offerID), invoice.OfferID)
		requireEnvelopeFields(t, invoice, data)
	}

	pending, err := db.store.FetchPendingInvoices(ctx)
	require.NoError(t, err)
	require.Contains(t, pending, payHash)
	requireFields(pending[payHash])

	added, err := db.store.InvoicesAddedSince(ctx, 1)
	require.NoError(t, err)
	require.Len(t, added, 1)
	requireFields(added[0])

	resp, err := db.store.QueryInvoices(ctx, invpkg.InvoiceQuery{
		NumMaxInvoices: 10,
	})
	require.NoError(t, err)
	require.Len(t, resp.Invoices, 2)
	requireFields(resp.Invoices[1])

	// The release of the preimage leaves the HTLC pending settlement
	// until its final outcome is recorded.
	ref := invpkg.InvoiceRefByHash(payHash)
	pendingSettle, err := db.store.UpdateInvoice(
		ctx, ref, nil, getUpdateInvoice(1, invoice.Terms.Value),
	)
	require.NoError(t, err)
	require.Equal(t, invpkg.ContractPendingSettle, pendingSettle.State)
	requireFields(*pendingSettle)

	pendingSettles, err := db.store.FetchPendingSettleInvoices(ctx)
	require.NoError(t, err)
	require.Contains(t, pendingSettles, payHash)
	requireFields(pendingSettles[payHash])

	settled, err := db.store.UpdateInvoice(
		ctx, ref, nil,
		getFinalizeHtlcs(true, models.CircuitKey{HtlcID: 1}),
	)
	require.NoError(t, err)
	require.Equal(t, invpkg.ContractSettled, settled.State)
	requireFields(*settled)

	settledSince, err := db.store.InvoicesSettledSince(ctx, 1)
	require.NoError(t, err)
	require.Len(t, settledSince, 1)
	requireFields(settledSince[0])
}

// testDeleteCanceledKeepsBoat12 verifies that the canceled-invoice GC deletes
// a canceled BOAT 11 invoice and keeps a canceled BOAT 12 invoice. Without its
// row, a later HTLC could rebuild the invoice.
func testDeleteCanceledKeepsBoat12(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	db := newDB(t)
	ctx := t.Context()

	offerID, offerHash := insertTestOffer(t, db)
	boat12, boat12Hash := newBoat12Invoice(
		t, fn.Some(offerID), testEnvelope(fn.Some(offerHash)),
	)
	boat12Index, err := db.store.AddInvoice(ctx, boat12, boat12Hash)
	require.NoError(t, err)

	boat11 := newInvoice(t, false, false)
	_, err = db.store.AddInvoice(ctx, boat11, testInvoicePaymentHash)
	require.NoError(t, err)

	cancel := func(*invpkg.Invoice) (*invpkg.InvoiceUpdateDesc, error) {
		return &invpkg.InvoiceUpdateDesc{
			UpdateType: invpkg.CancelInvoiceUpdate,
			State: &invpkg.InvoiceStateUpdateDesc{
				NewState: invpkg.ContractCanceled,
			},
		}, nil
	}
	hashes := []lntypes.Hash{boat12Hash, testInvoicePaymentHash}
	for _, hash := range hashes {
		_, err = db.store.UpdateInvoice(
			ctx, invpkg.InvoiceRefByHash(hash), nil, cancel,
		)
		require.NoError(t, err)
	}

	require.NoError(t, db.store.DeleteCanceledInvoices(ctx))

	_, err = db.store.LookupInvoice(
		ctx, invpkg.InvoiceRefByHash(testInvoicePaymentHash),
	)
	require.ErrorIs(t, err, invpkg.ErrInvoiceNotFound)

	stored, err := db.store.LookupInvoice(
		ctx, invpkg.InvoiceRefByHash(boat12Hash),
	)
	require.NoError(t, err)
	require.Equal(t, invpkg.ContractCanceled, stored.State)

	_, err = db.queries.FetchBoat12Invoice(ctx, int64(boat12Index))
	require.NoError(t, err)
}

// pendingSettleBoat12Invoice returns a BOAT 12 invoice whose HTLC set of two
// parts completed in memory, in the state that the registry writes.
func pendingSettleBoat12Invoice(t *testing.T) (*invpkg.Invoice, lntypes.Hash) {
	t.Helper()

	invoice, payHash := newBoat12Invoice(
		t, fn.None[int64](), testEnvelope(fn.None[[32]byte]()),
	)

	acceptTime := time.Unix(10, 0)
	resolveTime := time.Unix(20, 0)
	invoice.State = invpkg.ContractPendingSettle
	invoice.AmtPaid = invoice.Terms.Value
	invoice.Htlcs = make(map[models.CircuitKey]*invpkg.InvoiceHTLC)
	for i := uint64(1); i <= 2; i++ {
		key := models.CircuitKey{
			ChanID: lnwire.NewShortChanIDFromInt(i),
			HtlcID: i,
		}
		invoice.Htlcs[key] = &invpkg.InvoiceHTLC{
			Amt:           invoice.Terms.Value / 2,
			MppTotalAmt:   invoice.Terms.Value,
			AcceptHeight:  100,
			AcceptTime:    acceptTime,
			ResolveTime:   resolveTime,
			Expiry:        200,
			State:         invpkg.HtlcStatePendingSettle,
			CustomRecords: make(map[uint64][]byte),
		}
	}

	return invoice, payHash
}

// testBoat12InvoiceAddWithHtlcs verifies that the store writes the HTLCs, the
// amount paid and the state of a BOAT 12 invoice with its row, and that the
// startup scan of pending settles finds the invoice.
func testBoat12InvoiceAddWithHtlcs(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	ctx := t.Context()
	db := newDB(t)
	invoice, payHash := pendingSettleBoat12Invoice(t)

	addIndex, err := db.store.AddInvoice(ctx, invoice, payHash)
	require.NoError(t, err)
	require.Equal(t, addIndex, invoice.AddIndex)

	ref := invpkg.InvoiceRefByHash(payHash)
	got, err := db.store.LookupInvoice(ctx, ref)
	require.NoError(t, err)
	require.Equal(t, invpkg.ContractPendingSettle, got.State)
	require.Equal(t, invoice.AmtPaid, got.AmtPaid)
	require.Zero(t, got.SettleIndex)
	require.Len(t, got.Htlcs, len(invoice.Htlcs))
	for key, htlc := range invoice.Htlcs {
		gotHtlc, ok := got.Htlcs[key]
		require.True(t, ok)
		require.Equal(t, htlc.Amt, gotHtlc.Amt)
		require.Equal(t, htlc.MppTotalAmt, gotHtlc.MppTotalAmt)
		require.Equal(t, htlc.State, gotHtlc.State)
		require.Equal(t, htlc.AcceptHeight, gotHtlc.AcceptHeight)
		require.Equal(t, htlc.Expiry, gotHtlc.Expiry)
		require.True(t, htlc.AcceptTime.Equal(gotHtlc.AcceptTime))
		require.True(t, htlc.ResolveTime.Equal(gotHtlc.ResolveTime))
	}

	pending, err := db.store.FetchPendingSettleInvoices(ctx)
	require.NoError(t, err)
	require.Contains(t, pending, payHash)
}

// failingHtlcQueries fails the second HTLC insert that it gets.
type failingHtlcQueries struct {
	invpkg.SQLInvoiceQueries

	inserts *int
}

// InsertInvoiceHTLC fails the second call and passes all others on.
func (q *failingHtlcQueries) InsertInvoiceHTLC(ctx context.Context,
	arg sqlc.InsertInvoiceHTLCParams) (int64, error) {

	*q.inserts++
	if *q.inserts == 2 {
		return 0, errInsertHtlc
	}

	return q.SQLInvoiceQueries.InsertInvoiceHTLC(ctx, arg)
}

// errInsertHtlc is the error of the failing HTLC insert.
var errInsertHtlc = errors.New("insert htlc failed")

// testBoat12InvoiceAddHtlcRollback verifies that the row and the HTLCs of a
// BOAT 12 invoice are one transaction: a failed HTLC insert leaves no row, and
// a later add of the same invoice succeeds.
func testBoat12InvoiceAddHtlcRollback(t *testing.T, newDB boat12DBMaker) {
	t.Parallel()

	ctx := t.Context()
	db := newDB(t)

	var inserts int
	executor := sqldb.NewTransactionExecutor(
		db.base,
		func(tx *sql.Tx) invpkg.SQLInvoiceQueries {
			return &failingHtlcQueries{
				SQLInvoiceQueries: db.base.WithTx(tx),
				inserts:           &inserts,
			}
		},
	)
	store := invpkg.NewSQLStore(
		executor, clock.NewTestClock(time.Unix(1, 0)),
	)

	invoice, payHash := pendingSettleBoat12Invoice(t)

	_, err := store.AddInvoice(ctx, invoice, payHash)
	require.ErrorIs(t, err, errInsertHtlc)
	require.Zero(t, invoice.AddIndex)

	ref := invpkg.InvoiceRefByHash(payHash)
	_, err = store.LookupInvoice(ctx, ref)
	require.ErrorIs(t, err, invpkg.ErrInvoiceNotFound)

	addIndex, err := store.AddInvoice(ctx, invoice, payHash)
	require.NoError(t, err)
	require.NotZero(t, addIndex)

	got, err := store.LookupInvoice(ctx, ref)
	require.NoError(t, err)
	require.Len(t, got.Htlcs, len(invoice.Htlcs))
}
