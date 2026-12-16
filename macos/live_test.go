package main

import (
	"os"
	"testing"
)

// Optional black-box check via a controlled local HTTP proxy provided by the test runner.
func TestLiveChecks(t *testing.T) {
	endpoint := os.Getenv("CVP_TEST_LOOPBACK_PORT")
	if endpoint == "" {
		t.Skip("no local proxy supplied")
	}
	p, err := parseProxy("127.0.0.1:" + endpoint)
	if err != nil {
		t.Fatal("bad endpoint")
	}
	r, err := protectedRelay(p, "")
	if err != nil {
		t.Fatal("listener")
	}
	defer r.close()
	ip, cc, d, err := probe(r, "")
	if err != nil || ip == "" || len(cc) != 2 || d <= 0 {
		t.Fatal("HTTPS and country check failed")
	}
	if _, _, _, err = probe(r, "XX"); err != wrongCountry {
		t.Fatal("country mismatch not rejected")
	}
}
