//go:build !darwin

package main

import (
	"errors"
	"os"
)

func lockSession(*os.File) error { return errors.New("macOS required") }
