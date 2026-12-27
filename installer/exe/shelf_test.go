package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

func put(t *testing.T, path, text string) {
	t.Helper()
	os.MkdirAll(filepath.Dir(path), 0o755)
	if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
		t.Fatal(err)
	}
}
func read(t *testing.T, path string) string {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestMoveTank(t *testing.T) {
	r := t.TempDir()
	put(t, filepath.Join(r, "plugin-store", oldTank, "character_Conquest_Mad.json"), `{"tank_settings":1}`)
	put(t, filepath.Join(r, "plugin-data", oldTank, "profiles", "Mine é.utl"), "loot")
	put(t, filepath.Join(r, "plugin-data", oldTank, "routes", "a", "b.nav"), "nav")
	put(t, filepath.Join(r, "plugin-data", newTank, "profiles", "Newer.utl"), "newer")
	put(t, filepath.Join(r, "plugin-data", oldTank, "profiles", "Newer.utl"), "older")
	n, any, err := moveTank(r)
	if err != nil || !any || n != 3 {
		t.Fatal(n, any, err)
	}
	if read(t, filepath.Join(r, "plugin-store", newTank, "character_Conquest_Mad.json")) != `{"tank_settings":1}` ||
		read(t, filepath.Join(r, "plugin-data", newTank, "profiles", "Mine é.utl")) != "loot" ||
		read(t, filepath.Join(r, "plugin-data", newTank, "routes", "a", "b.nav")) != "nav" {
		t.Fatal("not all carried over")
	}
	if read(t, filepath.Join(r, "plugin-data", newTank, "profiles", "Newer.utl")) != "newer" {
		t.Fatal("wrote over a file")
	}
	if read(t, filepath.Join(r, "plugin-data", oldTank, "profiles", "Mine é.utl")) != "loot" {
		t.Fatal("the old folder was touched")
	}
	// Once: a profile deleted since isn't brought back by the next setup.
	os.Remove(filepath.Join(r, "plugin-data", newTank, "profiles", "Mine é.utl"))
	if n, any, err := moveTank(r); n != 0 || any || err != nil {
		t.Fatal(n, any, err)
	}
	// Stopped part-way (no marker): finished by the next.
	os.Remove(filepath.Join(r, "plugin-data", newTank, marker))
	if n, _, err := moveTank(r); n != 1 || err != nil {
		t.Fatal(n, err)
	}
	// Nothing there: a new player.
	if n, any, err := moveTank(t.TempDir()); n != 0 || any || err != nil {
		t.Fatal(n, any, err)
	}
}

func TestAddSource(t *testing.T) {
	const url = "https://example.org/plugins.json"
	r := t.TempDir()
	in, src := filepath.Join(r, "plugin-shelf", "installed.json"), filepath.Join(r, "plugin-shelf", "sources.json")
	put(t, in, `[{"id":"org.other","source":"https://o/p.json","release":{"name":"O","size":5}},{"id":"`+newTank+`","source":"file","release":{"name":"Tank"}},{"id":"`+bbID+`","source":"file","release":{"name":"BB","x":[1]}}]`)
	put(t, src, `{"sources":[{"url":"https://o/p.json","read_at":17,"list":"{}"}],"auto_update":"none","local":["C:\\a b"]}`)
	for i := 0; i < 2; i++ { // (twice: a second setup adds nothing)
		if err := addSource(r, url); err != nil {
			t.Fatal(err)
		}
	}
	var l []struct {
		ID, Source string
		Release    map[string]any
	}
	json.Unmarshal([]byte(read(t, in)), &l)
	if len(l) != 3 || l[0].Source != "https://o/p.json" || l[1].Source != url || l[2].Source != url || l[0].Release["size"] != 5.0 {
		t.Fatal(read(t, in))
	}
	var d struct {
		Sources []struct {
			URL    string
			ReadAt int `json:"read_at"`
			List   string
		}
		Auto  string `json:"auto_update"`
		Local []string
	}
	json.Unmarshal([]byte(read(t, src)), &d)
	if len(d.Sources) != 2 || d.Sources[0].ReadAt != 17 || d.Sources[0].List != "{}" || d.Sources[1].URL != url || d.Auto != "none" || d.Local[0] != `C:\a b` {
		t.Fatal(read(t, src))
	}
	// No sources file yet; and a plugin missing is said, with nothing changed.
	os.Remove(src)
	if err := addSource(r, url); err != nil {
		t.Fatal(err)
	}
	put(t, in, `[]`)
	if addSource(r, url) == nil || read(t, in) != `[]` {
		t.Fatal("a missing plugin passed")
	}
}
