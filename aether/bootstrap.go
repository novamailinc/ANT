package aether

import "strings"

// ParseDNSSeedTuples converts operator supplied seed tuples into the
// primary and secondary host pairs used by the DNS bootstrapper. The
// second host is optional. An empty or malformed tuple rejects the
// whole list so a partial seed list is never used silently.
func ParseDNSSeedTuples(tuples []string) ([][2]string, bool) {
	if len(tuples) == 0 {
		return nil, false
	}

	result := make([][2]string, len(tuples))
	for idx, tuple := range tuples {
		tuple = strings.TrimSpace(tuple)
		if tuple == "" {
			return nil, false
		}

		servers := strings.Split(tuple, ",")
		if len(servers) == 0 || len(servers) > 2 {
			return nil, false
		}
		for _, server := range servers {
			if strings.TrimSpace(server) == "" {
				return nil, false
			}
		}
		copy(result[idx][:], servers)
	}

	return result, true
}

// ShouldUseDNSBootstrap reports whether DNS peer discovery should run.
// Public networks keep their configured seed behavior. Local networks
// such as regtest run DNS discovery only when the operator explicitly
// configured a seed, so a fresh regtest node queries no external name
// by default and an independent operator can still run a local seed.
func ShouldUseDNSBootstrap(isLocalNetwork bool, explicitSeeds int) bool {
	if !isLocalNetwork {
		return true
	}

	return explicitSeeds > 0
}
