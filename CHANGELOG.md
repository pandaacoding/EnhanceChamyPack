# Changelog

## v1.8.0

First release tracked in git. Features in this version:

- Blinking `NOT ATTACKING` / `TOO FAR` / `WRONG WAY` warnings with an optional sound.
- Swing timer bar.
- Cooldown tracker with countdown, "ready soon" warning, and glow, sound and splash when ready. Spells can be added by dragging them from the spellbook or with `/ecp cd add`.
- Buff bar with totem buffs and watched buffs highlighted.
- Totem tracker: lit icons with time left while you have the buff, grey icons with a red running border in combat when you don't. Other Shamans' totems in your group are shown smaller with their name.
- Maelstrom Weapon bar with a `MAELSTROM READY` alert. In combat it reads the buff from Blizzard's Cooldown Manager (Maelstrom Weapon must be in Tracked Buffs), and detects full stacks by Lightning Bolt being free and instant.
- Clearcasting (Elemental Focus) alert.
- Windfury proc sound and `WINDFURY!` flash for Windfury Weapon and Windfury Totem procs. These are detected from spell events, because the combat log isn't available to addons on WoW: Forever.
- Settings window (`/ecp`) and slash commands.
- Non-Shaman characters get only the totem tracker.
- Handles WoW: Forever's hidden ("secret") combat values safely.

Not yet tested in real combat.
