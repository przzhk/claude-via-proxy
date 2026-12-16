package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
)

func saveReport() error {
	app := findClaude()
	p, err := readProfile()
	result := map[string]bool{"desktop": app != "", "signature": app != "" && verifyApp(app) == nil, "profile": err == nil, "https": false, "countryMatch": false}
	if err == nil {
		r, e := protectedRelay(p, "")
		if e == nil {
			defer r.close()
			_, cc, _, check := probe(r, p.Country)
			result["https"] = check == nil
			result["countryMatch"] = cc != "" && cc == p.Country
		}
	}
	data, e := json.MarshalIndent(result, "", "  ")
	if e != nil {
		return e
	}
	f, e := os.CreateTemp(filepath.Join(home, "Downloads"), "CVP-report-*.json")
	if e != nil {
		return e
	}
	defer f.Close()
	if _, e = f.Write(data); e != nil {
		return e
	}
	fmt.Println("  " + f.Name())
	return nil
}
