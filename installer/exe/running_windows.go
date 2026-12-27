//go:build windows

package main

import (
	"os/exec"
	"strings"
)

// Whether Pyreal is open (it keeps its plugins' settings in memory and writes them as it closes).
func pyrealOpen() bool {
	out, err := exec.Command("tasklist", "/NH", "/FI", "IMAGENAME eq pyreal*").Output()
	return err == nil && strings.Contains(strings.ToLower(string(out)), "pyreal")
}
