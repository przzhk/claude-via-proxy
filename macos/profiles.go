package main

import (
	"crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"unicode"
)

type savedProfile struct{ ID, Name string }
type catalog struct {
	Schema int
	Active string
	Items  []savedProfile
}

func validID(s string) bool {
	if s == "profile" {
		return true
	}
	_, err := hex.DecodeString(s)
	return err == nil && len(s) == 32
}
func (c catalog) valid() bool {
	if c.Schema != 1 {
		return false
	}
	found := c.Active == ""
	seen := map[string]bool{}
	for _, v := range c.Items {
		if !validID(v.ID) || seen[v.ID] || strings.TrimSpace(v.Name) == "" || len(v.Name) > 120 || strings.IndexFunc(v.Name, unicode.IsControl) >= 0 {
			return false
		}
		seen[v.ID] = true
		if v.ID == c.Active {
			found = true
		}
	}
	return found
}
func loadCatalog() (catalog, error) {
	var c catalog
	raw, err := os.ReadFile(filepath.Join(folder, "profiles.json"))
	if errors.Is(err, os.ErrNotExist) {
		c.Schema = 1
		// Adopt the 3.0 Keychain entry without reading or exporting the password.
		err = exec.Command("/usr/bin/security", "find-generic-password", "-s", service, "-a", "profile").Run()
		if err == nil {
			c.Active = "profile"
			c.Items = []savedProfile{{"profile", "Default"}}
		}
		return c, nil
	}
	if err != nil || json.Unmarshal(raw, &c) != nil || !c.valid() {
		return catalog{}, badProxy
	}
	return c, nil
}
func (c catalog) save() error {
	if !c.valid() {
		return badProxy
	}
	raw, err := json.Marshal(c)
	if err != nil {
		return err
	}
	f, err := os.CreateTemp(folder, "profile-")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(raw)
	closed := f.Close()
	if err != nil {
		return err
	}
	if closed != nil {
		return closed
	}
	return os.Rename(f.Name(), filepath.Join(folder, "profiles.json"))
}
func readItem(id string) (profile, error) {
	if !validID(id) {
		return profile{}, badProxy
	}
	var p profile
	out, err := exec.Command("/usr/bin/security", "find-generic-password", "-s", service, "-a", id, "-w").Output()
	if err != nil {
		return p, err
	}
	raw, err := base64.StdEncoding.DecodeString(strings.TrimSpace(string(out)))
	if err != nil || json.Unmarshal(raw, &p) != nil || len(p.Country) != 2 {
		return profile{}, badProxy
	}
	return p, nil
}
func readProfile() (profile, error) {
	c, err := loadCatalog()
	if err != nil {
		return profile{}, err
	}
	return readItem(c.Active)
}
func saveItem(id string, p profile) error {
	if !validID(id) {
		return badProxy
	}
	raw, err := json.Marshal(p)
	if err != nil {
		return err
	}
	cmd := exec.Command("/usr/bin/security", "-i")
	cmd.Stdin = strings.NewReader("add-generic-password -U -s " + service + " -a " + id + " -w " + base64.StdEncoding.EncodeToString(raw) + "\n")
	if err = cmd.Run(); err != nil {
		return err
	}
	check, err := readItem(id)
	if err != nil || check != p {
		return badProxy
	}
	return nil
}
func testItem(p profile) (string, error) {
	r, err := protectedRelay(p, "")
	if err != nil {
		return "", err
	}
	defer r.close()
	ip, cc, d, err := probe(r, p.Country)
	if err == nil {
		fmt.Printf("  HTTPS  %s · %d ms\n  %s · %s\n", quality(d), d.Milliseconds(), ip, cc)
	}
	return cc, err
}
func manageProfiles() error {
	c, err := loadCatalog()
	if err != nil {
		return err
	}
	fmt.Println(tr("  Мои прокси", "  My proxies"))
	for i, v := range c.Items {
		mark := " "
		if v.ID == c.Active {
			mark = "●"
		}
		fmt.Printf("  %s %d   %s\n", mark, i+1, v.Name)
	}
	choice := ask("1 Выбрать · 2 Добавить · 3 Проверить все · 4 Удалить · 0 Назад", "1 Switch · 2 Add · 3 Test all · 4 Delete · 0 Back")
	if choice == "3" {
		for _, v := range c.Items {
			fmt.Println("  " + v.Name)
			item, e := readItem(v.ID)
			if e == nil {
				_, e = testItem(item)
			}
			if e != nil {
				fmt.Println(tr("  Проверка не пройдена", "  Check failed"))
			}
		}
		return nil
	}
	if choice == "0" || choice == "" {
		return nil
	}
	if desktopActive() {
		return errors.New("quit Claude first")
	}
	var id string
	var p profile
	if choice == "2" {
		name := ask("Название", "Name")
		for _, v := range c.Items {
			if strings.EqualFold(name, v.Name) {
				return badProxy
			}
		}
		buf := make([]byte, 16)
		if _, err = rand.Read(buf); err != nil {
			return err
		}
		id = hex.EncodeToString(buf)
		c.Items = append(c.Items, savedProfile{id, name})
		if !c.valid() {
			return badProxy
		}
		fmt.Println("  socks5://login:password@IP:port  ·  HTTP(S)")
		line := ask("Прокси (пароль виден)", "Proxy (visible password)")
		if line == "" {
			return nil
		}
		p, err = parseProxy(line)
	} else if choice == "1" || choice == "4" {
		n, e := strconv.Atoi(ask("Номер профиля", "Profile number"))
		if e != nil || n < 1 || n > len(c.Items) {
			return badProxy
		}
		id = c.Items[n-1].ID
		if choice == "4" {
			if id == c.Active && len(c.Items) > 1 {
				return errors.New("switch profile before deleting")
			}
			if ask("Введите DELETE", "Type DELETE") != "DELETE" {
				return nil
			}
			if err = exec.Command("/usr/bin/security", "delete-generic-password", "-s", service, "-a", id).Run(); err != nil {
				return err
			}
			c.Items = append(c.Items[:n-1], c.Items[n:]...)
			if c.Active == id {
				c.Active = ""
			}
			return c.save()
		}
		p, err = readItem(id)
	} else {
		return nil
	}
	if err != nil {
		return err
	}
	cc, err := testItem(p)
	if err != nil && err != wrongCountry {
		return err
	}
	if cc == "" || ask("Для выбора введите код страны "+cc, "Type country code "+cc+" to activate") != cc {
		return nil
	}
	if p.Country != cc {
		p.Country = cc
		if _, err = testItem(p); err != nil {
			return err
		}
		if err = saveItem(id, p); err != nil {
			return err
		}
	}
	c.Active = id
	return c.save()
}
