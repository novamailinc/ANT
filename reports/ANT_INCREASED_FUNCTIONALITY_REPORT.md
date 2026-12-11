ANT Increased Functionality Report

1 Purpose
Bitcoin Lightning is just for small amounts of Bitcoin. ANT is built
to be better than Bitcoin Lightning Network by increasing the
functionality for large amounts. This report documents every small
amount limit found in the LND template, the old value, the new AETHER
value, and the test proof for the new value.

2 Limits found in the LND template

1 Non wumbo channel maximum
Old value: 16777215 sats, 0.16777215 BTC.
Location: funding/manager.go, MaxBtcFundingAmount, defined as
(1<<24) minus 1. The comment in the code says this limit is defined
in BOAT 0002, and serves as an initial precautionary limit while
implementations are battle tested in the real world.
Meaning: a channel that is not a wumbo channel cannot be larger than
about 0.16 BTC. A payment cannot be larger than its channel, so
ordinary Lightning payments are small by design.
AETHER change: unchanged. The non wumbo limit stays 16777215 sats,
so old style small channels still work exactly as before.

2 Wumbo channel maximum
Old value: 1000000000 sats, 10 BTC.
Location: funding/manager.go, MaxBtcFundingAmountWumbo.
Meaning: even a wumbo channel, which is the large channel type in
Lightning, is capped at 10 BTC by a soft limit. A payment that needs
a channel larger than 10 BTC cannot be made at all.
New AETHER value: 10000000000 sats, 100 BTC.
AETHER change: MaxBtcFundingAmountWumbo is now 10000000000, and a
new constant MaxBtcFundingAmountAETHER is set to the same value.
The new cap is 10 times the old wumbo cap and about 596 times the
old non wumbo cap. The cap is still bounded, and ANT is regtest
only, so no real funds are at risk while the larger limits are
proven.

3 Confirmation scaling maximum
Old value: 16777215 sats.
Location: lnwallet/confscale.go, maxChannelSize. The comment in the
code says this matches MaxBtcFundingAmount (0.16777215 BTC).
Meaning: fee and confirmation scaling for a channel was calculated
against a maximum expected channel size of about 0.16 BTC. A larger
channel was always forced to the maximum of 6 confirmations, so the
scaling gave no useful signal for large channels.
New AETHER value: 10000000000 sats, 100 BTC.
AETHER change: maxChannelSize is now 10000000000, so confirmation
scaling covers large AETHER channels up to 100 BTC.

4 Wumbo channels off by default
Old value: WumboChans is false unless the operator sets the wumbo
channels flag.
Location: lncfg/protocol.go, WumboChans, and config.go, DefaultConfig.
Meaning: a fresh LND node refuses large channels unless the operator
knows to turn wumbo on. Large amounts are opt in, not the default.
New AETHER value: WumboChans is true by default.
AETHER change: DefaultConfig in config.go now sets WumboChans to
true, so a fresh ANT node creates and accepts large channels up to
the AETHER maximum of 100 BTC without the operator having to set
the wumbo flag.

5 Maximum payment inside a channel
Old value: a single payment is bounded by the usable value of its
channel, minus reserve. See server.go, RequiredRemoteMaxValue, which
allows the remote peer to use the full channel value minus a reserve
of one percent.
Meaning: the payment limit is the channel limit. Small channels mean
small payments. This is the real reason Lightning is for small
amounts: the channel cap is the payment cap.
New AETHER value: a single payment of up to about 99 BTC inside a
100 BTC channel, after the one percent reserve.
AETHER change: no code change was needed here, because this rule
already scales with channel size. Raising the channel cap to 100 BTC
raises the payment cap to about 99 BTC automatically.

3 What was not changed
1 The BOAT 0002 non wumbo limit of 16777215 sats is unchanged.
2 The one percent channel reserve in RequiredRemoteMaxValue is
unchanged.
3 The maximum number of HTLCs per channel is unchanged. That is a
count limit, not an amount limit.
4 Invoice amounts in zpay32 are bounded by the invoice format, not
by a small amount cap, so no change was needed there.

4 Test proof
The tests are in aether/limits_test.go, 7 tests.
1 TestAETHERChannelMaximumIs100BTC proves the AETHER maximum is
10000000000 sats and is above the old wumbo maximum of
1000000000 sats and above the old non wumbo maximum of
16777215 sats.
2 TestAETHERWumboMaximumIs100BTC proves the wumbo maximum is
10000000000 sats.
3 TestAETHERNonWumboMaximumUnchanged proves the non wumbo maximum
is still 16777215 sats.
4 TestAETHERLargeChannelAboveOldWumboCap proves a 20 BTC channel,
2000000000 sats, is above the old 10 BTC wumbo cap and inside the
new 100 BTC AETHER cap.
5 TestAETHERLargePaymentWithinLargeChannel proves a 5 BTC payment
fits inside a 20 BTC channel after reserve, and is above the old
0.16777215 BTC non wumbo channel maximum.
6 TestAETHERConfirmationScalingCoversLargeChannels proves a 50 BTC
channel scales to 3 confirmations with the new 100 BTC scale, and
a 100 BTC channel scales to the maximum of 6 confirmations.
7 TestAETHERChannelAboveNewCapIsRefused proves a 101 BTC channel
exceeds both the AETHER maximum and the wumbo maximum, so a
channel above the new cap is refused at the cap. A live regtest
attempt to open a 101 BTC channel was not run, so the refusal is
proven at the constant level, not by a live regtest attempt. That
live over cap test is recorded as incomplete below.

Run: go test ./aether/
Result: recorded in logs/ant_limits_test.log. All 7 tests must pass
for this report to be true. If any test fails, the limit change is
not proven.

5 Regtest large payment proof
A larger amount payment that would have been too large for Lightning
small amount limits is proven on regtest in the combined tool test.
See the combined test report for the payment amount, txid, block
height, and balances. The test uses a channel larger than the old
10 BTC wumbo cap and a payment larger than the old 0.16777215 BTC
non wumbo cap, on Bitcoin Core regtest only, with no mainnet funds.
