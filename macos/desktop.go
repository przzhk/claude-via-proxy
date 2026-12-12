package main

import (
	"archive/zip"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"time"
)

const feedURL = "https://downloads.claude.ai/releases/darwin/universal/RELEASES.json"
const requirement = "identifier \"com.anthropic.claudefordesktop\" and anchor apple generic and certificate leaf[subject.OU] = \"Q6L2SF6YDW\""
const maxPackage = 1024 * 1024 * 1024

type releaseFeed struct {
	Current  string `json:"currentRelease"`
	Releases []struct {
		Version string
		Update  struct{ URL, Version string } `json:"updateTo"`
	}
}

func latest(s io.Reader) (string, string, error) {
	var feed releaseFeed
	if json.NewDecoder(io.LimitReader(s, 2<<20)).Decode(&feed) == nil && regexp.MustCompile("^[0-9]+(\\.[0-9]+){1,3}$").MatchString(feed.Current) {
		for _, v := range feed.Releases {
			prefix := "https://downloads.claude.ai/releases/darwin/universal/" + feed.Current + "/"
			if v.Version == feed.Current && v.Update.Version == feed.Current && strings.HasPrefix(v.Update.URL, prefix) && regexp.MustCompile("^Claude-[a-fA-F0-9]+\\.zip$").MatchString(strings.TrimPrefix(v.Update.URL, prefix)) {
				return v.Update.URL, feed.Current, nil
			}
		}
	}
	return "", "", errors.New("invalid release metadata")
}
func getPackage(ctx context.Context, u string) (io.ReadCloser, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", u, nil)
	if err != nil {
		return nil, err
	}
	client := http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	res, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	if res.StatusCode != http.StatusOK {
		res.Body.Close()
		return nil, fmt.Errorf("HTTP %d", res.StatusCode)
	}
	return res.Body, nil
}
func validArchive(path string) error {
	z, err := zip.OpenReader(path)
	if err != nil {
		return err
	}
	defer z.Close()
	for _, f := range z.File {
		if !filepath.IsLocal(f.Name) {
			return errors.New("unsafe path")
		}
	}
	exe, err := z.Open("Claude.app/Contents/MacOS/Claude")
	if err != nil {
		return err
	}
	defer exe.Close()
	var magic, count uint32
	if binary.Read(exe, binary.BigEndian, &magic) != nil || binary.Read(exe, binary.BigEndian, &count) != nil || magic != 0xcafebabe || count > 16 {
		return errors.New("not universal Mach-O")
	}
	cpus := map[uint32]bool{}
	for i := uint32(0); i < count; i++ {
		var row [5]uint32
		if binary.Read(exe, binary.BigEndian, &row) != nil {
			return io.ErrUnexpectedEOF
		}
		cpus[row[0]] = true
	}
	if !cpus[0x01000007] || !cpus[0x0100000c] {
		return errors.New("missing architecture")
	}
	return nil
}
func verifyApp(path string) error {
	return exec.Command("/usr/bin/codesign", "--verify", "--deep", "--strict", "-R", "="+requirement, path).Run()
}
func download() error {
	if runtime.GOOS != "darwin" || (runtime.GOARCH != "arm64" && runtime.GOARCH != "amd64") {
		return errors.New("macOS required")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Minute)
	defer cancel()
	source, err := getPackage(ctx, feedURL)
	if err != nil {
		return err
	}
	archive, version, err := latest(source)
	source.Close()
	if err != nil {
		return err
	}
	fmt.Println("  Claude Desktop ·", version, "· Universal · downloads.claude.ai")
	folder := filepath.Join(home, "Downloads")
	if err = os.MkdirAll(folder, 0700); err != nil {
		return err
	}
	temp, err := os.MkdirTemp(folder, ".cvp-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(temp)
	data, err := getPackage(ctx, archive)
	if err != nil {
		return err
	}
	defer data.Close()
	path := filepath.Join(temp, "download.zip")
	f, err := os.Create(path)
	if err != nil {
		return err
	}
	n, err := io.Copy(f, io.LimitReader(data, maxPackage+1))
	closeErr := f.Close()
	if err != nil || closeErr != nil || n > maxPackage {
		return errors.New("download incomplete")
	}
	if err = validArchive(path); err != nil {
		return err
	}
	unpack := filepath.Join(temp, "unpacked")
	if err = exec.Command("/usr/bin/ditto", "-x", "-k", path, unpack).Run(); err != nil {
		return err
	}
	app := filepath.Join(unpack, "Claude.app")
	if verifyApp(app) != nil || exec.Command("/usr/sbin/spctl", "--assess", "--type", "execute", app).Run() != nil {
		return errors.New("Anthropic signature or Gatekeeper check failed")
	}
	dest := filepath.Join(folder, "Claude-"+version+"-universal.zip")
	if err = os.Link(path, dest); err != nil {
		return errors.New("cannot save archive; check Downloads for existing file")
	}
	fmt.Println("  " + dest)
	fmt.Println(tr("Откройте ZIP и перенесите Claude.app в Программы. Не запускайте его напрямую.", "Open the ZIP and move Claude.app to Applications. Do not launch it directly."))
	return nil
}
func findClaude() string {
	for _, app := range []string{"/Applications/Claude.app", filepath.Join(home, "Applications", "Claude.app")} {
		if _, err := os.Stat(app); err == nil {
			return app
		}
	}
	return ""
}
func location(client *http.Client) (string, string, error) {
	res, err := client.Get("https://www.cloudflare.com/cdn-cgi/trace")
	if err != nil {
		return "", "", err
	}
	defer res.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(res.Body, 4096))
	if err != nil || res.StatusCode != 200 {
		return "", "", badProxy
	}
	return parseLocation(string(raw))
}
func parseLocation(trace string) (string, string, error) {
	var ip, cc string
	for _, line := range strings.Split(trace, "\n") {
		key, value, _ := strings.Cut(strings.TrimSpace(line), "=")
		switch key {
		case "ip":
			ip = value
		case "loc":
			cc = value
		}
	}
	if net.ParseIP(ip) == nil || !regexp.MustCompile("^[A-Z]{2}$").MatchString(cc) || cc == "XX" {
		return "", "", badProxy
	}
	return ip, cc, nil
}
func probe(r *relay, expected string) (string, string, time.Duration, error) {
	ip, country, err := location(r.client)
	if err != nil {
		return "", "", 0, err
	}
	if expected != "" && country != expected {
		return ip, country, 0, wrongCountry
	}
	start := time.Now()
	res, err := r.client.Head("https://api.anthropic.com/")
	if err != nil {
		return "", "", 0, err
	}
	res.Body.Close()
	if res.StatusCode/100 != 2 && res.StatusCode != 404 && res.StatusCode != 405 {
		return "", "", 0, badProxy
	}
	return ip, country, time.Since(start), nil
}
