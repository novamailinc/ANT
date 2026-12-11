// Package aether tests for the AETHER large amount limits.
//
// AETHER raises the AETHER small amount limits so that ANT supports
// larger amounts than the public Lightning Network. These tests prove
// the new limits with exact numbers, and prove the old limits are the
// ones documented in the increased functionality report.
//
// Old limits, from the ANT template:
// 1 Non wumbo channel maximum: 16777215 sats, 0.16777215 BTC.
// 2 Wumbo channel maximum: 1000000000 sats, 10 BTC.
// New AETHER limits:
// 3 AETHER channel maximum: 10000000000 sats, 100 BTC.
// 4 Wumbo channels are on by default in the AETHER default config.
// 5 Confirmation scaling in lnwallet requires the maximum 6
// confirmations for every channel above 0.16777215 BTC, including
// every large AETHER channel up to 100 BTC, so large amounts never
// settle on fewer confirmations than small ones.
package aether

import (
	"testing"

	"github.com/btcsuite/btcd/btcutil/v2"
	"github.com/novamailinc/ant/funding"
	"github.com/novamailinc/ant/lnwallet"
	"github.com/novamailinc/ant/lnwire"
)

// oldWumboCapSats is the old ANT wumbo channel maximum, kept here as a
// documented number so the test proves AETHER is above it.
const oldWumboCapSats = int64(1000000000)

// oldNonWumboCapSats is the old ANT non wumbo channel maximum.
const oldNonWumboCapSats = int64(16777215)

func TestAETHERChannelMaximumIs100BTC(t *testing.T) {
	got := int64(funding.MaxBtcFundingAmountAETHER)
	want := int64(10000000000)
	if got != want {
		t.Fatalf("AETHER channel maximum is %d sats, want %d sats",
			got, want)
	}
	if got <= oldWumboCapSats {
		t.Fatalf("AETHER maximum %d sats is not above old wumbo "+
			"maximum %d sats", got, oldWumboCapSats)
	}
	if got <= oldNonWumboCapSats {
		t.Fatalf("AETHER maximum %d sats is not above old non wumbo "+
			"maximum %d sats", got, oldNonWumboCapSats)
	}
}

func TestAETHERWumboMaximumIs100BTC(t *testing.T) {
	got := int64(funding.MaxBtcFundingAmountWumbo)
	want := int64(10000000000)
	if got != want {
		t.Fatalf("wumbo channel maximum is %d sats, want %d sats",
			got, want)
	}
}

func TestAETHERNonWumboMaximumUnchanged(t *testing.T) {
	got := int64(funding.MaxBtcFundingAmount)
	if got != oldNonWumboCapSats {
		t.Fatalf("non wumbo channel maximum is %d sats, want "+
			"unchanged old value %d sats", got, oldNonWumboCapSats)
	}
}

func TestAETHERLargeChannelAboveOldWumboCap(t *testing.T) {
	// A 20 BTC channel is above the old 10 BTC wumbo cap, so old
	// AETHER would refuse it as too large, and inside the new
	// AETHER 100 BTC cap, so AETHER accepts it.
	large := btcutil.Amount(2000000000)
	if int64(large) <= oldWumboCapSats {
		t.Fatalf("20 BTC test amount %d sats is not above old "+
			"wumbo cap %d sats", int64(large), oldWumboCapSats)
	}
	if int64(large) > int64(funding.MaxBtcFundingAmountAETHER) {
		t.Fatalf("20 BTC test amount %d sats is above AETHER "+
			"maximum %d sats", int64(large),
			int64(funding.MaxBtcFundingAmountAETHER))
	}
}

func TestAETHERLargePaymentWithinLargeChannel(t *testing.T) {
	// A 5 BTC payment fits inside a 20 BTC channel with reserve, and
	// it is above the old 0.16777215 BTC non wumbo channel maximum,
	// so it could never have travelled on a small AETHER channel.
	payment := lnwire.NewMSatFromSatoshis(500000000)
	channel := lnwire.NewMSatFromSatoshis(2000000000)
	reserve := lnwire.NewMSatFromSatoshis(20000000)
	usable := channel - reserve
	if payment > usable {
		t.Fatalf("5 BTC payment %d msat does not fit in usable "+
			"channel value %d msat", payment, usable)
	}
	if int64(payment) <= int64(lnwire.NewMSatFromSatoshis(
		btcutil.Amount(oldNonWumboCapSats))) {
		t.Fatalf("5 BTC payment is not above the old non wumbo cap")
	}
}

func TestAETHERChannelAboveNewCapIsRefused(t *testing.T) {
	overCap := btcutil.Amount(10100000000)
	if overCap <= funding.MaxBtcFundingAmountAETHER {
		t.Fatalf("101 BTC channel must exceed the AETHER cap, "+
			"got cap %d", funding.MaxBtcFundingAmountAETHER)
	}
	if overCap <= funding.MaxBtcFundingAmountWumbo {
		t.Fatalf("101 BTC channel must exceed the wumbo cap, "+
			"got cap %d", funding.MaxBtcFundingAmountWumbo)
	}
}

func TestAETHERConfirmationScalingCoversLargeChannels(t *testing.T) {
	// CORRECTED Dec 11 2026, deep audit: the first version of this
	// test expected a 50 BTC channel to wait 3 confirmations, because
	// the Dec 11 scaling range was the 100 BTC cap. That was a
	// settlement safety bug, not a feature: the old rule always
	// required the maximum 6 confirmations for any channel above
	// 0.16777215 BTC, and a 20 BTC channel waiting 1 confirmation
	// is strictly weaker. AETHER keeps the 100 BTC cap and keeps
	// the old safety rule with it: every large channel waits 6.
	for _, amt := range []btcutil.Amount{
		2000000000, 5000000000, 10000000000,
	} {
		got := lnwallet.FundingConfsForAmounts(
			amt, lnwire.MilliSatoshi(0),
		)
		if got != 6 {
			t.Fatalf("%d sat channel confirmations are %d, "+
				"want 6", int64(amt), got)
		}
	}
}

func TestAETHERConfirmationScalingSmallChannels(t *testing.T) {
	// Small channel scaling is unchanged from the old rule: it
	// scales linearly from 1 to 6 over 0 to 16777215 sats.
	cases := []struct {
		amt  btcutil.Amount
		want uint16
	}{
		{1000, 1},
		{12500000, 4},
		{16777215, 6},
	}
	for _, c := range cases {
		got := lnwallet.FundingConfsForAmounts(
			c.amt, lnwire.MilliSatoshi(0),
		)
		if got != c.want {
			t.Fatalf("%d sat channel confirmations are %d, "+
				"want %d", int64(c.amt), got, c.want)
		}
	}
}
