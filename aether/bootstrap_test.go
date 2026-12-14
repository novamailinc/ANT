package aether

import "testing"

func TestParseDNSSeedTuples(t *testing.T) {
	seeds, ok := ParseDNSSeedTuples([]string{
		"seed.local,soa.seed.local",
		"backup.local",
	})
	if !ok {
		t.Fatal("expected valid seed tuples")
	}
	if seeds[0] != [2]string{"seed.local", "soa.seed.local"} {
		t.Fatalf("unexpected first seed %v", seeds[0])
	}
	if seeds[1] != [2]string{"backup.local", ""} {
		t.Fatalf("unexpected second seed %v", seeds[1])
	}

	for _, tuples := range [][]string{
		nil,
		{""},
		{"a,b,c"},
		{"seed.local,"},
	} {
		if _, ok := ParseDNSSeedTuples(tuples); ok {
			t.Fatalf("expected tuples %v to be rejected", tuples)
		}
	}
}

func TestShouldUseDNSBootstrap(t *testing.T) {
	if ShouldUseDNSBootstrap(true, 0) {
		t.Fatal("regtest without explicit seed must not query DNS")
	}
	if !ShouldUseDNSBootstrap(true, 1) {
		t.Fatal("regtest with explicit local seed must use DNS")
	}
	if !ShouldUseDNSBootstrap(false, 0) {
		t.Fatal("public network seed behavior must remain enabled")
	}
}
