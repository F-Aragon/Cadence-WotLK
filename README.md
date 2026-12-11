# Cadence Cooldown Tracker

Group/raid cooldown tracker for **World of Warcraft 3.3.5 (WotLK)**. It shows who has which cooldown ready, as bars (and, with an optional module, as icons).

Many customization options: multiple zones, each with its own spells to track, choose whether the spells reset after a boss kill or wipe, add custom cooldowns, and many more.

![Bars with the effect bar running](docs/bars.png)

## Features

- **Bars per player and spell**, grouped in zones you can place anywhere. A spell that is ready shows **R**; otherwise the time left.
- **Effect bar (gold):** while the effect of a spell lasts (Bloodlust, Pain Suppression, Misdirection window...), the bar shows who cast it, on whom, and the real remaining time. The target also stays on the bar during the cooldown.
- **Talent-aware:** reads the talents of the group (LibGroupTalents) so a spell only shows if the player has it, and cooldown reductions are applied.
- **Several zones**, each with its own spells, look and position; export / import of the whole setup.
- **Role filter:** show each cooldown only for the roles that cast it (DPS / Tank / Heal).
- **Click actions** on a bar: whisper the player, say it in raid, send an on-screen alert.
- **Cooldown reset** for servers that reset everything: detects it with the server message (Whitemane module), DBM, or by comparison.
- **Communication** with other Cadence users, Method Raid Tools and BLT Raid Cooldowns. A **cooldown alert** (sound, text, icon, position) tells a player to use a spell, and a WeakAura export shows it to players who do not have the addon.
- Custom cooldowns, per-spell editing, **profiles with export / import**, English and Spanish interface.

![Configuration window with zones](docs/zones.png)

## Modules

| Folder | What it is |
|---|---|
| `Cadence` | The addon (bars, configuration, communication). Required. |
| `Cadence_Whitemane` | Optional. Resets the bars when the server announces a boss kill or a wipe. |
| `Cadence_Icons` | Optional. Shows the cooldowns as icons, free or anchored to the party / raid frames (Blizzard, ElvUI). Experimental. |

## Icons module (optional, experimental)

`Cadence_Icons` shows the same cooldowns as small icons, one per player and spell, for party and raid.

- **Free or anchored:** place all the icons in one spot you can drag, or anchor one row per player beside their group frame (Blizzard party frames and raid pullouts, or ElvUI). A player whose frame is not found is shown in the free spot.
- **Shared with Cadence:** the tracked spells, the role filter, the cooldowns, the effect bars, the click actions and the profile (it can use its own lists if you prefer).

![Icons next to the party frames](docs/icons.png)

Configuration is under **Icons** in `/cad`; `/cadicons` toggles the icons (`demo`, `lock`, `unlock`, `reset`, `on`, `off`). Its settings are saved in the profile, like the rest of Cadence. Requires `Cadence`.

## Profiles, export and import

Every setting lives in a **profile**: the zones, spells, roles, look, click actions, cooldown reset rules, the Communication options and (if installed) the Icons settings. A profile can be copied, renamed and shared as a text (`CAD2:`).

- **Export:** tick what you want, copy the text and send it. The tree follows the configuration window (Spells, Bars, Cooldown reset, Communication, Icons, Zones). Positions on screen are separate items and start unticked.
- **Import:** paste the text, press Read, tick what you want. Zones are added as new zones, or into a new profile. Items that need a module you do not have installed are shown in grey and are skipped.
- **Copy settings from...** another profile uses the same tree.

![Export tree](docs/export.png)

## Commands

`/cad` configuration · `/cad test` test bars · `/cad cdreset` reset all cooldowns · `/cad reset` recenter the window · `/cadalert` on-screen alerts · `/cadicons` icons module.

## Links

- Discord: https://discord.gg/9TyTnZZ8vZ
- GitHub: https://github.com/F-Aragon/Cadence-WotLK

## Credits and license

Inspired by Method Raid Tools, BLT Raid Cooldowns and the Merfin Raid Cooldowns WeakAura. Libraries: LibStub, CallbackHandler, LibSharedMedia, LibTalentQuery, LibGroupTalents (see `THIRD_PARTY_NOTICES.txt`).

Copyright (C) 2026 Chupanki. GPL v3 with additional terms; see `LICENSE.txt` and `NOTICE.txt`.
