// Big Brother Setup: one .exe that carries the whole setup folder, unpacks it to
// %LOCALAPPDATA%\Big Brother Setup and runs its Setup.ps1 (install or undo).
package main

import (
	"archive/zip"
	"bufio"
	"bytes"
	_ "embed"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

//go:embed payload.zip
var payload []byte

// Set at build time.
var setupNumber = "0"

func pause() {
	fmt.Print("\nPress Enter to close this window.")
	bufio.NewReader(os.Stdin).ReadString('\n')
}

func fail(format string, a ...interface{}) {
	fmt.Printf("\n"+format+"\n", a...)
	fmt.Println("Take a screenshot of this window and send it to CyberChrist on Discord.")
	pause()
	os.Exit(1)
}

func unpack(dir string) error {
	r, err := zip.NewReader(bytes.NewReader(payload), int64(len(payload)))
	if err != nil {
		return err
	}
	for _, f := range r.File {
		target := filepath.Join(dir, filepath.FromSlash(f.Name))
		if !strings.HasPrefix(target, filepath.Clean(dir)+string(os.PathSeparator)) {
			return fmt.Errorf("bad path in the installer: %s", f.Name)
		}
		if f.FileInfo().IsDir() {
			os.MkdirAll(target, 0o755)
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		in, err := f.Open()
		if err != nil {
			return err
		}
		out, err := os.Create(target)
		if err != nil {
			in.Close()
			return err
		}
		_, err = io.Copy(out, in)
		in.Close()
		out.Close()
		if err != nil {
			return err
		}
	}
	return nil
}

func main() {
	undo := false
	for _, a := range os.Args[1:] {
		switch strings.ToLower(strings.TrimLeft(a, "-/")) {
		case "undo", "u":
			undo = true
		}
	}
	fmt.Printf("Big Brother Setup %s\n\n", setupNumber)
	fmt.Println("This installs or updates Tank and Big Brother for Pyreal.")
	fmt.Println("Close Pyreal before you go on.")
	fmt.Println()
	if !undo {
		fmt.Println("  I  Install or update Tank and Big Brother")
		fmt.Println("  U  Undo: put your plugins back as they were before you first installed Big Brother")
		fmt.Println()
		in := bufio.NewReader(os.Stdin)
		for {
			fmt.Print("Press I or U, then Enter: ")
			line, err := in.ReadString('\n')
			line = strings.ToUpper(strings.TrimSpace(line))
			if line == "I" || line == "" && err == nil {
				break
			}
			if line == "U" {
				undo = true
				break
			}
			if err != nil {
				fail("No answer read: %v", err)
			}
		}
	}
	base := os.Getenv("LOCALAPPDATA")
	if base == "" {
		fail("Windows didn't say where your local app data folder is.")
	}
	dir := filepath.Join(base, "Big Brother Setup")
	os.RemoveAll(dir)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		fail("Couldn't make %s: %v", dir, err)
	}
	if err := unpack(dir); err != nil {
		fail("Couldn't unpack the installer: %v", err)
	}
	args := []string{"-NoProfile", "-ExecutionPolicy", "Bypass", "-File", filepath.Join(dir, "files", "Setup.ps1")}
	if undo {
		args = append(args, "-Undo")
	}
	cmd := exec.Command("powershell.exe", args...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	err := cmd.Run()
	fmt.Println()
	fmt.Println("README, the Loot Converter and the plugin files are kept in: " + dir)
	if err != nil {
		fail("Setup stopped: %v", err)
	}
	pause()
}
