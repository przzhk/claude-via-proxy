package main

import (
	"context"
	"net/http"
	"testing"
)

func TestAccess(t *testing.T) {
	a, e := newAccess("")
	if e != nil {
		t.Fatal(e)
	}
	r := &http.Request{Host: "api.anthropic.com:443", Header: make(http.Header)}
	if a.allowed(context.Background(), r, "") {
		t.Fatal("untrusted request")
	}
	r.Header.Set("X-CVP-Session", a.token)
	if !a.allowed(context.Background(), r, "") {
		t.Fatal("internal")
	}
	r.Host = "other.invalid:443"
	if a.allowed(context.Background(), r, "") {
		t.Fatal("unauthorized destination")
	}
	sample := "p789\nn127.0.0.1:8900->127.0.0.1:9010\n"
	if ownerPID(sample, "127.0.0.1:8900", "127.0.0.1:9010") != 789 || ownerPID(sample, "127.0.0.1:8900", "127.0.0.1:901") != 0 {
		t.Fatal("owner")
	}
}
