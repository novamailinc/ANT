//go:build !darwin && !windows && !kvdb_etcd && !kvdb_postgres
// +build !darwin,!windows,!kvdb_etcd,!kvdb_postgres

package wait

import "time"

const (
	// MinerMempoolTimeout is the max time we will wait for a transaction
	// to propagate to the mining node's mempool.
	MinerMempoolTimeout = time.Minute * 2

	// ChannelOpenTimeout is the max time we will wait before a channel to
	// be considered opened. The bound is 180 seconds because AETHER tests
	// run on a shared host with few CPUs, where node operations take
	// longer than on fast CI hardware. Step 48o proved 90 seconds is
	// still too tight here: the data loss protection case timed out
	// waiting for a pending force close to clear after its sweep was
	// mined, a case that passed in earlier full runs. The same reason
	// applies to ChannelCloseTimeout and DefaultTimeout below.
	ChannelOpenTimeout = time.Second * 180

	// ChannelCloseTimeout is the max time we will wait before a channel is
	// considered closed.
	ChannelCloseTimeout = time.Second * 180

	// DefaultTimeout is a timeout that will be used for various wait
	// scenarios where no custom timeout value is defined.
	DefaultTimeout = time.Second * 180

	// AsyncBenchmarkTimeout is the timeout used when running the async
	// payments benchmark. Ten minutes, matching the remote database
	// timeouts file, because AETHER tests run on a shared host.
	AsyncBenchmarkTimeout = time.Minute * 10

	// NodeStartTimeout is the timeout value when waiting for a node to
	// become fully started.
	NodeStartTimeout = time.Minute * 3

	// SqliteBusyTimeout is the maximum time that a call to the sqlite db
	// will wait for the connection to become available.
	SqliteBusyTimeout = time.Second * 10

	// PaymentTimeout is the timeout used when sending payments.
	PaymentTimeout = time.Second * 120
)
