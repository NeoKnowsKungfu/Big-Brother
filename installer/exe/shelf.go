// What Setup does to Pyreal's folder besides Setup.ps1, in code that is tested on real folders (shelf_test.go):
// Tank's data carried over to its new id, and the address Pyreal's Plugins screen updates Big Brother and Tank from.
package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
)

const (
	oldTank = "network.dereth.tank" // (Pyreal takes an id under network.dereth. only from Dereth's own source)
	newTank = "com.cyberchrist.tank"
	bbID    = "com.cyberchrist.bigbrother"
	marker  = ".moved from network.dereth.tank" // (Pyreal passes over names that start with a dot)
)

// Written aside and put in place whole, so a stop part-way leaves no half file.
func writeWhole(path string, data []byte) error {
	tmp := path + ".bbnew"
	if err := os.WriteFile(tmp, data, 0o644); err != nil {
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		os.Remove(tmp)
		return err
	}
	return nil
}

func copyFile(from, to string) error {
	in, err := os.Open(from)
	if err != nil {
		return err
	}
	defer in.Close()
	data, err := io.ReadAll(in)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
		return err
	}
	if err := writeWhole(to, data); err != nil {
		return err
	}
	if st, err := os.Stat(from); err == nil {
		os.Chtimes(to, st.ModTime(), st.ModTime())
	}
	return nil
}

// Every file of the folder `from` not yet in `to`, copied there; `from` is only read. Answers how many.
func copyMissing(from, to string) (int, error) {
	n := 0
	err := filepath.WalkDir(from, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(from, p)
		if err != nil {
			return err
		}
		target := filepath.Join(to, rel)
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		if _, err := os.Stat(target); err == nil {
			return nil
		} else if !errors.Is(err, fs.ErrNotExist) {
			return err
		}
		if err := copyFile(p, target); err != nil {
			return err
		}
		n++
		return nil
	})
	return n, err
}

// Tank's settings (plugin-store) and files (plugin-data: loot profiles, routes, metas, its log) copied to its new id's
// folders, once. The old ones stay as they are: Undo goes back to them. Stopped part-way, the next run finishes it.
func moveTank(root string) (int, bool, error) {
	done := filepath.Join(root, "plugin-data", newTank, marker)
	if _, err := os.Stat(done); err == nil {
		return 0, false, nil
	}
	n, any := 0, false
	for _, kind := range []string{"plugin-store", "plugin-data"} {
		from := filepath.Join(root, kind, oldTank)
		if st, err := os.Stat(from); err != nil || !st.IsDir() {
			continue
		}
		any = true
		c, err := copyMissing(from, filepath.Join(root, kind, newTank))
		n += c
		if err != nil {
			return n, true, err
		}
	}
	if err := os.MkdirAll(filepath.Dir(done), 0o755); err != nil {
		return n, any, err
	}
	return n, any, os.WriteFile(done, []byte("Copied by Big Brother's setup.\r\n"), 0o644)
}

// Pyreal told where Big Brother and Tank update from: the address among its sources, and both plugins as from it (an
// installed plugin updates only from the source it came from). Everything else in the two files is kept as it is.
func addSource(root, url string) error {
	shelf := filepath.Join(root, "plugin-shelf")
	record := filepath.Join(shelf, "installed.json")
	b, err := os.ReadFile(record)
	if err != nil {
		return err
	}
	var list []map[string]json.RawMessage
	if err := json.Unmarshal(b, &list); err != nil {
		return fmt.Errorf("installed.json: %w", err)
	}
	quoted, _ := json.Marshal(url)
	found := 0
	for _, e := range list {
		var id string
		json.Unmarshal(e["id"], &id)
		if id == bbID || id == newTank {
			e["source"] = quoted
			found++
		}
	}
	if found != 2 {
		return fmt.Errorf("installed.json lists %d of Big Brother and Tank", found)
	}

	sources := filepath.Join(shelf, "sources.json")
	doc := map[string]json.RawMessage{}
	if b, err := os.ReadFile(sources); err == nil {
		if json.Unmarshal(b, &doc) != nil || doc == nil {
			doc = map[string]json.RawMessage{} // (as Pyreal does with one it can't read)
		}
	}
	var have []map[string]json.RawMessage
	json.Unmarshal(doc["sources"], &have)
	listed := false
	for _, s := range have {
		var u string
		json.Unmarshal(s["url"], &u)
		listed = listed || u == url
	}
	if !listed {
		have = append(have, map[string]json.RawMessage{"url": quoted})
		if doc["sources"], err = json.Marshal(have); err != nil {
			return err
		}
		out, err := json.MarshalIndent(doc, "", "  ")
		if err != nil {
			return err
		}
		if err := writeWhole(sources, append(out, '\n')); err != nil {
			return err
		}
	}
	out, err := json.MarshalIndent(list, "", "  ")
	if err != nil {
		return err
	}
	return writeWhole(record, append(out, '\n'))
}

// Tank's old package, off the shelf (Setup.ps1 has backed the shelf up, and it is in the list no longer).
func dropOldTank(root string) error {
	return os.RemoveAll(filepath.Join(root, "plugin-shelf", oldTank))
}
