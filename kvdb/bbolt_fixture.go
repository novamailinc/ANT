package kvdb

import (
	"path/filepath"
	"testing"

	"github.com/btcsuite/btcwallet/walletdb"
	"github.com/stretchr/testify/require"
)

type boatFixture struct {
	t       *testing.T
	tempDir string
}

func NewBoatFixture(t *testing.T) *boatFixture {
	return &boatFixture{
		t:       t,
		tempDir: t.TempDir(),
	}
}

func (b *boatFixture) NewBackend() walletdb.DB {
	dbPath := filepath.Join(b.tempDir)

	db, err := GetBoltBackend(&BoltBackendConfig{
		DBPath:         dbPath,
		DBFileName:     "test.db",
		NoFreelistSync: true,
		DBTimeout:      DefaultDBTimeout,
		ReadOnly:       false,
	})
	require.NoError(b.t, err)

	return db
}
