// Big Brother Setup: one .exe that carries the whole setup folder, unpacks it to
// %LOCALAPPDATA%\Big Brother Setup and runs its Setup.ps1 (install or undo).
package main

import (
	"archive/zip"
	"bufio"
	"bytes"
	_ "embed"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
)

//go:embed payload.zip
var payload []byte

// Set at build time.
var setupNumber = "0"

// The logo: the watching eye over the name. Original art (nothing from the game's own emblem).
var eye = `                      _.-'''''''-._
                  .-'` + "`" + `    .---.    ` + "`" + `'-.
                .'       / .-. \       '.
               <        | ( @ ) |        >
                '.       \ '-' /       .'
                  '-._    '---'    _.-'
                      ` + "`" + `'--.....--'` + "`" + ``

var letters = `   ____  _         ____            _   _
  | __ )(_) __ _  | __ ) _ __ ___ | |_| |__   ___ _ __
  |  _ \| |/ _` + "`" + ` | |  _ \| '__/ _ \| __| '_ \ / _ \ '__|
  | |_) | | (_| | | |_) | | | (_) | |_| | | |  __/ |
  |____/|_|\__, | |____/|_|  \___/ \__|_| |_|\___|_|`

const (
	tagPad  = `           |___/              `
	tagline = "always watching your back"
	rule    = "  ─────────────────────────────────────────────────────────────────────────"
)

var colour = false
var stdin = bufio.NewReader(os.Stdin)

// Text in an ANSI colour, when the console takes colours.
func paint(code, text string) string {
	if !colour {
		return text
	}
	return "\x1b[" + code + "m" + text + "\x1b[0m"
}

const (
	cyan   = "96"
	white  = "97"
	grey   = "90"
	green  = "92"
	yellow = "93"
	red    = "91"
)

func pause() {
	fmt.Print("\n   " + paint(grey, "Press Enter to close.") + " ")
	stdin.ReadString('\n')
}

func help() {
	fmt.Println("   " + paint(grey, "Help: CyberChrist on Discord"))
}

func fail(format string, a ...interface{}) {
	fmt.Println()
	fmt.Println("   " + paint(red, "×  "+fmt.Sprintf(format, a...)))
	fmt.Println("   " + paint(grey, "Take a screenshot of this window and send it to CyberChrist on Discord."))
	pause()
	os.Exit(1)
}

// The versions this setup carries, read from its own files.
func versions() (bb, tank, pyreal string) {
	r, err := zip.NewReader(bytes.NewReader(payload), int64(len(payload)))
	if err != nil {
		return
	}
	read := func(name string) []byte {
		for _, f := range r.File {
			if f.Name == name {
				if rc, err := f.Open(); err == nil {
					b, _ := io.ReadAll(rc)
					rc.Close()
					return b
				}
			}
		}
		return nil
	}
	version := func(name string) string {
		var j struct {
			Release struct {
				Version string `json:"version"`
			} `json:"release"`
		}
		json.Unmarshal(read(name), &j)
		return j.Release.Version
	}
	bb, tank = version("files/BigBrother.json"), version("files/Tank.json")
	if m := regexp.MustCompile(`(?m)^\$PyrealVersion\s*=\s*'([^']+)'`).FindSubmatch(read("files/Setup.ps1")); m != nil {
		pyreal = string(m[1])
	}
	return
}

func banner() {
	fmt.Println()
	fmt.Println(paint(cyan, eye))
	fmt.Println(paint(white, letters))
	fmt.Println(paint(white, "           |___/") + tagPad[16:] + paint(grey, tagline))
	fmt.Println()
	bb, tank, pyreal := versions()
	parts := []string{"Setup " + setupNumber}
	if bb != "" {
		parts = append(parts, "Big Brother "+bb)
	}
	if tank != "" {
		parts = append(parts, "Tank "+tank)
	}
	if pyreal != "" {
		parts = append(parts, "Pyreal "+pyreal)
	}
	fmt.Println("  " + strings.Join(parts, paint(grey, "   ·   ")))
	fmt.Println(paint(grey, rule))
	fmt.Println()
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
	colour = setupConsole("Big Brother Setup " + setupNumber)
	banner()
	if !undo {
		fmt.Println("     " + paint(cyan, "[I]") + "  Install or update")
		fmt.Println("     " + paint(cyan, "[U]") + "  Undo " + paint(grey, "–") + " put your plugins back as they were")
		fmt.Println()
		for {
			fmt.Print("  Close Pyreal first, then press I or U and Enter:  ")
			line, err := stdin.ReadString('\n')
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
	root := ""
	if a := os.Getenv("APPDATA"); a != "" {
		root = filepath.Join(a, "Pyreal")
	}
	if !undo && root != "" {
		for pyrealOpen() {
			fmt.Print("   " + paint(yellow, "Pyreal is open. Close it, then press Enter here.") + " ")
			if _, err := stdin.ReadString('\n'); err != nil {
				fail("Pyreal is open. Close it and run this setup again.")
			}
		}
		n, any, err := moveTank(root)
		if err != nil {
			fail("Couldn't carry Tank's settings and files over to its new id (nothing was removed): %v", err)
		}
		if any {
			fmt.Printf("\n   %s  Tank's settings, loot profiles, routes and metas carried over: %d files (the old folder is kept)\n", paint(green, "√"), n)
		}
	}
	args := []string{"-NoProfile", "-ExecutionPolicy", "Bypass", "-File", filepath.Join(dir, "files", "Setup.ps1")}
	if undo {
		args = append(args, "-Undo")
	}
	fmt.Println()
	fmt.Println(paint(grey, rule))
	cmd := exec.Command("powershell.exe", args...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	err := cmd.Run()
	if err != nil {
		fmt.Println("   " + paint(grey, "The setup's files (README, the Loot Converter) are in "+dir))
		fail("Setup didn't finish.")
	}
	if url, err := os.ReadFile(filepath.Join(dir, "files", "source.txt")); err == nil && !undo && root != "" {
		if err := addSource(root, strings.TrimSpace(string(url))); err != nil {
			fail("Big Brother is installed, but Pyreal's Plugins screen couldn't be set up to update it: %v", err)
		}
		dropOldTank(root)
		fmt.Println("   " + paint(green, "√") + "  From now on Pyreal's Plugins screen (at sign-in) updates Big Brother and Tank")
		fmt.Println()
	}
	help()
	pause()
}
