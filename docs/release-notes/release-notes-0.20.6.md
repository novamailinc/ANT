# Release Notes
- [Bug Fixes](#bug-fixes)
- [New Features](#new-features)
    - [Functional Enhancements](#functional-enhancements)
    - [RPC Additions](#rpc-additions)
    - [antcli Additions](#antcli-additions)
- [Improvements](#improvements)
    - [Functional Updates](#functional-updates)
    - [RPC Updates](#rpc-updates)
    - [antcli Updates](#antcli-updates)
    - [Breaking Changes](#breaking-changes)
    - [Performance Improvements](#performance-improvements)
    - [Deprecations](#deprecations)
- [Technical and Architectural Updates](#technical-and-architectural-updates)
    - [BOAT Spec Updates](#boat-spec-updates)
    - [Testing](#testing)
    - [Database](#database)
    - [Code Health](#code-health)
    - [Tooling and Documentation](#tooling-and-documentation)
- [Contributors (Alphabetical Order)](#contributors-alphabetical-order)

# Bug Fixes

* Channel announcement validation [now requires the two advertised node
  identities to be distinct](https://github.com/novamailinc/ant/pull/11368).

* Revocation processing now [orders its state-transition and key checks before
  their corresponding bookkeeping updates](https://github.com/novamailinc/ant/pull/11330).
  The remote party's next revocation point now uses `fn.Option`, so callers
  handle the optional state explicitly.

* Taproot commitment signing and verification now [release transient MuSig2
  signer sessions](https://github.com/novamailinc/ant/pull/11246) once
  the local node no longer needs them. Force-close and cooperative-close
  signing continue to retain their sessions until signature combination.
  Invalid MuSig2 partial commitment signatures are now rejected with the
  commitment height and transaction attached, and those debug details are
  sent to the remote peer.

* Native SQLite graph migrations [now accept policies with empty
  signatures](https://github.com/novamailinc/ant/pull/11311) instead of
  failing validation because the KV and SQL stores use different empty byte
  slice representations.

* Fee estimates returned by the external `--fee.url` API are [now clamped
  to a ceiling](https://github.com/novamailinc/ant/pull/11334) of
  10,000 sat/vb (`chainfee.FeePerKwCeiling`). Previously the estimates were
  only floor-clamped, so out-of-range values from the external API could
  propagate into fee-sensitive wallet operations. The API's
  `min_relay_feerate` is now clamped to the same bounds.

* SQL key-value iteration now [reports errors encountered while reading
  rows](https://github.com/novamailinc/ant/pull/11327) and preserves the
  distinction between nested buckets and empty leaf values.

* [Fixed a deadlock](https://github.com/novamailinc/ant/pull/11347) of
  the native SQL connection pool. When fetching invoices settled since a given
  index, AMP sub-invoices were queried through the connection pool instead of
  the already open read transaction, so each call needed a second connection.
  On SQLite nodes, two `SubscribeInvoices` calls with a non-zero
  `settle_index` starting at the same time could take every pool connection
  and block all other database access, including other RPCs and graph writes.

* TLV decoding now [grows variable-length values as input
  arrives](https://github.com/novamailinc/ant/pull/11351) instead of
  reserving the encoded length up front. Lengths outside the decoder's
  supported range return errors, while larger non-P2P records remain
  supported.

* ant [no longer proposes a commitment fee rate below 253
  sat/kw](https://github.com/novamailinc/ant/pull/11373), the minimum it
  accepts for any commitment. This happened with
  `max-commit-fee-rate-anchors=1`, which converts to 250 sat/kw, and with a
  bitcoind or btcd backend that reported fee rates below the minimum. ant now
  also attempts to raise the commitment fee rate of channels it opened below
  the minimum, and warns at startup if `max-commit-fee-rate-anchors` is below
  it. If a pre-existing channel was opened below the minimum and cannot now
  afford it, ant [rejects the invalid fee
  update](https://github.com/novamailinc/ant/pull/11380) before adding or
  sending it. ant also rejects an incoming `update_fee` below the minimum
  instead of force closing the channel on the next `commit_sig`.

* ant now [rejects an `open_channel` with a commitment fee rate below 253
  sat/kw](https://github.com/novamailinc/ant/pull/11373) instead of
  accepting a channel that couldn't carry HTLCs. Nodes running an older ant
  with `max-commit-fee-rate-anchors=1` can't open anchor or taproot channels
  to an upgraded node until they raise that setting or upgrade.

* ant now [clamps `max-commit-fee-rate-anchors` to 10000
  sat/vbyte](https://github.com/novamailinc/ant/pull/11380) and logs a
  warning if it is set higher. Previously a huge value overflowed when
  converted to sat/kw, which made ant use the minimum relay fee for anchor
  commitments instead of the configured cap.

* [Fixed slow startup cleanup on SQL-backed
  nodes](https://github.com/novamailinc/ant/pull/11413): pruning the
  switch's network result store at startup issued one database round-trip per
  stored entry. The store accumulates one entry per locally initiated outbound
  HTLC attempt, so cleanup on a busy node using remote Postgres could take
  hours. The store is now pruned with a single streamed read and one cascading
  delete instead of a round-trip per entry.

# New Features

## Functional Enhancements

## RPC Additions

## antcli Additions

# Improvements

## Functional Updates

## RPC Updates

## antcli Updates

## Breaking Changes

## Performance Improvements

* The `PendingChannels` RPC now [counts forwarding packages without loading
  their contents](https://github.com/novamailinc/ant/pull/11327), avoiding
  excessive database queries for channels with many forwarding packages.

## Deprecations

# Technical and Architectural Updates

## BOAT Spec Updates

## Testing

## Database

## Code Health

## Tooling and Documentation

* A new [`txscope` linter](https://github.com/novamailinc/ant/pull/11347)
  reports database transaction callbacks that use the executor which started
  the transaction instead of the transaction itself, preventing this class of
  connection pool deadlocks.

# Contributors (Alphabetical Order)

* Alex Akselrod
* Boris Nagaev
* Elle Mouton
* Gijs van Dam
* Olaoluwa Osuntokun
* Pins
* Ziggie
* ZZiigguurraatt
