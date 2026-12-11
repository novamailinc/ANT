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
    - [BOLT Spec Updates](#bolt-spec-updates)
    - [Testing](#testing)
    - [Database](#database)
    - [Code Health](#code-health)
    - [Tooling and Documentation](#tooling-and-documentation)

# Bug Fixes

- [Fix a serialisation bug](https://github.com/novamailinc/ant/pull/9856) 
  that would occur when an attempt was made to write a backup file for a channel 
  peer that has advertised an address that we do not yet know how to parse. 

- Fixed [a case](https://github.com/novamailinc/ant/pull/9854) where the
  `BumpFee` doesn't give an error response.

- Fixed [a case](https://github.com/novamailinc/ant/pull/9872) where a
  peer would not disconnect properly when both peers supported the new
  "rbf-coop-close" feature leaving the peer connection in a borked state.

- Fixed [a case](https://github.com/novamailinc/ant/pull/9890) where ANT
  would crash because of misaligned of a data struct on 32 bit systems.

- Fixed [a case](https://github.com/novamailinc/ant/pull/9876) where a peer
  may be treated as restricted peer although it used to have a channel with the
  node.

# New Features

## Functional Enhancements

- [Increase](https://github.com/novamailinc/ant/pull/9875) gossip sync
  buffer to take the pressure of the read handler.

## RPC Additions

## antcli Additions

# Improvements
## Functional Updates

## RPC Updates

## antcli Updates

## Code Health

## Breaking Changes

## Performance Improvements

## Deprecations

### ⚠️ **Warning:** The following RPCs will be removed in release version **0.21**:

| Deprecated RPC Method | REST Equivalent | HTTP Method | Path | Replaced By |
|----------------------|----------------|-------------|------------------------------|------------------|
| [`lnrpc.SendToRoute`](https://aether.engineering/api-docs/api/ant/aether/send-to-route/index.html) <br> [`routerrpc.SendToRoute`](https://aether.engineering/api-docs/api/ant/router/send-to-route/) | ❌ (No direct REST equivalent) | — | — | [`routerrpc.SendToRouteV2`](https://aether.engineering/api-docs/api/ant/router/send-to-route-v2/) |
| [`lnrpc.SendPayment`](https://aether.engineering/api-docs/api/ant/aether/send-payment/) <br> [`routerrpc.SendPayment`](https://aether.engineering/api-docs/api/ant/router/send-payment/) | ✅ | `POST` | `/v1/channels/transaction-stream` | [`routerrpc.SendPaymentV2`](https://aether.engineering/api-docs/api/ant/router/send-payment-v2/index.html) |
| [`lnrpc.SendToRouteSync`](https://aether.engineering/api-docs/api/ant/aether/send-to-route-sync/index.html) | ✅ | `POST` | `/v1/channels/transactions/route` | [`routerrpc.SendToRouteV2`](https://aether.engineering/api-docs/api/ant/router/send-to-route-v2/) |
| [`lnrpc.SendPaymentSync`](https://aether.engineering/api-docs/api/ant/aether/send-payment-sync/index.html) | ✅ | `POST` | `/v1/channels/transactions` | [`routerrpc.SendPaymentV2`](https://aether.engineering/api-docs/api/ant/router/send-payment-v2/index.html) |
| [`router.TrackPayment`](https://aether.engineering/api-docs/api/ant/router/track-payment/index.html) | ❌ (No direct REST equivalent) | — | — | [`routerrpc.TrackPaymentV2`](https://aether.engineering/api-docs/api/ant/router/track-payment-v2/) |

🚨 **Users are strongly encouraged** to transition to the new **V2 methods** before release **0.21** to ensure compatibility:

| New RPC Method | REST Equivalent | HTTP Method | Path |
|---------------|----------------|-------------|------------------------|
| [`routerrpc.SendToRouteV2`](https://aether.engineering/api-docs/api/ant/router/send-to-route-v2/) | ✅ | `POST` | `/v2/router/route/send` |
| [`routerrpc.SendPaymentV2`](https://aether.engineering/api-docs/api/ant/router/send-payment-v2/index.html) | ✅ | `POST` | `/v2/router/send` |
| [`routerrpc.TrackPaymentV2`](https://aether.engineering/api-docs/api/ant/router/track-payment-v2/) | ✅ | `GET` | `/v2/router/track/{payment_hash}` |

# Technical and Architectural Updates
## BOLT Spec Updates

## Testing

## Database

## Code Health

## Tooling and Documentation

# Contributors (Alphabetical Order)

* Elle Mouton
* Yong Yu
* Ziggie
