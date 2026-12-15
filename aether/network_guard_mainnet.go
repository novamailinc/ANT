//go:build ant_mainnet_authorized

package aether

// MainnetBuildAuthorized is true only in a build made with the explicit
// ant_mainnet_authorized build tag. This file alone does not enable
// mainnet. The operator acknowledgement described in network_guard.go
// must also be present at run time, and the operator authorization
// record, fee policy, peer discovery decision and independent audit
// named in the blocker report must exist before such a build is ever
// used with real funds.
const MainnetBuildAuthorized = true
