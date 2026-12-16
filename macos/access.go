package main

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/hex"
	"net/http"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Authorize each exact local TCP tuple. The OS list is never logged.
type access struct {
	token string
	app   string
	slots chan struct{}
}

func newAccess(app string) (*access, error) {
	nonce := make([]byte, 32)
	if _, err := rand.Read(nonce); err != nil {
		return nil, err
	}
	return &access{token: hex.EncodeToString(nonce), app: app, slots: make(chan struct{}, 2)}, nil
}
func ownerPID(out, local, remote string) int {
	pid := 0
	for _, line := range strings.Split(out, "\n") {
		if strings.HasPrefix(line, "p") {
			pid, _ = strconv.Atoi(line[1:])
		}
		if line == "n"+local+"->"+remote {
			return pid
		}
	}
	return 0
}
func (a *access) allowed(ctx context.Context, q *http.Request, target string) bool {
	if subtle.ConstantTimeCompare([]byte(q.Header.Get("X-CVP-Session")), []byte(a.token)) == 1 {
		return q.Host == "www.cloudflare.com:443" || q.Host == "api.anthropic.com:443"
	}
	if a.app == "" {
		return false
	}
	select {
	case a.slots <- struct{}{}:
		defer func() { <-a.slots }()
	case <-ctx.Done():
		return false
	}
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	raw, err := exec.CommandContext(ctx, "/usr/sbin/lsof", "-nP", "-a", "-c", "Claude", "-iTCP", "-sTCP:ESTABLISHED", "-Fpn").Output()
	if err != nil {
		return false
	}
	pid := ownerPID(string(raw), q.RemoteAddr, target)
	if pid < 1 {
		return false
	}
	path, err := exec.CommandContext(ctx, "/bin/ps", "-ww", "-p", strconv.Itoa(pid), "-o", "comm=").Output()
	if err != nil {
		return false
	}
	binary := strings.TrimSpace(string(path))
	relative, err := filepath.Rel(filepath.Join(a.app, "Contents"), binary)
	return err == nil && filepath.IsLocal(relative) && strings.HasPrefix(filepath.Base(binary), "Claude")
}
