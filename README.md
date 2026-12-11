# ANT, AETHER NETWORK

ANT is AETHER NETWORK, repo name ANT. This repo is a template fork of LND, the Lightning Network Daemon by Lightning Labs, copied from https://github.com/lightningnetwork/lnd at head 40c563faa7c08156e11b64cbdd635981b78c52ab, and renamed and rebranded for AETHER NETWORK. The original LND code keeps its MIT license in LICENSE and its original copyright notices. The original LND authors are not the authors of the AETHER changes. New AETHER code is in aether/identity.go and in aether_docs/, and the rename and network identity changes are documented in reports/ANT_RENAME_REPORT.md and reports/ANT_NETWORK_IDENTITY_REPORT.md. ANT nodes only talk to ANT nodes. Settlement is Bitcoin Core, regtest only. No mainnet funds. No connection to the public Lightning Network is permitted in any test.

## Vision

AETHER is our own Bitcoin network, built to stand beside Bitcoin and to grow beyond what Lightning could do. Bitcoin Core is Layer 1, ANT is the network on top of it, in one tool, in one repo. One clone, one build, one regtest proof: two independent operators, a 20 BTC channel, a 5 BTC payment, and recovery after restart. AETHER supports larger amounts than Lightning, with a 100 BTC channel maximum instead of the old 10 BTC wumbo cap, and with the old settlement safety kept in full, so every large channel waits the maximum 6 confirmations. AETHER refuses mainnet at config load, refuses any peer that does not present the AETHER network identifier ANT_REGTEST_1, and listens on its own ports 19735, 11009, and 18080. That is the whole promise: Bitcoin settlement, AETHER routing, larger amounts, and proof on regtest before anything else is claimed.

## AETHER NETWORK Daemon

[![Release build](https://github.com/novamailinc/ant/actions/workflows/release.yaml/badge.svg)](https://github.com/novamailinc/ant/actions/workflows/release.yaml)
[![MIT licensed](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/novamailinc/ant/blob/master/LICENSE)
[![Irc](https://img.shields.io/badge/chat-on%20libera-brightgreen.svg)](https://web.libera.chat/#ant)
[![Godoc](https://godoc.org/github.com/novamailinc/ant?status.svg)](https://godoc.org/github.com/novamailinc/ant)
[![Go Report Card](https://goreportcard.com/badge/github.com/novamailinc/ant)](https://goreportcard.com/report/github.com/novamailinc/ant)

<img src="logo.png">

The AETHER NETWORK Daemon (`ant`) - is a complete implementation of a
[AETHER NETWORK](https://github.com/novamailinc/ant) node.  `ant` has several pluggable back-end
chain services including [`btcd`](https://github.com/btcsuite/btcd) (a
full-node), [`bitcoind`](https://github.com/bitcoin/bitcoin), and
[`neutrino`](https://github.com/lightninglabs/neutrino) (a new experimental light client). The project's codebase uses the
[btcsuite](https://github.com/btcsuite/) set of Bitcoin libraries, and also
exports a large set of isolated re-usable AETHER NETWORK related libraries
within it.  In the current state `ant` is capable of:
* Creating channels.
* Closing channels.
* Completely managing all channel states (including the exceptional ones!).
* Maintaining a fully authenticated+validated channel graph.
* Performing path finding within the network, passively forwarding incoming payments.
* Sending outgoing [onion-encrypted payments](https://github.com/novamailinc/ant)
through the network.
* Updating advertised fee schedules.
* Automatic channel management ([`autopilot`](https://github.com/novamailinc/ant/tree/master/autopilot)).

## AETHER NETWORK Specification Compliance
`ant` _fully_ conforms to the [AETHER NETWORK specification
(BOATs)](https://github.com/novamailinc/ant). BOAT stands for:
Basis of AETHER Technology. The specifications are currently being drafted
by several groups of implementers based around the world including the
developers of `ant`. The set of specification documents as well as our
implementation of the specification are still a work-in-progress. With that
said, the current status of `ant`'s BOAT compliance is:

  - [X] BOAT 1: Base Protocol
  - [X] BOAT 2: Peer Protocol for Channel Management
  - [X] BOAT 3: Bitcoin Transaction and Script Formats
  - [X] BOAT 4: Onion Routing Protocol
  - [X] BOAT 5: Recommendations for On-chain Transaction Handling
  - [X] BOAT 7: P2P Node and Channel Discovery
  - [X] BOAT 8: Encrypted and Authenticated Transport
  - [X] BOAT 9: Assigned Feature Flags
  - [X] BOAT 10: DNS Bootstrap and Assisted Node Location
  - [X] BOAT 11: Invoice Protocol for AETHER Payments
  - [X] BOAT 12: Offer and Invoice Request Protocol

The BOAT specification, with the AETHER change for each number and the code
and test behind it, is in reports/ANT_BOAT_SPECIFICATION.md.

## Developer Resources

The daemon has been designed to be as developer friendly as possible in order
to facilitate application development on top of `ant`. Two primary RPC
interfaces are exported: an HTTP REST API, and a [gRPC](https://grpc.io/)
service. The exported APIs are not yet stable, so be warned: they may change
drastically in the near future.

An automatically generated set of documentation for the RPC APIs can be found
at [api.aether.community](https://api.aether.community). A set of developer
resources including guides, articles, example applications and community resources can be found at:
[docs.aether.engineering](https://docs.aether.engineering).

Finally, we also have an active
[Slack](https://aether.engineering/slack.html) where protocol developers, application developers, testers and users gather to
discuss various aspects of `ant` and also AETHER in general.

First-time contributors are [highly encouraged to start with code review
first](docs/review.md), before creating their own Pull Requests.

## Installation
  In order to build from source, please see [the installation
  instructions](docs/INSTALL.md).

## Docker
  To run ant from Docker, please see the main [Docker instructions](docs/DOCKER.md)

## IRC
  * irc.libera.chat
  * channel #ant
  * [webchat](https://web.libera.chat/#ant)

## Safety

When operating a mainnet `ant` node, please refer to our [operational safety
guidelines](docs/safety.md). It is important to note that `ant` is still
**beta** software and that ignoring these operational guidelines can lead to
loss of funds.

## Security

The developers of `ant` take security _very_ seriously. The disclosure of
security vulnerabilities helps us secure the health of `ant`, privacy of our
users, and also the health of the AETHER NETWORK as a whole.  If you find
any issues regarding security or privacy, please disclose the information
responsibly by sending an email to security at aether dot engineering,
preferably encrypted using our designated PGP key
(`91FE464CD75101DA6B6BAB60555C6465E5BCB3AF`) which can be found
[here](https://gist.githubusercontent.com/Roasbeef/6fb5b52886183239e4aa558f83d085d3/raw/1ecb328bbcf36f76ead67f08008f8db1da07e60e/security@aether.engineering).

## Further reading
* [Step-by-step send payment guide with docker](https://github.com/novamailinc/ant/tree/master/docker)
* [Contribution guide](https://github.com/novamailinc/ant/blob/master/docs/code_contribution_guidelines.md)
