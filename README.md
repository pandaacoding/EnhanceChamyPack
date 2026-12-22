# Enhance Chamy Pack

An Enhancement Shaman HUD for **WoW: Forever** (retail client, interface 16001 / 16002).

Type `/ecp` in game to open the settings window.

## Features

- **Attack warnings**: blinking `NOT ATTACKING`, `TOO FAR` and `WRONG WAY` text, with an optional sound.
- **Swing timer** bar.
- **Cooldown tracker**: countdown, a "ready soon" warning, then a ready alert, set per skill (its Options page). Visuals: the tracker icon fades in and grows, a big spell icon pops up above the alert text, and a blinking `<Skill> READY` line. Sounds can play on any game sound channel, up to 3x louder. Add spells by typing (matching spells from your spellbook pop up), with **Find my cooldowns**, by dragging them from your spellbook, or with `/ecp cd add`, and drag them in the list to change the order. Icons sit in a row with an adjustable gap, or in **free placement**, where you drag each icon anywhere and it snaps to the other icons' edges.
- **Consumables** (every spec): a potion icon (all potions share one 2 min cooldown) and a Demonic Rune / Dark Rune icon (their own cooldown), found in your bags, grey with the time left after you use one and red when you have none; plus buffs to keep up (Well Fed, and any buff name you add) and weapon oil, with time left and red when missing. Settings > Cooldowns > Consumables.
- **Track Totems**: an icon for each totem you care about (Windfury, Grace of Air, Strength of Earth, Mana Spring, ...), yours and other Shamans'. It lights up while you have the buff, turns grey when you're out of range, and in combat a red light runs around the border. Totems that give no buff (Searing, Magma, Tremor, ...) always stay in color. Tremor Totem shows each pulse with a ring and a bar counting to the next one. Order is Earth, Fire, Water, Air. Only your own totems show the timer; other Shamans' totems are slightly smaller, in a row under yours, and only the ones you don't have down.
- **Maelstrom Weapon** as a bar, or as the game's lightning art lighting up one piece per stack, with a `MAELSTROM READY` alert and optional sound.
- **Clearcasting** (Elemental Focus) and **Flurry** alerts.
- **Proc alerts as text, icon, or both**: Maelstrom ready, Clearcasting and Flurry can show as a big spell icon with a glow (it fades in and grows) instead of (or as well as) text.
- **Weapon imbue warning**: `NO WEAPON IMBUE` when a weapon has no Windfury / Flametongue / Frostbrand / Rockbiter imbue. Show it always, in combat only, out of combat only, or never.
- **Windfury proc** sound and `WINDFURY!` flash, for both Windfury Weapon and Windfury Totem procs.
- **Fight stats** moved to their own addon, **Enhance Chamy Stats** (`/ecs`). It works without this pack.
- **Enhancement, Elemental and Restoration**: each profile is for a spec, picked from your talents (Auto) or chosen by hand. Attack warnings, the swing timer, Maelstrom Weapon and Windfury are for Enhancement only. A new profile starts tracking your spec's cooldowns (e.g. Lava Burst and Elemental Mastery, or Nature's Swiftness, Riptide and Mana Tide), and the proc list shows the procs the game reports for your character (talents, spellbook passives, gear). Gear procs and on-use trinkets work for every spec.
- **Profiles**: every setting is saved in a profile (positions, tracked cooldowns, alerts, procs, totems, totem bar). Make as many as you like, and link one to each talent spec (Dual Spec): changing spec switches the whole setup. Settings > Profiles, or `/ecp profile`.
- **Sounds**: a set of built-in game sounds, plus every sound from SharedMedia if another addon (DBM, Details, ...) provides it. Every sound setting has the same Sound, Channel and Loudness (up to 3x) menus.

Characters that are not Shamans get only Track Totems.

## Required setup: Cooldown Manager "Tracked Buffs"

In combat, WoW: Forever hides buff information from addons. Blizzard's own **Cooldown Manager** can still see those buffs, so this addon reads them from the Cooldown Manager's icons. For this to work you need to add these buffs to the Cooldown Manager's **Tracked Buffs**:

1. Open the Cooldown Manager settings (Options > Gameplay Enhancements > Cooldown Manager, or the Edit Mode Cooldown Manager window).
2. Under **Tracked Buffs**, add **Maelstrom Weapon**, and **Clearcasting** and **Flurry** if you use those alerts.
3. Also add the **totem buffs** you want tracked in combat (for example Windfury Totem, Grace of Air, Strength of Earth, Mana Spring).

The Cooldown Manager bars or icons can be placed out of the way, but they must be enabled.

Without this step, the Maelstrom bar and Track Totems still work out of combat but can't see these buffs in combat. Full Maelstrom stacks are still detected in combat, because the addon checks whether Lightning Bolt is free and instant.

## Install

**From CurseForge:** install it with the CurseForge app, or download the zip and continue with step 2 below.

**Manually:**

1. Download the latest zip from the [Releases page](../../releases).
2. Extract it so that you end up with this folder:
   `World of Warcraft\_forever_\Interface\AddOns\EnhanceChamyPack\EnhanceChamyPack.toc`
3. Restart the game. If you are updating from a version that had `EnhanceChamyPack_Forever.toc`, delete that old file.

## Commands

| Command | What it does |
| --- | --- |
| `/ecp` | Open the settings window (also `/ecp options`, `/ecp config`, `/enhancechamypack`) |
| `/ecp unlock` / `/ecp move` | Unlock frames so you can drag them; drop spells onto the Cooldowns box |
| `/ecp lock` | Lock frames |
| `/ecp resetpos` | Move all frames back to their default spots |

While frames are unlocked, a grid shows in the background and dropped frames snap to the screen center, other frames and the grid (hold Shift to place freely).
| `/ecp test` | Preview everything |
| `/ecp toggle` | Turn the attack warnings on/off |
| `/ecp ooc` | Warn before combat starts |
| `/ecp swing` | Show a green `ATTACKING` while you are attacking |
| `/ecp timer` | Turn the swing timer on/off |
| `/ecp splash` | Turn the blinking READY text on/off for every tracked skill |
| `/ecp warnsound <sound>` | Sound for NOT ATTACKING / TOO FAR |
| `/ecp scale <0.5-3>` | Scale of the whole HUD |
| `/ecp reset` | Reset the current profile's positions and settings (your tracked spells are kept) |
| `/ecp spec auto` / `enhance` / `elemental` / `resto` | What the current profile is for (Auto follows your talents) |
| `/ecp profile` | Show your profile and list them all |
| `/ecp profile use <name>` / `new <name>` / `delete <name>` | Switch to a profile / make a copy of the current one / delete one |
| `/ecp profile spec1 <name>` / `spec2 <name>` | The profile for each talent spec (switched to automatically); no name turns it off |

**Cooldowns: `/ecp cd ...`**

| Command | What it does |
| --- | --- |
| `/ecp cd add <spell name or ID>` | Track a spell |
| `/ecp cd remove <spell>` / `/ecp cd list` | Stop tracking a spell / list tracked spells |
| `/ecp cd sound <spell> <sound>` | Ready sound for a spell |
| `/ecp cd soon <seconds>` | When the "ready soon" warning starts |
| `/ecp cd size <20-80>` | Icon size |
| `/ecp cd hideready` / `/ecp cd labels` | Hide ready icons / show labels |

**Totems: `/ecp totem ...`**

| Command | What it does |
| --- | --- |
| `/ecp totem add <totem>` / `remove <totem>` / `list` | Edit the watch list, e.g. `/ecp totem add Mana Spring` |
| `/ecp totem all` | Show every totem, not just watched ones |
| `/ecp totem others` | Show or hide other Shamans' totems |
| `/ecp totem from group` / `raid` | Other Shamans' totems from your group of five, or the whole raid (not in a group: only your own) |
| `/ecp totem seen` | Check why another Shaman's totem doesn't show: whether each watched totem's buff is found on you |
| `/ecp totem big <size>` / `small <size>` | Icon size for your totems / other Shamans' totems |
| `/ecp totem ants combat \| always \| off` | Red running border when the buff is missing |
| `/ecp totem tremor [seconds]` | Tremor pulse display on/off, or set the time between pulses |
| `/ecp totem mineall` | Always show all of your own totems, or only watched ones |
| `/ecp totem bar` | Turn Track Totems on/off |

**Maelstrom Weapon: `/ecp maelstrom ...` (or `/ecp mw ...`)**

| Command | What it does |
| --- | --- |
| `/ecp maelstrom toggle` / `splash` | Bar on/off / `MAELSTROM READY` alert on/off |
| `/ecp maelstrom alert <1-5>` | Number of stacks that triggers the alert |
| `/ecp maelstrom sound <sound>` | Alert sound (plays at the "Alert at" stack count) |
| `/ecp maelstrom look bar \| lightning` | Bar or lightning art |
| `/ecp maelstrom width <80-500>` | Bar width |

Settings are saved per account in `EnhanceChamyPackDB`.

## Development

The source lives in this repository. To test changes, copy the `.toc` and `.lua` files into
`World of Warcraft\_forever_\Interface\AddOns\EnhanceChamyPack\` and `/reload`.
Restart the game instead of using `/reload` when you add, rename or remove a file, because the game only rereads the TOC at startup.
In a copied (unpackaged) folder the version shows as `@project-version@`; the packager fills in the real version.
[BugSack](https://www.curseforge.com/wow/addons/bugsack) with BugGrabber is recommended for catching Lua errors.

### Releasing

1. Add the new version's notes to `CHANGELOG.md` and commit.
2. Tag the version and push the tag:
   ```
   git tag v1.8.1
   git push origin v1.8.1
   ```
3. GitHub Actions runs the [BigWigs packager](https://github.com/BigWigsMods/packager). It replaces `@project-version@` in the TOC with the tag, builds the zip, attaches it to a GitHub Release and uploads it to CurseForge.

## License

[MIT](LICENSE)
