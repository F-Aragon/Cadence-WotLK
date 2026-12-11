# Cadence Cooldown Tracker

Group/raid cooldown tracker for **World of Warcraft 3.3.5 (WotLK)**. It shows who has which cooldown ready, as bars (and, with an optional module, as icons).

Many customization options: multiple zones, each with its own spells to track, choose whether the spells reset after a boss kill or wipe, add custom cooldowns, and many more.

<p align="center"><img src="docs/zones.png" alt="Configuration window with zones"></p>

## Features

- **Bars per player and spell**, grouped in zones you can place anywhere.
- **Effect bar:** shows who cast a spell, on whom, and the time left, even during the cooldown.
- **Talent-aware:** cooldown reductions are applied and spells only show for players who have them.
- **Role filter** and **click actions** (whisper, say in raid, on-screen alert).
- **Cooldown reset** for servers that reset everything (Whitemane module, DBM or comparison).
- **Communication** with Cadence, Method Raid Tools and BLT Raid Cooldowns users.
- **Profiles** with export / import. English and Spanish.

<p align="center"><img src="docs/bars.png" alt="Bars with the effect bar running"></p>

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

<p align="center"><img src="docs/icons.png" alt="Icons next to the party frames"></p>

Configuration is under **Icons** in `/cad`; `/cadicons` toggles the icons (`demo`, `lock`, `unlock`, `reset`, `on`, `off`). Its settings are saved in the profile, like the rest of Cadence. Requires `Cadence`.

## Profiles, export and import

Every setting lives in a **profile**: the zones, spells, roles, look, click actions, cooldown reset rules, the Communication options and (if installed) the Icons settings. A profile can be copied, renamed and shared as a text (`CAD2:`).

- **Export:** tick what you want, copy the text and send it. The tree follows the configuration window (Spells, Bars, Cooldown reset, Communication, Icons, Zones). Positions on screen are separate items and start unticked.
- **Import:** paste the text, press Read, tick what you want. Zones are added as new zones, or into a new profile. Items that need a module you do not have installed are shown in grey and are skipped.
- **Copy settings from...** another profile uses the same tree.

<p align="center"><img src="docs/export.png" alt="Export tree"></p>

## Commands

`/cad` configuration · `/cad test` test bars · `/cad cdreset` reset all cooldowns · `/cad reset` recenter the window · `/cadalert` on-screen alerts · `/cadicons` icons module.

## Links

- Discord: https://discord.gg/9TyTnZZ8vZ
- GitHub: https://github.com/F-Aragon/Cadence-WotLK

## Credits and license

Inspired by Method Raid Tools, BLT Raid Cooldowns and the Merfin Raid Cooldowns WeakAura. Libraries: LibStub, CallbackHandler, LibSharedMedia, LibTalentQuery, LibGroupTalents (see `THIRD_PARTY_NOTICES.txt`).

Copyright (C) 2026 Chupanki. GPL v3 with additional terms; see `LICENSE.txt` and `NOTICE.txt`.
