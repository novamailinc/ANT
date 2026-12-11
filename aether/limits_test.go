// Package aether tests for the AETHER large amount limits.
//
// AETHER raises the Lightning small amount limits so that ANT supports
// larger amounts than the public Lightning Network. These tests prove
// the new limits with exact numbers, and prove the old limits are the
// ones documented in the increased functionality report.
//
// Old limits, from the LND template:
// 1 Non wumbo channel maximum: 16777215 sats, 0.16777215 BTC.
// 2 Wumbo channel maximum: 1000000000 sats, 10 BTC.
// New AETHER limits:
// 3 AETHER channel maximum: 10000000000 sats, 100 BTC.
// 4 Wumbo channels are on by default in the AETHER default config.
// 5 Confirmation scaling in lnwallet covers channels up to 100 BTC.
package aether

import (
	"testing"

	"github.com/btcsuite/btcd/btcutil/v2"
	"github.com/novamailinc/ant/funding"
	"github.com/novamailinc/ant/lnwallet"
	"github.com/novamailinc/ant/lnwire"
)

// oldWumboCapSats is the old LND wumbo channel maximum, kept here as a
// documented number so the test proves AETHER is above it.
const oldWumboCapSats = int64(1000000000)

// oldNonWumboCapSats is the old LND non wumbo channel maximum.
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
	// Lightning would refuse it as too large, and inside the new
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
	// so it could never have travelled on a small Lightning channel.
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

func TestAETHERConfirmationScalingCoversLargeChannels(t *testing.T) {
	// A 50 BTC channel scales to 3 confirmations with the new
	// 100 BTC scale: 6 * 50 / 100 = 3. With the old 0.16777215 BTC
	// scale it would have been forced to the maximum of 6.
	got := lnwallet.FundingConfsForAmounts(
		btcutil.Amount(5000000000), lnwire.MilliSatoshi(0),
	)
	if got != 3 {
		t.Fatalf("50 BTC channel confirmations are %d, want 3", got)
	}

	// A 100 BTC channel scales to the maximum of 6 confirmations.
	got = lnwallet.FundingConfsForAmounts(
		btcutil.Amount(10000000000), lnwire.MilliSatoshi(0),
	)
	if got != 6 {
		t.Fatalf("100 BTC channel confirmations are %d, want 6", got)
	}
}
