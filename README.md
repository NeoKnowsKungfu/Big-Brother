# Big Brother

Big Brother is a plugin for [Pyreal](https://github.com/jacobjohnston/pyreal), the Asheron's Call
client, made for the Conquest server. It puts everything in one window. It hunts, loots, heals and
buffs through the **Tank** plugin (included here, the default) or through **RynthAI**, Pyreal's own
automation: you choose the hunting engine on the Hunt tab, and Big Brother controls either one, with
nothing to set up in either. (When Pyreal logs you in with RynthAI paused, Tank hunts for Big Brother until
you press Start on RynthAI's panel.)
On its own it handles restocking, banking, rejoining your fellowship, buffing other players,
recovering from a death, travel, quests, dailies, custom loops and progression.

It needs **Pyreal 0.5.7 or newer** (0.6.6-preview.3 is the newest it has been checked against).

## Download and install

Get the latest **Big Brother Setup** from the [Releases](../../releases) page. Close Pyreal,
run the setup and press **I**. If you have no recent Pyreal, the setup offers to download it. Then
start Pyreal, tick **Tank** and **Big Brother** in the plugin list, and follow the Welcome tab.
**U** in the setup undoes the install.
After that you update inside Pyreal: at the sign-in screen open **Plugins**, press **Refresh**, then **Update to...** by Big Brother and by Tank. (The **Update Big Brother** shortcut on your desktop does it with the setup instead.)

Every feature, how to use it, and what to watch out for: **[the User Guide](docs/USER-GUIDE.md)**.
What changed in each version: [bigbrother/whatsnew.txt](bigbrother/whatsnew.txt).

## What's here

| Folder | What it is |
|---|---|
| `bigbrother/` | The Big Brother plugin (Luau), as it is installed into Pyreal |
| `tank/` | The Tank plugin, with the services Big Brother uses to set it up, pause it and resume it |
| `installer/` | The setup folder (`Setup.ps1`, README, Loot Converter) and the Go program that turns it into one .exe |
| `tools/build.py` | Builds the installer from this repository |
| `tools/mk*.py` | Regenerate the quest, place, spell and navigation data from their sources (see below) |
| `tests/` | The test harness: runs Big Brother and Tank against a fake Pyreal |
| `docs/` | The User Guide |

## Building the installer

You need Python 3 and Go 1.24 or newer.

```
python3 tools/build.py 90
```

This writes `dist/Big Brother Setup 90/` and `dist/Big Brother Setup 90.exe`, with the versions taken from
`bigbrother/plugin.toml` and `tank/plugin.toml`. To give the .exe an icon, use any resource editor
(for example rcedit) afterwards.

## Running the tests

The tests run under `texlua` (part of TeX Live), which includes a Lua 5.3 interpreter:

```
texlua tests/t2.lua bigbrother .
```

The last line reports how many checks passed and failed. Two of Tank's checks run on their own: spell families, `texlua tests/spells_family.lua`, standing your ground with Nav off, `texlua tests/stand.lua tank/engine.lua`; walking among portals (going round them, and getting out of a spot it stuck in), `texlua tests/step.lua`; travel to walled-in places and the first person a walkthrough names, `texlua tests/walled.lua`; and Pyreal's own automation in the way, `texlua tests/pyauto.lua`. The harness also checks every window against
Pyreal's limits on nodes, depth and text. Scrolls in the pack read: `texlua tests/pack_scrolls.lua`. A stamina or mana spell that keeps failing: `texlua tests/recharge_fails.lua`. Back from a death (heal, rebuff, go; no resting for stamina or mana): `texlua tests/after_death.lua`.

### Slow-PC test mode

Pyreal stops a plugin step that runs past 4 ms, and a step that is fine on a fast PC can go over on a slower one.
These runs meter every step as a slower PC would take it (Lua instructions counted, big reads from the game and
searches of big files charged) and fail any step past the budget, with where its time went:

```
BUDGET=1 texlua tests/t2.lua bigbrother .     # all of Big Brother's checks, then a full-size level 300 character
texlua tests/budget_tank.lua                  # Tank's start, force buff and targeting on the same character
```

`SLOW`, `NS`, `HOSTX` and `BUDGET_MS` change how slow a PC is assumed (see `tests/budget.lua`); `NEAR=0.7`
also lists steps past 70% of the budget, and `TRACE=1` prints the stack where a step first goes over.

## Regenerating the data

`bigbrother/questdata/`, `bigbrother/places.txt`, `bigbrother/scrolls.lua` and
`installer/files/navigation-hints.tsv` are generated, and they're committed, so you only need this to
refresh them. Point the scripts at their sources with environment variables:

- `ACE_WORLD`: the ACEmulator world data, with `patches/Database/Patches` and `base/Database/3-Core`
- `BB_WIKI`: a JSON export of the Asheron's Call Community Wiki's Quest Summary pages

Then run, for example, `python3 tools/mkquests.py`.

## Contributing

Forks and pull requests are welcome. When you change something:

- run the tests and keep them passing
- add a line to `bigbrother/whatsnew.txt`
- raise the version in `bigbrother/plugin.toml` (and `tank/plugin.toml` for Tank changes)

## Credits and licenses

- **The Collections lists**, the summoning essence scores, and how the Trade Browser and Server Lists read what they hear come from [Oracle of Dereth](https://github.com/advis61/OracleOfDereth)
  by Advis Eveldan, under the MIT license.
- **Big Brother** is © CyberChrist, under the MIT license ([LICENSE](LICENSE)).
- **Tank** is by the Dereth contributors, with tank-acx-kit's changes, both MIT; see
  `tank/LICENSE-*.txt`. Its bundled routes and loot profiles are other people's; see
  `tank/THIRD-PARTY.md`.
- **Quest, walkthrough and augmentation text** comes from the
  [Asheron's Call Community Wiki](https://asheron.fandom.com) contributors, under
  [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). The adapted text in
  `bigbrother/questdata/` is shared under the same license.
- **Places, quest givers, /myquests names, the portal map and the creature weakness table** are drawn from the
  [ACEmulator](https://github.com/ACEmulator) project's world data (AGPL-3.0).
- **Lil Brother's letters** are drawn from the fonts Inter (SIL Open Font License 1.1) and DejaVu Sans and
  DejaVu Sans Mono (Bitstream Vera license).

See [NOTICE.md](NOTICE.md) for which files these apply to.

Asheron's Call is a trademark of its owner. This project is not affiliated with or endorsed by its
owner or by the Conquest server.

Questions or bugs: **CyberChrist** on Discord, or open an issue.
