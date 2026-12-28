# Changelog

## 1.0.4

Failed casts and the settings reset behave, and profile strings are read as data.

### Fixed

- Importing a profile string only reads data now. Before, a pasted string ran as Lua code.
- X and Y boxes in settings always change their own setting. Blizzard reuses settings rows between addons, so a box could write to another row's setting.
- The X and Y numbers follow the mover while you drag it.
- **Reset settings** applies every change at once.
- A failed cast no longer plays the slide animation again for the heal before it.
- With one icon, a new cast no longer pushes out the last finished heal.

### Changed

- Turning the addon off clears the strip.

### Removed

- Internal helpers that nothing used.

## 1.0.3

Maintenance release. Nothing changes in play.

### Changed

- The release build uses the current GitHub checkout action.

## 1.0.2

The strip no longer redraws every frame while older heals wait to fade.

### Changed

- Older heals keep a constant opacity until **Fade time** runs out, so the strip now sleeps until then. During the fade only the opacity changes. It looks the same.

### Removed

- Internal helpers that nothing called.

## 1.0.1

The X and Y settings rows no longer break the Blizzard settings list.

### Fixed

- Pixel offset rows create the settings callback handles Blizzard expects, so opening settings no longer errors.

## 1.0.0

First release.

### Added

- Icon strip of healing spells you cast, newest at a saved point.
- 1 px black outline on every icon. A heal still casting is 75% opacity and desaturated. When it finishes it is 100% opacity and full color. Older heals snap to 50% opacity.
- Icons shown, fade time, casting opacity, previous-heal opacity, and outline size and color are settings. Older heals drop after 10 seconds, oldest first, at most 5.
- Lock, X, Y, grow, size, count, spacing, zoom, opacity, fade, and animation settings.
- `/hh`, `/hh unlock`, `/hh test`, `/hh reset`.
- Minimap button, addon compartment, and profile export/import.
