# Changelog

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
