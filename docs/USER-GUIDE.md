# Big Brother User Guide

Big Brother (version 2.3) is a plugin for the [Pyreal](https://github.com/jacobjohnston/pyreal) client for
Asheron's Call, made for the Conquest server. It is one window for everything: it runs **Tank** (a
VTank-style hunting, healing and looting bot) and adds everything around a hunt: resupply trips, banking,
dailies, quests, safety checks and recovery when things go wrong.

It reads your character (level, skills, spells, gear) and sets Tank up to suit, so a mage, a melee
character and an archer each get sensible defaults.

**Contents:** [Installing](#installing) · [The window](#the-window) · [Welcome](#welcome) · [Home](#home) ·
[Lil Brother, hotkeys and commands](#lil-brother-hotkeys-and-commands) · [Hunt](#hunt) · [Buffs](#buffs) ·
[Supplies and the bank](#supplies-and-the-bank) · [Loot](#loot) · [Fellow](#fellow) ·
[Nav: places, routes, portals and travel](#nav-places-routes-portals-and-travel) · [Quests](#quests) ·
[Progression](#progression) · [Conquest](#conquest) · [Settings and safety nets](#settings-and-safety-nets) ·
[Where your files are](#where-your-files-are) · [Troubleshooting](#troubleshooting) · [Getting help](#getting-help)

Throughout, **Good to know** points out limits and surprises.

---


**Numbers:** a number in Big Brother's windows works like the ones on the Supplies tab: type it in its box, or
use the buttons either side of it (-5 and +5, say). A typed number takes once it's within the setting's range.
Shares and distances (a health percentage, how far to keep from someone) are sliders.

## Installing

1. Download the latest **Big Brother Setup** from the [Releases](../../../releases) page and run it. There's nothing to unzip.
2. Close Pyreal, then press **I** to install or update. **U** undoes the install and puts back what you had before.
3. If you have no Pyreal 0.5.7 or newer, the setup offers to download 0.6.5 from Pyreal's GitHub
   releases. It checks the download against the release's checksums, unpacks it where you choose and puts a
   shortcut on your desktop.
4. Start Pyreal and log in. Tank and Big Brother are ticked on Pyreal's Plugins screen the first time Pyreal
   sees them (if either isn't, tick it). Big Brother opens and sets Tank up for you (a loot profile, your
   debuffs, pets); then follow the Welcome tab.
5. **Your own files:** the setup makes Tank's folders for your own loot profiles, routes and metas, and puts
   **Tank Files** on your desktop to open them. Drop your .utl, .nav and .met files in `profiles`, `routes`
   and `metas` there, then pick them in Big Brother.
6. **Updating later:** log out to Pyreal's sign-in screen and open **Plugins**. Press **Refresh**, then **Update to...**
   by Big Brother and by Tank (they update separately). Then log back in. If that ever fails, double-click
   **Update Big Brother** on your desktop: it downloads the newest setup, checks it and starts it; close Pyreal and
   press **I**.

**Good to know**
- Windows SmartScreen may warn that the setup is from an unknown publisher, because it isn't code-signed.
  Click **More info**, then **Run anyway**.
- Big Brother needs **Pyreal 0.5.7 or newer**; 0.6.6-preview.3 is the newest it has been checked against.
- Use the Tank that comes with Big Brother. Another Tank lacks the parts Big Brother uses to set it up,
  pause it and resume it, and Big Brother will say "Tank needs updating".
- Undo never removes Pyreal itself. Backups are kept in the "Pyreal plugin backups" folder in your user
  folder.
- If the setup doesn't work, press U, start Pyreal, open Plugins, and use **Install from File...** for
  `files\Tank.zip` and `files\BigBrother.zip` in the setup folder.

---

## The window

Open it from Pyreal's plugin bar, with Alt+Shift+B, or by typing `/bb`. It has twelve tabs: Welcome,
Home, Buffs, Supplies, Loot, Fellow, Hunt, Nav, Quests, Progression, Conquest and Settings.

- The **minimize** button rolls the window up to its title bar.
- Big Brother's button on the plugin bar shows **running**, **paused** or **idle**.
- **Pop-up messages** appear at the top of the screen for restocks due or done, dailies that become ready,
  deaths, Lazy Mode tasks done and Tank reloads. Turn them off under Settings > Extra Settings.
- **Stay in combat mode** (Settings > Extra Settings, on by default): while Big Brother hunts, loots, travels or
  runs a quest, loop or Lazy Mode, it keeps you in combat mode, so your weapon's or wand's defenses (melee
  defense, missile defense and the like) stay up. Out of combat mode for more than a few seconds, you're put back.
  It leaves you in peace for what needs it (enlightening, putting gear back on). While it's on, RynthAI's own
  Peace Mode When Idle is kept off. Turn it off to let the engine choose.

**Good to know**
- Settings are kept **per character**. What Big Brother learns about the world (portals, saved quest spots)
  is shared by all your characters on that world.

---

## Welcome

An 11-step setup checklist with a **Go** button for each step, and a short guide to what every tab is for.
Hide the tab under Settings > Extra Settings once you're set up.

---

## Home

- **A newer Big Brother:** at login and every 6 hours (or as often as you choose under Settings > Updates), Big
  Brother asks GitHub whether a newer release is out.
  When one is, the top of the Home tab and the chat say so, with what to do: log out to the sign-in screen,
  **Plugins**, **Refresh**, then **Update to...** by Big Brother and by Tank. **Check for Updates** asks now.
- **Layout** (at the top of Home, or Settings > Extra Settings, **Home screen layout**) sets Home out your way. Each has the same
  buttons and figures:
  - **Button rail:** every main button in one column down the left, grouped as Play, Quick Actions and Open. Beside it: your
    bars, XP, next level, kills and items kept, then what's going on, line by line.
  - **Customize Home** (beside Layout) changes the layout you're looking at; each keeps its own changes, and Start Over, then
    Done, gives you Big Brother's own back. Cards can be taken off and put back (Add..., Cards). A box moves with what's on it.
  - **My Dashboard:** one more, to set out from nothing but the Button rail. In any of them: drag anything to move it,
    drag its corner to size it, click it to remove or rename it. **Add...** lists every button and setting in Big Brother's
    window, its tabs, figures and pictures (health, XP graph, timers, supplies, fellowship), your loops, your places and every
    quest; find one by typing. You can add headings and buttons that type a command (/hom). Undo goes back up to 30 steps, Start
    Over brings back the Button rail's layout. Start Hunting and Cancel All can be moved, not removed. It holds up to 250
    things, is kept per character, and needs Big Brother's own look.
  - **Cards:** a card each for hunting, buffs, supplies, loot, fellowship, bank, dailies and your body, with its buttons under it.
  - **Classic:** boxes in two columns: Quick actions, What Big Brother is doing, This session and Supplies.
- **What's going on:** buffs, supplies, loot profile and pack space, bank, fellowship, and how many dailies are ready (**Do All
  Ready** runs those Big Brother does by itself). Your own loops are under them, those ready first; **Run** starts one.
- **Session Report** opens a window of its own: XP, kills and mana on one timeline (the last 1, 4 or
  12 hours) with what happened marked on it; point at any minute to read it. Then XP by
  place, the loot kept lately and a list of what happened. **Start Over** begins it again. It carries on through a reload or
  a relog within half an hour. Items kept are listed when Tank hunts; RynthAI doesn't tell which it kept.
- With Big Brother's own look turned off, Home is the plainer page of buttons and lines it used to be.
- **Find a Setting:** type a word ("brain", "lifestone", "loot") to list every matching setting and button
  and the tab it's on. Click a result to go there.

**Hunting and monitoring**
- **Monitor** heals and buffs you while you play yourself.
- **Hunt** does that and fights too.
- **Stop Hunting** stops the fighting but keeps healing and buffing you. **Stop Monitor** stops both.

**Cancel All** stops everything at once:
- whatever Big Brother is doing (a trip, corpse recovery, travel)
- buffing others
- Lazy Mode, Guide Me and the arrow
- Tank's following, hunting and monitoring, and RynthAI's (every one of its features, the ones you turned on too)

**Good to know**
- After **Cancel All**, nothing heals you until you start Monitor or Hunt again.
- **Lil Brother's Cancel** and **Alt+Shift+X** (`/bb cancel`) are the same as **Cancel All**.
- Each tab's **Cancel** cancels only that tab's own thing: on the Buffs tab, buffing; on Dailies, Quests and Guide Me,
  the quest; elsewhere, Big Brother's job under way (a trip, a restock, a mule run). The hunting goes on.
- The Hunt and Monitor buttons change the moment you click. Tank takes a moment to get going; if it hasn't
  within 20 seconds, the button goes back.
- While Big Brother is busy (a trip, travel, corpse recovery), Tank's buttons don't act, and a pop-up says
  so. Wait for it to finish, or press Cancel All.

---

## What's new in 3.8.0

- **Updates from Pyreal's Plugins screen:** log out to the sign-in screen, open **Plugins**, press **Refresh**, then
  **Update** by Big Brother and by Tank. Nothing to download and Pyreal stays open. The setup turns this on.
- Tank's folder is now `plugin-data\com.cyberchrist.tank`. The setup copies your files there and keeps the old folder.

## What's new in 3.7.0

- **Uber Bellas** is a callout: Big Brother joins the caller's group, goes in, fights and collects the reward
  (Callouts, below).
- **Use Selected Wand** uses the very staff you picked, also when you carry others by the same name.
- Fellowship invites Big Brother asked for are accepted by themselves; any other is yours to answer.
- **Live info:** corrected places, quest timers, callout steps, portals and guide notes come from GitHub by themselves,
  with no new version and no restart. It is read at login, every few hours (Settings > Updates, as often as it looks
  for a newer version) and with **Check for Updates**. It's information only, never code, and never turns anything on;
  it can switch a broken feature off for the versions it's broken in. Your own changes always win: guide entries you
  edited, callouts whose words or steps you changed, where you said someone stands. Settings > Updates turns it off.
- **Deaths never stop a hunt** by themselves: with **When you die** set to keep hunting, it goes on however often you die. (Tank's own **Stop after deaths** is there if you want a number for a hunt; 0, as it comes, is never.)
  Why hunting stopped stays at the top of the Home tab until you start it again.

## What's new in 3.6.0

- **Your build** (Hunt tab, Fighting): Auto, Void mage, War mage, Melee or Archer. The Fighting box shows that build's options: a mage's wand, arcs and rings; a melee character's weapon, shield, aim height, power and Recklessness; an archer's bow, ammo, aim height and power.
- **Anchor Here** is a button by Stop Hunting on the Hunt tab. Hunting no longer anchors by itself; press it where you want to stay, and press it again (Drop Anchor) to let go.
- **Tidier tabs**: each section's help is a small **?** right after its title; rest the pointer on it (or on a switch) for the whole of it.
- **Pyreal's portal knowledge**: travel uses the portals Pyreal knows (learned by anyone's play on your PC, or published by
  the server), with where each one sends you, alongside Big Brother's own.
- **Quest Knowledge Base** (below, under Conquest): tell Big Brother who gives a quest, who takes it in, where to hunt
  and where to collect its item; it learns as it goes, and hands a kill task in by itself when it's done.
- Deposits every 5 minutes (was 90 seconds), and a busy server is tried again 30 seconds later, not 10.
- Callouts know where to go: a loot step goes to its place first (Darsh), and a callout with no steps of its own is
  done from the Quest Knowledge Base.
- **Big Brother's colour** (Settings > Extra Settings): Blue, Red, Green, White, Purple, Orange, Teal, Pink or Gold
  for Big Brother's own look; or its own look off, for Pyreal's usual windows.
- Sliders follow the pointer when pressed and dragged (they went straight to 100%), with - and + either side and the
  mouse wheel stepping them.
- **Big Brother learns from its loops** (Collect Logs, What Big Brother learned): a quest's hunting step gets three
  times its slowest good run (5 minutes at least) once done twice, not 20 minutes every time; one that failed its last
  2 runs gets 6 minutes and goes last in the round; and where its item really dropped is hunted first next time.
- **Telemetry** (Settings > Extra Settings, Keep telemetry): what Big Brother does and how it goes, kept 8 days in its
  data folder for running it for days at a time; Export Telemetry makes one file to send. Nothing said in chat is kept.
- Trips no longer recall to the Marketplace, then the lifestone, then the Marketplace again: a recall seen to begin
  is never asked again.
- With RynthAI hunting, your usual weapon goes back in hand after a monster that has its own (a slayer, or a row on
  the Hunt tab naming one), once none of those is in range.
- No more endless loops in and out of a dungeon: walks stop 15 m short of a portal by where they're going; put out of
  a step's dungeon, Big Brother goes back in, then hunts at the script's own spot, then gives the step up; the idle
  watchdog gives a step up after 3 nudges in 15 minutes.
- Hunting works from the first login: Pyreal's own switches left on from a RynthAI session (which stopped Tank's
  every heal, buff and fight) are turned off by themselves, and with RynthAI paused at login Tank covers for it.

## What's new in 3.5.0

- Every window in Big Brother's own look (below, under Lil Brother).
- Tank is the hunting engine by default again, and Big Brother hunts from the first login with nothing to set up.
  Pyreal's own switches left on from a RynthAI session (they'd stop Tank's heals, buffs and fights) are turned off
  by themselves.
- Pyreal 0.5.7: Pyreal can log you in with RynthAI paused, and no plugin may press its Start. With RynthAI chosen
  and paused at login, Tank hunts, heals and buffs for Big Brother that session by itself; press Start on RynthAI's
  panel any time and Big Brother goes back to RynthAI. Follow works with RynthAI. The Hunt tab has RynthAI's new **Attack vulned monsters first**
  and **Debuffs only, no attack spells** (Cast on every monster first box). Pyreal's old fixed stops (3 deaths in an
  hour, 8 hours of running) are RynthSuite's Safety Stops now, off until you set them; one you set is kept.
- Loops know the game's quest timers ("You may complete this quest again in ..."), the pincers' timers are learned
  at their pickup, and Turn In What I Have goes straight to the Marketplace's back room.
- Settings that were lost at every login (your loops, saved spots, gear sets, Callouts, the engine you chose) are kept.

## Lil Brother, hotkeys and commands

**Lil Brother** is a small on-screen panel showing:
- your bars and what's going on
- where the arrow points and how far
- Hunt, Monitor, Buff, Resupply, LFG and Cancel buttons

**At a Glance** (the button at its foot, or ☰ at its top) puts a picture of the run in place of its lines: XP an hour in large
figures, time to the next level, kills, items kept, deaths, the last hour in bars, and **Needs you**, which speaks up only
when something does (packs nearly full, supplies low, an update). The same button puts the lines back. It works in the small
panel too.

**Big Brother's own look.** Where Pyreal lets a plugin draw its own windows, every window of Big Brother's (the
main window, its tabs, Vitals, the loot windows and the rest) is drawn by Big Brother itself, in RynthAI's style in
blue, with the same controls in the same places. Drag a window by its title bar to put it anywhere (it stays there);
a window that can be sized has a grip at its bottom right; the wheel scrolls a page or a table; a line too long for
its window is cut short, and shows whole when the pointer rests on it. The plugin bar's button opens and closes the
main window (Pyreal's own window flashes for a moment as it does). Turn off **Big Brother's own look for every window
and Lil Brother** (Settings, Extra Settings) for Pyreal's usual windows.

Where Pyreal lets a plugin draw its own windows, Lil Brother is drawn by Big Brother itself, in the look of
RynthAI's windows in blue: a near-black panel with thin lines. Drag it by its title bar to put it anywhere (it
stays there), size it by dragging its right edge or bottom right corner (full and compact each keep their width),
and close it with its ✕. With the pointer over a button, the line at its foot says what the
button does. **−** and **+** switch between the full panel and a small one. To have Pyreal's usual panel
instead, turn off **Big Brother's own look for every window and Lil Brother** (Settings, Extra Settings).

The usual panel: **Less** and **More** switch between the full panel and a small one. To move it, type
`/plugin huds unlock`, drag it, then lock it again.

**Session** (Home > Combat and Earnings, `/bb session`): **Combat**, what you deal and take monster by monster (click one for
the kinds of damage); **Earnings**, what you make an hour, now and at each hunting spot; **Kill Tasks**, their pace and time left.
**Timers** (Home, `/bb timers`): your void spells left on the target, with Conquest's longer times, and what's left on you of
buffs, rare gems, drinks and surges. **Nearby** (Nav, `/bb nearby`):
everything around you by name. **Collections** (Quests, `/bb collections`): markers, titles, recalls, Facility Hub, flagging
quests and skill credits, what you have and the way to the rest (press Read My Quests first).

**Tou-Tou, Frozen Valley, Hoshino and Neftet kill tasks** (Conquest > Dailies): Lazy Mode takes every task the place has, hunts
them together, and hands them all in on one trip. One still on its timer is left out.

**Trade Browser** (Loot > Trading, `/bb trade`): everything the other side of a trade shows, a line each, with what your loot
profile says of it; type words to search. With a trade bot (CyTrader), click an item for its price in points and MMDs. **Buy**
asks the bot for it, waits until that alone is on its side, and puts your notes in; **Withdraw What I'm Short** takes them from
the bank. You always press Trade yourself.

**Server Lists** (Home, or Fellow > Pick One, `/bb lists`): the fellowships looking for members, with Ask to Join, and the
leaderboards. **Cantrips I Wear** (Progression > Gear Builder, `/bb cantrips`): the best of each, and what's worn twice.

**Keep a log of my chat** (Settings > Chat, off until you turn it on): 14 days, in Big Brother's data folder under `chat`. It
stays on your PC and is never in Collect Logs.

**Chat** (Settings > Chat): hide kill-task counts, banked luminance, or lines with words you choose (never a tell); and
triggers: when a line has your words, pop up a message, stop hunting, go to the Marketplace or type a command. Other players'
lines can only pop up a message. **Warn me when a player killer comes near** says who and how far.

**Hotkeys** (change any of them under Settings > Hotkeys):

| Keys | Does |
|---|---|
| Alt+Shift+H | Start or stop hunting |
| Alt+Shift+M | Start or stop monitoring |
| Alt+Shift+L | Show or hide Lil Brother |
| Alt+Shift+K | Lil Brother smaller or bigger |
| Alt+Shift+B | Open or close the Big Brother window |
| Alt+Shift+R | Resupply now |
| Alt+Shift+X | Cancel what Big Brother is doing |
| Alt+Shift+N | Next step of the picked quest |
| Alt+Shift+G | Go to the picked quest's step |
| Alt+Shift+I | Print the selected item in chat |

**Commands:** `/bb help` lists them. (The old `/buff` still works, for buttons and macros that use it.) Among them:
- `/bb hunt`, `monitor`, `stop`, `now`, `full`, `loot`
- `/bb follow`, `unfollow`, `rejoin`, `player`
- `/bb lil`, `compact`, `window`, `next`, `quest`
- `/bb restock`, `cancel`, `deposit`, `withdraw <pyreals>`, `bank`
- `/bb dailies`, `gear`, `scan`, `body`, `spells`, `status`
- `/bb go <name or coordinates>`

**Good to know**
- A changed hotkey takes effect about 3 seconds after you stop typing.

---

## Hunt

- **Hunting engine** (top of the Hunt tab): **Tank**, the default, or **RynthAI (Pyreal)**. Choosing RynthAI opens
  a window recommending one setting in RynthAI: in RynthSuite's Settings window, **General** tab, under Starting
  Up, **Start Macro On Login**. Pyreal can log you in with RynthAI paused (after a stop of its own, even with that
  on), and no plugin may press its Start: then Tank hunts, heals and buffs for Big Brother that session, by itself,
  until you press Start on RynthAI's panel. RynthAI is Pyreal's
  own automation (RynthAi's, ported whole): it fights, patrols dungeons, loots with your .utl loot profile, buffs
  and heals. Big Brother drives it everywhere it used Tank: Start Hunting, Lazy Mode, loops, quest steps and
  callouts. Inside a dungeon it patrols the rooms and finds the monsters (every monster it meets, and it never goes
  down a ledge); for a boss whose spot Big Brother knows, like Sir Bellas, Lazy Mode walks you straight to him instead
  (running past what's on the way unless "Fight everything on the way" is on) and fights him there; outside it fights where you hunt, or
  along the hunting route you chose (loaded into RynthAI). Big Brother is in control: the settings on its tabs
  (attack range, pets, heals and rebuffs, looting, the loot file, the route) are written into RynthAI, and what
  you change in RynthAI's own window comes back into Big Brother. You never have to open RynthAI's window, but
  you can. While Big Brother moves you (a trip, a corpse, a hand-in), RynthAI's fighting and looting pause and
  its heals and buffs go on. Choose **Tank** to hunt with Tank as before; on a server that doesn't allow
  RynthAI's fighting, Tank hunts whatever is chosen. RynthAI's loot profiles and routes live in its RynthSuite
  folder (RynthSuite\<server>\Loot and Nav, beside Pyreal's settings folder). The setup copies Tank's there (yours
  and those it comes with) for each server you've logged into with this Pyreal, never writing over a file; run it
  again after your first login with a new Pyreal. One Big Brother can't find there is said in chat.
- **Hunt Now checks:** before hunting, Big Brother checks you have a weapon, buffs, supplies and pack space,
  and tells you what's missing. Press Hunt again within 10 seconds to hunt anyway.
- **Why? window:** every reason Tank is or isn't hunting right now, each with its fix (also under Settings >
  Extra Settings).
- **Weapons:** your usual weapon (or wand): Use Selected Wand (the very one you select, of several by one name).
- **Monsters: how each one is fought** (Tank's whole monster list, here). Click a row to change it, or type a
  name (part of one works: Bovine covers every kind) or press From Selected, then Save. A new row starts as
  Everything else is fought, with only what you change being its own.
  - **Priority:** higher is fought first; **Leave it alone** never fights it.
  - **Attack it** (off: debuff only), **Rings when several are close**, **Streaks instead of bolts**.
  - **Damage** (auto picks the best element), **Extra vuln**, **Weapon** (one you carry, or your usual one),
    and the **debuffs** cast on it. Auto goes by Pyreal's weakness table: each monster's resistances and armor,
    the armor it always wears included.
  - **Everything else** is how every monster without a row is fought; it can be changed but not removed.
- **Every Other Tank Setting** (a button on the Hunt tab, and on Settings): every setting Tank's own window has
  that the tabs don't (ring range and count, power, recklessness, targeting, ghosts, doors, unsticking,
  corpse timings, kits, mana refills, dispels, when to stop, Tank's vendor trips), so Tank's window is never
  needed.
- **Running, not AutoRun:** Tank runs with the forward key and steers as it goes, like a player, rather than
  tapping AutoRun on and off: no "AutoRun ON/OFF" in chat, no stopping to turn at every bend, and a monster on
  the move is run at where it is now.
- **Metas:** choose, edit and run metas (Hunt tab, Metas).
- **Pets:** Summon pets, and your summoning mastery (Primalist, Necromancer or Naturalist), kept in Big Brother's
  settings, with "pick up only essences of my mastery, from level" right beside it. With RynthAI hunting, Big
  Brother summons the pets itself (RynthAI only summons from essences listed in its own Items window, which a
  plugin can't fill): an essence of your mastery your Summoning skill uses, the highest level first, once enough
  monsters (Monsters for a pet) are in sight within the pet range and no pet of yours is out. With Tank, Tank does.
  **Pet element** picks which essence: **auto** takes the one whose element gets the most of its blow through to the
  monster (Pyreal's weakness table, from each creature's resistances and armor), the highest level of that element;
  a monster the table doesn't hold (a server's own creature, such as Conquest's Hell Bovines) gets your highest
  level. Or pick an element, and that's what's summoned.
- **Debuffs with RynthAI** (Hunt tab, Cast on every monster first): RynthAI takes debuffs only from its own monster
  rules, which a plugin can't write, so with RynthAI hunting Big Brother casts the switched-on ones itself, on the
  monster RynthAI is fighting (the one selected): your best known level of each (up to Max spell level), again
  before it runs out (damage-over-time curses once they've run their course). **Vuln** is the vulnerability of your
  pet's element. None while your health is under half or your mana under a fifth. Imperil (armor) helps every
  melee blow, your pets' included; it does nothing for your own spells, which armor doesn't stop.
  **Magic Yield** lowers the monster's Magic Defense, so your spells and the other debuffs are resisted less:
  worth it where you see a lot of "resists your spell". It has to land itself first, and each cast of it is a
  cast not spent on damage. It's also in each monster's own row (Weapons), so you can use it only where you need it.
- **Attack range and Run at monsters within:** any monster inside the attack range is a target, and one out of
  sight is walked to, through whatever stands between. About 25 m suits a mage; Big Brother warns you when it's
  over 35 m (the slider stops at 60). With **Nav** off, Tank stands its ground: it only fights what it can reach
  from where it stands.
- **Which one it fights:** the closest. Only these go first: a quest's, kill task's or boss's monster (a higher priority in
  your Monsters list), the one you select with **Attack the one you select first** on, and Bitch Slap Mode going after one
  that hit you from out of range. It moves to another once that one is clearly closer (3 m and a quarter nearer). One behind
  a wall waits for one it can hit. **Pick targets** (Every Other Tank Setting) can pick by turning instead.
- **Big Brother Mode:** after close calls or deaths it can play safer. Each thing it may change is its own toggle: heal
  you earlier (on), shorten your attack range so fewer come at once (off: it only suggests it), stay near a fellow, or
  move to a safer spot. Turn a toggle off and your own setting is back at once. Your own settings come back when you turn it off, or after 45 calm
  minutes. Your attack range comes back sooner, once there's been nothing that close to fight for 45 seconds. Whatever hits
  you from further off is fought anyway, as far as your own range goes.
- **Fighting your way in:** going to a kill spot, a kill task's monsters or your lazy daily, Big Brother hunts from the
  edge inwards. It runs on past a few, but stops and fights once 8 are close (Quests, Settings: **Running past: stop and
  fight once this many are on me**), or as soon as you're hit or cursed. With more than 15 on you (**Fighting: fall back
  from more than**) it backs off the way it came and fights them there. 0 turns either off.
- **Long log** (Settings, Extra Settings; off to start with): for overnight runs. Keeps what Big Brother, Tank and the game
  say, and how you are every 5 minutes, for 7 days on your PC, through logouts and restarts. What players say isn't in it,
  nor each blow and kill. With it on, Collect Logs writes the report first, then the last 24 hours in up to ten files of 400 KB beside it.
- **Get out of a fight I'm losing** (in the Big Brother Mode box, works with Big Brother Mode on or off): when
  your health drops below the mark you set (default 35%) that many times within 2 minutes (default 2) while
  hunting, Big Brother gets you out by **/ls**, the **Lifestone Recall spell** or the **Portal Recall spell**.
  Then Tank heals you, casts every buff and goes back as it does after a death: to your route, to whoever you
  follow, or to where you were hunting. If the game says you're too busy, the recall is asked again; if it
  hasn't begun within 8 seconds, Big Brother gives up and Tank carries on (healing first).
- **Slide casting (PvE only, never PvP)** (off until you turn it on): while Tank or RynthAI casts at a monster,
  you slide back and to one side, as mages did in retail. **Slide**: Alternating (changes sides every so many
  casts, now and then one cast later so there's no beat to read), Left, Right, or Adaptive (away from the last
  bolt it saw, else alternating). **Slide for** is how long the keys are held, **Start after the cast by** how
  long after the cast is sent (the server turns you toward the target first; moving before that spoils the
  turn), **Pause when changing sides** adds a wait when it switches. **Turn back toward the target** faces the
  target again halfway through each slide. **Watch for a monster's bolts** slides you out of the way of a bolt
  or arrow flying at you, to the side it passes away from. It never slides into a wall or off a drop: the other
  side, or no slide. It is never used in PvP (Conquest bans plugins that act for you there): nothing while
  you're PK or PK Lite, nothing when the target isn't a monster, nothing for ten minutes after a player hits
  you. Big Brother only moves you; Tank or RynthAI still pick and cast the spells, and anything Big Brother
  is doing itself (a trip, a quest step) comes first. The timings are starting points: with **Debug logging**
  on, chat shows each cast, its slide and how it ended, and every 10 casts a summary compares slid casts with
  standing ones (how many landed, how long they took), so you can tune them.

**When you die**
- **"Recall after death skipped because no portal destination is available"** is Pyreal's, not Big Brother's: RynthSuite's
  Settings, General tab, On Death, **Recall On Death** is set to cast a portal recall, and no portal is tied on that
  character. Set it to Off and use Big Brother's After you die, or tie a portal (Primary Portal Tie, cast at the portal).
  Big Brother says so when it happens, and says under After you die when what you chose still needs something.
- **After you die** is one choice:
  - **Keep hunting:** Tank gets ready and goes back to what you were doing (below). It's for hunting sessions: a
    death during a loop or quest script stops hunting where you come back to life instead (a loop then hands in
    what it collected), and dying 3 times in 10 minutes stops it too, so one bad spot can't kill you over and over.
  - **Get my body, then keep hunting:** the same, with your body first.
  - **Stop hunting, stay where I come back.**
  - **Lifestone Recall spell, /ls, Marketplace (/mp), /hom to your mansion:** recall there; hunting stops.
  - **Get my body, then log out:** back for your body by the quickest way it knows (/ls, Lifestone Recall,
    portals or walking), loot it, log out.
  - **Log out.**
- **Pyreal's own death limit:** after 3 deaths within an hour, Pyreal stops all of RynthAI's automation (its Staying
  Safe; a fixed limit nothing can change). With "keep hunting" (or "get my body, then keep hunting"), Big Brother
  carries on once you're alive again: a quest script you were in (a Lazy Mode daily runs one) is run again from the
  step it stopped at, and its steps take you back; plain hunting goes back to where you were hunting (your anchor,
  else where you died), by any way there is, and hunts there. With the others it stays stopped.
- **Ledges with no way down:** inside a dungeon, when Pyreal plans no way to where a walk goes (or it's stuck twice)
  and that place is at least 3 m below you and within 80 m, Big Brother steps off toward it, once a walk, and carries
  on from below. Not with your health under 60%.
- **The Vitals window** (Settings tab, Vitals): Heal At, Re-stam At and Get Mana At, and the same with nothing to
  fight, as RynthAI's Recharge window names them; moved here, they're RynthAI's at once (and Tank's, when Tank hunts).
  Pyreal lets a plugin set no other line of RynthAI's Recharge window, and open none of its windows: Stamina To
  Health At, Emergency Heal At, Top HP and the rest are shown as RynthAI has them, to be set once in its own window.
  Fast heal, Stamina to Health first and Rest when idle are Tank's only.
- **Vitals first:** everything Big Brother does itself while you hunt (a debuff cast, an essence used, a stance
  switched, a deposit typed, the idle watchdog's nudge, RynthAI paused to open a quest's corpse) waits while
  RynthAI (or Tank) is healing or wants to, while your health, stamina or (for a cast) mana is within 5% of the
  engine's heal lines (Recharge, Hunting tab), or while health is falling fast (12% in 3 seconds). Pyreal's
  Auto-Heal casts only when you aren't busy, and each "too busy" makes its next try wait longer (up to 8 seconds):
  Big Brother never makes you busy when a heal is due. Big Brother's own casts are also 4 seconds apart, so
  RynthAI's go between. RynthAI's Stamina to Health line is its own (Pyreal's default: only once health is under
  30%); a plugin can't set it, so it's set in RynthAI's Vitals window. Collect Logs shows RynthAI's heal settings.
- **The idle watchdog:** when Big Brother is hunting, in a quest script or in a loop and nothing happens for 30
  seconds (no moving, casting, attacking, killing or looting, and no new step), and it isn't waiting on respawns
  where it should be (a quest step's spot, or your anchor, with nothing in range), it says so and gets things going:
  a step out of where you stand, RynthAI's hunt started again, and a quest step's walk to its spot again. Still
  nothing 30 seconds later: a quest step is given up (a loop goes on to its next quest, and lists it as not done,
  with why), and plain hunting goes back to your anchor (never mid-fight). Collect Logs shows it.
- **Pyreal's 8-hour limit:** Pyreal also stops all of RynthAI's automation after 8 hours of running (a fixed limit).
  Conquest has no limit on how long you run, and the server's rules come first, so Big Brother starts it again at
  once (a new run), and a quest script in the middle of it carries on. A server's own limit ("this server allows it
  for at most N hours") is that server's rule, and is kept.
- **A death partway through a quest script** (its walk cancelled) used to end it. With "keep hunting", it's carried
  on from that step once you're alive again. A loop's script is left to the loop, which carries on at that quest.
- **No body to get:** with Clutch of the Miser, or whenever the game says you don't need to recover your corpse,
  the body is skipped: "keep hunting" just keeps hunting, and "log out" just logs out.
- **Always ready first:** after a death Tank heals you to 90% with your heal spell (it rests only if you have no
  heal to cast) and casts every buff the death took (one kept by an augmentation isn't cast again, nor one with
  plenty of time left), and only then goes back out. There's no switch for it: going back
  unbuffed only gets you killed again. Until every buff is on it only fights a monster right at hand (within 12 m), where
  you stand, never one further out, however far your attack range reaches, and it loots nothing and doesn't head back.
- **Fights on the way back:** walking or travelling back (to your spot, where you fell, or your route), Tank
  fights any monster that comes at it, loots the kill and heals as it does while hunting, then goes on.
- **Keeping on hunting** goes back to:
  - **On a route:** the route.
  - **Following someone:** them. If it can't see them, and their Tank doesn't say where they are, it goes back to
    where you fell, which is where they were, and waits there for them.
  - **Neither:** the monsters around the lifestone (within about 120 m). If there are none, back to where you fell.
  - **Hunting standing in one spot** (navigation off): back to the spot you started hunting at, and on hunting
    there. If the fighting had drawn you well away from that spot (say you pressed Start at the lifestone and
    hunted 100 m off), back to where you fell instead, since that's where you were hunting.
- **Hunting where you stand:** on the Nav tab, Hunting route, set **Route** to **none (hunt where you stand)**, or
  untick **Walk the route while hunting**.
- **Stay anchored** (Nav tab, Hunting route, on by default): hunting where you stand, the spot where hunting began
  is your anchor (or where you press **Anchor Here**). Fights and looting far-off bodies (a wide loot range) can
  carry you away; once nothing is left to fight or loot and you're farther than the distance set (30 m), you're
  walked back. Staying alive comes first: the walk waits until no monster is within 15 m, your health is at least
  80% and nothing has hit you for 8 seconds, and a monster coming that close or a hit on the way stops it; hunting
  goes on, and the walk starts again once it's quiet. Lazy Mode keeps to its own kill spot instead, and RynthAI's dungeon hunt isn't anchored.
- **My Lifestone Recall Comes Here** notes where your Lifestone Recall spell lands. /ls takes you to the
  lifestone you last used, which can be a different one.

**DAFUQ: what just killed me**
- For your last five deaths it sums up who hit you and how hard, the biggest hits, and heals, resists and
  fizzles. For the last two it also keeps the whole 45 seconds of combat and game text, with your health,
  stamina and mana.
- **Where each death's body is:** coordinates and the nearest town outdoors, or the dungeon indoors, and
  whether you've opened it yet.
- **Go to Body**, **Point the Arrow** and **Mark All Bodies** (map, radar and world).
- **Print to Chat** and **Save to File**.
- **Suggestion:** from your health second by second in your last three deaths, DAFUQ says whether **Get out of
  a fight I'm losing** would have saved you, and what to set it to if not: the health you still had about 6
  seconds (a recall's time) before the end, and twice if your health dipped that low more than once. **Use the
  Suggestion** sets it. A death that went from full health to dead faster than any recall is told apart (a
  shorter Attack range helps there), and Big Brother Mode is suggested when it's off. Collect Logs includes them too.

**Good to know**
- If Big Brother can't get you ready (buffing is off or fails, or your health won't come up), it **doesn't run
  back** and doesn't log you out. It tells you why; get ready yourself, then press **Recover Body**.
- The game's own `/corpse` only remembers your last outdoor death. DAFUQ covers indoor deaths and older
  bodies, but only deaths since Big Brother 2.2.2.
- Big Brother can't tell when the server has decayed a body, so an old one may say "not opened" and be gone.

**Worn items and mana.** When a worn item runs out of mana, the server ends its spells (your cantrips with them), and a
mana stone or charge doesn't bring them back until the item is taken off and put on. Tank refills everything you wear
once an item is under **Refill items under (%)**, and at once, in a fight too, when the game warns that one is low. If
one has run out, or was already out when you started, Tank refills it, takes it off and puts it back on, one piece at a
time. That needs one free slot in your main pack. **Re-equip items whose spells ended** turns it off. Weapons and wands
are left alone. Carry a charged mana stone or a mana charge: Tank says so when it needs one and you have none.

---

## Sharing with friends

**Share** (Quests and Nav tabs, Callouts, Custom Loops, and the Quest Knowledge Base) moves callouts, loops, quests, nav
routes and places from one Big Brother to another. Nothing is sent anywhere by itself: it makes a file, and you give it
to whom you like.

- **Give.** Click what to share, name the file, press Make the File. It's saved in
  `%APPDATA%\Pyreal\plugin-data\com.cyberchrist.bigbrother\share`. With "Add what they use too" on, a loop brings its
  quests, and a quest its route, people, items, monsters' places and portals. Your notes, timers, settings and your
  character's name are never in it.
- **Bring In.** Put the file you were given in that same folder, press Look Again, then Open. Each thing is marked New,
  Different (from yours) or You have it. New ones are ticked for you; a route that types chat commands, or anything
  different from yours, is yours to tick. Add Ticked adds them.
- Callouts and loops come in switched off, so read their steps before you turn them on. A nav route with the name of one of
  yours gets a number instead of replacing it. **Undo Last Add** takes it back until you log out (added route files stay).

**Record a Run** (Quests tab) writes down a quest as you do it by hand. Type the quest's name, press Start Recording, do
it from the quest giver to the hand-in, then Stop Recording. It notes who you talk to, portals into dungeons, a kill
task's count, and what you hand in with where you got it. It can't see you fight a boss who drops nothing, or pull a lever: for those use
Kill Selected Monster, Use Selected Thing and Go Here as you do them. Save as the Quest's Steps, tidy them in the Knowledge
Base if needed, and share them.

---

## Buffs

- **Buff sets** you can switch between, a **Full Buff** or a **Refresh** on demand, and buffing from a
  buffbot.
- **Your buffs:** pick a buff, then **Never Cast** or **Cast It**. **Add** takes a family or any spell's name
  (Electric Bane, say). Protections and armor banes are cast by element: adding one ticks its element under
  **Protections and armor**, and **Take Off** unticks it.
- **Spell audit:** what you know and what's missing, by school and level.
- **Buffing others:** answers players who tell you a word you choose, with a choice of who may ask. It uses
  your mana and components, and gets mana back as it goes.

---

## Supplies and the bank

- **Restocking:** pick what to keep stocked (tapers, scarabs, mana charges, or any vendor item), with a Low
  and a Target for each, typed or set with the -10 and +10 buttons.
- **Ask me first** (on by default): when something drops to Low while hunting, Big Brother pops up
  "Restock due" (again every 10 minutes) and goes only when you press **Resupply Now** (Alt+Shift+R).
- **Resupply Now** fills everything up to its Target, and doesn't make the trip when everything is full.
- **Vendors:** a default vendor, plus any NPC you add by selecting it; each item remembers which vendor
  sells it.
- **Pay from the bank:** uses /autobank so you don't carry pyreals.
- **Coming back:** by lifestone, Marketplace or walking. **Big Brain Mode** works out the quickest way back,
  such as Portal Recall to the hunting spot.
- **Bank:** deposits automatically every 5 minutes to start (Deposit by itself while hunting, every (seconds); between fights, never in the middle of one), then stacks items of the same name (peas, tapers,
  scarabs). **Stack Now** does it at once.

**Good to know**
- In a dungeon Big Brother **always** asks before a trip, so it never pulls you out of one by itself. With
  "Ask me first" off, trips go by themselves outdoors only.
- After a death, Tank waits up to 5 minutes for you to be healed and buffed; a restock trip in that time starts
  the 5 minutes again. If it still gives up, it says why: "out of spell components" when that's the reason.
  Resupply Now after it has given up starts hunting again once the trip is back.
- A trip that fails is retried 5 minutes later, and the Supplies tab says why nothing is going.

---

## Loot

- **Loot profiles:** choose your VTank-style loot profile. Big Brother can make one for you.
  **Loot Converter.html** (in the setup folder) turns VTank files into Pyreal's format.
- **Always Loot:** ticks that add rules on top of your loot file without editing it: rares, set pieces,
  items worth a set amount, Legendary cantrips (all, caster ones, or only the ones you list), and more.
  **Legendary weapons: only** a kind you pick (casting, melee, or missile) leaves Legendary weapons of the
  other two kinds. Its rules sit above every other rule, your profile's included, so nothing keeps them.
  Armor and jewelry aren't affected.
- **How many essences to carry** (Hunt tab, Pets): **Carry at most this many essences** is the limit, 0 for none; every
  essence counts, with a level in its name or not. **Past the limit, still pick up an element I have fewer than** keeps
  that many of each element coming (2 to start with, 0 to keep strictly to the limit). Under them is what you carry, by
  element. The limit doesn't take away what you already have. **Carry at most this many of each element** does the same
  for each element on its own.
- **Dropping essences** (Hunt tab, Pets): used-up ones are dropped on the ground while you hunt (a tick, on to start
  with). **Drop extras too** also drops those past the most of each element: another mastery's first, then the lowest
  level, then the emptiest. A dropped essence is gone for good. **Drop Them Now** does both at once; the line beside it
  says how many would go. Anything marked Mine or Keep stays. The element part is Tank's; RynthAI keeps to the limit.
- **Summoning:** keeps only the essences of your mastery (the same choice as on the Hunt tab's Pets), from a
  level you choose up to 600, and caps how many you carry.
- **Full pack:** cram into side packs, then go to the Marketplace, log out, recall, sell at a vendor, or keep
  hunting with looting off until there's room.
- **Never Loot:** ticks for what's never picked up, whatever your loot profile or Always Loot says. Three kinds:
  **Legendary cantrips** of no use to you (Strength on a mage, say), **weapon kinds** (swords, axes, bows,
  casters...), and **words in a name** ("Lorica, Gauntlets"). Its rules sit at the very top of your loot file.
  A cantrip tick leaves an item whose Legendaries are *all* ticked ones; an item that also has a Legendary you
  didn't tick is kept, since it has something you want.
  Always Loot and Never Loot both read your loot file: a rule of your own that says the same as a tick shows ticked (and
  changing the tick changes that rule), and the file's other rules are listed at the bottom, to change with **Edit Rules**.

**Mules: what you keep to a mule, your junk salvaged**
- **Add your mules** by typing a name and pressing **Add**, or by selecting the mule in the game and pressing
  **Add Selected** (which also notes where it stands). You can have several; **Try First** puts one at the top.
- **Your mules wait in the Marketplace** (Conquest lets one character per IP out of it). Big Brother goes by /mp,
  looks for the mule where it lands, then where it last saw it in the Marketplace.
- **Mule Is Here:** stand by a mule that waits on another floor and press it, so Big Brother knows where to look.
- **Mules for some kinds only:** click a mule in the list (a mule you just added is picked for you; the line
  under the list says which is picked), then tick the kinds it takes: Jewelry, Weapons, Wands, staves and orbs,
  Armor, Clothing, Salvage, Gems, Scrolls, Keys, Mana stones. Each tick is saved as you make it, and the list's
  Takes column shows it. Tick as many as you like (Weapons and Wands together, say); none ticked, or **Take
  Everything (untick all)**, means everything. Those mules are visited first; a mule that takes everything gets the rest, and anything a
  full or logged-out kind-mule couldn't take.
- **A full mule** is passed over and the next one gets the rest. When every mule is full and your pack is full
  too, **"When your pack is full and every mule is full too"** decides what happens, with the full-pack choices.
- **Marks:** select an item in your pack and press **Mark Selected Keep** (goes to your mule), **Mark Selected
  Junk** (salvaged) or **Mark Selected Mine** (never given or salvaged, whatever the loot profile says). The same
  button again takes the mark off.
- **Never given or salvaged:** what you wear or wield; what you fight with, even while it's in your pack (Tank's
  usual weapon, wand, offhand and ammo, and every weapon in the Monsters list on the Hunt tab, which Tank takes up
  and puts away as it fights); anything marked Mine; and components, kits, food, money, trade notes, essences,
  your Ust and what you restock. A run says which of your weapons it kept back.
- **What goes, and what's junk, by:** your marks, your loot profile (its Keep rules go to the mule, its Salvage
  rules are salvaged), or both.
- **Mule Now** (by the mule list, or `/bb mule`): any time, full pack or not. It salvages the junk where you stand with your Ust, goes by /mp to the first
  mule on the list that's logged in, gives it what you keep, and comes back.
- **When your pack is full → mule** (Hunt tab) makes the run by itself whenever your pack fills, then goes back
  to hunting.

**Good to know**
- Your mule must be **logged in** (a second Pyreal) and in the Marketplace. A mule that isn't there is skipped,
  and the next one on the list is tried.
- **Packs full while you hunt:** with "stop looting, keep hunting", Big Brother says so when looting stops (and every
  half hour while it lasts), tells you how to have a mule take it, and says when it's looting again.
- By the loot profile, what you wear, components, kits, food, pyreals, trade notes and what you restock never go.
  Summoning essences stay too, except those past **Carry at most this many essences** (Hunt tab, Pets): your mastery's
  and the highest levels are kept, a few of every element, and the extras go to the mule. Your own marks always count (except on what you wear).
- Attuned items can't be given; they stay in your pack and are named.
- Salvaging needs a Ust in your pack.
- Tank's first setup chooses the LootSnob profile when Tank has it, and Tank's own basic profile otherwise.
- Keep your own .utl files in `%APPDATA%\Pyreal\plugin-data\com.cyberchrist.tank\profiles` (make the folder if
  needed). Run a VTank file through the Loot Converter first.

---

## Fellow

- **LFG:** finds and joins open fellowships.
- **Rejoins** after a disconnect.
- Shows each member's health, stamina and mana, and heals fellows, with marks of its own per member.
- **Follows** a leader while hunting (**Follow and Hunt**) or only healing (**Start Following**).
  **Stop Following**, or Cancel All, ends it.
- **Allegiance:** your allegiance's name and size, your rank, and your monarch, patron and vassals with each
  one's level, rank, loyalty, leadership and the experience they've passed up (offline members dimmed). A
  vassal's own vassals show under them once you open their branch in the game's Allegiance window.

---

## Nav: places, routes, portals and travel

- **Find a place:** a name, a saved place, or coordinates such as `34.1S 80.7E`, and travel there.
- **Saved places:** **Save Here**, then travel to them later.
- **Routes:** record a route by walking it, or load a VTank .nav file.
- **The arrow:** every trip points Pyreal's arrow where it's going. On the game's map, **Ctrl+click** travels
  there and **Alt+click** points the arrow (turn this off on the Nav tab).
- **Ledge drops:** "Trips may jump down ledges that cost up to this much health" (0, the default, never jumps down).

**Travel** takes the shortest way it knows:
- walking, and Pyreal's own routes
- the Town Network
- recalls (/ls, Lifestone Recall, Portal Recall)
- chains of up to three portals, starting where you stand or at the Marketplace (/mp), and on through the
  Subway (the Abandoned Mines portal) to its portals

When it uses portals it says the way in chat, for example "Travel: /mp, Ayan Baqur Portal, then on foot
(about 2 minutes)".

**Your allegiance mansion:** once you've gone there with /hom, Big Brother knows where it is; the portal devices
you take there are learned like any portal, and trips use them (for example the Direlands ones).

**Checking the way as it goes**
- Just after landing somewhere (a portal, a recall), it waits a few seconds for the land to load before
  planning, so nearby portals and short ways are known.
- Partway through a walk, and again a few seconds after each landing on the way, it plans again from where you
  are. A way much quicker than what's left changes the trip to it ("Travel: a quicker way from here"), as
  turning round by hand used to.
- A walk far longer than the distance as the crow flies (a detour of kilometres) has the other ways tried first:
  /mp and the Marketplace's portals, the Town Network, recalls.
- A known portal right where you stand that leads there is taken as soon as it's quicker at all.

**Portals**
- Big Brother comes knowing 73 portals (every Marketplace floor, the Subway and others).
- It learns each portal you go through and where it really leads ("Learn each portal I go through").
- **Scan Portals** reads every portal you walk past: walk past each one without touching it, on every floor,
  then press Stop Scan.
- **Export Portals** writes them to a file to share.
- **Export What's Moved** writes a small file of the portals and quest people Big Brother has seen somewhere else
  than the original game has them. Nothing is sent by itself: pass the file to CyberChrist and it can be put right for
  everyone through the live info, with no update to install.

**Good to know**
- A portal it has only scanned, which shows no coordinates, is used only when its name says the town it leads
  to ("Portal to Ayan Baqur"). Going through it once teaches the rest.
- A place inside a building counts as the building's spot on the map; a place inside a dungeon counts as the
  dungeon's entrance. Travel to someone inside a dungeon (Drocogst in your society's Stronghold) goes to the
  entrance, through it, and on inside.
- Into a portal it runs straight in. Only when another portal stands in the way does it go the careful way: to a
  spot clear of the others, then in.
- Pyreal's arrow can't point into an area you aren't in. So for a place inside a building elsewhere, it
  points at the building from outside; for a place inside a dungeon, at its entrance.

---

## Quests

The **Quests** tab covers retail quests. Conquest's own are on the Conquest tab.

- **Every retail quest:** 779 quests from the Asheron's Call Community Wiki, each with its level, timer,
  rewards and whole walkthrough, step by step, inside the game.
- **Find and filter:** by quest, NPC, item or reward; by your level, ready now, not done yet, kill tasks,
  group, solo, society, flagging, luminance or augmentation gems. Retired quests can be hidden.
- **Your status:** **Read Timers** (or any /myquests list, including Pyreal's own Journal) shows which you've
  done and when each is ready again. On Pyreal 0.5.2 Read Timers asks Pyreal for the list instead of typing
  /myquests, and your timers update by themselves whenever the server sends a new list.
- **Getting there:** **Go There** travels to the quest giver (exact spots for about 400 of them) or to the
  coordinates a step gives; a step that says "Talk to <someone>" before any coordinates goes to that person
  first. Go There takes you to one step only: on a quest with a script, **Do It** does every step.
  Places walled in by mountains (the Graveyard) are entered by their portal. Where portals stand in a row (the
  Subway), Big Brother lines up so the straight way in passes no other, and checks which portal it went
  through: the wrong one, and it goes back and tries again. Every walk watches the way the character is really
  heading and stops short of a portal it isn't meant to take; one that took you anyway is kept further from
  after that, and the way into it isn't taken again. **Point the Arrow**, **Mark on Map** (map, radar and world), **Next Step**, and
  **Save This Spot** for steps nobody wrote down. **Clear Marks** takes the marks down.
- **Guide Me:** for any quest, takes you to each of its steps in turn and says what to do there (chat, and the line
  above the steps). Do it, and it goes on by itself once it can see it's done: they've talked to you, the item is in
  your pack, it's handed in, the monster is dead. Else press **Next Step** (Alt+Shift+N). Press Guide Me again to
  stop; it takes up where you left it (**Start Script Over**: from the first step). **Do It** does the steps for
  you instead. A quest whose write-up gives no steps is guided by the places it names.
- **Do It:** does the whole quest. A kill task is got from its giver, hunted until the game counts it done (where the
  walkthrough says, or at a spot you saved) and handed in. Any other goes by its steps. Press it again to stop.
  What's in your way is fought when it hurts you, holds you up or crowds you; what the quest asks you to kill is hunted.
  **Fight everything on the way**, below the buttons, fights the rest too.
- **Quest items and keys:** while a quest runs, the corpse of a monster that carries something it still needs is opened
  as it falls, and only that is taken, whether looting is on or not. The keys of locked doors in the dungeon count too: a
  door that stops you has its key hunted, if you haven't it, and is opened. One that only a lever or a button opens has
  that gone to and pulled; when the lever is itself behind such a door, that door's lever first. The
  first door in your way is always dealt with before anything past it: its key if you hold it; your lockpicks, when your
  Lockpick is up to it; its key fetched, when it lies, is in a chest or is carried in that dungeon; else Big Brother says
  which key it takes and who has it.
- **A quest's steps:** Big Brother does the whole thing: travels, talks to
  the givers, hunts what the quest needs, loots and picks up its items, uses keys on doors, goes through the
  dungeon (fighting what attacks on the way), recalls, and hands it in. Where it stopped is kept, so pressing it
  again carries on from there; **Start Script Over** goes back to the first step. Scripted so far: Investigating
  the Societies (all three ways) and the three society initiations. **Go to the Test or Initiation** on the
  Conquest tab uses them, and follows a recruiter on to Jondor Torgren first.
  - **Run past monsters:** on the way, a script doesn't stop for monsters unless you're hurt (below 60%, your
    choice under **Hurt below**), so the quests' low monsters don't slow it down. Tick **Fight everything on the
    way** to stop for each one instead. Once you're hurt, any monster within 35 m counts (archers and mages too),
    and it also fights while a step stands still: talking to someone, using a portal, waiting. When monsters are
    actually holding you up (striking at you, even blows you evade, while the walk gets nowhere for 5 seconds),
    it fights just until the way is clear (20 seconds at most) and walks on. A fight ends as soon as Tank is idle
    or nothing it can see is left within reach.
    A step you died on, or one that looks for something among monsters, is different: the way there is fought from
    the edge in.
  - **Per daily:** at the bottom of Conquest > Dailies, select a daily and tick or untick **Fight everything on
    the way (the selected daily)**. Lazy Mode and Do All Ready use that daily's choice: for its quest script
    (the John Loop's scripts all follow the John Loop's choice) and for the walks of a kill task to its giver and
    kill spot. A daily you haven't chosen for follows this Quests setting. On, a monster close by is fought, and
    so is one in range while your health is going down (an archer or a mage hitting you).
  - **Quest loot priority (Fight, Loot):** like the Hunting tab's sliders, for quest scripts, loops and dailies (one
    setting, shown here, in Custom loops and in Dailies). Loot above Fight (the default): the quest's item is taken
    from its corpse at once, fight or no fight, and only being hurt stops the walk to it. Level: once nothing is
    right on you. Fight above Loot: once the fight around you is over. When the game says a monster carried the item
    ("The force of your killing blow breaks Silver Tusker's tusk!"), Big Brother goes straight to that corpse,
    wherever it fell, even mid-walk.
  - **Room in your packs:** before a script or loop starts, and before every pickup, items in your main pack are
    moved into side packs with room (loot and gear first; components, kits, wands and food last; packs, foci and
    what you wear never). While one runs, 3 main-pack slots are kept free when nothing is fighting you. With every
    pack full, a quest item isn't picked up (that would start its timer and lose it) and Big Brother says so.
  - **Loot while doing quest scripts:** off by default (those monsters drop little); Tank's own looting setting
    comes back when the script ends.
  - A script can also search a dungeon with Pyreal's own patrol (Hunting an area) for an item whose place isn't
    known, where the server allows that, and go through a portal Big Brother has learned by its name (the
    Subway's Graveyard portal, say).
  - Scripts are plain text, `questdata/scripts.txt` in Big Brother's folder, a step a line. More quests are a few
    lines each; see the top of that file.

**Good to know**
- **Done this way:** some quests can be done more than one way (Ler Rhan's side or Isin Dule's, one of several stones).
  Pick which in the Quests tab; Do It and Guide Me go by it. A society's own way goes by your society.
- **Do It on a quest nobody wrote steps for:** Big Brother works the steps out from the write-up and its world data,
  does what it can, and hands you the rest: chat says **Your turn** and what to do. It goes on when you press
  **Next Step**, or by itself when what comes next is in front of you. The line above the buttons says how many
  steps it made and how many are yours. Quests that are a puzzle, need two teams, or need lockpicking still need
  you. If one goes wrong, stop it with Cancel and send Collect Logs.
- Big Brother hides the long /myquests list from your chat; Debug mode shows it.
- Steps with no known place just show their walkthrough. Save This Spot fills the gap for next time, for all
  your characters on the world.
- The walkthroughs are the wiki's, so they can be out of date or describe retail rather than Conquest.

---

## Progression

Five tabs of their own:

- **Augmentations:** Conquest's own (Creature, Item, Life, Void, War, Melee, Missile, Spell Duration, Specialized Skill;
  enlightenment and combat perks; gear upgrades), every XP augmentation and luminance aura, with what it does, its cost and whom to see
  (**Go There**, **Point the Arrow**). Filter by kind and group, and hide the ones you've finished.
  **Read My Augs** asks the server for your Conquest ones (`/augs` and `/enl augs`); click one for what the next costs and
  what it takes to get to 10, 20, 30 and 65. Its price is worked out from the patch notes: the game says the real one.
  At the bottom, a line says how much luminance you hold, what the aura ranks enlightenment still needs cost,
  and how much more you need to earn.
- **Gear Builder, Print:** an item's whole line in chat, as Mag-Tools printed it: **Print Selected Item** (Alt+Shift+I,
  `/bb print`, or on the Loot tab), or everything you wear or a saved set (**Print It**, `/bb print worn`,
  `/bb print <set>`), which goes to a file too. Only you see it. `+(rule)` in front: your loot profile keeps it; `-`: it
  doesn't. A weapon's brackets: average hit / most damage, attack / melee defense, with Blood Drinker 8, its cantrips and its
  tinkers used (10).
- **Spend XP:** give what you want raised a number, 1 to 10 (**Suggest for My Build** starts you off), and **Spend XP** puts
  your unassigned experience there, the cheapest for what it's worth to you first, for about half a minute a press (Pyreal
  allows raises only just after your click). **Keep back** leaves that many million.
- **Respec:** set what you want to be and see what it costs before you pay for it.
  - **Innates:** Big Brother reads them when your attributes are raised to their most; otherwise type them as Pyreal's
    Character window shows them (Profile tab, "Innate attributes"). Moving 10 points takes two gems: one lowers, one raises.
  - **Skills:** click one, then **Specialized**, **Trained** or **Untrained**. Each step down is a gem, and so is
    specializing. Training costs only skill credits. Credits and XP put into a dropped skill come back.
  - **What it takes** adds it up: MMDs, skill credits left, specialized credits against your limit, and what stands in the
    way. Gems were 1 MMD each when last seen; the Shrine's price is checked on the spot, and nothing is bought if it's gone up.
  - **Respec for Me** (press twice) goes to the Shrine of Knowledge and does it. When there's a skill to train it waits for
    you to press **Train Now**, because Pyreal needs your click for that. If anything stops it, press it again to go on.
  - Take off gear that needs a skill you're dropping. It puts your weapon away itself.
- **Skill goals** (under Respec): where your skills could go (training, quest bonuses, enlightenment, buffs and cantrips) and
  how to get there.
  - **Check Selected Item:** select an item (in your pack, on a corpse, on the ground) and press it: the first skill
    number it asks that you don't reach comes in, and the rest are said in chat. No trip to the Gear Builder.
  - **Reach:** type the number (like 408).
  - **Base:** for a "Wield requires base ..." line. Buffs and cantrips don't raise a base, so they don't count.
  - What each way gives: training (+5), specializing (+5 more, and 18 more points experience can buy, each
    cheaper), the skill's buff by level (level 8 +45), its cantrip by level (Legendary +35 here; Epic, Major and
    Minor are retail's +15, +10, +5 and may be more on Conquest), the attribute buffs and cantrips, Jack of All
    Trades, and enlightenment.
- **Ready for it?:** your figures against a place's, a quest's or a loop's monsters, and where you could fight.
  - **Check:** type a place (a dungeon's name, like Tusker Honeycombs), a quest script (Tusk: Tusker Liberator Tusk),
    a loop (Coin run) or a monster's name, and press it. Each monster gets **Easy**, **OK**, **Tough** or **Too
    hard** for you, with why: how often its blows land on you (its attack against your defense), its biggest hit
    after your armor and protections and what share of your health that is, how often you hit it, and how often
    its spells get through your Magic Defense. Below, what would help most: how much more defense to make its blows
    50/50, which armor and protection is thin against its biggest hit, how much more attack to hit it 75% of the
    time, how much more Magic Defense against its spells.
  - **Casters count against you:** when a monster in the place casts vulnerabilities or imperils that get through
    your Magic Defense half the time or more, every monster there is checked with those on you too, and the first
    thing it suggests is to kill (or dispel) that caster first.
  - **Monsters Around Me:** the same for every monster near you. Use it in a place Big Brother has no figures for
    (Conquest's own dungeons and creatures, like a treasure vault): go in a little way and press it.
    It examines each one and keeps its level and health, for all your characters; what it hits you with, what your
    blows do to it and where it lives is added as you fight. The game tells no more of a creature than that, so one
    only Conquest has is rated from your fights: after 15 blows at you, or 10 kills. **Save Monster List** puts it all
    in a file (monsters-learned.txt, in Big Brother's data folder), with nothing of you in it.
  - **Where Should I Fight?:** Conquest's own hunting places first (from the ConQUESTS guide): the hardest you
    qualify for at the top, then the ones you still need a level or an enlightenment for, with what each pays an
    hour and which are UCM dungeons. Then every dungeon in the game's data whose monsters are all Easy or OK for
    you, the toughest first, with where it is and the most experience a kill there gives.
  - **Check on a Conquest place** (Treasure Vault, Olthoi X, Misery of Magic...): whether you qualify, what it pays,
    what to fight with, how to get there and its rules. Its monsters aren't in the game's data: Monsters Around Me
    once you're there.
  - **Spot hunts** (UCM dungeons): click one (or Check it), pick a **Spot** and press **Hunt This Spot**: Big Brother
    goes in through its portal, walks you to that spawn, anchors you there and starts hunting. **Save Spot Here**
    (standing on a spawn inside one) adds your own. A spot list of your own can go in Big Brother's data folder,
    `extras/spots.txt`, a line a spot: `Dungeon|Spot name|ns|ew|z` (z in metres; `#` starts a note).
  - **Go There:** click a place in the list (or Check a Conquest place) and press it. Big Brother goes through the
    place's own portal when it knows it, else by the portal that leads there (Misery of Magic: the Graveyard, then
    its own portal inside, learned once you take it), else to where the guide puts it.
  - **Read My Armor:** appraises what you wear: each piece's armor level and its protection against each kind of
    damage (banes and impens counted), by body part. Done by itself the first time you check. Press it again after
    you change armor. Your protection spells, armor spells and resistance augmentations are read as they are when
    you check, so buff first.
  - The line under the verdict shows your armor against each kind (protection spells beside it), and the body
    parts where it's thin.
  - The monsters' figures are retail's, from the game's world data. Conquest may have changed some, and its own
    places and creatures aren't in it. What a monster really does to you is kept as you fight it (its blows, your
    evades, its biggest hit, its spells), and once there are 15 of its blows, those count over the estimate.
  - The sums are the game's (ACE's): a blow lands by attack against defense, does its damage times the monster's
    strength and damage rating, and is cut by your armor against its kind, your protections and your resistance
    augmentations. Your damage and damage resistance ratings can't be read, so they're left out: with ratings, you
    take less than shown.
- **Gear Builder:** reads your character and worn items, shows what to build toward (requirements,
  tinkering, set pieces, wards), checks whether you can use a selected item and what would fix it, and makes
  a loot profile for it.
  - **Legendary cantrips:** every Legendary cantrip you wear and what it's on, and the ones you still want. **Show**
    picks: still looking for (wanted, not worn), wanted, worn, or every one. Pick one and press **Want It** or
    **Don't Want It**; **Back to My Build's** resets the list to your build's (what you fight with and its
    attributes, your trained defenses, your specialized skills, the seven wards). Wanted ones are looked for by the
    loot profile you make (Make Profile and Use It). Any Legendary cantrip you wear that Big Brother doesn't list
    yet is added to the list by itself.
- **Quick loot file for a suit** (Gear Builder): choose what you're building, then **Make It and Use It**. The file picks up
  only that.
  - **A base suit** comes first: armor, clothing and jewelry with at least so many (2) of the Legendaries your build wants,
    until every one is covered. **Count only those I don't wear yet** narrows it to what's missing.
  - **A set suit** next: pieces of the set with so many (2) Legendaries of any kind, and workmanship no higher than you say
    (lower tinkers better). It suggests a set by how you fight: Adept's for mages, Dexterous for archers, Hearty for melee
    (Dedication from level 225). Choose any other, and a second one to go with it. Dedication comes from gems put on pieces
    with no set, so for it those are picked up too.
  - **Weapons for my build too**: your own kind of weapon, with a Legendary that's wanted or good on a weapon; for casters,
    of so much damage bonus.
  - **Also**: rares, Pyreal peas, essences, legendary keys, as you tick them.
  Never Loot goes on top with no exceptions. **Want It** and **Don't Want It** change which Legendaries count. Each suit is a
  file of its own name: pick between them on the Loot tab.
- **Item Scan** (by Open Gear Builder): **Scan My Gear** lists everything you wear and carry, worn first: every
  cantrip by tier, the stats that matter (ratings, armor level, a caster's bonuses, set, Arcane Lore and wield
  needs), your loot profile's verdict and whether you can use it. Click a piece for all its numbers; **Save
  Report** writes the list to a file. **Scan** reads a trade bot's offer, an open chest or a vendor, examines each item in full, and shows
  what matches your loot profile and the Gear Builder. For each item, its **Legendary cantrips**, each marked
  "new to you" or "you wear one: (where)", and "[not on your list]" for one you haven't asked for; a wand's
  **OD**; and **what you wear in that slot now**, with its Legendaries, so you can see a swap (an item with two
  Legendaries, or one for a slot you've been waiting to change). Items with a Legendary you don't wear, or two
  or more, are sorted to the top. Everything scanned is also kept for **Outfit Suggestions**: your own gear under
  your name, a trade under the name of whoever offered it (a mule).
- **Loot Sifter** (Progression > Gear Builder, or the Gear Builder's own button): every piece Big Brother has
  read, in one list: what you wear, your packs, each mule's (log in on it and press **Scan My Gear** once) and a
  trade's (Item Scan). All of it is shown, not only what your loot profile keeps.
  - **Scan My Gear** reads everything this character wears and carries. With **Scan gear as it's picked up**
    on (Settings > Extra Settings), each piece you loot is read as it lands in your packs, and one you sell,
    give away or drop leaves the list, so the list is ready in the morning without a scan.
  - **Find:** any words, all of which must be there: a cantrip ("legendary void", "storm ward"), a spell, a
    stat ("d2", "soldier"), a slot ("ring"), a place ("Mule Mo"). **Only what my loot profile keeps** narrows
    it to those (pieces read before 2.17 need a Scan My Gear for that). **Where** (everywhere, worn, a mule),
    **Kind** (armor, clothing, jewelry, weapons) and **Sort**: most wanted cantrips, most cantrips, most
    Legendaries, slot, name, where, tinkers left, tinkers done, armor level, ratings, lowest needs, value, loot
    profile keeps first, can use first. **Reverse** turns the order round. **Clear** shows everything again.
  - Columns: the piece, where it is, its slot, every cantrip by tier, its stats, the loot profile's word, whether
    you can use it (always judged buffed: by the highest each skill, attribute and vital has been seen, though you
    may not be buffed right now; a base requirement goes by base, as in the game), its tinkers and its value. Click one for all of it: other spells, requirements against your
    skills, and more. **Select in Game** for one on this character; **Save Report** writes what's shown to a
    file; **Forget This Place** drops a mule or trade picked in Where.
  - **Suggest Outfit** builds the outfit (below) from this same list.
- **Changing your build** (a respec at the skill heads: Marketplace, first floor, back wall): Big Brother sees it by your
  skills within about a minute and changes over: the Hunt tab, the Gear Builder's set and cantrips, and the weapon
  hunting uses when you're wielding one. It says what's left for you to do. Go back, and your old gear list is back too.
- **Building a suit:** the Gear Builder's list has armor with a Legendary attribute and Crit Damage 2 or Crit Damage
  Resist 2: the pieces to start from. Suggest My Outfit counts the armor set chosen in the Gear Builder: its first 5
  pieces (every piece for Dedication).
- **Outfit Suggestions** (the Gear Builder's Suggest My Outfit, or the Loot Sifter's Suggest Outfit): puts together every piece Big Brother has read (worn, your packs,
  your mules') into the outfit worth most, with the next best choices for each slot, and lists the pieces worth
  tinkering.
  - **Suggest My Outfit** (Gear Builder) or **Read My Gear and Suggest** reads what this character wears and
    carries right then (what you looted overnight included) and suggests. Log in on each mule and press it
    there too: it's kept for every character on the server, so your mules' pieces show on your main. Or open a
    trade with a mule, have it offer its gear, and press Item Scan's Scan.
  - **Suggest:** slot by slot, the piece worth most. The cantrips your build wants (the Gear Builder's list)
    count first, by tier (a Legendary over an Epic over a Major over a Minor; a cantrip you'd already have at
    that tier does nothing). Then ratings (D, DR, C, CR, CD, CDR), armor level, a caster's damage and defense
    bonuses, other cantrips, how far it tinkers, and lower Arcane Lore and wield needs. Every slot is filled,
    even with no wanted cantrip. **Stats** shows each piece's numbers; **Other choices**, the next best two for
    that slot. Pieces you don't wear now are green. Weapons are only your kind (a caster for a mage), and nothing
    you can't wield or activate is suggested. Underneath: the wanted cantrips not at Legendary yet.
  - **Tinkering candidates:** every piece with 2 or more wanted Legendary cantrips. **Tinker aim** (14 to start; Conquest
    allows 20) sets what counts: "Tinker it: good to N" when tinkering stays above the Tinkering Guide's stop
    chance at your skill for at least that many tinkers, counting the ones it has. Jewelry and clothing aren't
    tinkered.
  - **Read From** lists every character and place read, with when; **Forget It** drops one.
- **Tinker Next Step** (Plan a Piece) puts the planned bags on a piece in your pack: by itself at 100% (or what you set), and at
  any risk only when you press again.
- **Tinkering:** opens the **Tinkering Guide** (also `/bb tinker`). On Conquest everyone starts with every
  tinkering skill trained, so this is for anyone who has never tinkered. A failed tinker destroys the item,
  so Big Brother never risks one without your press.

### Tinkering Guide

- **Salvage:** every kind of salvage, what it does, which skill applies it, what it goes on and whether it's an
  imbue. Filter by Armor, Weapons, Casters, Jewelry or Imbues.
- **Trinkets:** what the six trinket materials add at minor, moderate and major (Diamond damage, Gromnie Hide damage
  reduction, Ruby health, Amber stamina, Sapphire mana, Pyreal experience), the steps with an Item Tinkering
  Armature, who sells the armatures, the limits and your chance. A guide only: you apply it yourself. The rules are
  the AC Community Wiki's; Conquest's wiki tells of no change to them.
- **Plan a Piece:** pick something you wear and press **Plan It**. Not worn? Select it in the game (in your
  pack, in a trade window, on the ground) and press **Plan Selected Item**, or press **Read My Packs** to list
  every weapon, wand and armor in your packs (they show in Your Gear too). Each step shows the salvage, what it does and
  your chance, worked out from your skill, the item's workmanship, the bag's workmanship and how many tinkers
  are already on it (Conquest allows 20; past the 10th the chance is an estimate, marked *est.*).
  - Conquest's way: **tinker first, foolproof imbues last.** Every imbue comes as a foolproof bag, which always
    works, and each imbue counts as a tinker, so done first it would make every tinker after it harder.
  - Armor: Steel, then the imbue for your lowest defense (Peridot melee, Zircon magic, Yellow Topaz missile).
  - Weapons and war wands: 16 tinkers (Granite once and Iron for melee, Mahogany for missile, Green Garnet for
    wands), then 4 foolproof imbues: Yellow Garnet (Biting Strike), Turquoise (Crushing Blow), White Quartz
    (Cleave or Arrow Split) and a main one, Fire Opal's Crippling Blow (or the rend for its damage type; Black Opal
    on a wand with no element). Never Sunstone on a wand: Armor Rending does nothing for spells.
  - Void wands: 17 Green Garnet, then 3 foolproof imbues: Yellow Garnet, Turquoise and Onyx (Void Rending, a void
    wand's main imbue).
  - A piece already imbued gets tinkers only: Big Brother can't tell which of Conquest's imbues it has.
  - **FP** means a foolproof bag: the imbue always works. The chance without one is shown beside it.
  - **Bag workmanship** and **Stop below** (default 50%) set where the plan says to stop.
- **Shopping List:** the bags the worthwhile steps need, against the salvage bags you carry. **Keep This
  Salvage When Looting** adds a rule to your loot file that salvages items of those materials at the
  workmanship you pick and keeps the bags (**Stop** removes it). The same rule is under Loot > Salvage as
  **Salvage for my tinkering plan**.
- **Salvage page: collect one salvage.** Click a salvage (Onyx, say), pick its workmanship, and press **Collect
  This Salvage When Looting**: items of that material are salvaged as they're looted and bags of it are kept.
  **Into** picks the loot file in use, or a new loot file named in the box below (a copy of the one in use,
  with this salvage added; or a new file of just this salvage when none is in use). **Stop Collecting It**
  takes it out again. What's collected adds to the Shopping List's salvage rather than replacing it.
- **Full bags:** a tinker takes a full bag, so collecting salvage (either button) also turns on Tank's
  **Combine salvage bags** (Loot tab, Your pack), and gives your loot file combine ranges where it has none for
  that material: workmanship 1-6, 7, 8, 9 and 10, so a W10 bag is never poured into a W6 one. Tank needs an
  **Ust** in your pack to salvage and to combine; Big Brother says so when there isn't one.
- **Your Gear:** every worn piece with its workmanship, tinkers, imbue, a wand's OD and a verdict (Good to
  tinker, Careful, Finished, Hunt a better one).
- **OD (over damage), wands only:** the wand's damage bonus vs monsters plus its Spirit Thirst (Minor 1, Major 3,
  Epic 5, Legendary 7), over the best natural roll of +18%, one OD a percent. OD7 (+18% and Legendary Spirit
  Thirst) is the most. A wand is worth tinkering from OD5 (say +18% with Epic, or +16% with Legendary). Only an
  untinkered wand has an OD. **Loot > Weapons > Wand of OD at least** keeps wands that drop at that OD or better.
- **How It Works:** the rules in plain words, and what to look for when hunting a piece to tinker (high
  workmanship, no tinkers yet, not imbued).

**Good to know**
- Your augmentation count is read from your character for 51 of them. For the rest, use **I Have One More**
  and **One Less**.
- Point the Arrow always says what it did: where it points, or why it couldn't.

---

## Conquest

Conquest's own content, kept up to date by hand as the server changes. The tab has pages of its own, each a
tab inside it: **Society**, **Enlightenment**, **Dailies**, **ConQUESTS**, and **Bank and Characters**.

- **Characters' Packs** (Bank and Characters; or `/bb packs mana forge key`): what each of your characters on this server
  wears and carries, looked through from any of them. Log in on a character once: it's read by itself about half a minute
  after, and again when its packs change. Search by words (MMD works), by character or by kind; **Add up each item** counts
  an item over all of a character's packs; click one to see who else has it and where. Cantrips show for gear the Loot
  Sifter has read. What's shown is as of when you were last on that character. It's kept on this PC only, never said in
  chat and left out of Collect Logs. **Keep each character's packs** turns it off.

- **Dailies and timers:** tracks Conquest's timed quests and stipends from /myquests (kill tasks, Edric Thane,
  Ice Giants, Bellas gems, treasure maps, the Anti Parazi and Monroe stipends and more), shows what's ready
  next, and pops up when one becomes ready. **Show** picks Everything, Society quests only, or everything but
  them. **Go to NPC** takes you to the daily's giver; **Go Hunt** takes you to its kill spot and starts hunting
  there. **Mark Done** starts a daily's countdown yourself, and has the game asked for its own timer, which is used once
  it has a new one; pressed again, it takes the mark off.
- **Lazy Mode:** for a kill task, it talks to the NPC, puts the task's monsters first, hunts at the kill spot
  until the game's own count says done, hands it in, and tells you. It ignores chat, and goes back to hunting
  if the NPC says the task isn't finished. A daily with a quest script of its own is run by the script instead:
  **Aimaru Fort: Darshmaul** (Vovran of the Web in Shoushi, Darshmaul killed at Aimaru Fort, his finger handed in).
- **The John Loop** (Lazy Mode on it): John in Arwic rewards 30 different Legendary quests. Big Brother runs
  every Legendary quest it has a script for, one after another, skipping any still on its own timer: **Ninja
  Academy**, **Foundry of Izexi** and **Janthef's Release** so far. Your count towards 30 is the server's own
  (from Pyreal's quest list), told as it goes; at 30 it goes back to John for the reward. A quest that stops
  part-way (a death, a door that won't open) stops the loop where you are: its step is in Quests, and Do It
  there carries on from it. Lazy Mode again stops the loop.
- **Facility Hub Portal Gem**: with one in your pack (some quest givers hand it out), every trip, loop and quest that
  needs the Hub uses it first. Without it, or when it doesn't work, it's the Town Network's portal.
- **The Facility Hub** (Quests: pick Facility Hub Quests, then Do It): the Hub's wardens each set a task once
  per character. Big Brother does every one it has a script for that you haven't done (the warden's own flag)
  and are the warden's level for: talks to the warden, goes, gets the piece he wants to see (and has it mended or
  traded where the task says), and shows it to him. Scripted: Mosswart Camp (Ice Tachi), Hunter's Leap (Lilitha's
  Bow), Dangerous Cave (Tibri's Fire Spear), Fledgemaster's Camp (Ruschk Hunter Leggings), Catacombs of the
  Forgotten (Mi Krau-Li's Jitte), Mountain Sewer (Ancient Arbalest), Suntik (Acid Axe), Banderling Camp (Quarter
  Staff of Fire), Skeleton Fort (Axe Head Helm), Castle of Baron Nuvillus (Crown of Bone) and Bellig Tower Base
  (Hammer of Lightning). The rest (Colier, Glenden Wood, Eastham, Dryreach and the others with keys, rescues or
  several dungeons) are by hand for now. Each is also under Quests as its own script. Do It again stops it.
- **Do All Ready** (beside Lazy Mode): every ready daily Lazy Mode can do by itself, one after another: those
  with a script, and kill tasks with their giver saved (Save Selected NPC) and a kill spot saved (Save Kill Spot
  Here). One Lazy Mode stops on (the giver refuses, hunting stops) is left and the next one done. Press it again
  to stop. This is how the **coin kill tasks** run: Viridian Rise (3, every 4 hours, 10 coins each), the Fort of
  Despair camp (5 a day), Hoshino, Frozen Valley, Rynthid Plains, Neftet and Tou-Tou. The wiki names no givers
  or places for most of them, so set each up once: type its name under New daily and press Add (one daily per
  giver), then by the giver Save Selected NPC, and where its monsters are Save Kill Spot Here. ConQUESTS lists
  them with what they pay.
- **Custom loops** (Conquest tab, below Dailies): quests and dailies you pick, run one after another, every so
  many hours. To make one: press **New Loop**, type its name, click a quest in the **Quests and dailies to add** list
  (narrow it with **Find** or the choice beside it: what Big Brother does by itself, kill tasks, dailies, tusks and
  pincers, everything), press **Add to Loop**, and **Save** when it holds all you want. One marked "you do it yourself"
  has no steps, so a loop passes it over. **Quest On/Off** turns the quest you clicked off without taking it out: it keeps its place, isn't done, and the loop
  doesn't wait for it (Turn In What I Have still hands in what you hold). **Move Up**, **Move Down** and **Take Out** change the quest you clicked in the
  selected loop. **Kill tasks: four places** (Tou-Tou, Frozen Valley, Hoshino, Neftet) comes made, off until you turn
  it on. (Names can still be typed, and **Add Selected Daily** adds the one selected in Dailies.) One that can't be done (on its timer, refused) is left and the
  next done. Turned on (**On/Off**), a loop runs when it's due, going at once even mid-hunt, and brings you back
  after, hunting again; **Run Now** runs the selected one at once (press it again to stop). Big Brother starts
  you with **Coin run: tusks and pincers**: every Tusker tusk quest (14) and Olthoi pincer quest (10: with the Worker, Warrior
  and Mutilator pincers, added to a Coin run you already had once), about 70 coins a day on Conquest or more. It's off until you turn it on. With **Collect every tusk and pincer first, then hand
  them all in at the Marketplace** on (it is, unless you turn it off for a loop), Big Brother collects them back to
  back, then makes one trip (/mp) to the Marketplace's back room, off the main floor to the SW: the tusks to its
  **Brighteyes, the Tailor**, the pincers to **Black Market Behdo**. One the Marketplace won't take stays in your
  pack (Turn In What I Have hands it in later). Big Brother remembers where the two stand once it has seen them;
  until then (the back room is out of sight from where /mp lands you) it tells you to walk into the back room once. Each tusk and pincer is a quest script of its own ("Tusk: Female Tusker Tusk", "Pincer:
  Harvester Pincer"...): it goes into the monster's dungeon, kills it for its tusk or pincer, and hands it in.
  It goes round the spots where the ones carrying it stand; a spot it finds no way to is left out of the rounds,
  and when there's no way to any of them the step is given up and the loop goes on.
  **Run when every quest in it is ready** (a switch for the selected loop): instead of every so many hours, the
  loop runs once every quest in it is off its timer, all in one trip (the tusk timers come ready minutes apart).
  Big Brother checks once a minute; the list's Next column shows how many are ready and when all will be. A tusk or
  pincer is matched to its own pickup timer ("Tusk picked up from a Female Tusker"); one the game shows no timer
  for is ready the loop's hours after Big Brother last did it. When the game says a quest is on its timer ("You
  may complete this quest again in 19h 40m.", picking it up or handing it in too soon), Big Brother keeps that as
  its timer: the step ends at once, and a loop doesn't go to that quest until then (the list says "on its timer:
  ready in 19h 40m") but goes on to the next. Each pickup also asks the game for your quest timers again. Before leaving a hunt it finishes the fight
  first (nothing fighting or within 15 m, health 80% or more, not hit for 8 seconds); if that hasn't happened in 2
  minutes, it gets out by /mp. After, it goes back to where you were hunting (your anchor, when Stay anchored is
  on) and hunts again.
  **Tusks and pincers** are hunted by the dungeon's exit (its Surface portal), where they drop: the spot comes from
  Big Brother's own portal data, and RynthAI's navigation gets you there. A dungeon whose exit Big Brother hasn't
  seen yet starts at the script's spot, and moves to the exit as soon as it's learned.
  **Where a loop stopped:** the list's Next column says "stopped at 9 of 21", and with the loop selected the line
  under the buttons says which quest, which step of its script, why it stopped and when. **Resume** carries on from
  there. While a loop runs the same button is **Pause**: the loop stops where it is and shows Paused, and its
  schedule (or "when ready") doesn't start it again until you press Resume or Run Now. Go anywhere and do anything
  meanwhile, logging out too. **Resume** goes back to where you were and on from the same step, with the kill tasks
  done and the items collected still counted; a quest you did yourself meanwhile is passed over when its timer has
  begun. To start one over instead, pick it under **Start at** and press Run Now. After a round, the same line lists the quests that weren't done, and why.
  A loop remembers where it is. If it stops partway (you press Stop, you die, you log out, the server restarts),
  the next run carries on at the step of the quest it stopped in, not the first. **Start at** (below the quests) shows where
  it left off and lets you pick any quest in the loop to begin from instead. Once a whole round is done, the next
  starts at the first again.
  Carrying a tusk or pincer already (collected, then off to something else)? **Turn In What I Have** takes each
  one of the selected loop you carry to the Marketplace (or its quest's NPC) and hands it in, nothing hunted,
  then back where you were. Or Start at that quest and Run Now: its collecting is done at once, and it goes on to the hand-in and the
  rest of the loop.
  A tusk or pincer drops only from the few monsters placed for it, at the far end of the dungeon by its Surface
  portal (in a few dungeons, at several spots far apart): a collect step goes straight there (fighting whatever
  comes at you on the way), hunts only those about their spots, going round the spots in turn, loots their bodies
  in one go, and waits for them to spawn again until the item drops.
- **Giving reward items to the Town Crier.** Tick "Then give the items they reward me with to the Town Crier" on a loop,
  and once everything is handed in, the jewelry, treated kits and other items the NPCs gave you go to him. The same
  switch is on the Quests tab for everything (every quest, daily, callout and loop), with one for just the selected
  quest, and under Dailies for just the selected daily. It is off until you switch it on, because what's given is gone.
  - It goes to a Town Crier in sight or within 250 m, otherwise by /mp to the Conquest Town Crier. If Big Brother has
    never seen him, walk up to him once.
  - Never given: trade notes, coins, keys, tokens and the like, anything a quest asks for, anything marked, anything
    you had before it began, and anything a player gave you. Add your own under **Never give away** (part of a name,
    commas between).
  - A loop or quest that's stopped gives nothing away.
  - **Quest by quest, in a loop.** Under Custom Loops, select a loop and its quests are listed below it. Pick one, then
    choose **Its reward items** (As the loop, Keep them all, Give to the Town Crier) and what to **Never give away** from
    that quest. These are the quest's own settings: the Quests tab shows the same ones. The box for every quest at once
    is on the Quests tab.
  - **Edit Selected Quest** opens that quest in the Knowledge Base at its steps, to change where it goes or what it does.
- **Where the monsters stand** (Quests tab): the same for every quest script, not just tusks and pincers. A
  quest's item often drops only from a few monsters placed for it, and a boss stands in one place, so each collect
  and kill step goes straight to where the game's data places them (46 monsters so far) and hunts round there,
  instead of searching the whole dungeon. The box lists every hunting step and how many spots are known. For one
  with none (or to add more), stand where they spawn and press **Add a Spot Here**; **Clear My Spots** removes yours.
  Lazy Mode's kill tasks use the same: with nothing in sight, Big Brother goes to the nearest of the task's monsters
  about the kill spot, and back to the spot when none are about.
  Inside a dungeon, every kill step (and a collect step with no spot) uses Pyreal's own dungeon patrol (Auto-Combat with Hunting an
  area), as soon as you're through the portal: it roams the dungeon to find them. Once a fight is over, Big Brother loots every corpse of the step's monster in the area in one go (the
  patrol paused while it does), then patrols on
  until the step is done, and puts Pyreal's settings back as they were. Outside dungeons, Tank hunts as before.
  If Pyreal won't start its patrol, or it goes off partway, Big Brother says why in chat and Tank hunts instead.
  With Tank as the engine only one of them fights: the patrol looks for monsters, and the moment one is near (15 m, in
  sight) it is switched off and Tank fights; with nothing left to fight, the patrol goes on.
  Each tusk and pincer is in a dungeon of its own (Male Tusker in Tusker Lodge, Crimsonback in Tusker Cave...): a
  step goes in by that dungeon's entrance (by the Facility Hub's portal of the dungeon's own name, which drops
  you right outside it), and never hunts in another one. If it ends up in the wrong place, it
  stops and says where it is and where it should be.
- **Pits:** a drop is walked up to and hopped off gently, and a way without a fall is taken when there is one. After a jump down inside a dungeon, the way goes on from wherever you landed (the bridge in Tusker Abode's pit). At the
  bottom of a pit, Big Brother jumps back up to the ledge or bridge the way goes on from, when your Jump skill reaches it.
- **Out of the acid:** burned while standing still in acid, magma or poisoned air (buffing, waiting, casting), Big Brother walks
  you back out the way you came, and what was going on goes on there. It doesn't go round pools on the way somewhere, and a
  hand-to-hand fight is finished first while your health is above 60%. Settings > Extra Settings turns it off. With RynthAI
  fighting, Pyreal's own Escape Acid and Lava does it.
- Every fight Big Brother runs (quest steps, dailies, Lazy Mode bosses, loops, callouts, group bosses) is kept going the
  same way: hunting switched off or left paused partway is turned back on in about 3 seconds. It stays off when you press
  Stop Hunting, Stop Monitor or Cancel All, when Tank stops for a reason of its own (a full pack, no components), or when
  you're no longer where the fight is.
- **Where to go.** Every hunting step, in every quest, daily and loop, looks its place up the same way: spots you saved,
  then where Big Brother has seen the monster in the game, then the game's own data. If a place can't be got to, up to
  two others its monsters are known at are tried.
- **Getting there.** When Pyreal has no way planned inside a dungeon, Big Brother works one out over the dungeon's rooms:
  doors are opened (with their own key when locked), ledges and pits taken as far as Settings' "Trips may jump down
  ledges that cost up to this much health" allows, and another way round tried when one is shut. What stopped it is said.
- **Big Brother can do it** (the Quests tab's Show list): the quests with steps to run. Most were worked out from the
  wiki's walkthroughs and the game's data and say "not tried yet" until they have finished once for you; until then
  nothing runs them by itself. A few cover only part of their write-up, and say so: read it as well. Conquest may have changed some: set a wrong step right in the Quest Knowledge Base.
- **Quest Knowledge Base** (**Open Quest Knowledge Base** at the top of the Quests tab, and the **Knowledge Base** button
  in Dailies, Quests, Callouts and ConQUESTS): everything Big
  Brother knows, in one list you can search: dailies, the Conquest guide, retail quests, people, items, monsters and portals.
  Type a part of a name in **Find**, or choose **Mine** to see only what you've changed. Click one to open it.
  - **What you change is yours alone.** It stays on this PC, for all your characters on that world. It's never sent,
    never said in chat, and Collect Logs leaves it out. It's always used before anything else.
  - **Undo** takes back your last changes, one at a time (20 at most). **Back to Big Brother's** takes everything of
    yours off the one that's open, except your notes.
  - **Do It** runs it: its steps, or Lazy Mode for a daily. **New Quest** adds one of your own, named as in Find.
  - **Steps**: pick what the step does, name who or what (**Use Selected** takes it from the game), choose its place and
    press **Add Step**. Click a step to change, move or remove it. The first change makes the whole list yours.
  - **Facts**: level, ENL, how often, what it pays, and what it's about. An empty box goes back to Big Brother's own.
    The game's own timer, when it gives one, still comes before the hours here.
  - **My notes**: anything you like. Find looks in them too.
  - **Kill tasks**: every one you've had, how far along it is and who takes it in.

  - **Write-up**: the quest's own.
  - **Export for Everyone** writes what you changed of it (never your notes) to quest-fixes.txt in Big Brother's data
    folder. Nothing is sent by itself: pass it to CyberChrist and it can be put right for everyone, with no new version.

  **Everything that runs a quest goes by its page here**: Do It, Guide Me, Lazy Mode, loops, callouts and trips. Where
  nobody wrote a quest's steps, Big Brother works them out from its write-up and they're shown here too. Change a
  place or a step and that's what they all do from then on.

  **Who and where** has four rows first (a person, an item, a monster or a portal has one: where it is), then a row
  for everything else its steps go to: each portal, person, door, item and monster. Select one, stand at the spot and
  press **Selected Row: Where I Stand** (by a portal or a door, its own place is taken):
  - **Quest giver** and **Hand in to**: click the NPC in the game and press **Selected NPC Gives It** or
    **Selected NPC Takes It In** (or type their name in the box, standing by them).
  - **Hunt**: stand where its monsters are and press **Hunt Here** (the monster's name in the box, or the
    quest's own).
  - **Collect**: where its item is picked up when someone else has killed the boss and everyone runs in (Darsh,
    FO down): stand there and press **Collect Here**, with the item's name in the box when the quest names more
    than one.
  Select a row to set its place to **Where I Stand** or the **Next Map Click** (a plain click on the game's map),
  **Go There**, or **Clear Selected Row**. Each place says where it came from: **yours** comes first and is never
  written over, then what Big Brother **saw in game**, then **Big Brother's data** (the quest scripts, places.txt,
  the dailies' list). An NPC set by name goes for every quest script, daily and callout that names them.
  Big Brother learns by itself, as it learns quest timers from the game: an NPC that talks to you is kept where
  they stand, an item you collect where you picked it up (off a corpse too), and a kill task's giver as they give
  it. **Kill tasks**: the game's "You have killed 44507 Hell Bovines! You must kill 50000 to complete your task."
  is counted; at 50000 Big Brother finishes the fight, goes to the one who gave it (Dec Kane, by the Cow
  lifestone), hands it in, and goes back to where you were, hunting again if you were. Turn **Hand in a kill task
  by itself** off to only be told. **Selected NPC Takes This Task** sets who takes one in, **Hand In Now** goes at
  once.
  A callout with no steps of its own and an item to collect is done from these: to the giver if there is one,
  where the item is collected (lying there, or off the corpse), then handed in. A quest script's first talk step
  goes to the Quest giver you set, its last give step to Hand in to, its loot and pickup steps to Collect, its
  kill and collect steps to Hunt. Lazy Mode hands a daily in to Hand in to when it's set. A loot step now goes to
  its place before looking for the corpse (it waits up to 30 seconds there for one), and the new step
  `grab <Item> [from <Monster>] [@ place]` takes an item lying there or off a corpse.
  When a callout fails with monsters at you, Big Brother leaves by /ls. Done or not, and if you die on it too, it takes
  you back to where you were and hunts there if you were hunting.
  If you die on it and come back to life near your anchor, or near where you were hunting with monsters about, you hunt
  on from there at once. And if you were hunting when it was answered, Big Brother keeps checking that you're hunting
  again after, until you stop it yourself.
  `clear <Monster> [@ place]` fights them until none is left about (a boss fight a crowd is in).
  `tasks A; B; C = <timer> @ place | place` hunts several kill tasks at once, going round the places, until the game says each
  is done; one on its timer is left out.
  `task <Monster>[/<other>...] @ place` hunts a kill task you've been given until the game says it's done (by the
  game's own "You have killed..." count, every monster there fought), and `timer <name>` names the game's timer for
  a quest so a loop knows when it's ready. A `portal` step
  can use a portal Big Brother hasn't taken yet, from where the game's own data puts it.
- **Dying on a quest**: a quest, a daily, or a quest in a loop is gone back to. Big Brother heals, casts the buffs you
  lost, travels to the step it was on and carries on. **Go back to a quest after dying on it, at most** (Quests tab,
  Settings) is the only thing that stops that: 0, as it comes, is no limit; any other number is how many times a run.
  It needs **When you die** set to keep hunting. A callout goes back to hunting instead, except one that takes an item off
  a body someone else made (Darsh, the Forgotten One): with the item in your pack it goes on to hand it in, and without it,
  it goes in again for up to 15 minutes from the call. On that run nothing stops to fight or heal; under 25% health it gets
  out by /ls, heals and goes back in, up to 3 times.
- **Callouts** (Conquest tab, below Dailies): when someone calls a daily on a channel you listen to ("Darsh",
  "FO down", "Books", "Ice Giants"), Big Brother goes at once, even mid-hunt: it does the daily, takes you back
  to where you were, and hunts again if you were hunting. Once its daily is done, it isn't answered again until
  that daily's timer is up: Big Brother knows it's done when it finishes it, when the one who finishes its steps
  gives you the reward (also when you did it by hand: Captain Tulmada for Books, Vovran for Darsh), and when the
  game says it's on its timer. Tick **Answer callouts in chat** to turn it on; set
  **Channels to listen to** (General, Conquest's global chat, Allegiance and Fellowship to start). Each callout has a name, its words
  (whole words, comma between; any one of them calls it; a one-word name in a question, in thanks or as somebody's name is taken for talk, "Darsh down" for a call) and a daily: select the daily in Dailies above, then
  Save. Darsh goes by the **Lifestone Recall spell** (to where you linked, right outside Aimaru Fort; not
  /ls, which takes you to the lifestone you're attuned to): `recall spell`, his finger from his body, then to
  Vovran. Books goes to Eastham and through the Patriarch's Valley portal by the Meeting Hall, jumps down off the
  cliff into the valley and fights the ritual's three bosses (Kazyk Ri, Minik Ra and Nivinizk T'thuunixis) until
  none is left (`clear T'thuunixis @ 59.2N 10.3W`), then talks to the Captain Tulmada in the valley for the reward (the one at the top only takes the books). It answers
  to "dropping books" and "books npc up", not to any talk of books. In steps, `recall` is /ls and `recall spell` the spell. **Curator** answers "cur down" and "cur going down" (not "cur hot", which warns that
  his guards are up): the Subway's Rynthid Plains portal, the Catacombs of Torment (open only while the four crystals are down),
  the Inner Sanctum, his mask's shard, then Morgethais. If he's still alive you wait by the drop, up to 7 minutes. The weapon
  and key across the lava are left to you. With no steps of its own the daily is done as Lazy Mode does it (others need
  their giver and kill spot saved). For a boss someone else killed, give the callout its own steps, quest
  script steps with ; between, e.g. `go 82.4N 41.4W; loot Head from Forgotten One; give Head > Helsing`;
  **Add Where I Stand** adds a `go` to where you are (inside a dungeon too). **Run It Now** tries one at once.
  **Ready?** in the list says whether it would be answered now, or when it was done and when it's ready again.
  **Not Done** takes the mark off one that wasn't really done.
  **False alarm**: called, but nobody starts it? Big Brother fights what's there and waits 3 minutes (yours to set), then
  goes back to where you were and hunts again if you were hunting. Called again after 30 seconds, it goes again.
  **Answer during a loop or quest too** (off to start): a custom loop, a quest run by itself or a Lazy Mode task is paused
  where it is, the callout done, and it goes on at the same step, also after a false alarm or a death. Cancel All during
  the callout leaves it paused; Resume carries it on. Not while handing in at the Marketplace, coming back from a death,
  or during the John Loop or Do All Ready. **Run It Now** pauses and carries on the same way, ticked or not.
  It doesn't answer a daily still on its timer, while you're dead or busy (a restock, a trip, another daily),
  or within 10 minutes of the last time; what it heard and did is listed under the callouts. Each daily's
  Fight everything on the way choice is used.
  **Uber Bellas** is a group's boss, so it's answered only when someone is calling a group ("LFM", "xp me", "need 2",
  "1 spot open"), not when it's only talked about. Big Brother first tells the caller "xp" and waits up to 90 seconds
  for the invite, while you hunt on; no invite, and nothing changes. In another fellowship already, it goes only with
  **Leave my fellowship for a group boss** ticked. Then: to Ambassador Fehyin in Hebian-To, through the portal that opens by him
  (whoever leads hands in the Insatiable Eater Jaw; it waits up to 20 minutes), and in the arena it hunts, Sir Bellas
  first. His green warnings pop up at the top: what they ask of you is yours to do. After a
  death it heals, casts any buffs you lost (none with the Enduring Enchantment augmentation) and goes back in while the portal is open, as many times as **Group boss: go back in after
  dying** says (10 to start with, 0 to 50), then gets the reward from Fehyin. Level 180 and ENL 2. Already in the group?
  Select it and press **Run It Now**. In steps: `enter Fehyin @ 38.9S 82.6E; boss Bellas; reward Fehyin @ 38.9S 82.6E`.
  **Add to Callouts** (in Dailies, and on the Quests tab under the quest) makes the selected daily or quest a
  callout, with starting words from its name; change them under Callouts and press Save. A quest callout is done
  by its quest script, or, for a kill task with no script, by Lazy Mode.
- **Crater Village (Edric Thane, Rorf):** whatever the task asks for, Black Dragons, Bronze Dragons or Dragon's Eggs, is
  fought first. In Lazy Mode, others further than 12 m are left alone while one of the task's is within 60 m, unless
  you're under 70% health. Taken by hand, the task's monsters are fought first in your own hunting until it's done.
  This needs Tank hunting: RynthAI picks its own targets.
- **Joining others at the kill spot:** for a daily with **At the kill spot, ask the players there to let me into
  their fellowship** ticked (on by itself for Edric Thane's task and the Crater Village dragons), Lazy Mode tells
  the nearest players at the kill spot "xp", one at a time (at most four, none asked twice in half an hour),
  until one takes you in, then hunts. Kill tasks count a fellowship's kills, so it goes quicker. No one about, or
  no one answers: it hunts alone.
- **Hell Bovines kill task:** its timer is shown by name. Its task giver at the Secret Cow Level is Conquest's
  own: walk to them once, click them, press Save Selected NPC, and Save Spot Here where you hunt; then Lazy Mode
  runs it like any kill task.
- **Where the dailies are:** Big Brother knows where more dailies' people stand: Sir Bellas (through the
  Marketplace's Augmentation Realm Main Level portal, to the end of the dungeon), Nalicana, Jawaq ibn Janath and
  Morgethais (the Curator of Torment, its inner sanctum, shard and tentacle weapons). For any other with no
  place saved, it looks the person up in the world's data. The Conquest-only people it can't know yet: walk to
  them once, click them, and press Save Selected NPC. Found a quest's place somewhere other than where Big
  Brother thought (an entrance in the Marketplace's lower level, say)? Stand there and press **Save Where I
  Stand**: Go to NPC comes there from then on.
- **Sir Bellas in Lazy Mode** is a fight, not a talk: it goes to him, fights him first, keeps the blank gem
  whatever the loot file says (Loot > Always loot > Blank augmentation gems), and stops once the gem is in your
  pack.
- **ConQUESTS guide:** Conquest's quests, bosses, hunting areas and Marketplace notes from the Conquest wiki, Conquest's
  Discord and its players' notes, which you can edit and add to. **Do It** runs a kill task entry straight from the guide. Hunting
  areas carry their October requirements, what they pay, what to fight with and whether they're UCM
  dungeons. **Getting started** has the way up, what to hold before enlightening, void damage over time,
  overpower, and opening a boss's body.
- **Packs:** knowledge of your own, or your group's, laid over what Big Brother comes with. Big Brother reads
  `extras/pack.txt` in its data folder at login: guide entries, callouts' steps, quests' steps, where people and creatures
  stand, in the words listed at the top of `live/live.txt` and `pack.lua`; recorded runs go in `extras/routes/`, a file
  each, and a quest's step `follow <route>` plays one back exactly, jumps included. A pack is information, never code. It is
  never sent or offered for sharing, and what you set yourself wins over it. The window's title says which pack is in use.
- **Conquest's rules, kept while hunting:** in a UCM dungeon (Treasure Vault, Misery of Magic, Olthoi X,
  Shadowfang, Hatred Tunnels, Temple of Riches) Conquest allows one character on one spawn, standing still.
  Hunting where you stand there, Big Brother anchors you where you start and keeps you within 15 m (your own
  anchor distance when it's shorter); Drop Anchor still lets it go. A route or RynthAI's dungeon hunt there is
  warned about once, and your settings are left as they are. While you're PK or PK Lite, Big Brother stops
  hunting and does nothing for you until you're not: Conquest bans plugins that act for you in PvP.
- **Enlightenment:** your enlightenment count, when you last enlightened (and the first time Big Brother saw),
  and a checklist of what enlightening asks on Conquest: level 300 (the server goes to 300), the luminance
  auras from ENL 11, Master of a society from ENL 31, no vitae penalty, 25 free slots in your main pack, and
  what /enl costs.
  Before enlightening it reads your Conquest bank (/b b), so luminance and coins kept there count.
  On Conquest the auras are needed only from ENL 11, Master of a society only from ENL 31, no vitae penalty,
  and each costs 100 Conquest Coins and 1M luminance times the level you go to (ENL 2: 200 coins, 2M).
  - Past level 275 the game shows no XP to the next level ("infinity"); that's the game, not a problem.
    Big Brother's Hunt page says so instead of a time.
  - **Your Seer:** you walk with one Seer at a time. Big Brother works out the one you've bought from; choose one
    here if you haven't yet. Choosing a different one (say, after respecing from magic to melee) switches you
    on the next aura it buys, and every rank bought from the old Seer is lost. Without that choice, it always
    answers No to switching.
  - **Buy Missing Auras:** for each rank still missing that your luminance pays for, Big Brother goes to the
    Seer, picks up the aura's token where it lies, hands it over and answers Yes to spending the luminance,
    Nalicana's first. Then it goes back where you were.
  - **Enlighten Now** (press it twice): makes room with your mules if the pack is short of 25 free slots, buys
    the auras left, then types **/enl** and answers Yes to its cost, the way Conquest does it: no trip to the
    Font. The server enlightens only one standing still, outside and in peace mode, so first Big Brother
    recalls to your lifestone if you're in a dungeon or the Marketplace, goes to peace mode and jumps, and
    does those again if the server still says busy, moving or inside. Only if /enl asks nothing (later enlightenments may still need the Font) does it travel to the Temple
    of the Font portal by the Deru Tree on the Viridian Rise (by the Ancient Statue at the Menhir Ring when
    there's no other way in; you need Access to the Viridian Rise done), use the Font, and answer Yes. If /enl
    asks but the server says no (short of Conquest Coins, say), it stops and tells you why. **This can't be undone:** you go back to level 1 without your luminance
    and auras.
  - **After enlightening:** go to your lifestone (/ls), the Marketplace, back where you were, stay at the Font,
    or log out. **Then at level** is when Big Brother puts things back (0 is off).

    **After enlightening.** Enlightening takes you to level 1: everything you wore goes into your packs and your
    skills are untrained. Big Brother notes your gear and skills from level 275 (the last note before /enl is what
    comes back; the line under the settings says when it was). At the level you choose (say 180), with **At that
    level, put things back** on, it:
    - puts your gear back on (armor and jewelry first, then the weapon, then the shield): **Put this gear on**
      chooses what you wore when you enlightened, or a set you saved (**Save What I Wear as a Set**, named);
    - goes to the **Shrine of Knowledge** in the Marketplace and, with a gem bought for 1 MMD each, trains and then
      specializes your skills: **Skills** chooses the ones you had before, your own lists (**Train** and
      **Specialize**, commas between, spelled as the game spells them), or leaves them;
    - recalls to your lifestone (/ls) and hunts (**Then /ls and hunt**).
    It all runs by itself, while you're away. **Put Things Back Now** runs it at once. Pyreal 0.5.6's own Equipment
    Sets (its Character window) are kept for its own windows, where a plugin can't reach them, so Big Brother keeps
    its own sets.
  - **Enlighten automatically** (off by default): while you're hunting at level 300 with everything in hand,
    Big Brother does all of the above by itself.
  - **Hold quest turn-ins for after I enlighten** (off by default): quest turn-ins pay far more at level 1.
    With it on, Darshmaul's Finger is kept instead of handed to Vovran, and right after you enlighten Big
    Brother hands it in at level 1. The others worth holding (Falatacot Depot, Disturbance in the Ley Lines,
    Virindi Rescue, a Blank Augmentation Gem, Rescuing Mouf P, Asheron's Raiment, Hive Olthoi Carapaces, the Ice
    Giants kill task) are listed then, to hand in by hand.
- **Society:** your society (Celestial Hand, Eldrytch Web or Radiant Blood), your rank and its number, how
  many more to the next test, the ribbons in your pack and handed in this 20-hour window, and the ribbon quests
  your rank may do, with their timers. Enlightenment takes your society away, and asks for Master only from
  your 10th; this works you back up when you want the rank.
  - **Your way to Master:** every step from no society to Master, in order: Investigating the Societies, your
    society's Initiation, then for each rank the ribbons up to its test and the test itself (then the Promotions
    Officer). Done steps are marked +, the one to do now > with NOW, and your rank against the number each step
    needs. The line above it says what to do next.
  - **Do Next Step:** does the step marked NOW: runs its quest script where there is one (Investigating the
    Societies and the Initiations go there and back by themselves), else takes you to who gives it; on a
    ribbons step it turns Society Mode on and puts your society quests in Dailies.
  - **Mark NOW Step Done:** for a quest step you finished that Big Brother didn't see (done before you had it,
    say). **Undo Marked Steps** takes the marks away. Steps counted from your rank can't be marked.
  - **Your society quests:** every ribbon quest your rank may do, the ones ready now first (in green), each
    with its kind (Kill, Collect, Deliver, Boss, Errand), the rank that may first do it, the ribbons it pays and
    its timer. "[spot]" marks a kill task with its kill spot saved. Click one: **About it** says who gives it
    and where, what it asks and what it pays.
    - **Do It:** runs the quest's script where there is one; a kill task with its kill spot saved, by Lazy
      Mode; otherwise it takes you to who gives the quest and talks to them, and the walkthrough is under Quests.
    - **Walkthrough (Quests tab):** opens it there, with Guide Me.
    - **Save Kill Spot Here:** standing where a kill task's monsters are; then Do It and Society Mode can do it
      by themselves.
  - **Do All Ready:** every ready ribbon quest Big Brother has a script for, in one go: picks them all up in
    your Stronghold, does them a place at a time, comes back and hands them all in, then hands your ribbons to the
    Commendations Officer. One that fails is said and skipped; **Do It** carries it on from where it stopped.
    **Cancel** or **Cancel All** stops the whole run, and so does a death. While Big Brother walks you, Tank is
    paused but still heals you. Scripted so far, with their places from the game's world data: the eight
    Initiate quests (the open Graveyard, the Direlands Gear Knight invasion, the Dark Isle).
  - **Add My Society Quests to Dailies:** each goes in with who gives it in your stronghold and where they stand.
    Save a kill spot on the kill tasks and Lazy Mode can do them.
  - **Hand In Ribbons:** to your stronghold's Commendations Officer, as many as your rank may hand in per
    20 hours. **See the Promotions Officer** once you've done a test. **Go to the Test or Initiation** takes you
    to the quest you need next (your society's Initiation when you aren't in one, under Society to join) and talks
    to who gives it. A recruiter who sends you to Jondor Torgren first is followed on to him (Investigating the
    Societies). The quest is shown under Quests with its walkthrough and Guide Me; the steps themselves (a maze,
    a locked door) are yours.
  - **Society Mode:** hands in ribbons, sees the Promotions Officer when a test is due, and runs the ready
    society kill tasks you've saved a kill spot for, with Lazy Mode. The tests and everything else are yours.
    **Turn Society Mode on after enlightening** starts it after the Font.
  - The rank numbers are retail's (tests due at 98, 298, 598 and 998; Master at 1001; 50, 100, 150 and 200
    ribbons per 20 hours). **Show Hand-ins** lists each hand-in with the rank before and after, to check them
    against the server.
- **Bank and characters:** your balance and the server's character commands.

---

## Settings and safety nets

- **Vitals:** when to heal, restore stamina and mana, and rest. **Below this health %, heal with level VI spells** makes Tank use a
  quicker-casting level VI heal when you're close to death, or falling fast towards that mark (0 is off).
  **With stamina at or above this %, heal with Stamina to Health first** spends spare stamina on health and saves
  your mana (70% is a good start; 0 is off).
  Stamina to Mana is cast only when it gives more mana than it costs; with your stamina nearly gone, Tank
  uses Revitalize or rests instead.
- **Hotkeys:** see [above](#lil-brother-hotkeys-and-commands).
- **Pop-up messages:** on by default.
- **Scan gear as it's picked up:** off by default. On, every piece of armor, clothing, jewelry or weapon that
  lands in your packs is read for the Loot Sifter (a moment each, between other things).
- **Stalk Me Mode:** players who tell you a word you choose get your map coordinates and the dungeon or town
  you're near. You choose who may ask (fellowship, allegiance, names you list, or anyone). Each player is
  answered at most every 30 seconds, and Big Brother tells you each time.
  With **And the way to me from the Marketplace** on, they also get the way from /mp: the portals, which way to run
  and how far (in a straight line), and the dungeon's portal. Never your recalls, mansion or a Gateway.
- **Help with Kill Quests** (a button in Stalk Me Mode, only when your pack has a help key; both of you need the same one):
  - **Calling:** type the names, or leave it empty for everyone in your fellowship, and press **Call Them and Start**. You do
    the quest as with Do It. Without a fellowship, one is made. They're let in when they reach you, and sent home when it's over.
  - **Coming:** turn on **Come and help when I'm called**. A loop or quest under way is paused, and gone on with after; if you
    were hunting, you go back to that spot. **Leave my fellowship to help** is off at first: in another fellowship, you don't go.
  - A kill counts for everyone in the fellowship within 75 m who has that task, so a helper stays close.
  - **Call Off / Stop Helping** ends it for both. `/bb call Name, Name` calls from chat.
- **bb report in:** off by default, in the same box, for the same players. They tell you `bb report in` and get one
  line: time, kills, deaths, XP, luminance and coins. `bb report in extended` adds earnings an hour, the items your
  loot profile kept (counted with Tank), what you killed most, and your dailies on cooldown and ready. `/bb report in`
  and `/bb report in extended` show you your own. The figures are the Session window's; Start Over there begins anew.
- **Pyreal's own automation:** since Pyreal 0.5.0-preview.7, Pyreal's own features (the RynthAi dashboard:
  Auto-Heal, Auto-Buff, Auto-Loot, Auto-Combat, Follow and Assist, the hunts) come first. While one is on,
  Tank's heals, buffs, looting or fights in that work are refused, and while Follow or a hunt is on, Big
  Brother's trips are too. Pyreal also turns Auto-Heal on with Auto-Buff, Auto-Loot or Auto-Combat and leaves
  it on. Before Start Hunt, Start Monitor, a trip or Do It, Big Brother finds the one in the way and says
  which, and turns it off. (Big Brother is in control: one in the way is turned off at once, and at login those
  left on from a RynthAI session are turned off while Tank is the engine.)
  While Tank runs, one turned on partway (the dashboard's Run starts Auto-Heal) is turned off and said. A
  quest script's dungeon patrol puts Pyreal's features back as they were after.
- **Quest scripts, Do All Ready and Lazy Mode** keep Tank monitoring the whole run (heals and buffs), fighting
  when they hunt, and put it back as it was after.
- **Debug mode:** off by default. On, it prints everything Big Brother and Tank do to chat. Off, chat only gets
  what came of things (done, failed, and why); the steps of trips, mule runs and corpse recovery are left out.
- **Gentle Mode** (on by default): Big Brother takes smaller steps and leaves more of Pyreal's time budget
  unused, so Pyreal doesn't cut it off on slower PCs. Startup takes a little longer with it on. If your PC never
  has trouble, you can turn it off for that PC; a time budget error turns it back on.
- **Recovery:**
  - Big Brother and Tank rest before running out of Pyreal's time budget, and catch their own errors, so
    Pyreal doesn't suspend them for errors.
  - If Pyreal cuts Tank off anyway, Tank starts itself again and Big Brother reloads it, then puts it back to
    hunting or monitoring.
  - If it keeps happening, Tank stops hunting but keeps healing you, and warns you.
  - **Reload Big Brother** does it by hand.
- **Server questions:** a Yes or No the server asks after one of Big Brother's own actions (handing an item to
  a quest giver, using a portal) is answered Yes. It never says Yes to an augmentation.
- **Warnings:** low mana with nothing to restore it, a full pack, low supplies.
- **Bugs? Contact Me!:** **Collect Logs** writes one report with everything needed to fix a problem.
- **Updates** (at the bottom): how often Big Brother checks GitHub for a newer release (at login only, every
  hour, 3, 6 or 12 hours, every day, or never), **Check for Updates Now**, and when it last checked.

**Good to know**
- **Stalk Me Mode** tells other players where you are. Set "who may ask" carefully, especially "anyone".
- Debug mode is very chatty. Turn it on only to look into a problem.

---

## Where your files are

| What | Where |
|---|---|
| Big Brother's files (DAFUQ saves, Collect Logs reports, portal exports) | `%APPDATA%\Pyreal\plugin-data\com.cyberchrist.bigbrother` |
| Tank's files, your loot profiles, Tank's log | `%APPDATA%\Pyreal\plugin-data\com.cyberchrist.tank` (profiles in `profiles`) |
| Backups made by the setup | the "Pyreal plugin backups" folder in your user folder |

---

## Troubleshooting

| Problem | Try |
|---|---|
| Big Brother doesn't load | Check you're running Pyreal 0.5.0-preview.8 or newer, and that both Tank and Big Brother are ticked |
| "Tank isn't running" | Tick Tank on Pyreal's Plugins screen |
| "Tank needs updating" | Install the Tank that came with this Big Brother (run the setup again) |
| Hunt does nothing | Open the **Why?** window; or Big Brother may be busy, so press Cancel All |
| Tank doesn't heal or buff, or a trip won't move | Pyreal's own Auto-Heal, Auto-Buff, Follow or a hunt may be on (RynthAi dashboard): Big Brother turns it off by itself and says which |
| Pyreal suspends Big Brother for its time budget (often at login) | Check **Gentle Mode** is on (Settings > Extra Settings; it is by default), then `/plugin reload com.cyberchrist.bigbrother`, and send Collect Logs if it happens again |
| Tank keeps being stopped by Pyreal | Big Brother reloads it by itself; if it says Tank stopped hunting, send Collect Logs |
| A mule run says "no mule found" | Log the mule in, stand by it and press **Mule Is Here** |
| Travel takes a long way | Make sure the portals on the way are known: take them once, or Scan Portals there |
| Restock never goes | With "Ask me first" on, press Resupply Now; the Supplies tab says why nothing is going |
| Time budget errors keep coming | Play a while, then send **Collect Logs**: its Time budget section shows which part of Big Brother is slow on your PC |
| "Something went wrong (...)" | Turn on Debug mode, restart Pyreal, do it again, and send Collect Logs |

---

## Getting help

Questions, ideas or bugs: **CyberChrist** on Discord, or open an issue on GitHub. Use **Settings > Bugs?
Contact Me! > Collect Logs** and send the report with your message. If the problem is with Tank, include
`tank-log-<your name>.txt` from Tank's folder too.
