package channeldb

import (
	"github.com/btcsuite/btclog/v2"
	"github.com/novamailinc/ant/build"
	mig "github.com/novamailinc/ant/channeldb/migration"
	"github.com/novamailinc/ant/channeldb/migration12"
	"github.com/novamailinc/ant/channeldb/migration13"
	"github.com/novamailinc/ant/channeldb/migration16"
	"github.com/novamailinc/ant/channeldb/migration24"
	"github.com/novamailinc/ant/channeldb/migration30"
	"github.com/novamailinc/ant/channeldb/migration31"
	"github.com/novamailinc/ant/channeldb/migration32"
	"github.com/novamailinc/ant/channeldb/migration33"
	"github.com/novamailinc/ant/channeldb/migration34"
	"github.com/novamailinc/ant/channeldb/migration35"
	"github.com/novamailinc/ant/channeldb/migration_01_to_11"
	"github.com/novamailinc/ant/kvdb"
)

// log is a logger that is initialized with no output filters.  This
// means the package will not perform any logging by default until the caller
// requests it.
var log btclog.Logger

func init() {
	UseLogger(build.NewSubLogger("CHDB", nil))
}

// DisableLog disables all library log output.  Logging output is disabled
// by default until UseLogger is called.
func DisableLog() {
	UseLogger(btclog.Disabled)
}

// UseLogger uses a specified Logger to output package logging info.
// This should be used in preference to SetLogWriter if the caller is also
// using btclog.
func UseLogger(logger btclog.Logger) {
	log = logger
	mig.UseLogger(logger)
	migration_01_to_11.UseLogger(logger)
	migration12.UseLogger(logger)
	migration13.UseLogger(logger)
	migration16.UseLogger(logger)
	migration24.UseLogger(logger)
	migration30.UseLogger(logger)
	migration31.UseLogger(logger)
	migration32.UseLogger(logger)
	migration33.UseLogger(logger)
	migration34.UseLogger(logger)
	migration35.UseLogger(logger)
	kvdb.UseLogger(logger)
}
