package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestCatalog(t *testing.T) {
	old := folder
	folder = t.TempDir()
	defer func() { folder = old }()
	c := catalog{1, "profile", []savedProfile{{"profile", "First"}, {strings.Repeat("a", 32), "Second"}}}
	if err := c.save(); err != nil {
		t.Fatal(err)
	}
	restored, err := loadCatalog()
	if err != nil || len(restored.Items) != 2 || restored.Active != "profile" {
		t.Fatal("migration")
	}
	raw, err := os.ReadFile(filepath.Join(folder, "profiles.json"))
	if err != nil || strings.Contains(string(raw), "Password") {
		t.Fatal("private data")
	}
	for _, id := range []string{"bad", "x\n", "-U", ""} {
		c.Items[1].ID = id
		if c.valid() {
			t.Fatal("unsafe keychain id")
		}
	}
}
