//go:build !kvdb_etcd
// +build !kvdb_etcd

package itest

import "github.com/novamailinc/ant/lntest"

// testEtcdFailover is an empty itest when ANT is not compiled with etcd
// support.
func testEtcdFailover(ht *lntest.HarnessTest) {}

// testLeaderHealthCheck is an empty itest when ANT is not compiled with etcd
// support.
func testLeaderHealthCheck(ht *lntest.HarnessTest) {}
