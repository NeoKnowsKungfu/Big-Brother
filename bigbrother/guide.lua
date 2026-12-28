-- What the AC Conquest wiki (conquestac.fandom.com, read in December 2026) says is worth doing, and where.
-- `key`: one that can be put among the dailies, under it. `npc`: the place to go; `portal`: a word of the name
-- of the Marketplace portal there; `market`: in the Marketplace; `person`: a word of whom to look for.
-- `level` and `enl`: what it asks of a character.

local C = require("core")
local G = {}

G.KINDS = { "Everything", "Quests", "Boss fights", "Hunting areas", "Marketplace", "Getting started" }
local Q, B, H, M, S = "Quests", "Boss fights", "Hunting areas", "Marketplace", "Getting started"

G.LIST = {
	{ kind = Q, key = "dragons", name = "Dragon culling", level = 35, npc = { ns = 34.0, ew = 56.5 }, person = "Alessia", who = "Alessia Renault",
		note = "Kill task from Alessia Renault, outside the Dragon Hatchery in the crater near Arwic. The Dragon Queen inside can drop the Broodmother's Staff, a mage weapon." },
	{ kind = Q, key = "cratervillage", name = "Crater Village dragons", portal = "crater", person = "Rorf", words = {}, hours = 20, who = "Rorf Legget, Crater Village",
		note = "Rorf Legget, Edric's Assistant, clears your documents; then talk to Edric Thane again for a new task. Dragons here are harder than Caul; less XP, more luminance and coins." },
	{ kind = Q, key = "edric", name = "Crater Village: Edric Thane's task", portal = "crater", person = "Edric", words = { "dragonhunter" }, hours = 20, who = "Edric Thane, Crater Village",
		note = "Edric Thane gives the Crater Village dragon task each day. If he has none for you, see Rorf Legget first to clear your documents." },
	{ kind = Q, key = "aimaru", name = "Aimaru Fort: Darshmaul", npc = { ns = -33.4, ew = 72.8 }, person = "Vovran", who = "Vovran of the Web", reward = "550K lum, 30 coins, 50 MMD",
		note = "Vovran of the Web in Shoushi sends you to Aimaru Fort, 34.1S 80.7E. Bring allies. Every 20 hours; once per IP address." },
	{ kind = Q, key = "icegiants", name = "Ice Giants kill task", hours = 20, enl = 3, person = "Bjorn", reward = "1.75B XP, 1.5M lum, 75 coins, 80 MMD",
		note = "Bjorn Stjostrom, in the forest north of Fiun Outpost (shortcut portal in the outpost). Every 20 hours since July. ENL 3+. A group fight. Hold the turn-in until after you enlighten for the most XP." },
	{ kind = Q, key = "stipend1", name = "Stipend: Anti Parazi (6 days)", words = { "apstipend", "parazi" }, hours = 144, market = true, person = "Parazi", who = "Anti Parazi, Marketplace 2nd floor",
		reward = "a stipend", note = "Speak to Anti Parazi on the Marketplace's second floor for a free stipend (every 6 days, by /myquests). Spend stipends at Marid, same room: spells, a box of 10 promissory notes, or a blank augmentation gem. Restricted per IP since July." },
	{ kind = Q, key = "stipend2", name = "Stipend: Monroe (4 days)", words = { "stipendtimer", "monroe" }, hours = 96, market = true, person = "Monroe", who = "Monroe, Marketplace 2nd floor",
		reward = "a stipend", note = "Speak to Monroe on the Marketplace's second floor for a free stipend (every 4 days, by /myquests). Spend it at Marid in the same room." },
	{ kind = Q, key = "treasuremaps", name = "Treasure maps (two a day)", words = { "treasuremap" }, hours = 20, market = true, person = "Tindallion", who = "Tindallion, Marketplace main floor",
		reward = "coins, loot", note = "Use up to two treasure maps a day (20-hour timer), 30 minutes to an hour. Maps drop from monsters; Tindallion sells the shovel for 1 MMD. /rrtm rerolls an unreachable map once an hour, within two clicks of it." },
	{ kind = Q, key = "deathtemple", name = "Death Temple Run", words = { "deathtemple" }, hours = 20, level = 100, reward = "150K lum, 15 coins, 35 MMD, a key",
		note = "A daily dungeon run at Yaraq: run past the traps to the end. Pays XP, luminance, coins, MMDs and a Durable Legendary Key. Level 100+." },
	{ kind = Q, key = "denofghosts", name = "Den of Ghosts: the Forgotten One", words = { "ghostden", "forgottenone", "denofghosts", "helsing" }, hours = 20, npc = { ns = 82.5, ew = -43.5 },
		person = "Helsing", who = "Helsing, the Ghost Hunter, Desolation Beach", reward = "XP, lum, coins",
		note = "Speak to Helsing, the Ghost Hunter, by where the Desolation Beach portal leaves you (82.5N 43.5W). Enter the Den of Ghosts at 82.4N 41.4W, kill the Forgotten One and bring Helsing his head." },
	{ kind = Q, key = "thuun", name = "T'Huun (Books event)", words = { "tthuun", "thuun" }, hours = 20, reward = "800M XP, 345K lum, 15 coins", person = "Tulmada", who = "Captain Tulmada, Patriarch's Valley",
		note = "A daily event: when someone calls \"books\", go to Eastham. The white Patriarch's Valley portal is by the Meeting Hall (17.6N 63.5E). Run forward from where it leaves you and jump off the cliff: the fight is in the valley below (about 59.2N 10.3W). Kill the ritual's three bosses, Kazyk Ri, Minik Ra and Nivinizk T'thuunixis (the tentacles don't count). Once they're dead, Captain Tulmada appears down in the valley and gives the reward; he stays only a short while. (Before the fight he's up by where the portal leaves you, taking the summoner's three Summoning Rituals tomes.)" },
	{ kind = Q, key = "viridian", name = "Viridian Rise", reward = "150K lum, 15 coins a boss essence",
		note = "Three kill tasks every 4 hours, rare boss essences every hour (150K luminance and 15 coins each), portal rewards every 4 hours. VR6 also gives 20 Amber Shards." },
	-- Kill tasks that pay Conquest Coins (the wiki's patch notes; it names no givers or places for most). Each
	-- giver is a daily of its own: Add to Dailies, Save Selected NPC by the giver, Save Kill Spot Here, and Do All
	-- Ready does them.
	{ kind = Q, key = "vrkt", name = "Viridian Rise kill tasks (3)", hours = 4, reward = "100K lum, 10 coins each",
		note = "Three kill tasks on the Viridian Rise, every 4 hours each, among them Ilmera's and Alikpsiwa's (their markers are on the first floor; Ilmera hands in at the center). Add one daily per giver (New daily, then Save Selected NPC and Save Kill Spot Here) and Do All Ready runs them." },
	{ kind = Q, key = "despairkt", name = "Fort of Despair camp kill tasks (5)", hours = 20, reward = "keys, coins, lum",
		note = "Five daily kill tasks from the emissaries at the camp outside the Fort of Despair, reached through Tou-Tou: Legendary Keys, Conquest Coins and luminance. Tier 8 monsters. Add one daily per emissary and Do All Ready runs them." },
	{ kind = Q, key = "hoshinokt", name = "Hoshino kill tasks", hours = 20, reward = "coins, lum",
		note = "Hoshino's kill tasks pay Conquest Coins (since March). The Event Coin NPC sells a gem, for 2 event coins, that lands you at them." },
	{ kind = Q, key = "fvkt", name = "Frozen Valley kill tasks", hours = 20, reward = "coins, lum",
		note = "Frozen Valley's kill tasks pay some Conquest Coins (since February). The Event Coin NPC sells a gem, for 2 event coins, that lands you at them." },
	{ kind = Q, key = "rynthidkt", name = "Rynthid Plains kill tasks", hours = 20, reward = "coins, lum",
		note = "The Rynthid Plains kill tasks pay Conquest Coins (since March); Rynthid monsters there also give coins as they die. The plains' portal is in the Subway." },
	{ kind = Q, key = "neftetkt", name = "Neftet kill tasks", hours = 20, reward = "coins, lum", note = "Neftet's kill tasks pay some Conquest Coins (since February)." },
	{ kind = Q, key = "toutoukt", name = "Tou-Tou kill tasks", hours = 20, reward = "coins, lum", note = "Tou-Tou's kill tasks pay some Conquest Coins (since February)." },
	{ kind = Q, key = "atlan", name = "Ascended Atlan: Shattered Stone", words = { "timeshatteredstone", "shatteredstone" }, hours = 164,
		note = "The Shattered Stone pickup for the Ascended Atlan is every 6 days 20 hours (from 14 days in September)." },
	{ kind = Q, key = "blood", name = "Captains of Blood and Khao", reward = "XP and coins",
		note = "Each captain, outside the Darktide Temple, gives a daily kill task: 50,000 of the other's disciples." },
	{ kind = Q, key = "johnloop", name = "John Loop", words = { "johnloop" }, hours = 20, reward = "Up to 3B XP, 150 coins",
		note = "A chain of quests. Whispers Beneath the Earth can stand in for the Oubliette of Mhoire in it." },
	{ kind = Q, key = "whispers", name = "Whispers Beneath the Earth", words = { "whispersbeneath" }, hours = 20, who = "Elyndor Vael, Neydisa Castle",
		npc = { ns = 69.5, ew = 17.6 }, person = "Elyndor", spot = { ns = -36.0, ew = 64.9 }, reward = "XP, lum, coins, a key",
		note = "Talk to Elyndor Vael in Neydisa Castle. Then Shoushi, the Shou-Zin Villas portal (31.3S 72.6E), and up to the Defiled Trail (36.0S 64.9E). Kill the Fire, Frozen and Corrupted Flayers for three pieces, loot the legendary key on the ground, combine the pieces and give Elyndor the shield." },
	{ kind = Q, key = "slavemaster", name = "Slave Master", words = { "slavemaster" }, hours = 20, reward = "1.6B XP, 500K lum, 15 coins",
		note = "The quest puts a burden debuff on you: don't hand in at 290% burden or more, or the reward (a Legendary Key among it) can't be given to you. Its upper temple doors only open once the room's creatures are dead, and stay open 20 minutes." },
	{ kind = Q, name = "Quests to hold until you enlighten", reward = "billions of XP",
		note = "These pay far more XP after you enlighten if you finish them and hold the turn-in: Ice Giant kill task 1.75B, Oubliette of Castle Mhoire 1.1B (save pages), Falatacot Depot 500M (books), Lugian Assault 500M (only one), Darshmaul 450M (fingers), Mouf P ~350M, Virindi Rescue 315M (essences), End of Days 300M (scarabs), Hoshino Infiltration 300M (rings), blank aug gems 250M, Lost Lore 190M (notes)." },
	{ kind = Q, key = "hoshinodie", name = "Hoshino Must Die", words = { "hoshinomustdie" }, hours = 20, reward = "375K lum, 20 coins, 50 MMD" },
	{ kind = Q, key = "hivequeen", name = "Hive Queen Assault", words = { "hivequeen" }, hours = 20, reward = "200K lum" },
	{ kind = Q, key = "dericost", name = "Halt Dericost Ritual", words = { "dericostritual" }, hours = 20, reward = "140K lum, 25 MMD, 5 keys", note = "The keys are legendary keys." },
	{ kind = Q, key = "foothold", name = "Rynthid Foothold", words = { "rynthidfoothold" }, hours = 20, reward = "115K lum", note = "Also the Rynthid recall quest." },
	{ kind = Q, key = "bloodstone", name = "Bloodstone Investigation", words = { "bloodstoneinvest" }, hours = 20, reward = "100K lum, 25 MMD" },
	{ kind = Q, key = "pincers", name = "Olthoi pincers and Tusker tusks", words = {}, hours = 20, reward = "XP, coins, MMD", market = true, who = "Black Market Behdo and Brighteyes, the Tailor, the Marketplace's back room",
		note = "Pincers go to Black Market Behdo and tusks to Brighteyes, the Tailor, in the Marketplace's back room (off the main floor to the SW). Behdo Yii in Redspire and Brighteyes in Oolutanga's Refuge take them too. Each dungeon has a portal in the Facility Hub. Once per IP address. Custom loops > Coin run does them all." },
	{ kind = Q, name = "Sir Bellas: blank augmentation gem", note = "Every 2 days. Kill Sir Bellas at the end of the Augmentation Realm Main Level (its Marketplace portal; level 125) and loot the blank gem from his corpse. Lazy Mode does it all. The Luminance Augmentation Gem is every 7." },

	-- (The stamp is Conquest's own: "You've stamped BellasPrimaryRewardClaimed!", so "uberbellas" never matched it.)
	{ kind = B, key = "uberbellas", name = "Sir Bellas, Uber", words = { "bellasprimaryreward", "uberbellas", "bellasuber" }, hours = 116, level = 180, enl = 2, who = "Fehyin, Hebian-To",
		npc = { ns = -38.9, ew = 82.6 }, person = "Fehyin", reward = "150 coins, ~2.7M lum, blank aug gem", note = "Ambassador Fehyin, middle of Hebian-To. A group of up to 6: only the first six of the fellowship through the portal once he locks it get in. One of you brings an Insatiable Eater Jaw (Insatiable Vault, 97.4N 48.0W). 10 to 20 minutes with a good group; bring damage reduction, and watch for his green warnings in chat. Fehyin pays you. On its 4 day 20 hour timer you still get a smaller prize (75 coins, ~1.3M lum, a gem), on a timer of its own. The cold phase has been out since 7 December. Conquest tab > Callouts joins a group and goes by itself." },
	{ kind = B, key = "ubertusker", name = "Uber Tusker Arena", level = 150, enl = 2, reward = "XP, lum, MMD, coins", note = "Jhango, the Second Prince, in the Throne of the Tusker King. 6 to 10 players. Every 4 days 20 hours." },
	{ kind = B, key = "ubercurator", name = "Uber Curator", words = { "uberrtw", "ubercurator" }, hours = 116, who = "Rynthid camp",
		note = "Destroy four pillars, then an NPC at the Rynthid camp opens a portal. The first pillar starts a one hour clock. Don't talk to the Virindi inside until everyone is ready. Every 4 days 20 hours." },
	{ kind = B, key = "thorsten", name = "Thorsten's Tears", words = { "thorsten" }, hours = 116, level = 225, enl = 2, reward = "Dedication imbue, Impen gem",
		note = "Every 5 days. Rewards a Dedication set imbue gem (turns non-set armor into Dedication) and a random Minor, Major or Epic Impenetrability gem, plus luminance, XP and coins." },
	{ kind = B, key = "uberhmd", name = "Hoshino Must Die, Uber", words = { "uberhmd", "hmduber", "uberhoshino" }, hours = 116, enl = 4, person = "Bist'elle",
		note = "Spirit of Bist'elle in Hoshino Fortress, by the HMD hatch. At most 6 players, NPK only, ENL 4+ (a minimum). Main and consolation prizes on their own 5-day timers, 20 hours apart." },
	{ kind = B, key = "uberslave", name = "Slave Master, Uber", words = { "uberslave", "slavemasteruber" }, hours = 116, enl = 4, person = "Katset",
		note = "Katset, behind the Temple in Neftet. Bring a pair of A'nekshay Bracers. At most 6 players, NPK only, ENL 4+. Main and consolation prizes on 5-day timers." },

	-- Hunting areas: what each asks (Conquest's 6 Oct rebalance), where, what it pays an hour (Crown's guide, May,
	-- Treasure Vault +10% since; players' figures for the rest), and how to fight there. `ucm`: Conquest's unattended
	-- macroing rule holds there (one character on ONE spawn, stationary; anything more is disciplined); `lbs`: its
	-- landblocks, so Big Brother knows when you're inside. `pk`: player killers only (Big Brother never hunts there).
	{ kind = H, name = "Crater dragons (Dragon Hatchery)", level = 35, npc = { ns = 34.0, ew = 56.5 }, note = "Near Arwic. For the Dragon culling daily. New players level here to about 150 (a fellowship's leech), then stay until their luminance is full; Sawato Swamp's dragon kill task is the next step." },
	{ kind = H, name = "Egg Orchard (Main and East wings)", level = 40, rates = "8-10 coins, 250K lum, ~1B XP an hour", note = "The fastest way up at low level, on your own or leeching: Rippers. The guide's path: levels 1-160 here, at the Cows or in Hoshino outdoors. Stay until you have a ninja or epic suit from its loot." },
	{ kind = H, name = "Hoshino Death Valley", npc = { ns = 77.2, ew = -42.2 }, note = "ENL 0. Ghosts (fire for ninjas, bludgeon for the rest). Tier 8: XP and luminance, meant for macroing and luminance groups. A Soulbound weapon helps (see Setoichi)." },
	{ kind = H, name = "Uziz overflow camp", npc = { ns = -15.8, ew = 29.1 }, note = "Tier 8, north of Uziz. Less XP than other tier 8 places, some luminance. No kill tasks or vendors, so it is open to macroing." },
	{ kind = H, name = "Secret Cow Level (Hell Bovines)", enl = 1, market = true, person = "Ulgrim", rates = "20-28 coins (30% less since May), 1.8B+ XP, 150K lum an hour; tier 8 loot", weapon = "a cow slayer, or the best lightning weapon you have",
		note = "Give Wirt's Leg to Ulgrim in the Marketplace (the leg is on Wirt's corpse in the middle of Tou-Tou). At ENL 0 you can run there instead: north from Creepy Canyon along the coast to the Cow lifestone, 18.3N 86.2W. Cows (lightning). Still the best XP after enlightening, and good for rares; Dec Kane's 50,000 Hell Bovines task is here. Fellowships: have the dead log out (Mag-Tools logoutondeath) so the fellowship keeps room." },
	{ kind = H, name = "Treasure Vault", level = 150, enl = 1, npc = { ns = -32.3, ew = 12.7 }, ucm = true, lbs = { 0x594C, 0x594D }, rates = "15-17 coins, 500K lum, 600M XP an hour (+10% since October); tier 8 loot, promissory notes", weapon = "Soulbound or an Apex weapon",
		note = "Al-Arqas (an Al-Arqas portal gem gets you there). Ghosts, drudges and eaters. Players call it the best all-round grind once you can stand it, even for mages (about 300M XP and 170K lum an hour for one macroing character). Its bookshelf gives quest bonus, it has three rare chests, and two Secret Passage torches drop there (deeper, faster treasure). UCM: one spawn, standing still." },
	{ kind = H, name = "Misery of Magic", level = 140, enl = 2, npc = { ns = -66.0, ew = -44.4 }, via = "Graveyard",
		via_note = "Misery of Magic's own portal is in the Graveyard: take it, and Big Brother knows it from then on.", ucm = true, lbs = { 0x5969, 0x596A, 0x596B }, rates = "19-21 coins, 650K lum, 900M XP an hour; no loot",
		note = "At the Graveyard (Call of the Mhoire Forge recall). Undead (fire): a mage's dungeon. Often empty; players find the Treasure Vault as good or better. UCM: one spawn, standing still." },
	{ kind = H, name = "Abandoned Experiment (Olthoi X)", level = 120, enl = 3, npc = { ns = 42.2, ew = 55.8 }, ucm = true, lbs = { 0x0081, 0x0082, 0x0083 }, rates = "20-22 coins, 800K lum, ~1B XP an hour; nothing drops", weapon = "Paradox, or a bludgeon Olthoi-slayer weapon",
		note = "Up the southern ridge of the Olthoi Camp (Paradox-touched Olthoi Infested Area recall). Olthoi (lightning, bludgeon). The guide's pick for levels 160-225. Archers there die from running out of kits and tapers: stock up. Pets stay near their summoner here. UCM: one spawn, standing still." },
	{ kind = H, name = "Shadowfang Dungeon (werewolves)", level = 140, enl = 5, npc = { ns = 28.9, ew = 28.3 }, ucm = true, lbs = { 0x0059, 0x005A }, rates = "loot, promissory notes, Alpha Werewolf Livers", weapon = "pierce does well",
		note = "By Glenden Wood (Town Network gem). Werewolves and mites. Alpha Werewolves drop Livers: 100 of them make a Heart at Ghaminah by the entrance, and Van Helsing inside trades for Hearts (level 6 aetheria among them). Bodies rot in 2 minutes, so keep your loot rules tight. Pets stay near their summoner here. UCM: one spawn, standing still." },
	{ kind = H, name = "Hatred Tunnels", level = 100, enl = 6, npc = { ns = 43.5, ew = 31.9 }, ucm = true, lbs = { 0x5753, 0x5754 }, rates = "coins, XP, luminance",
		note = "By Holtburg. Shadows (frost: the Burning and Smoldering Shadows are weak to it; a shadow slayer helps) and undead (fire). Several spots, so several fellowships fit. Pets stay near their summoner here. UCM: one spawn, standing still." },
	{ kind = H, name = "Temple of Riches", level = 160, enl = 10, npc = { ns = -20.7, ew = 6.6 }, ucm = true, lbs = { 0x017E, 0x017F, 0x0180 }, rates = "coins, XP, luminance; now and then an Ancient Tablet",
		note = "In Neftet (Neftet recall). Reedsharks (slash does better than pierce) and Aneks (acid): bring an Anekshay slayer. About 37 spawns. Pets stay near their summoner here. UCM: one spawn, standing still." },
	{ kind = H, name = "Sawato Swamp dragons", npc = { ns = -23.4, ew = 52.7 }, person = "Gokku", rates = "tier 8 loot, Dragon Trophies (4% a kill)", weapon = "a Fae slayer (Gokku sells a 2.2x Ancient Dragon Blood gem)",
		note = "Take the Sawato Fort portal in Sawato Village once for the DragonTraining stamp, or kills give no trophies. Two kill tasks here (Elder Chaos Dragons among them). Hard: fully equipped Fae-slayer players together, about ENL 10+. Trophies are Dragon Isle's currency, so you can save them before ENL 20. Gokku stands by the lifestone. The dragons can drop the Adept helmet mage suits start from." },
	{ kind = H, name = "Dragon Isle", enl = 20, npc = { ns = -25.1, ew = 52.1 }, rates = "God items (outdoor island only), Dragon Trophies, level 6 aetheria", note = "Through the Swamp Ruin in Sawato Swamp (Go There takes you to its entrance), ENL 20+ (a shortcut to the swamp is in Sawato village, near 28.5S 59.1E). The outdoor island's monsters drop the God items (about one a day of hunting); the Dragon Temple inside is a UCM area for fellowships of 14. A +2 damage necklace and +2 vitality clothing come from here, and the dragons can drop the Adept helmet." },
	{ kind = H, name = "Ice Giants (Sons of Ymir)", enl = 3, person = "Bjorn", rates = "the kill task: 1.75B XP, 1.5M lum, 75 coins, 80 MMD", note = "The forest north of Fiun Outpost (shortcut portal in the outpost); Bjorn Stjostrom gives the kill task, every 20 hours. The giants are fortified and give little luminance themselves: go as a group, 60-90 minutes. Its completion is step 6 of Laban's ring path." },
	{ kind = H, name = "Sand Shallows", level = 180, note = "Four solo, instanced caves under Neftet (the purple portal dots by the sunken stones round Neftet). Pays Ancient Tablets, Neftet's currency (Timruk sells ring augmentations for them)." },
	{ kind = H, name = "Hoshino Sewers", level = 180, note = "Solo, instanced, under the three Hoshino towns. You have to use things and read their descriptions, not just kill. Pays Hoshino currency." },
	{ kind = H, name = "Rynthid Infested Plains", level = 180, note = "Better luminance than Dragon Isle, players say. Six kill tasks (Custom loops has them)." },
	{ kind = H, name = "Baishi Combat Arena", pk = true, note = "Player killers only (+10% XP). Big Brother never hunts in PvP: Conquest bans plugins that act for you there." },
	{ kind = H, name = "Caul Cano, levels 140-180", note = "From about level 135, Singularity Caul (a short flagging quest; the Singularity Bore portal is in the Subway). Loot on: the peas go to your suit later." },
	{ kind = H, name = "Setoichi (soulbound weapons)", npc = { ns = 77.8, ew = -39.6 }, person = "Setoichi", note = "On the mountain at Hoshino. See him once you have your soulbound weapon; his Ghost Slayer gem quest starts with Yasujiro in his library, 78.4N 41.0W." },

	{ kind = M, name = "Spirit Keeper", market = true, person = "Spirit Keeper", note = "Totems for Conquest Coins, then luminance to use: Creature 25, Spell Duration 30, Melee, Missile, Void and War damage 50, Life 75, Item 100, Specialized Skill credits 125. The Spirit Guide takes back one bought by mistake." },
	{ kind = M, name = "Marid (spend stipends)", market = true, person = "Marid", note = "Second floor. Spend your weekly stipends on spells, a box of 10 promissory notes, or a blank augmentation gem." },
	{ kind = M, name = "Master of Trade", market = true, person = "Master of Trade", note = "Third floor. 250 MMDs for 100 Conquest Coins, and other things for coins, an infinite mana stone among them." },
	{ kind = M, name = "Urza the Salvager", market = true, person = "Urza", note = "Third floor. Foolproof salvage; also Heroic Protector and Destroyer imbues for coins. Urza's Assistant sells bigger bags and infinite salvage." },
	{ kind = M, name = "Herald of Events", market = true, person = "Herald", note = "Third floor. Spend Dragon Coins and event tokens." },
	{ kind = M, name = "Minister of Mules", market = true, person = "Minister", note = "Second floor. Turns a character into a mule; speak again for better storage bags." },
	{ kind = M, name = "Exotic Goods Trader", market = true, person = "Exotic Goods", note = "Stamina kits with 100 uses, for 2 Conquest Coins." },
	{ kind = M, name = "Pippin", market = true, person = "Pippin", note = "Buys blank augmentation gems. At the top of the stairs by the lifestone." },
	{ kind = M, name = "Rev's Rare Exchanger", market = true, person = "Rare Exchange", note = "Trades rares. Top floor." },
	{ kind = M, name = "The Wanderer", market = true, person = "Wanderer", note = "Sells the Divine Craftsman's Crystal for 20,000 MMD. Top floor, southeast corner." },
	{ kind = M, name = "Shrine of Knowledge", market = true, person = "Shrine of Knowledge", note = "The skill heads: first floor, at the back wall. Respec for MMDs, with no cooldown, as often as you like. Also in Arwic. Big Brother sees a new way of fighting by itself and changes over (weapon, gear list, Hunt tab)." },
	{ kind = M, name = "Event Coin NPC", market = true, note = "Sells gems, for 2 event coins, that never run out and land you at the Hoshino and Frozen Valley kill tasks. The wiki doesn't say who it is." },
	{ kind = M, name = "Tindallion, the Treasure Hunter", person = "Tindallion", market = true, note = "Sells the shovel treasure maps need, for 1 MMD. The wiki doesn't say where he stands; Big Brother looks in the Marketplace." },

	{ kind = S, name = "Old Man Gones", npc = { ns = 42.1, ew = 33.6 }, person = "Old Man Gones", note = "In Holtburg. The starter quest, which shows you the server. Leave a pack slot open." },
	{ kind = S, name = "The path up (Crown's guide)", note = "Levels 1-160: Egg Orchard, the Cows or Hoshino outdoors. 160-225: Olthoi X or Misery of Magic. 225-300: the Treasure Vault, or the Cows for faster XP and less luminance. New players: the Marketplace's two stipends first, then leech at the Crater dragons to about 150, Sawato Swamp's dragon kill task, level 7 spells and components, and stay until your luminance is full." },
	{ kind = S, name = "Before you enlighten: hold these", note = "Do these but keep the turn-ins, and hand them in at level 1 for far more XP: Falatacot Depot, Disturbance in the Ley Lines, Virindi Rescue (keep the Essence of Dravann), a Blank Augmentation Gem (do your augmentations before Pippin), Rescuing Mouf P, Asheron's Raiment (Extreme), Darshmaul's Finger, 120+ Hive Olthoi Carapaces, and the Ice Giants kill task. Tokens keep for days. Buy level 1 gear from Killrax the Enlightened first (Marketplace, first floor, west wing, the far hall). The Apostate Grand Director's mask shard is kept for enlightenment too." },
	{ kind = S, name = "Bosses: open the body when the fight is over", note = "The game ignores opening a corpse while you're casting or swinging, so stop fighting for a moment to open a boss's body. And a body lying there doesn't mean the boss is dead: bosses often come back before their old body rots." },
	{ kind = S, name = "Void damage over time", note = "The server never tells you which spells are on a monster, so engines cast Corrosion, Corruption and Destructive Curse again on monsters that already have them. With the enlightenment augmentation they jump to others, and each has a 20% chance to burst for 20% of the monster's life when it dies. Players measured about half again more damage with the curses up (more with a nether wand)." },
	{ kind = S, name = "Rings: Laban's path (Hoshino tent)", note = "Each ENL from 1 to 10, Laban gives a task that powers up a loot-made ring: 1M luminance, 2 Dragon Coins, 250 Conquest Coins, a vial of Thorsten's Tears, an Uber Curator mask shard, the Ice Giants kill task, 100 spectral cash, 50 Ancient Tablets, an Uber Bellas gem. PvE ratings only." },
	{ kind = S, name = "Gear ratings worth chasing", note = "God item jewelry (+1 D and DR) and cloak (+1 CD); Metos rating imbues on the weapon; Paragon weapon ratings; the Hoshino Paragon Ring with +20 health; Neftet +1 CD/CDR on armor; the VR rating imbue on every armor piece; Tenebrous helm and chest (+2 damage each); Dragon Isle's necklace, clothing and level 6 aetheria; enlightenment's +4 DR/CDR augmentations. Shield armor now adds to your body's (it used to multiply), so a good shield is worth more than it was." },
	{ kind = S, name = "Overpower", note = "Past a point some monsters hit you whatever your defense (Darshmaul has it since August): for those, health, armor and damage reduction matter more than defense." },
	{ kind = S, name = "Enlightenment", note = "Look into it as you near level 300. Costs rise past ENL 25, and past 65 augmentations of one kind." },
	{ kind = S, name = "Luminance limits", note = "You can send one player 500K a day and receive 1.5 million. Lum Sent and Lum Received, under Bank, show yours." },
	{ kind = S, name = "Quest bonus", note = "A permanent XP multiplier, about 1 point a quest step (even starting one or looting a pickup). Run cheap, fast quests early. /bonus shows yours; Account Quests, under Progress, lists what your account has done (once every 30 minutes)." },
	{ kind = S, name = "Starter suit at level 180", note = "From the Leveling Guide: 5 Defender pieces, a 4-piece set for your class (Adept for mages, Hearty for melee, Dexterous for archers), all 7 elemental wards, Melee and Magic Defense, and your class's innates. Price it at the Trade Depot bots first." },
	{ kind = S, name = "Building a suit (mage or melee)", note = "From Conquest's players, December 2026. Look for armor with Legendary attributes first, best with Crit Damage 2 or Crit Damage Resist 2 (the most loot armor has), then fill in the rest around it. Mages start from an Adept set (5 pieces give all of its bonus), beginning with the helmet the dragons drop (Sawato Swamp and Dragon Isle); melee can go Dedication, where every piece counts, using gems that turn a piece without a set into Dedication. Tenebrous head and chest are what finished suits are built around. The Gear Builder looks for these, and Suggest My Outfit counts your set." },
	{ kind = S, name = "Tinkering on Conquest", note = "Items tinker up to 20 times. A weapon or war wand takes all three secondaries (Yellow Garnet: Biting Strike; Turquoise: Crushing Blow; White Quartz: Cleave or Arrow Split) plus one main imbue (a rend, Fire Opal, Sunstone or Black Opal). A void wand takes Yellow Garnet and Turquoise plus Onyx (Void Rend); mixed gem bags are wasted on void. Every imbue comes foolproof: tinker first, imbue last (16 + 4, or 17 + 3 on a void wand). Wands: tinker OD5 and up (damage bonus plus Spirit Thirst over +18%). Yellow Garnet and Turquoise: Marketplace 3rd floor vendor; Onyx there or the Colosseum." },
	{ kind = S, name = "Joining a fellowship", note = "Tell any member the word xp; there is no invite queue. Fellowships hold 14 and share XP from level 1." },
	{ kind = S, name = "Can't see something?", note = "Fix Invisible, under Progress, has the server send what is around you again." },
}

-- The player's own changes, kept for the world: edits[id] = fields, removed[id] = true, added = entries of their own.
local GUIDE_FIELDS = { "name", "kind", "who", "person", "npc", "portal", "market", "level", "enl", "reward", "note" }
G.FIELDS = GUIDE_FIELDS
for _, g in ipairs(G.LIST) do
	g.id = g.key or g.name
	g.wiki = true
end
local mine = nil
local function own()
	if mine == nil then
		local ok, v = pcall(function() return store.world.bigbrother_guide end)
		mine = ok and type(v) == "table" and v or {}
		mine.edits, mine.removed, mine.added = mine.edits or {}, mine.removed or {}, mine.added or {}
		mine.next = mine.next or 1
	end
	return mine
end
-- G.all's answer, and its entries by id, kept until the guide changes (it was built afresh for every lookup).
local cache, by_id = nil, nil
local function keep()
	pcall(function() store.world.bigbrother_guide = mine end)
	G.changed = true
	cache, by_id = nil, nil
end
-- (The live info changed: made again.)
function G.refresh()
	G.changed = true
	cache, by_id = nil, nil
end
function G.reload()
	mine = nil
	G.changed = true
	cache, by_id = nil, nil
end

-- Every entry, the player's changes made.
function G.all()
	if cache == nil then
		cache = G.build_all()
		by_id = {}
		for _, e in ipairs(cache) do
			by_id[e.id] = by_id[e.id] or e
		end
	end
	return cache
end
function G.build_all()
	local m, out = own(), {}
	for _, g in ipairs(G.LIST) do
		if not m.removed[g.id] then
			C.breathe(2)
			local e = {}
			for k, v in pairs(g) do
				e[k] = v
			end
			-- (The live info over what's shipped, and yours over both.)
			require("live").over("guide", e)
			for k, v in pairs(m.edits[g.id] or {}) do
				e[k] = v ~= false and v or nil
			end
			e.edited = m.edits[g.id] ~= nil
			out[#out + 1] = e
		end
	end
	-- One the live info adds: a key no shipped entry has, with a name and a kind.
	local have = {}
	for _, g in ipairs(G.LIST) do
		have[g.key or ""] = true
	end
	local new = {}
	for key, x in pairs(require("live").data().guide) do
		if not have[key] and x.name ~= nil and x.kind ~= nil and not m.removed[key] then
			new[#new + 1] = key
		end
	end
	table.sort(new)
	for _, key in ipairs(new) do
		local e = require("live").over("guide", { key = key, id = key, wiki = true })
		for k, v in pairs(m.edits[key] or {}) do
			e[k] = v ~= false and v or nil
		end
		e.edited = m.edits[key] ~= nil
		out[#out + 1] = e
	end
	for _, g in ipairs(m.added) do
		local e = {}
		for k, v in pairs(g) do
			e[k] = v ~= false and v or nil
		end
		out[#out + 1] = e
	end
	local KB = require("kb")
	for _, e in ipairs(out) do
		-- Any can be made a daily.
		e.key = e.key or "g:" .. e.id
		-- (The Quest Knowledge Base's facts, yours first.)
		for f in pairs(KB.FACTS) do
			local v, by = KB.fact("daily:" .. e.key, f)
			if v ~= nil then
				-- (`own`: what it is without yours, for the window.)
				if by == "you" then
					e.own = e.own or {}
					e.own[f] = KB.base_role("daily:" .. e.key, f) or e[f] or false
				end
				e[f] = v
			end
		end
	end
	return out
end
function G.by(id)
	G.all()
	return by_id[id]
end

-- Saves `fields` for entry `id` (nil: a new one). Answers its id.
function G.save(id, fields)
	local m = own()
	local function copy(into)
		for _, k in ipairs(GUIDE_FIELDS) do
			local v = fields[k]
			if v == nil or v == "" then
				v = false
			end
			into[k] = v
		end
		return into
	end
	for _, g in ipairs(m.added) do
		if g.id == id then
			copy(g)
			keep()
			return id
		end
	end
	if id ~= nil and G.by(id) ~= nil then
		m.edits[id] = copy({})
	else
		id = "own" .. m.next
		m.next = m.next + 1
		local g = copy({ id = id, mine = true })
		table.insert(m.added, g)
	end
	keep()
	return id
end
function G.remove(id)
	local m = own()
	for i, g in ipairs(m.added) do
		if g.id == id then
			table.remove(m.added, i)
			keep()
			return
		end
	end
	m.removed[id] = true
	keep()
end
-- The wiki's own words again.
function G.reset(id)
	own().edits[id] = nil
	keep()
end
function G.bring_back()
	local n = 0
	for _ in pairs(own().removed) do
		n = n + 1
	end
	own().removed = {}
	keep()
	return n
end

-- Its place among the character's means: nil when it can do it, or what it lacks.
function G.lacks(g)
	local ok, enl = pcall(function() return game.player_int(390) end)
	enl = ok and enl or 0
	if (g.level or 0) > (game.player.level or 0) then
		return "level " .. g.level
	elseif (g.enl or 0) > enl then
		return "ENL " .. g.enl
	end
	return nil
end
function G.needs(g)
	local out = {}
	if g.level ~= nil then
		out[#out + 1] = "Lvl " .. g.level
	end
	if g.enl ~= nil then
		out[#out + 1] = "ENL " .. g.enl
	end
	return #out > 0 and table.concat(out, ", ") or "-"
end

G.kind, G.can = G.KINDS[1], false
function G.shown()
	local out = {}
	for _, g in ipairs(G.all()) do
		if (G.kind == G.KINDS[1] or g.kind == G.kind) and not (G.can and G.lacks(g) ~= nil) then
			out[#out + 1] = g
		end
	end
	return out
end

-- Text in lines of at most `most` letters.
function G.wrap(text, most)
	local out, line = {}, ""
	for w in string.gmatch(text, "%S+") do
		if #line + #w + 1 > most and line ~= "" then
			out[#out + 1] = line
			line = w
		else
			line = line == "" and w or line .. " " .. w
		end
	end
	if line ~= "" then
		out[#out + 1] = line
	end
	return out
end

return G
