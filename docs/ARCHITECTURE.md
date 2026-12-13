# How the OmniChef Godot code is organized

This is the plan for where code goes and how the pieces talk to each other. It's written to be read
by a designer, not only a programmer. The aim: you can always guess where something lives, and every
game rule can be tested without opening a game window.

## 1. The big idea: three layers

Every system (characters, hex grid, armies, towns...) is split into three layers.

| Layer | What it is | Where | Can it see the screen? |
|---|---|---|---|
| **Data** | Numbers and lists: troop stats, class passives, flee chances. JSON files. | `data/<area>/` | No |
| **Rules** | Code that decides what happens: "this attack kills 40 archers", "this troop flees". | `systems/<area>/` | No |
| **Scenes** | What you see and click: hex map, unit tokens, HP bars, buttons. | `scenes/<area>/` | Yes |

The rules never touch the screen. Scenes never decide outcomes.

A scene only does two things:

- it **shows** the current state;
- it **passes your clicks** to the rules ("move unit to C4").

**Why this helps you:**

- **Tuning:** change a number in `data/` and it takes effect, with no code to edit.
- **Testing:** the rules can be tested in milliseconds without a window, the way the Python tests
  worked.
- **Changing the look:** a new battle screen, or proper art later, can't break the combat rules.
- **No duplicates:** auto-resolved battles (NPC against NPC, or a battle you skip) run the same rules
  with no scene at all, so they never drift apart from the battles you play.

## 2. Folder layout

```
OmniChefGodot/
  data/<area>/        JSON game data (already there: rpg, army, world, town, npc, champions, encounters)
  systems/<area>/     rules code, one folder per area
  scenes/<area>/      screens and visual pieces (.tscn and the script beside each one)
  tests/<area>/       tests, mirroring systems/ folder for folder
  autoload/           the 3 always-on helpers (section 4)
  addons/             plug-ins such as gdUnit4; never edited by hand
  tools/              helper scripts that aren't part of the game (Godot ignores this folder)
  docs/               these guides and the to-do list
```

The areas follow the steps in `PORTING_TODO.md`:

| Area folder | What it holds | Step |
|---|---|---|
| `core` | shared basics: data loader, seeded random numbers, small helpers | 1 |
| `character` | the one stat model for the player, Adventurers and Champions; classes, items, gear, enemies | 1 |
| `hexgrid` | hex tiles, A1-style labels, distance, paths, range | 2 |
| `battle` | turn-based combat on the hex grid, for both party and army battles | 3, 4 |
| `army` | troops, armies, slots, commanders, refills, fleeing | 4 |
| `world` | the world hex map, terrain, travel, the game clock | 5 |
| `town` | districts, buildings, economy, research | 6 |
| `npc` | Adventurers, NPC parties and towns, diplomacy, war | 7 |
| `champions` | Champion placement, the Champion cap, loyalty | 8 |
| `locations` | walkable maps, dungeons, encounters | 9 |
| `save` | saving and loading | 10 |
| `dm` | DM tools | 10 |

Party and army battles share one `battle` folder: the rules are the same, only the grid size
(12×12 or 26×26) and the units differ.

## 3. Naming

| Thing | Style | Example |
|---|---|---|
| Files and folders | lower case with underscores | `flee_check.gd`, `army_battle.tscn` |
| Classes (`class_name`) | each word capitalised | `FleeCheck`, `HexGrid`, `CharacterStats` |
| Functions and variables | lower case with underscores | `roll_flee()`, `highest_leadership` |
| Constants | all capitals | `MAX_LEVEL` |
| Signals (messages that something happened) | past tense | `troop_fled`, `unit_moved`, `turn_ended` |
| Tests | `test_` + the file they test | `systems/army/flee_check.gd` → `tests/army/test_flee_check.gd` |

All code is **typed GDScript**: every variable says what kind of value it holds. The project setting
turns untyped code into an error, so mistakes show up early.

## 4. The always-on helpers (autoloads)

An *autoload* is a script Godot starts with the game and keeps running, reachable from anywhere by
name. Every autoload can be reached and changed from anywhere, so too many of them turn into a
tangle. We keep it to three:

| Name | What it holds | Why it exists |
|---|---|---|
| `GameData` | all the JSON from `data/`, loaded once and checked at startup | So a broken data file gives one clear error at start, and no code reads files on its own. |
| `GameState` | the current game: characters, armies, towns, the clock, the random-number seed | This is exactly what gets saved, all in one place. |
| `EventBus` | a list of game-wide signals, such as `battle_ended` or `town_captured` | Lets distant systems react to each other without being wired together (section 5). |

**Random numbers** live in `GameState` as a seeded generator, so the same seed and the same choices
always give the same result. That makes tests repeatable and replays possible. Rules get the
generator handed in, instead of calling Godot's `randi()` directly.

## 5. How the pieces talk

Three rules:

1. **Calls go down:** a scene calls the rules ("attack this troop"), and a system calls the smaller
   systems it's built from.
2. **Signals go up:** when the rules change something, they send a signal ("troop fled"), and any
   scene showing that thing updates itself. Rules never call scenes.
3. **The `EventBus` is only for news between systems** that don't own each other. For example, a
   battle ending changes town morale and Champion loyalty.

**Example: an army battle kill causes a flee check**

1. You click "Attack" on the battle screen. The scene `scenes/battle/army_battle.tscn` calls
   `battle.attack(attacker, target)`. It only passes the click on; it decides nothing.
2. The battle rules (`systems/battle/`) work out the damage. In this example the target troop loses
   60% of its units.
3. The battle asks the army rules: `FleeCheck.roll(troop, army, rng)`. 60% is over
   `flee_loss_threshold` (0.5), so it rolls. The rule takes the army's highest Leadership and reads
   the flee numbers from `GameData`.
4. The troop flees. The battle emits `troop_fled(troop)`.
5. The battle screen hears `troop_fled`: it plays the retreat and greys out the token.
6. At the end, the battle emits `battle_ended` on the `EventBus`. The Champions system hears it and
   updates loyalty, without the battle code knowing that Champions exist.

Steps 2 to 4 run the same way in a test or an auto-resolved battle. There's just no screen
listening.

## 6. Saving

- Everything that changes during play lives in **plain state objects** inside `GameState`, such as
  `CharacterState`, `ArmyState` and `TownState`. Scenes and nodes don't hold game state, so nothing
  is lost when a screen closes.
- Each state object can turn itself into a dictionary (`to_dict()`) and back (`from_dict()`).
- A save file is `GameState` as one dictionary, written as JSON. It has a **version number**, so an
  older save can be upgraded when the game changes, the way the Python saves worked.
- Write the JSON with full precision, `JSON.stringify(data, "", true, true)`; the default keeps
  only about 15 digits. Even then Godot's JSON reader can be off in the very last digit
  (1.9500000000000002 reads back as 1.95), so rules never compare saved decimals for exact equality.
- Data from `data/` is not saved; only what changed is. So balance changes reach old saves too.

## 7. Where do I put X?

| I want to... | Put it in |
|---|---|
| change a number (troop HP, flee chance, building cost) | the JSON file in `data/<area>/` |
| add a new troop type, item or class | a new entry in the matching `data/` JSON file |
| change how something is decided (a damage formula, AI behaviour) | a script in `systems/<area>/` |
| change how something looks (colours, layout, tokens) | the scene in `scenes/<area>/` |
| add art or sounds later | `assets/<area>/` (made when we have some) |
| add a test | `tests/<area>/test_<file>.gd` |
| write down a design decision | `docs/PORTING_TODO.md`, or a new doc in `docs/` |

If you're not sure, ask Claude. Moving a file later is easy if you do it inside Godot's FileSystem
dock (see `EDITOR_GUIDE.md`).
