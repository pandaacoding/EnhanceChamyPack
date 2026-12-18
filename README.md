# Enhance Chamy Pack

An Enhancement Shaman HUD for **WoW: Forever** (retail client, interface 16001 / 16002).

Type `/ecp` in game to open the settings window.

## Features

- **Attack warnings**: blinking `NOT ATTACKING`, `TOO FAR` and `WRONG WAY` text, with an optional sound.
- **Swing timer** bar.
- **Cooldown tracker**: countdown, a "ready soon" warning, then a glow, sound and splash when the spell is ready. Drag spells from your spellbook onto the Cooldowns box, or use `/ecp cd add`.
- **Buff bar** that highlights totem buffs and any buffs you choose to watch.
- **Totem tracker**: an icon for each totem you care about (Windfury, Grace of Air, Strength of Earth, Mana Spring, ...). It lights up with a clock sweep while you have the buff, turns grey when you don't, and in combat a red light runs around the border. Your own totems are shown large; other Shamans' totems in your group are shown smaller with their name.
- **Maelstrom Weapon bar** with a `MAELSTROM READY` alert and optional sound.
- **Clearcasting** (Elemental Focus) alert.
- **Windfury proc** sound and `WINDFURY!` flash, for both Windfury Weapon and Windfury Totem procs.

Characters that are not Shamans get only the totem tracker.

## Required setup: Cooldown Manager "Tracked Buffs"

In combat, WoW: Forever hides buff information from addons. Blizzard's own **Cooldown Manager** can still see those buffs, so this addon reads them from the Cooldown Manager's icons. For this to work you need to add these buffs to the Cooldown Manager's **Tracked Buffs**:

1. Open the Cooldown Manager settings (Options > Gameplay Enhancements > Cooldown Manager, or the Edit Mode Cooldown Manager window).
2. Under **Tracked Buffs**, add **Maelstrom Weapon**.
3. Also add the **totem buffs** you want tracked in combat (for example Windfury Totem, Grace of Air, Strength of Earth, Mana Spring).

The Cooldown Manager bars or icons can be placed out of the way, but they must be enabled.

Without this step, the Maelstrom bar and totem tracker still work out of combat but can't see these buffs in combat. Full Maelstrom stacks are still detected in combat, because the addon checks whether Lightning Bolt is free and instant.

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
| `/ecp test` | Preview everything |
| `/ecp toggle` | Turn the attack warnings on/off |
| `/ecp ooc` | Warn before combat starts |
| `/ecp swing` | Show a green `ATTACKING` while you are attacking |
| `/ecp timer` | Turn the swing timer on/off |
| `/ecp splash` | Turn the blinking READY alerts for skills on/off |
| `/ecp warnsound <sound>` | Sound for NOT ATTACKING / TOO FAR |
| `/ecp buffs all \| totems \| off` | What the buff bar shows |
| `/ecp watch <buff>` / `/ecp unwatch <buff>` | Highlight a buff on the buff bar, or stop highlighting it |
| `/ecp scale <0.5-3>` | Scale of the whole HUD |
| `/ecp reset` | Reset positions and settings (your tracked spells are kept) |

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
| `/ecp totem raid` | Include the whole raid, not just your party |
| `/ecp totem big <size>` / `small <size>` | Icon size for your totems / other Shamans' totems |
| `/ecp totem ants combat \| always \| off` | Red running border when the buff is missing |
| `/ecp totem mineall` | Always show all of your own totems, or only watched ones |
| `/ecp totem bar` | Turn the totem tracker on/off |

**Maelstrom Weapon: `/ecp maelstrom ...` (or `/ecp mw ...`)**

| Command | What it does |
| --- | --- |
| `/ecp maelstrom toggle` / `splash` | Bar on/off / `MAELSTROM READY` alert on/off |
| `/ecp maelstrom alert <1-5>` | Number of stacks that triggers the alert |
| `/ecp maelstrom sound <sound>` | Sound at full stacks |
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
