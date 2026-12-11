package lncfg_test

import (
	"testing"

	"github.com/novamailinc/ant/kvdb"
	"github.com/novamailinc/ant/lncfg"
	"github.com/stretchr/testify/require"
)

// TestDBDefaultConfig tests that the default DB config is created as expected.
func TestDBDefaultConfig(t *testing.T) {
	defaultConfig := lncfg.DefaultDB()

	require.Equal(t, lncfg.BoltBackend, defaultConfig.Backend)
	require.Equal(
		t, kvdb.DefaultBoatAutoCompactMinAge,
		defaultConfig.Boat.AutoCompactMinAge,
	)
	require.Equal(t, kvdb.DefaultDBTimeout, defaultConfig.Boat.DBTimeout)
	// Implicitly, the following fields are default to false.
	require.False(t, defaultConfig.Boat.AutoCompact)
	require.True(t, defaultConfig.Boat.NoFreelistSync)
}
