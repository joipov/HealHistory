# Heal History

An icon strip of the healing spells you just cast. The newest icon is the heal **Litany of Light** remembers: the next heal refunds mana only if its name is different.

Target client: World of Warcraft **Forever**, release client (`_forever_`, `## Interface: 16001`). The old Forever beta (`_classic_beta_`) uses the same TOC and game type.

## Features

- A horizontal or vertical row of recent healing-spell icons, newest at the saved point. Older heals grow away from it, so that last-heal icon does not jump.
- Only healing spells you cast. Failed and interrupted casts never stay. Channel ticks do not add extra icons. Ranks of the same spell share a name, matching Litany of Light.
- Heals are recognized by their English names and spell text. On a non-English client most heals are not shown.
- Every icon has a 1 px black outline. A heal still casting is 75% opacity and desaturated. When it finishes it goes to 100% opacity and full color. Older heals snap to 50% opacity, still in color.
- **Lock position**, **X**, **Y**, **Grow**, **Icon size**, **Icons shown**, **Icon spacing**, **Icon zoom**, **Opacity**, **Fade time**, **Casting opacity**, **Previous heal opacity**, **Animation**, **Outline size**, and **Outline color**. Turn **Lock position** off to drag the strip. Sample icons show where it will sit until a real heal is on screen. Type **X** and **Y** on the mover or in settings. Right-click it to lock.
- Defaults: 5 icons. Older heals drop after 10 seconds. A sixth icon on the strip drops the oldest. The newest finished heal stays until a newer one finishes.
- One minimap launcher, via LibDBIcon when present, otherwise a built-in button. On by default. The addon compartment and `/hh` open settings.

## Commands

| Command | Effect |
| --- | --- |
| `/hh`, `/healhistory` | Open the settings panel |
| `/hh unlock` | Toggle the drag area |
| `/hh reset` | Restore settings to defaults |
| `/hh test` | Show sample healing icons |
| `/hh debug` | Toggle debug chat |
| `/hh help` | List these commands |

## Files

Loaded in TOC order; modules communicate only through the shared `ns` table.

| File | Concern |
| --- | --- |
| `Database.lua` | SavedVariables defaults and validation |
| `Heals.lua` | Spell-name identity and which spells count as heals |
| `Display.lua` | Icon strip, fade, drag position |
| `Events.lua` | Successful and pending healing casts, login line |
| `MinimapButton.lua` | LibDBIcon launcher or built-in button, addon compartment |
| `Profile.lua` | Settings export and import as a string |
| `Options.lua` | Settings panel, slash commands |

## Development

The repository lives outside the game folder; the AddOns entry is a
directory junction to it:

```
mklink /J "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\HealHistory" "E:\Development\Joipov\HealHistory"
```

The same link works under `_classic_beta_` if the old beta client is still installed.

Static checks (no game client needed):

```
luacheck .            # .luacheckrc: Lua 5.1, explicit WoW globals
luajit tests/run.lua  # or: lua5.1 tests/run.lua
```

LuaLS uses `.luarc.json` and Ketho's WoW API annotations. The repo-local
`.annotations/` folder declares the Forever secret-value helpers those
annotations lack.

`assets/` is release media for CurseForge and Wago (screenshots, and a logo
when one exists). The game does not load it, and it is not part of the addon
zip. Do not delete it during cleanup.

Local zip, with the addon folder at the root, written to `.release/`:

```
powershell -File package.ps1
```

Releases: push an annotated tag (`git tag -a 1.0.0 -m "1.0.0"`). The
`Package and release` workflow runs BigWigsMods/packager, which reads the game
version from the TOC and the manual changelog from `CHANGELOG.md`.
