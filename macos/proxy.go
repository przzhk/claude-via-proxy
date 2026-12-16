package main

import (
	"bufio"
	"context"
	"crypto/tls"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
)

type profile struct{ Scheme, Endpoint, User, Password, Country string }

var badProxy = errors.New("invalid proxy")
var endpoint = regexp.MustCompile("^(" + ipPattern + "):(\\d{1,5})(?::|@|$)")
var endSuffix = regexp.MustCompile("[:@](" + ipPattern + "):(\\d{1,5})$")

const ipPattern = "(?:[0-9.]+|\\[[a-fA-F0-9:.]+\\])"

func parseProxy(raw string) (profile, error) {
	p := profile{Scheme: "http"}
	raw = strings.TrimSpace(raw)
	if strings.ContainsAny(raw, "\r\n\x00") {
		return p, badProxy
	}
	if proto, line, ok := strings.Cut(raw, "://"); ok {
		p.Scheme = strings.ToLower(proto)
		raw = line
		if p.Scheme == "socks5h" {
			p.Scheme = "socks5"
		}
	}
	switch p.Scheme {
	case "http", "https", "socks5":
	default:
		return p, badProxy
	}
	var pair, host, port string
	if match := endpoint.FindStringSubmatch(raw); match != nil {
		host, port = match[1], match[2]
		pair = raw[len(match[0]):]
		if pair == "" && (strings.HasSuffix(match[0], ":") || strings.HasSuffix(match[0], "@")) {
			return p, badProxy
		}
	} else if match := endSuffix.FindStringSubmatch(raw); match != nil {
		host, port = match[1], match[2]
		pair = raw[:len(raw)-len(match[0])]
		if pair == "" {
			return p, badProxy
		}
	} else {
		return p, badProxy
	}
	n, err := strconv.Atoi(port)
	ip := net.ParseIP(strings.Trim(host, "[]"))
	if err != nil || n < 1 || n > 65535 || ip == nil {
		return p, badProxy
	}
	p.Endpoint = net.JoinHostPort(ip.String(), strconv.Itoa(n))
	if pair != "" {
		p.User, p.Password, _ = strings.Cut(pair, ":")
		if p.User == "" || p.Password == "" || len(p.User) > 255 || len(p.Password) > 255 {
			return p, badProxy
		}
	}
	return p, nil
}
func socks(c net.Conn, p profile, target string) error {
	method := byte(0)
	if p.User != "" {
		method = 2
	}
	exchange := func(data []byte, version, status byte) error {
		if _, err := c.Write(data); err != nil {
			return err
		}
		var r [2]byte
		if _, err := io.ReadFull(c, r[:]); err != nil {
			return err
		}
		if r[0] != version || r[1] != status {
			return badProxy
		}
		return nil
	}
	if err := exchange([]byte{5, 1, method}, 5, method); err != nil {
		return err
	}
	if method == 2 {
		a := append([]byte{1, byte(len(p.User))}, p.User...)
		a = append(a, byte(len(p.Password)))
		if err := exchange(append(a, p.Password...), 1, 0); err != nil {
			return err
		}
	}
	host, port, err := net.SplitHostPort(target)
	if err != nil || len(host) > 255 {
		return badProxy
	}
	n, err := strconv.ParseUint(port, 10, 16)
	if err != nil || n == 0 {
		return badProxy
	}
	data := []byte{5, 1, 0}
	if ip := net.ParseIP(host); ip != nil {
		if ip.To4() != nil {
			data = append(append(data, 1), ip.To4()...)
		} else {
			data = append(append(data, 4), ip.To16()...)
		}
	} else {
		data = append(append(data, 3, byte(len(host))), host...)
	}
	if err := exchange(binary.BigEndian.AppendUint16(data, uint16(n)), 5, 0); err != nil {
		return err
	}
	var rep [2]byte
	if _, err = io.ReadFull(c, rep[:]); err != nil || rep[0] != 0 {
		return badProxy
	}
	size := 0
	switch rep[1] {
	case 1:
		size = 4
	case 4:
		size = 16
	case 3:
		if _, err = io.ReadFull(c, rep[:1]); err != nil {
			return err
		}
		size = int(rep[0])
	default:
		return badProxy
	}
	_, err = io.CopyN(io.Discard, c, int64(size+2))
	return err
}

func (p profile) tunnel(ctx context.Context, target string) (net.Conn, io.Reader, error) {
	// Only the numeric proxy endpoint is dialed here.
	host, _, e := net.SplitHostPort(p.Endpoint)
	if e != nil || net.ParseIP(host) == nil {
		return nil, nil, badProxy
	}
	dialer := net.Dialer{Timeout: 8 * time.Second}
	c, err := dialer.DialContext(ctx, "tcp", p.Endpoint)
	if err != nil {
		return nil, nil, err
	}
	ok := false
	defer func() {
		if !ok {
			c.Close()
		}
	}()
	c.SetDeadline(time.Now().Add(10 * time.Second))
	var from io.Reader
	switch p.Scheme {
	case "socks5":
		if err = socks(c, p, target); err != nil {
			return nil, nil, err
		}
		from = c
	case "http", "https":
		if p.Scheme == "https" {
			secure := tls.Client(c, &tls.Config{ServerName: host, MinVersion: tls.VersionTLS12})
			if err = secure.HandshakeContext(ctx); err != nil {
				return nil, nil, err
			}
			c = secure
		}
		header := ""
		if p.User != "" {
			header = "Proxy-Authorization: Basic " + base64.StdEncoding.EncodeToString([]byte(p.User+":"+p.Password)) + "\r\n"
		}
		if _, err = fmt.Fprintf(c, "CONNECT %s HTTP/1.1\r\nHost: %s\r\n%s\r\n", target, target, header); err != nil {
			return nil, nil, err
		}
		lim := &io.LimitedReader{R: c, N: 32768}
		r := bufio.NewReader(lim)
		response, err := http.ReadResponse(r, &http.Request{Method: "CONNECT"})
		if err != nil || response.StatusCode/100 != 2 {
			return nil, nil, badProxy
		}
		lim.N = 1 << 62
		from = r
	default:
		return nil, nil, badProxy
	}
	ok = true
	c.SetDeadline(time.Time{})
	return c, from, nil
}

type relay struct {
	access *access
	proxy  profile
	server *http.Server
	url    *url.URL
	client *http.Client
	ctx    context.Context
	stop   context.CancelFunc
	slots  chan struct{}
}

func listen(p profile) (*relay, error) {
	return startRelay(p, nil)
}
func protectedRelay(p profile, app string) (*relay, error) {
	a, err := newAccess(app)
	if err != nil {
		return nil, err
	}
	return startRelay(p, a)
}
func startRelay(p profile, a *access) (*relay, error) {
	l, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	r := &relay{access: a, proxy: p, url: &url.URL{Scheme: "http", Host: l.Addr().String()}, ctx: ctx, stop: cancel, slots: make(chan struct{}, 96)}
	r.server = &http.Server{Handler: r, ReadHeaderTimeout: 8 * time.Second, MaxHeaderBytes: 16384, ErrorLog: log.New(io.Discard, "", 0)}
	r.client = &http.Client{Timeout: 12 * time.Second, Transport: &http.Transport{Proxy: http.ProxyURL(r.url), DisableKeepAlives: true}, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	if a != nil {
		r.client.Transport.(*http.Transport).ProxyConnectHeader = http.Header{"X-Cvp-Session": []string{a.token}}
	}
	go r.server.Serve(l)
	return r, nil
}
func (r *relay) close() { r.stop(); r.server.Close(); r.client.CloseIdleConnections() }

var validTarget = regexp.MustCompile("^[A-Za-z0-9_.:-]+$")

func (r *relay) ServeHTTP(w http.ResponseWriter, q *http.Request) {
	host, port, e := net.SplitHostPort(q.Host)
	n, pe := strconv.ParseUint(port, 10, 16)
	if e != nil || pe != nil || n == 0 || !validTarget.MatchString(host) || q.Method != "CONNECT" {
		w.WriteHeader(400)
		return
	}
	select {
	case r.slots <- struct{}{}:
		defer func() { <-r.slots }()
	default:
		w.WriteHeader(503)
		return
	}
	if r.access != nil && !r.access.allowed(r.ctx, q, r.url.Host) {
		w.WriteHeader(http.StatusForbidden)
		return
	}
	up, src, err := r.proxy.tunnel(r.ctx, q.Host)
	if err != nil {
		w.WriteHeader(502)
		return
	}
	defer up.Close()
	down, buf, err := w.(http.Hijacker).Hijack()
	if err != nil {
		return
	}
	defer down.Close()
	if r.ctx.Err() != nil {
		return
	}
	if _, err = io.WriteString(down, "HTTP/1.1 200 Connection Established\r\n\r\n"); err != nil {
		return
	}
	done := make(chan struct{}, 2)
	pump := func(out io.Writer, in io.Reader) { _, _ = io.Copy(out, in); done <- struct{}{} }
	go pump(up, buf.Reader)
	go pump(down, src)
	select {
	case <-r.ctx.Done():
	case <-done:
	}
}
