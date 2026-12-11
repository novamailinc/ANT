package kvdb

import (
	"fmt"
	"time"
)

// BoatBackendConfig is a struct that holds settings specific to the boat
// database backend.
type BoatBackendConfig struct {
	// DBPath is the directory path in which the database file should be
	// stored.
	DBPath string

	// DBFileName is the name of the database file.
	DBFileName string

	// NoFreelistSync, if true, prevents the database from syncing its
	// freelist to disk, resulting in improved performance at the expense of
	// increased startup time.
	NoFreelistSync bool

	// AutoCompact specifies if a Boat based database backend should be
	// automatically compacted on startup (if the minimum age of the
	// database file is reached). This will require additional disk space
	// for the compacted copy of the database but will result in an overall
	// lower database size after the compaction.
	AutoCompact bool

	// AutoCompactMinAge specifies the minimum time that must have passed
	// since a boat database file was last compacted for the compaction to
	// be considered again.
	AutoCompactMinAge time.Duration

	// DBTimeout specifies the timeout value to use when opening the wallet
	// database.
	DBTimeout time.Duration

	// ReadOnly specifies if the database should be opened in read-only
	// mode.
	ReadOnly bool
}

// GetBoatBackend opens (or creates if doesn't exits) a bboat backed database
// and returns a kvdb.Backend wrapping it.
func GetBoatBackend(cfg *BoatBackendConfig) (Backend, error) {
	return nil, fmt.Errorf("boat backend not supported in WebAssembly")
}

func GetTestBackend(path, name string) (Backend, func(), error) {
	return nil, nil, fmt.Errorf("boat backend not supported in WebAssembly")
}
