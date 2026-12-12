package main

import (
	"bufio"
	"bytes"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"strings"
	"testing"
	"time"
)

func TestProxyLine(t *testing.T) {
	for _, s := range []string{"http://u:p@192.0.2.9:80", "192.0.2.9:80:u:p", "u:p:192.0.2.9:80", "socks5h://192.0.2.9:80@u:p"} {
		p, e := parseProxy(s)
		if e != nil || p.User != "u" || p.Password != "p" || p.Endpoint != "192.0.2.9:80" {
			t.Error(s)
		}
	}
	for _, s := range []string{"https://host.test:80", "192.0.2.9:0", "192.0.2.9:65536", "socks4://192.0.2.9:80", "1.2.3.4:9:a"} {
		if _, e := parseProxy(s); e == nil {
			t.Error(s)
		}
	}
}
func TestLocation(t *testing.T) {
	for _, s := range []string{"ip=::1\nloc=XX", "loc=FR\n", "ip=foo\nloc=RU"} {
		if _, _, err := parseLocation(s); err == nil {
			t.Fail()
		}
	}
	if _, c, e := parseLocation("ip=192.0.2.1\nloc=GB\n"); e != nil || c != "GB" {
		t.Fail()
	}
}
func TestRelease(t *testing.T) {
	json := "{\"currentRelease\":\"1.0.2\",\"releases\":[{\"version\":\"1.0.2\",\"updateTo\":{\"version\":\"1.0.2\",\"url\":\"https://downloads.claude.ai/releases/darwin/universal/1.0.2/Claude-abc.zip\"}}]}"
	if _, _, e := latest(strings.NewReader(json)); e != nil {
		t.Fatal(e)
	}
	for _, replacement := range []string{"http://downloads.claude.ai", "https://example.com", "https://downloads.claude.ai.example.org"} {
		if _, _, e := latest(strings.NewReader(strings.Replace(json, "https://downloads.claude.ai", replacement, 1))); e == nil {
			t.Fail()
		}
	}
	if path := os.Getenv("CVP_TEST_ZIP"); path != "" {
		if err := validArchive(path); err != nil {
			t.Fatal(err)
		}
	}
}
func TestRelay(t *testing.T) {
	for _, scheme := range []string{"http", "socks5", "reject"} {
		t.Run(scheme, func(t *testing.T) {
			ln, err := net.Listen("tcp4", "127.0.0.1:0")
			if err != nil {
				t.Fatal(err)
			}
			defer ln.Close()
			p := profile{Scheme: scheme, User: "u", Password: "p", Endpoint: ln.Addr().String()}
			if scheme == "reject" {
				p.Scheme = "socks5"
			}
			r, e := listen(p)
			if e != nil {
				t.Fatal(e)
			}
			defer r.close()
			c, e := net.DialTimeout("tcp", r.url.Host, time.Second)
			if e != nil {
				t.Fatal(e)
			}
			defer c.Close()
			c.SetDeadline(time.Now().Add(4 * time.Second))
			fmt.Fprint(c, "CONNECT demo.invalid:443 HTTP/1.1\r\nHost: demo.invalid:443\r\n\r\nping")
			ln.(*net.TCPListener).SetDeadline(time.Now().Add(3 * time.Second))
			u, e := ln.Accept()
			if e != nil {
				t.Fatal(e)
			}
			defer u.Close()
			u.SetDeadline(time.Now().Add(4 * time.Second))
			peer := bufio.NewReader(u)
			expect := func(data string) {
				b := make([]byte, len(data))
				if _, err := io.ReadFull(peer, b); err != nil || !bytes.Equal(b, []byte(data)) {
					t.Fatalf("bad exchange %q", b)
				}
			}
			if scheme == "http" {
				q, err := http.ReadRequest(peer)
				if err != nil || q.Host != "demo.invalid:443" || q.Header.Get("Proxy-Authorization") != "Basic dTpw" {
					t.Fatal("CONNECT")
				}
				fmt.Fprint(u, "HTTP/1.1 200 OK\r\n\r\npong")
			} else {
				expect("\x05\x01\x02")
				if scheme == "reject" {
					fmt.Fprint(u, "\x05\x00")
					b := make([]byte, 12)
					io.ReadFull(c, b)
					if !strings.Contains(string(b), "502") {
						t.Fatal("downgrade")
					}
					return
				}
				fmt.Fprint(u, "\x05\x02")
				expect("\x01\x01u\x01p")
				fmt.Fprint(u, "\x01\x00")
				expect("\x05\x01\x00\x03\x0cdemo.invalid\x01\xbb")
				fmt.Fprint(u, "\x05\x00\x00\x01\x00\x00\x00\x00\x00\x00pong")
			}
			expect("ping")
			rd := bufio.NewReader(c)
			if _, err = http.ReadResponse(rd, &http.Request{Method: "CONNECT"}); err != nil {
				t.Fatal(err)
			}
			b := make([]byte, 4)
			if _, err = io.ReadFull(rd, b); err != nil || string(b) != "pong" {
				t.Fatal("response body")
			}
			r.close()
			c.SetReadDeadline(time.Now().Add(time.Second))
			if _, err = rd.ReadByte(); err == nil || os.IsTimeout(err) {
				t.Fatal("tunnel still open")
			}
		})
	}
}
