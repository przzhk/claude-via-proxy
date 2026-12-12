package main

import (
	"bufio"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

var version = "dev"

const service = "io.github.przzhk.claude-via-proxy"

var home, _ = os.UserHomeDir()
var folder = filepath.Join(home, "Library", "Application Support", "Claude via Proxy")
var english bool
var input = bufio.NewReader(os.Stdin)
var wrongCountry = errors.New("country changed")

func tr(ru, en string) string {
	if english {
		return en
	}
	return ru
}
func ask(ru, en string) string {
	fmt.Print("  " + tr(ru, en) + " > ")
	s, err := input.ReadString('\n')
	if err != nil {
		if err == io.EOF {
			return "0"
		}
		return ""
	}
	return strings.TrimSpace(s)
}
func alert(text string) {
	fmt.Println("  " + text)
	exec.Command("/usr/bin/osascript", "-e", "on run argv", "-e", "display alert \"Claude via Proxy\" message (item 1 of argv) as warning", "-e", "end run", text).Run()
}
func readProfile() (profile, error) {
	var p profile
	out, err := exec.Command("/usr/bin/security", "find-generic-password", "-s", service, "-a", "profile", "-w").Output()
	if err != nil {
		return p, err
	}
	raw, err := base64.StdEncoding.DecodeString(strings.TrimSpace(string(out)))
	if err != nil || json.Unmarshal(raw, &p) != nil || len(p.Country) != 2 {
		return profile{}, badProxy
	}
	return p, nil
}
func saveProfile(p profile) error {
	raw, err := json.Marshal(p)
	if err != nil {
		return err
	}
	// Only base64 enters the command interpreter. Never put secrets into argv.
	cmd := exec.Command("/usr/bin/security", "-i")
	cmd.Stdin = strings.NewReader("add-generic-password -U -s " + service + " -a profile -w " + base64.StdEncoding.EncodeToString(raw) + "\n")
	if err = cmd.Run(); err != nil {
		return err
	}
	check, err := readProfile()
	if err != nil || check != p {
		return errors.New("Keychain write failed")
	}
	return nil
}
func quality(d time.Duration) string {
	if d <= time.Second {
		return tr("быстро", "fast")
	}
	if d <= 2500*time.Millisecond {
		return tr("нормально", "normal")
	}
	return tr("медленно", "slow")
}
func configure(change bool) error {
	var p profile
	var err error
	if change {
		fmt.Println("  http://user:pass@IP:port   socks5://IP:port")
		fmt.Println(tr("  При вводе пароль виден.", "  Password visible during input."))
		s := ask("Прокси [Enter — назад]", "Proxy [Enter to return]")
		if s == "" || s == "0" {
			return nil
		}
		p, err = parseProxy(s)
		if err != nil {
			return badProxy
		}
		fmt.Printf("  %s   %s\n", strings.ToUpper(p.Scheme), p.Endpoint)
	} else {
		p, err = readProfile()
		if err != nil {
			return err
		}
	}
	r, err := listen(p)
	if err != nil {
		return err
	}
	defer r.close()
	ip, cc, d, err := probe(r, p.Country)
	reviewed := err == wrongCountry
	if reviewed {
		fmt.Println("  " + p.Country + " → " + cc)
		if ask("Для смены страны введите "+cc, "Enter "+cc+" to change the country") != cc {
			return wrongCountry
		}
		p.Country = cc
		ip, cc, d, err = probe(r, p.Country)
		change = true
	}
	if err != nil {
		return err
	}
	fmt.Printf("  HTTPS  %s · %d ms\n  %s · %s\n", quality(d), d.Milliseconds(), ip, cc)
	if change {
		if !reviewed && ask("Для сохранения введите код страны "+cc, "To save, enter country code "+cc) != cc {
			return nil
		}
		p.Country = cc
		if err = saveProfile(p); err != nil {
			return err
		}
		fmt.Println(tr("  Сохранено в Связке ключей.", "  Saved in Keychain."))
	}
	return nil
}
func launch() error {
	app := findClaude()
	if app == "" || verifyApp(app) != nil {
		return errors.New("Claude.app missing or signature invalid")
	}
	if desktopActive() {
		return errors.New("quit Claude first")
	}
	lock, err := os.OpenFile(filepath.Join(folder, "session.lock"), os.O_CREATE|os.O_RDWR, 0600)
	if err != nil {
		return err
	}
	defer lock.Close()
	if err = lockSession(lock); err != nil {
		return err
	}
	p, err := readProfile()
	if err != nil {
		return err
	}
	r, err := listen(p)
	if err != nil {
		return err
	}
	defer r.close()
	_, _, _, err = probe(r, p.Country)
	if err != nil {
		return err
	}
	cmd := exec.Command("/usr/bin/open", "-W", "-a", app, "--args", "--proxy-server="+r.url.String(), "--proxy-bypass-list=<-loopback>", "--disable-quic")
	cmd.Env = append(os.Environ(), "HTTP_PROXY="+r.url.String(), "HTTPS_PROXY="+r.url.String(), "NO_PROXY=")
	if err = cmd.Start(); err != nil {
		return err
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	checks := time.NewTicker(30 * time.Second)
	defer checks.Stop()
	deadline := time.AfterFunc(50*time.Second, r.close)
	defer deadline.Stop()
	started := time.Now()
	for {
		select {
		case err = <-done:
			if err != nil || time.Since(started) < 2*time.Second {
				return errors.New("Claude exited")
			}
			return nil
		case <-checks.C:
			_, cc, err := location(r.client)
			if err != nil || cc != p.Country || !deadline.Reset(50*time.Second) {
				r.close()
				return wrongCountry
			}
		case <-r.ctx.Done():
			return wrongCountry
		}
	}
}
func desktopActive() bool {
	err := exec.Command("/usr/bin/pgrep", "-x", "Claude").Run()
	var status *exec.ExitError
	return !(errors.As(err, &status) && status.ExitCode() == 1)
}

func clearProfile() error {
	if desktopActive() {
		return errors.New("quit Claude first")
	}
	if ask("Удалить настройки из Связки ключей? Введите DELETE", "Type DELETE to erase the saved Keychain profile") != "DELETE" {
		return nil
	}
	return exec.Command("/usr/bin/security", "delete-generic-password", "-s", service, "-a", "profile").Run()
}

func menu() {
	for {
		fmt.Println("\n  ✳  Claude via Proxy    " + version + "  ·  macOS Beta")
		fmt.Println("  ───────────────────────────────────────────")
		if findClaude() == "" {
			fmt.Println(tr("  [5] Скачать Claude Desktop\n  [2] Настроить прокси", "  [5] Download Claude Desktop\n  [2] Configure proxy"))
		} else {
			fmt.Println(tr("  [1] Запустить Claude\n  [2] Настроить прокси\n  [3] Проверить связь, IP и страну\n  [5] Скачать Claude Desktop", "  [1] Launch Claude\n  [2] Configure proxy\n  [3] Check connection, IP and country\n  [5] Download Claude Desktop"))
		}
		fmt.Println(tr("  [6] Удалить профиль прокси", "  [6] Remove proxy profile"))
		fmt.Println(tr("  [0] Выход\n  ───────────────────────────────────────────\n  [8] Switch to English", "  [0] Exit\n  ───────────────────────────────────────────\n  [8] Переключить на русский"))
		fmt.Println(tr("  Нет системной блокировки прямого трафика.", "  No system-wide direct traffic block."))
		var err error
		switch ask("Выбор", "Choice") {
		case "1", "":
			if findClaude() == "" {
				fmt.Println(tr("  Сначала скачайте Claude через [5].", "  Download Claude with [5] first."))
				continue
			}
			err = exec.Command("/usr/bin/open", filepath.Join(home, "Applications", "Claude via Proxy.app")).Run()
		case "2":
			if desktopActive() {
				fmt.Println(tr("  Сначала закройте Claude через Quit.", "  Quit Claude first."))
				continue
			}
			err = configure(true)
		case "3":
			err = configure(false)
		case "5":
			if err = download(); err != nil {
				fmt.Println(tr("  Проверьте папку Загрузки или откройте https://claude.com/download", "  Check Downloads or visit https://claude.com/download"))
				continue
			}
		case "6":
			err = clearProfile()
		case "8":
			english = !english
			err = os.WriteFile(filepath.Join(folder, "lang"), []byte(tr("ru", "en")), 0600)
		case "0":
			return
		default:
			continue
		}
		if err != nil {
			fmt.Println(tr("  Не удалось выполнить действие. Проверьте настройки и доступ к Связке ключей.", "  Action failed. Check proxy settings and Keychain access."))
		}
	}
}
func main() {
	if runtime.GOOS != "darwin" || home == "" || os.Geteuid() == 0 {
		fmt.Fprintln(os.Stderr, "Run on macOS as your normal user")
		os.Exit(1)
	}
	if err := os.MkdirAll(folder, 0700); err != nil {
		os.Exit(1)
	}
	lang, _ := os.ReadFile(filepath.Join(folder, "lang"))
	english = string(lang) == "en"
	if len(os.Args) > 1 && os.Args[1] == "menu" {
		menu()
		return
	}
	if err := launch(); err != nil {
		if err == wrongCountry {
			alert(tr("Страна изменилась или не подтверждена. Релей закрыт. Закройте Claude и проверьте пункт 3.", "Country changed or unverified. Relay closed. Quit Claude and check option 3."))
		} else {
			alert(tr("Проверьте Claude.app, закройте Claude через Quit и настройте прокси в пункте 2.", "Check Claude.app, quit Claude and configure your proxy in option 2."))
		}
		os.Exit(1)
	}
}
