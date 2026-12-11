package lnwallet

import (
	"github.com/btcsuite/btcd/btcutil/v2"
	"github.com/novamailinc/ant/lnwire"
)

const (
	// minRequiredConfs is the minimum number of confirmations we'll
	// require for channel operations.
	minRequiredConfs = 1

	// maxRequiredConfs is the maximum number of confirmations we'll
	// require for channel operations.
	maxRequiredConfs = 6

	// maxChannelSize is the maximum expected channel size in satoshis.
	// AETHER raised this from 16777215 to 10000000000 to match the
	// AETHER maximum channel size of 100 BTC. It is the cap on how
	// large a channel may be, not the range confirmation scaling is
	// measured over. See scaleChannelMax below.
	maxChannelSize = 10000000000

	// scaleChannelMax is the channel size confirmation scaling is
	// measured over, in satoshis. It is the old non wumbo maximum of
	// 16777215 sats (0.16777215 BTC), unchanged from the LND template.
	//
	// BUG FIX, deep audit Dec 11 2026: the Dec 11 limit raise set the
	// scaling range to the new 100 BTC cap. That silently weakened
	// settlement safety for every large channel. A 20 BTC channel
	// scaled to 6 * 20 / 100 = 1 confirmation, and a 50 BTC channel
	// to 3, where the old rule always required the maximum of 6
	// confirmations for any channel above 0.16777215 BTC. Larger
	// amounts must carry at least as much settlement safety as
	// smaller ones, never less. The fix restores the old rule:
	// scaling only runs up to scaleChannelMax, and any channel above
	// it, including every AETHER large channel up to 100 BTC, waits
	// the maximum 6 confirmations.
	scaleChannelMax = 16777215
)

// ScaleNumConfs returns a linearly scaled number of confirmations based on the
// provided channel amount and push amount (for funding transactions). The push
// amount represents additional risk when receiving funds.
func ScaleNumConfs(chanAmt btcutil.Amount, pushAmt lnwire.MilliSatoshi) uint16 {
	// For channels above the scaling range, always require maximum
	// confirmations. This covers every AETHER large channel, up to
	// the 100 BTC cap, and it is the old LND wumbo rule, kept on
	// purpose: a large funding transaction must never confirm on
	// fewer blocks than a small one.
	if chanAmt > scaleChannelMax {
		return maxRequiredConfs
	}

	// Calculate total stake: channel amount + push amount. The push amount
	// represents value at risk for the receiver.
	scaleChannelMaxMsat := lnwire.NewMSatFromSatoshis(scaleChannelMax)
	stake := lnwire.NewMSatFromSatoshis(chanAmt) + pushAmt

	// Scale confirmations linearly based on stake.
	conf := uint64(maxRequiredConfs) * uint64(stake) /
		uint64(scaleChannelMaxMsat)

	// Bound the result between minRequiredConfs and maxRequiredConfs.
	if conf < minRequiredConfs {
		conf = minRequiredConfs
	}
	if conf > maxRequiredConfs {
		conf = maxRequiredConfs
	}

	return uint16(conf)
}

// FundingConfsForAmounts returns the number of confirmations to wait for a
// funding transaction, taking into account both the channel amount and any
// pushed amount (which represents additional risk).
func FundingConfsForAmounts(chanAmt btcutil.Amount,
	pushAmt lnwire.MilliSatoshi) uint16 {

	return ScaleNumConfs(chanAmt, pushAmt)
}
