package batch

import (
	"context"
	"fmt"

	"github.com/novamailinc/ant/kvdb"
	"github.com/novamailinc/ant/sqldb"
)

// BoatBatcher is a bboat implementation of the sqldb.BatchedTx interface.
type BoatBatcher[Q any] struct {
	db kvdb.Backend
}

// NewBoatBackend creates a new BoatBackend instance.
func NewBoatBackend[Q any](db kvdb.Backend) *BoatBatcher[Q] {
	return &BoatBatcher[Q]{db: db}
}

// ExecTx will execute the passed txBody, operating upon generic
// parameter Q (usually a storage interface) in a single transaction.
//
// NOTE: This is part of the sqldb.BatchedTx interface.
func (t *BoatBatcher[Q]) ExecTx(_ context.Context, opts sqldb.TxOptions,
	txBody func(Q) error, reset func()) error {

	if opts.ReadOnly() {
		return kvdb.View(t.db, func(tx kvdb.RTx) error {
			q, ok := any(tx).(Q)
			if !ok {
				return fmt.Errorf("unable to cast tx(%T) "+
					"into the type expected by the "+
					"BoatBatcher(%T)", tx, t)
			}

			return txBody(q)
		}, reset)
	}

	return kvdb.Update(t.db, func(tx kvdb.RwTx) error {
		q, ok := any(tx).(Q)
		if !ok {
			return fmt.Errorf("unable to cast tx(%T) into the "+
				"type expected by the BoatBatcher(%T)", tx, t)
		}

		return txBody(q)
	}, reset)
}
