package invoices

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/novamailinc/ant/lntypes"
	"github.com/novamailinc/ant/lnwire"
)

// ErrCanceledBoat12Kept refuses the delete of a canceled BOAT 12 invoice.
var ErrCanceledBoat12Kept = errors.New("a canceled BOAT 12 invoice is kept, " +
	"so that no later HTLC can rebuild it")

// CheckCanceledDelete returns ErrCanceledBoat12Kept for a BOAT 12 invoice. The
// canceled row is the only record that refuses a later HTLC, because an HTLC
// without a row rebuilds the invoice from its envelope.
func CheckCanceledDelete(invoice *Invoice) error {
	if invoice.IsBoat12 {
		return ErrCanceledBoat12Kept
	}

	return nil
}

// memoryInvoiceUpdater is an InvoiceUpdater that writes nothing. UpdateInvoice
// changes the invoice itself, so this updater lets the update logic run on a
// memory set.
type memoryInvoiceUpdater struct{}

// AddHtlc does nothing.
func (memoryInvoiceUpdater) AddHtlc(CircuitKey, *InvoiceHTLC) error {
	return nil
}

// ResolveHtlc does nothing.
func (memoryInvoiceUpdater) ResolveHtlc(CircuitKey, HtlcState,
	time.Time) error {

	return nil
}

// AddAmpHtlcPreimage does nothing.
func (memoryInvoiceUpdater) AddAmpHtlcPreimage([32]byte, CircuitKey,
	lntypes.Preimage) error {

	return nil
}

// UpdateInvoiceState does nothing.
func (memoryInvoiceUpdater) UpdateInvoiceState(ContractState,
	*lntypes.Preimage) error {

	return nil
}

// UpdateInvoiceAmtPaid does nothing.
func (memoryInvoiceUpdater) UpdateInvoiceAmtPaid(lnwire.MilliSatoshi) error {
	return nil
}

// UpdateAmpState does nothing.
func (memoryInvoiceUpdater) UpdateAmpState([32]byte, InvoiceStateAMP,
	CircuitKey) error {

	return nil
}

// Finalize does nothing.
func (memoryInvoiceUpdater) Finalize(UpdateType) error {
	return nil
}

// isInvoiceNotFound returns true for the errors that mean that no single
// invoice row matches a reference.
func isInvoiceNotFound(err error) bool {
	return errors.Is(err, ErrInvoiceNotFound) ||
		errors.Is(err, ErrNoInvoicesCreated) ||
		errors.Is(err, ErrInvRefEquivocation)
}

// rebuildsBoat12 returns true when the HTLC has an invoice envelope and a path
// id, and the registry has a reconstructor to rebuild the invoice.
func (i *InvoiceRegistry) rebuildsBoat12(ctx *invoiceUpdateCtx) bool {
	return ctx.invoiceEnvelope != nil && ctx.pathID != nil &&
		i.cfg.Boat12Reconstructor != nil
}

// rebuildBoat12Invoice rebuilds the BOAT 12 invoice of the HTLC from its
// invoice envelope, with an empty HTLC set.
func (i *InvoiceRegistry) rebuildBoat12Invoice(
	ctx *invoiceUpdateCtx) (*Invoice, error) {

	// NotifyExitHopHtlc has no context to pass on.
	invoice, err := i.cfg.Boat12Reconstructor.ReconstructInvoice(
		context.TODO(), ctx.invoiceEnvelope, *ctx.pathID, ctx.hash,
	)
	if err != nil {
		return nil, err
	}

	invoice.Htlcs = make(map[CircuitKey]*InvoiceHTLC)

	return invoice, nil
}

// lookupInvoice returns the invoice row of the reference, or else a copy of
// the memory set of its payment hash. It reports whether the invoice comes
// from a memory set. When neither exists, it returns the error of the row
// lookup.
func (i *InvoiceRegistry) lookupInvoice(ctx context.Context,
	ref InvoiceRef) (Invoice, bool, error) {

	invoice, err := i.idb.LookupInvoice(ctx, ref)
	hash := ref.PayHash()
	if !isInvoiceNotFound(err) || hash == nil {
		return invoice, false, err
	}

	i.boat12SetsMtx.Lock()
	entry, ok := i.boat12Sets[*hash]
	i.boat12SetsMtx.Unlock()
	if !ok {
		return invoice, false, err
	}

	memory, err := CopyInvoice(entry)
	if err != nil {
		return Invoice{}, false, err
	}

	return *memory, true, nil
}

// updateInvoice updates the invoice of the reference. It is the one place that
// updates a memory set. A memory set that releases the preimage gets its row
// here, before the caller can give out the preimage. A canceled memory set also
// gets its row here.
func (i *InvoiceRegistry) updateInvoice(ctx context.Context, ref InvoiceRef,
	setID *SetID, rebuilt *Invoice,
	callback InvoiceUpdateCallback) (*Invoice, error) {

	// Only an AMP reference by set id has no payment hash. Memory sets are
	// keyed by payment hash, and a BOAT 12 invoice is never AMP.
	hash := ref.PayHash()
	if hash == nil {
		return i.idb.UpdateInvoice(ctx, ref, setID, callback)
	}

	update, err := i.updateBoat12Set(ctx, *hash, rebuilt, callback)
	if err != nil {
		return nil, err
	}
	if !update.found {
		return i.idb.UpdateInvoice(ctx, ref, setID, callback)
	}

	// The event loop reads the events, and it can wait for the mutex of
	// the memory sets. So the Open event goes out after the update.
	if update.opened != nil {
		i.notifyClients(*hash, update.opened, nil)
	}

	return update.invoice, nil
}

// boat12SetUpdate is the result of updateBoat12Set.
type boat12SetUpdate struct {
	// invoice is the updated invoice.
	invoice *Invoice

	// opened is the content of the Open event of a new row. It is nil when
	// no row was written.
	opened *Invoice

	// found is true when a memory set or a rebuilt invoice existed for the
	// hash. Only then does the update run on a memory set. A memory set
	// next to a row goes, and found is false, so that the update runs on
	// the row.
	found bool
}

// updateBoat12Set runs the update logic on a copy of the memory set of the
// hash, or of the rebuilt invoice when no memory set exists. A result that
// released the preimage or is canceled goes to the invoice database. On an
// error, the memory set does not change.
func (i *InvoiceRegistry) updateBoat12Set(ctx context.Context,
	hash lntypes.Hash, rebuilt *Invoice,
	callback InvoiceUpdateCallback) (boat12SetUpdate, error) {

	i.boat12SetsMtx.Lock()
	defer i.boat12SetsMtx.Unlock()

	entry, ok := i.boat12Sets[hash]
	switch {
	case !ok && rebuilt == nil:
		return boat12SetUpdate{}, nil

	case !ok:
		entry = rebuilt

	// The i.idb.AddInvoice call below can commit the row and still return
	// an error, for example when the commit ack is lost. The memory set
	// then stays, but the row has the outcome. The lookup only checks if a
	// row exists, so its invoice is not used. With a row, the memory set
	// goes, and i.idb.UpdateInvoice after this call reads the row again and
	// runs the callback in the same transaction as its write.
	default:
		_, err := i.idb.LookupInvoice(ctx, InvoiceRefByHash(hash))
		if err == nil {
			delete(i.boat12Sets, hash)

			return boat12SetUpdate{}, nil
		}
		if !isInvoiceNotFound(err) {
			return boat12SetUpdate{found: true}, err
		}
	}

	invoice, err := CopyInvoice(entry)
	if err != nil {
		return boat12SetUpdate{found: true}, err
	}

	invoice, err = UpdateInvoice(
		&hash, invoice, i.cfg.Clock.Now(), callback,
		memoryInvoiceUpdater{},
	)
	if err != nil {
		return boat12SetUpdate{found: true}, err
	}

	switch {
	// A canceled set gets a canceled row, so that no later HTLC can
	// rebuild the invoice.
	case invoice.State.PreimageReleased(),
		invoice.State == ContractCanceled:

		_, err := i.idb.AddInvoice(ctx, invoice, hash)
		if err != nil {
			return boat12SetUpdate{found: true}, fmt.Errorf(
				"unable to write BOAT 12 invoice %v: %w", hash,
				err,
			)
		}
		delete(i.boat12Sets, hash)

		// The Open event shows the invoice as it was before the
		// update. No one changes the entry, so the event can keep
		// it.
		opened := *entry
		opened.AddIndex = invoice.AddIndex

		return boat12SetUpdate{
			invoice: invoice,
			opened:  &opened,
			found:   true,
		}, nil

	// A set without an accepted HTLC holds nothing, so it goes.
	case len(invoice.HTLCSet(nil, HtlcStateAccepted)) == 0:
		delete(i.boat12Sets, hash)

	default:
		i.boat12Sets[hash] = invoice
	}

	return boat12SetUpdate{invoice: invoice, found: true}, nil
}
