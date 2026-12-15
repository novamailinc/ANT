//go:build !ant_mainnet_authorized

package aether

// MainnetBuildAuthorized is false in every default build. A future
// mainnet release would need a separate build made with the explicit
// ant_mainnet_authorized build tag after a recorded operator
// authorization, and that build would still need the operator
// acknowledgement described in network_guard.go before mainnet could
// start. Neither gate is enabled by this file.
const MainnetBuildAuthorized = false
