# Roll Call, Godot port

A Godot 4.5 port of the web game in `play/rollcall/`: the hub, Battle, Ranked and Endless,
with the same heroes, rules, numbers, art and animations as the web version.

## Run it

1. Install Godot 4.5 or newer (standard build, no .NET needed).
2. Open `godot/rollcall/project.godot` and press Play.

The project is portrait, 390 x 844 base size, and stretches to taller or wider screens.
Progress is saved to `user://rollcall_save.json`.

## What is ported

| Area | State |
| --- | --- |
| 18 heroes with stats and skills, 9 monsters with their traits | Ported. Battle logic follows the web build line for line. |
| Scoring (13 combos) and boost percent | Ported, covered by `tests/sim.gd`. |
| Battle: 3 hearts, comeback pick, showdown, arena rivals, trophies and arenas | Ported. |
| Ranked: rating, seven leagues, bonuses, league floors, season table, monthly rollover, rewards | Ported, covered by `tests/save_test.gd`. |
| Endless: monster waves, bosses every fifth wave, carried health, no revives, Mend, milestones | Ported, covered by `tests/modes_test.gd`. |
| Rival AI: draft valuation, dice holds by expected value, boost targeting | Ported. Its dice turn is shown roll by roll. |
| Collection: cards, levels (+10% a level), deck of six, mastery and titles | Ported. |
| Economy: gold, gems, chests, daily deals, dice skins, pass, daily and weekly quests, trophy road | Ported. Gem packs, the premium pass and ad chests are simulated, as on the web. |
| Hub: Play, Heroes, Shop, Ranked and Pass tabs; quests, trophy road, profile and help sheets | Ported, laid out for Godot rather than copied pixel for pixel. |
| Characters: rigged parts, elbow and wrist, attack / awakening / victory animations | Ported. Art is exported from the web build as images. |
| Scenes: one per arena, plus the graveyard for Endless | Ported as still backdrops. |
| Effects and sound | Hit sparks, rings, heal pillars, confetti, screen shake; sounds are synthesised from the web recipes. |
| Phones | Safe-area padding, the Android back button, a short vibration on heavy hits. |

## Differences from the web build

- Friend matches are not ported. The web build uses a browser peer-to-peer library; Godot needs its own networking for that.
- Scenes are still images: the web build's drifting weather and foreground props that sit in front of units are not animated here.
- Awakening effects are shared (a pillar of light and a ring) instead of one bespoke effect per hero. The awakening animations themselves are per hero.
- Rival heroes in the last arena are level 3. The web build reads past the end of its level table there, which this port does not copy.
- The save file is separate from the web game's browser storage; progress does not carry over.

## Layout

```
project.godot        engine settings and autoloads
main.tscn            the only scene; every screen is built in code
scripts/
  data.gd            autoload Data: loads data/game.json, scoring helpers
  save.gd            autoload Save: the save file and every rule that changes it
  sfx.gd             autoload Sfx: synthesised sound effects
  ui.gd              autoload UI: colours, buttons, icons, badges, sheets, chest opening
  match_state.gd     rules of a match or Endless run and the rival's decisions (no rendering)
  battle.gd          the auto-battle simulation (no rendering); emits events
  character.gd       rigged character node and animation player
  main.gd            the match screen: HUD, arena, action tray, results
  hub.gd             everything between matches
  fx.gd              particle effects
  die.gd, unit_bar.gd  small custom controls
  tray_parts.gd      scorecard icons, round hero heads and roll pips for the dice tray
data/game.json       heroes, monsters, combos, animations and rig pivots, exported from the web build
data/meta.json       arenas, quests, pass, ranked and Endless tables, exported from the web build
art/chars/<id>/      body parts per character, plus full.png for cards
art/scenes/          arena backdrops
fonts/               Germania One and Nunito (SIL Open Font License, see the licence files)
tests/               headless tests and an on-screen autoplay that saves screenshots
tools/               how the art and data were exported (needs the web build's test page)
```

## Checks

```
godot --headless --path . --import
godot --headless --path . res://tests/sim.tscn          # 40 simulated matches + scoring checks
godot --headless --path . res://tests/save_test.tscn    # economy, ranked and season rules
godot --headless --path . res://tests/modes_test.tscn   # Endless waves and collection levels
godot --path . res://tests/autoplay.tscn -- /tmp/shots  # taps through the hub, then plays all three modes
godot --path . res://tests/tray_shots.tscn -- /tmp/tray  # the dice tray in each state, with four and six heroes
```

The autoplay uses its own save file, sends real pointer events for a first pass over the buttons,
and then drives the rest by calling the screen's functions.

## Android and iOS

A debug APK has been exported from this project (Godot 4.5 templates, arm64 and 32-bit ARM,
package `com.studio067.rollcall`, debug key); it has not been run on a device yet.
For your own builds the usual Godot steps apply: install the export templates
from the editor, add an Android or iOS export preset, set the package name and signing keys,
and export. `export_presets.cfg` is ignored by git on purpose because it can hold key paths.
For a store release the simulated purchases and ad chests need real billing and ad plugins.
