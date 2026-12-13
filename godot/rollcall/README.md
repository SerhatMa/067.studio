# Roll Call, Godot port

A Godot 4.5 port of the web game in `play/rollcall/`. This is the first milestone: one Battle
match against the rival, using the same heroes, rules, art and animations as the web version.

## Run it

1. Install Godot 4.5 or newer (standard build, no .NET needed).
2. Open `godot/rollcall/project.godot` and press Play.

The project is portrait, 390 x 844 base size, and stretches to taller or wider screens.

## What is ported

| Area | State |
| --- | --- |
| 18 heroes with stats and skills | Ported. Battle logic follows the web build line for line. |
| Scoring (13 combos) and boost percent | Ported, covered by `tests/sim.gd`. |
| Match rules: 3 hearts, comeback pick, showdown | Ported. |
| Rival AI: draft valuation, dice holds by expected value, boost targeting | Ported. |
| Characters: rigged parts, elbow and wrist, attack / awakening / victory animations | Ported. Art is exported from the web build as images. |
| Battle scenes | Backdrops for all six are exported. The match uses Mushroom Glade for now. |
| Match screens: draft, dice, infuse, ready, battle, result | Ported with a simpler look. |

## Not ported yet

- Home hub: collection, deck building, chests, shop, pass, quests, trophy road, profile, mastery.
- Ranked (rating, leagues, season table) and Endless (monster waves). Monster art and data are already exported.
- Saving. Nothing is written to disk yet.
- Sound, haptics, particle effects, weather in scenes, hero info sheets, tapping heroes on the field.
- The rival's dice turn shown step by step (it rolls instantly behind the scenes).
- Friend matches.
- Hero levels from the collection (every hero fights at collection level 1).

## Layout

```
project.godot        engine settings
main.tscn            the only scene; the screen is built in code
scripts/
  data.gd            autoload: loads data/game.json, scoring helpers
  match_state.gd     rules of a match and the rival's decisions (no rendering)
  battle.gd          the auto-battle simulation (no rendering); emits events
  character.gd       rigged character node and animation player
  main.gd            screens, flow, and reactions to battle events
  die.gd, unit_bar.gd  small custom controls
data/game.json       heroes, combos, animations and rig pivots, exported from the web build
art/chars/<id>/      body parts per character, plus full.png for cards
art/scenes/          arena backdrops
fonts/               Germania One and Nunito (SIL Open Font License, see the licence files)
tests/               headless simulation and an on-screen autoplay that saves screenshots
tools/export_from_web.js   how the art and data were exported (needs the web build's test page)
```

## Checks

```
godot --headless --path . --import
godot --headless --path . res://tests/sim.tscn          # 40 simulated matches + scoring checks
godot --path . res://tests/autoplay.tscn -- /tmp/shots  # plays a match on screen, saves screenshots
```

## Android and iOS

Not exported or run on a device yet. The usual Godot steps apply: install the export templates
from the editor, add an Android or iOS export preset, set the package name and signing keys,
and export. `export_presets.cfg` is ignored by git on purpose because it can hold key paths.
