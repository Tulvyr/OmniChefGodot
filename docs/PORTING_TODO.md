# OmniChef port to Godot: to-do list

This is the master checklist for moving OmniChef from Python (`MasterFileOmniChef`) into this Godot
project. Tick items off as they're done.

Items from the user's feature list are tagged **[A1]**, **[R7]** and so on. Section 2 maps every tag to
the step that builds it, so nothing gets lost. Before each step starts we ask detail questions; the
open ones are listed per step.

**Working rules**

- Typed GDScript.
- Tests in gdUnit4, run with `.\run_tests.ps1`.
- One git commit per finished piece.
- The Python project is read-only reference: we port the rules that still fit and redesign the rest.

---

## 1. Steps

### Step 0: Project setup

- [x] Create the Godot 4.8 project with a placeholder main scene.
- [x] Start the local git repo.
- [x] Write the editor guide (`docs/EDITOR_GUIDE.md`).
- [x] Move the project to `C:\Users\ckell\Desktop\Godot Stuff\OmniChefGodot` (2026-12-12).
- [x] Connect GitHub: `https://github.com/Tulvyr/OmniChefGodot`, branch `main`.
- [x] Install gdUnit4 6.2.0, with a test runner (`run_tests.ps1`) and a smoke test
      (`tests/test_smoke.gd`). Version 5.0.3 didn't work with Godot 4.8.
- [x] Create the `data/` folder and copy every Python JSON data file into it, sorted by area (see
      section 3). 48 files; `tests/test_data_files.gd` checks that each one parses.
- [x] Pull the RPG data that's written inside Python code into JSON: items, enemies, classes,
      constants, gear perks and consumables.
  - `tools/export_rpg_data.py` writes 13 files into `data/rpg/`, one per Python module. Each key
    is a Python constant name, so every value can be traced back to its source. Run it again if the
    Python data changes.
  - The files are `constants`, `items`, `enemies`, `creatures`, `class_passives`, `gear_perks`,
    `consumables`, `loot`, `progression`, `character`, `battle`, `battle_ai` and `regeneration`.
  - The gear perk list itself was already in `rpg_tables.json`.
  - `tests/test_rpg_data.gd` checks that the files agree with each other: every class has a passive
    and stat weights, every enemy type has a template, and loot only drops known consumables.
  - Not exported: True Words code (that's its own step), and the enemy AI behaviours, which are code
    rather than data.

### Step 1: Shared character model and RPG data

- [x] Data loader: read `res://data` JSON and check it, so a bad file gives a clear error.
- [x] Seeded random numbers, so the same seed gives the same results (port `rng.py`).
- [x] **One character model for the player, Adventurers and Champions [S1].** Port `character.py`:
  - primary and secondary stats;
  - levels and progression;
  - class passives.
- [x] Add **Leadership** as the sixth secondary stat [S2].
- [x] Move **Renown** into the character model as a status, not a spendable stat [S3].
- [x] Classes, skills and techniques.
- [x] Items, equipment, gear perks, consumables and loot.
- [x] Enemies and creatures.
- [x] Rebuild the key stat and level tests from the Python suite as gdUnit4 tests.

**Answered (2026-12-12):**
- **Leadership** is the sixth secondary stat. In your words: "leadership is meant to be used in army
  battles where if a large number of units is killed by a certain attack that troop will have a
  chance to flee. Having a higher leadership score lowers this chance." So it's a morale stat for
  step 4 army battles.
- **Renown** is a status, not a stat you spend.
- Neither is a priority yet.
- Leadership is raised by putting free stat points into it, like strength or luck.
- Every commander has a Leadership score. A troop's flee check uses the **highest Leadership in its
  army** (details in step 4).

**Decided (2026-12-12, your OK on all five):**
1. Port the Python stats and formulas as-is: 5 primary and 6 secondary stats (Leadership is the
   sixth), primaries rolled 1 to 6 at the start, and the same HP, mana and damage maths. Tune later.
2. Gear can roll Leadership, but only on helmets, necklaces and capes (the `back` slot). Leadership
   does nothing in party fights for now; it's for armies.
3. Leadership replaces the Champions' separate "command" rating. Their other ratings (scouting,
   administration and so on) stay until step 8.
4. Everyone has Renown: the player, Adventurers and Champions. It's earned, never spent, and uses
   the six ranks Unknown, Recognized, Respected, Renowned, Famous, Legendary. It's separate from noble
   titles (Commoner up to King or Queen).
5. True Words magic becomes its own step, 3b, after the 12x12 test fight.

**Done (2026-12-12), 122 gdUnit4 tests passing.** Smaller choices made while building it:
- Class Leadership weights for gear rolls: Paladin 1.4; Fighter and Bard 1.3; Cleric 1.1; Journeyman,
  Barbarian, Ranger and Shaman 1.0; Druid, Magus, Oracle and Summoner 0.9; Artificer, Monk,
  Occultist, Sorcerer, Witch, Warlock and Wizard 0.8; Rogue 0.7.
- Enemies have Leadership 0, so their stats match the Python game exactly.
- A Leadership skill gives no move in party fights.
- New gear perk **Attuned (Leadership)**: helmet, necklace and back only, like Leadership itself.
- Random rolls follow the same rules as Python but aren't the same rolls (Godot's dice differ).
- Waiting for later steps: True Word skill books in loot and the True Words effects on hits (3b);
  making custom items by hand (DM tools, step 10); pets.

### Step 2: Hex grid core (shared by both battle sizes)

- [x] Hex grid code: neighbouring tiles, distance, line of sight and pathfinding.
- [x] Chess-style tile labels: letter for the column, number for the row (A1, Q13) [B5].
  - [x] Party grid: A–L × 1–12, so `M14` is rejected [B3][B5].
  - [x] Army grid: A–Z × 1–26 [B2][B5].
- [x] Only one occupant per tile: troop, Champion, Adventurer, player or enemy [B4].
- [x] Movement goes through neighbouring tiles, up to the unit's speed per turn [B6]. The default
      speed is 1 [B7].
- [x] Melee reaches neighbouring tiles only [B8].
- [x] Ranged attacks reach up to 4 tiles [B9].
- [x] Thorough tests, since everything in steps 3 and 4 builds on this.

**Decided (2026-12-13, your "All yes"):**
1. Pointy-top hexes in offset rows: every other row is shifted half a tile to the right. Labels are
   chess-style, letter = column and number = row. Labels outside the map are rejected. Inside, the
   code uses axial/cube coordinates for neighbours and distance.
2. Terrain matters. **Blocking** tiles can't be entered and block line of sight. **Rough** tiles
   cost 2 movement. The terrain rules live in data (`data/hexgrid/`), not in code.
3. One occupant per tile.
4. Movement goes through neighbouring tiles up to the unit's speed (default 1). Pathfinding counts
   movement cost. **Zone of control:** entering a tile next to an enemy ends movement.
5. Melee reaches neighbouring tiles only. Ranged reaches up to 4 tiles and needs line of sight:
   blocking terrain blocks it, units don't.
6. In a turn a unit may move, then attack. Attacking ends its turn; no moving after attacking.

**Done (2026-12-13), 165 gdUnit4 tests passing.** Smaller choices made while building it:
- Row 1 is the top row on screen; the shifted rows are 2, 4, 6 and so on.
- Units can walk through allies but not through enemies, and can only stop on an empty tile.
- A unit that starts its turn next to an enemy may walk away.
- A unit that hasn't moved yet can always take one step, even onto rough ground costing more than
  its speed. Otherwise speed-1 units could never cross rough ground. (`ALWAYS_ONE_STEP` in
  `data/hexgrid/hex_rules.json` turns this off.)
- A line of sight running exactly along the edge between two tiles is clear if either side is.
- Only enemies can be attacked.
- Turn actions (move, then attack, attack ends the turn) are in `HexTurn` now; damage waits for step 3.
- Debug view: `scenes/hexgrid/hex_grid_debug.tscn` (see EDITOR_GUIDE).

### Step 3: Party combat on 12×12 (the test slice)

- [x] Port the RPG battle rules to the grid [B1]:
  - turn order;
  - abilities;
  - status effects;
  - barriers, binding and stuns;
  - weapons and shields.
- [x] Enemy AI on the grid (port `battle_ai.py` and add movement and positioning).
- [x] Playable battle scene:
  - hex map;
  - unit tokens;
  - showing move and attack range;
  - clicking to move and attack;
  - turn and HP display.
- [x] Battle results feed back into the character: XP, injuries, loot.
- [x] **Checkpoint:** you play it and judge the feel before we go further. (Played; the Attack
      button now always waits for you to pick a target.)

**Decided (your answers: "1) no d20, 60% Sense + 40% Agility. 2-6) yes"):**
1. **Turn order:** no d20 roll. Initiative = 0.6 × Sense + 0.4 × Agility (+ any gear initiative
   bonus), worked out once when the battle starts. The weights live in data. Ties go to higher
   Agility, then higher Sense, then a seeded coin flip. Units act one at a time in that order.
2. **Speed:** characters (heroes and enemies in this fight) have speed 3, set in data. Troops keep
   the default of 1 for step 4. Armour and Agility speed changes wait until later.
3. **A turn:** move first, then one action: attack, skill or technique, item, or defend. Any
   action ends the turn.
4. **Fleeing:** only from a tile on the map's edge, using the Python flee chance. The battle ends
   "escaped" when every surviving party member has fled.
5. **Control:** you control every party member; only enemies use the AI. The AI is the Python
   `battle_ai.py` plus movement: melee fighters close in, ranged ones keep their distance, and
   they focus weak targets.
6. **Test fight:** your character plus 2 companions against 3-5 goblin-type enemies. The party
   starts on rows 11-12 and the enemies on rows 1-2, with a seeded scatter of rough and blocking
   tiles. Every unit's start is guaranteed to be reachable.

**Built, waiting for your checkpoint. 215 gdUnit4 tests passing.** Smaller choices made while
building it:
- The code is in `systems/battle/`: `BattleUnit` (a hero or enemy in the fight), `BattleRules`
  (turn order and chance formulas), `PartyBattle` (turns and actions), `BattleAI` and `TestFight`.
  The screen is `scenes/battle/party_battle.tscn`, now the main scene (F5).
- Sense is a secondary stat that starts at 0, so for new characters Agility decides turn order
  until Sense is raised.
- Reach on the grid: melee hits the next tile; bows and crossbows reach 4 tiles with line of sight;
  enemy spells (Arcane Bolt, Daze, Mend) reach 4 (`SPELL_RANGE`); potions on an ally and guarding
  reach the next tile (`SUPPORT_RANGE`). Sweep hits every opponent in weapon reach.
- A bound unit can't move as well as not attacking or fleeing. Struggling is a simple stand-in
  (the binding weakens by the better of Strength and Will) until True Words arrive in step 3b.
  (Now the real rule: see step 3b.)
- True Words hooks are in place but unused: barrier, binding, invisible, stunned, and a hook where
  spell upkeep will tick each turn. (Barrier, binding and upkeep are in use since step 3b, part 1.)
- Dead and fled units leave the map, so their tiles free up.
- Injuries: party members at 0 HP when the battle ends are listed as injured. Champion wounds
  will hook onto that later.
- Loot is consumables only, like the Python battle; True Word skill books come with step 3b.
- The test fight is tuned so the party wins about 4 fights in 5 when the AI plays both sides
  (3 Standard goblins plus 2 Minions in the pool, 3-5 picked). You play better than the AI, so it
  may feel easy: change the ranks in `data/battle/test_fight.json` to make it harder.
- The player's character is called "Hero" in the test fight.

### Step 3b: True Words magic

True Words magic: casting, skill books and unique effects (about 280 KB of Python). Moved out of
step 1 so the 12x12 test fight comes sooner. Built together with the class redesign (below).

- [x] Read a spoken phrase as a spell: its words, effects, delivery, reach, duration, power and mana
      cost. 260 phrases give the same results as the Python engine.
- [x] One casting pipeline (`systems/true_words/spell_casting.gd`) with three places where an Exotic
      can change a spell: before pricing, before it lands, and afterwards (`spell_modifier.gd`).
- [x] Characters know True Words, and any class can cast the ones it knows.
- [x] Casting in the 12x12 battle: damage, healing, barriers and bindings, with upkeep, time limits
      and the real struggle rule.
- [ ] The other effects: control, perception, movement, transformation, creation, manifestation,
      mind, time, fate, space and utility. Until then those spells are refused and cost nothing.
- [ ] Cones, bursts, rings and walls as shapes on the hex grid.
- [x] A Cast button on the battle screen, with ready-made phrases, a preview and target picking. The
      test heroes know True Words: Hero Koth, Wren Shul, Brother Aldo Dral, Ash and Koth.
- [ ] Spells for the battle AI.
- [ ] Skill books: learning words, the limits on lineages, casting formulas, and books in loot.
- [ ] Unique effects (including invisibility).
- [ ] Casting in army battles and outside battle.

**Part 1 done (2026-12-17).** Choices made while building it:
- Reach follows the delivery: a "self" spell only reaches you, a touch the next tile, and everything
  else 4 tiles with line of sight. Spells can't be dodged, blocked or parried.
- Barriers and bindings don't stack; the stronger one stays.
- Barriers and bindings end when their caster falls or flees.
- Only barriers and bindings last. A "sustained" damage or healing spell happens once, with no upkeep.
- Every spell scales with Intellect until skill books bring their own formulas.
- Words are learned without limits until skill books arrive.
- An Exotic of any discipline can change spells, but none has to (decided 2026-12-17). No Exotic has
  its real rules yet.

### Class redesign

The plan and the design record are in `docs/class_redesign/`. Phases 1 to 3 go with step 3b.

- [x] Data files for disciplines, classes, subclasses, Exotics, Class Signatures, Path Ultimates and
      Class Ultimates (`data/rpg/class_path/`), with a validator that runs at startup and in the tests.
- [x] Characters follow a class path (`ClassPath`) with level gates at 1, 5, 10, 20, 30 and up to 90.
      Journeyman, Ranger and Rogue are gone as classes; Rogue is still an enemy type.
- [x] Old saves are refused with a clear message.
- [x] Exotic hooks in the True Words pipeline (step 3b).
- [ ] Review the 20 subclass and Exotic pairs the validator lists, and write the 57 Path Ultimates.
- [ ] Real rules for the 18 Class Signatures (the Fighter's is done). Then delete `data/rpg/class_passives.json`: it holds the
      old passives as temporary stand-ins, because three battle rules still rest on them.
- [x] Shared combat rules (`data/battle/combat_core.json`): one reaction a round, opportunity attacks,
      Surge, the four Exotic resource archetypes, announced attacks, temporary effects, pushes, shapes.
- [x] The Fighter, playable to level 50 (`data/battle/abilities.json`, `BattleAbilities`): four maneuvers,
      Flow, Counterforce, Presence, the four Path Ultimates and Hundred Techniques.
- [x] Spellshape changes a True Word's delivery: focus, line, cone or burst.
- [ ] Colin approves or changes the Fighter drafts (all rules and numbers in those two files).
- [ ] Rules for the other 17 classes, the other Exotics and their ultimates. Resonances built so far:
      Weapon Savant with Flow, Field Marshal with Presence.
- [ ] Designs and rules for the Artifact to Divine tiers (refused as "not in the game yet").
- [x] Character sheet (`scenes/character/character_sheet.tscn`): stats, HP, mana, level, XP, title,
      gear, skills, True Words and the class path, with choosing a tier and spending free points.
- [x] A testing-only bar that adds levels, only when the game runs from the editor.
- [ ] Change gear and cast out-of-battle spells from the character sheet.
- [x] The battle AI minds opportunity attacks, announced attacks and Challenge, uses its own announced
      attacks, and plays Fighters on auto battle.
- [ ] The plan's full AI: utility scoring and intelligence tiers. Auto battle doesn't cast True Words, and
      ignores Shove, Reposition, weapon switching and two Finishers.
- [ ] Update `data/champions/champion_character_generation.json`, which still uses old class names
      (with step 8).

**Done so far (2026-12-17), 411 gdUnit4 tests passing.** Choices made while building it:
- The design record has 32 Exotics; the plan says 33. The data follows the record.
- Mechanic tags are a first draft. So are the Class Signatures and Class Ultimates; only the Fighter's
  have battle rules. 53 of the 57 Path Ultimates are placeholders.
- Surge is one meter: 100 pays for the Path Ultimate and 200 for the Class Ultimate, once a battle each.
- An opportunity attack uses the same reaction as Counterforce, so a fighter gets one or the other.
- "A maneuver with every action" became: each maneuver once a turn, since a turn has one action.
- Presence has no Finisher, so its users fill Surge more slowly.
- A stun and a daze are still the same thing: the next turn is lost.
- Scout uses the old Ranger's Keen Eye as its stand-in passive, and the average of Ranger's and
  Rogue's gear weights. Quick Study and Envenomed Blades are gone.
- Choices on the path are permanent; changing your mind (respec) is an open question.
- Picking a class settles the discipline. An Exotic doesn't need a subclass first.
- Test-fight heroes and trained commanders get their class directly, even below level 10.
- Free points are set aside first and only spent on Confirm. Class path choices ask once, then they're
  final.
- The sheet can't be opened from the world map while a battle is waiting, so its preview stays right.

### Real-time combat prototype (branch `prototype/action-combat`)

- [x] One Fighter against three goblins in a 3D arena, Dark Souls style (`scenes/action/`).
- [x] Colin played it: "It feels great."
- [x] Swing speed, stagger and blocking from stats, weapon kinds, and a testing panel to try them.
- [x] Art style test: cel shading, ink lines, palette, sky and scenery on placeholder shapes.
- [ ] Choose character models and animations, add sound, then redesign classes, True Words and companions for it.

### Step 4: Armies and army combat on 26×26

- [x] Troop types from `troops.json`, `troop_lineages.json` and `troop_progression.json`, each with:
  - unit count, with some types bigger than others (archers have far more units than cavalry) [R9];
  - rarity;
  - cost;
  - training time.
- [x] Assemble armies from troops [R1]:
  - a commander and at least 2 troops are required [R2];
  - 15 slots [R6];
  - each hero (Champion, Adventurer or player) takes 1 slot [R6];
  - several heroes may share one army [R5].
- [x] Commanders can be a Champion, an Adventurer, the player, or a generic commander trained at any
      military building [R3].
- [x] Generic commanders give bonuses tied to the building that trained them; an archery-range
      commander boosts archer damage [R4].
- [x] Champions act like Total War lords [C2]:
  - strong single units;
  - special abilities;
  - army-wide buffs;
  - they gain XP.
- [x] Every troop and commander has its own HP bar [R7].
- [x] Damage kills a share of a troop's units [R8], and injured troops fight weaker [R10].
- [x] **Fleeing [S2]:** a troop that loses 50% or more of its units to a single attack may flee.
  - Higher Leadership lowers the chance. The check uses the highest Leadership in the army, and
    every commander has a Leadership score.
  - Flee chance = `flee_base_chance` × H ÷ (H + Leadership), and never below `flee_min_chance`.
    H is `flee_leadership_half_point`.
  - Starting values, all in `data/army/army_rules.json` so you can tune them:
    - `flee_loss_threshold` 0.5: one attack must kill at least half of the troop's units.
    - `flee_base_chance` 0.5: a 50% chance to flee with no Leadership.
    - `flee_leadership_half_point` 100: 100 Leadership halves the chance.
    - `flee_min_chance` 0.05: the chance never drops below 5%.
  - Examples: 0 Leadership gives 50%, 50 gives 33%, 100 gives 25%, 300 gives 12.5%.
  - Why a curve and not a flat amount per point: each level gives 1 free point. A flat 1% per point
    would hit the floor at 45 Leadership, which made higher scores pointless. The curve keeps every
    point useful, the same way Resilience and armour work in the Python game.
- [x] Dead commanders and troops are removed from the army [R11].
- [x] Healing comes from commander abilities or from being stationed in a town [R12].
- [x] Refill losses at a town that can train that troop type at equal or higher rarity. The cost and
      time are a share of the full price, matching the share of units lost (25% lost means 25% of the
      cost and time) [R13].
- [x] The army battle scene on the 26×26 grid uses the step 2 rules [B2].
- [x] Army upkeep.
- [ ] **Checkpoint:** you play the army battle and judge the feel before step 5.

**Decided (your "all yes" to the 7 step 4 questions):**
1. **Troops:** a troop is one regiment. It takes 1 army slot and stands on 1 hex. How many soldiers
   it has depends on its type and is set in data: roughly archers 120, infantry 80, cavalry 40.
2. **Troop stats:** a troop combat table in data, by role and tier (basic, professional, elite):
   HP per soldier, damage, armour, reach (melee, or ranged up to 4) and speed. `troops.json`,
   `troop_lineages.json` and `troop_progression.json` keep the costs, rarity and training time.
3. **Speed:** infantry and archers 2, cavalry 4, siege and very heavy troops 1. The default of 1 is
   the fallback. All of it is in data.
4. **Commander dies:** the next hero in the army takes command, and the army's Leadership becomes
   the highest left. With no hero left, the army is leaderless: it fights on with Leadership 0 and
   afterwards can only march home until it gets a new commander (a flag that step 5 enforces).
5. **Skipped and NPC battles:** the same grid battle runs in the background with the AI playing
   both sides.
6. **Heroes:** every hero (Champion, Adventurer, player) gets their own token with their own stats
   and skills, and gives the whole army a small buff (a data setting). Champions act like Total War
   lords: strong single units with abilities and army buffs, and they gain XP.
7. **Test battle:** your commander and 6 troops against a goblin warband on the 26×26 grid, played
   with F5.

**Built, waiting for your checkpoint.** Smaller choices made while building it:
- The code: `systems/army/` has `TroopCatalog` (troop types), `TroopState` (a regiment),
  `ArmyState` (an army), `ArmyCommanders` (generic commanders), `FleeCheck` and `ArmyLogistics`
  (healing, refills, upkeep). `systems/battle/` has `ArmyBattle`, `ArmyFighter`, `ArmyAI` and
  `TestArmyFight`. The screen is `scenes/battle/army_battle.tscn`; F5 now opens a battle menu
  (`scenes/battle/battle_menu.tscn`) with both test battles.
- Troop types: every troops.json role is sorted into a combat type in
  `data/army/troop_combat.json`: infantry (80 soldiers, speed 2), archers (120, speed 2, reach 4),
  cavalry (40, speed 4), flyers (20, speed 4), sappers (60, speed 1), siege (20, speed 1, reach 4)
  and beasts (10, speed 1). Tier sets HP and damage per soldier and armour; a lineage's quality
  bonus raises HP and damage.
- Combat: a regiment hits with its standing soldiers × damage per soldier, less the target's
  armour, ±15%. Extras: role bonuses (spears +50% on cavalry, light and shock cavalry +30% on
  archers), a cavalry charge (+30% after moving 2+), hitting back at 50% when struck in melee,
  archers at half strength with an enemy next to them, Defend takes 60%.
- Heroes: their own stats, weapon and skill. A hero's hit on a regiment ×4 (they cut down several
  soldiers); only 12% of a regiment's strength reaches a hero. Each standing hero gives their
  army +5% damage (player, Champion), +3% (Adventurer) or 0 (generic commander, who instead gives
  +15% to the troops their building trains, +20% for siege). Heroes can Rally (heal a regiment
  within 3 tiles by 15% of its full HP, never past where it started the battle; every 3 rounds).
- Turn order (changed after you played it): heroes by 60% Sense + 40% Agility; each army's
  regiments act right after its first hero to act, by type (cavalry 6, archers 4, infantry 3, ...);
  an army with no hero left goes at the end of the round; ties settled by a seeded roll. Worked out
  each round and again when a hero falls. (Heroes leading armies will be much higher level later.)
- Items (your request after playing it): heroes can use potions and other consumables in the army
  battle, the same as in the party fight, on themselves or a hero on the next tile. My choice:
  items work on heroes only, never on regiments (Rally brings soldiers back). The AI and heroes on
  standing orders drink when badly hurt. Your Hero carries a potion and a bandage, the Warchief
  two potions, and the goblin archers went from 85% to 92% size to keep your win rate near 7 in 10.
- Auto battle and standing orders (your request after playing it), in both battles: Auto battle
  (button or A) hands your side to the AI and back; Orders on a selected unit: Hold, Guard area
  (radius 3, in battle_grid.json), Target (ends when the target is gone) and Kite (ranged only).
  The rules are in `systems/battle/unit_orders.gd`, and both AIs follow a unit's order first, so
  auto-resolve can use them later.
- Fleeing regiments leave the field but stay in the army. Wiped-out regiments and fallen heroes
  are removed from the army after the battle [R11].
- Losses: 40% of a regiment's lost soldiers are wounded (they heal in a town at 25% of the
  regiment's size a day; heroes heal 50% of their HP a day) and the rest are dead (refill).
- Refills: a pure rule taking the town as `{"buildings": {...}, "troop_qualities": {...}}`. It
  needs the troop's building at the level its tier needs and the troop's quality or better; it
  costs the training cost and time × the share that died. Paying and waiting are step 5's job.
- Upkeep: each regiment's daily food, copper and crystals from troops.json (per regiment), plus
  2,000 copper a day for each generic commander.
- Retreat: the whole army leaves; each regiment loses `retreat_casualty_percent` (5%).
- A battle that reaches 60 rounds ends as a stalemate.
- XP: the winners' standing heroes share 1 XP per enemy soldier lost, plus Elite-rank XP for each
  enemy hero who fell.
- Auto-resolve: `TestArmyFight.auto_resolve(army_a, army_b, seed)` plays the same battle with
  the AI on both sides (about 1-2 seconds).
- The test battle is tuned so your army wins about 7 in 10 when the AI plays both sides
  (the goblin archers are 92% size).

### Step 5: World map

- [x] Hex world map like Civ 6 [W1], with terrain types [W2] built from the existing biomes and
      resource nodes.
- [x] World generation (port `world.py` and `world_generation.json`) on hexes, with a minimum
      distance between towns [W3]. Plain-language write-up: `docs/WORLD_GENERATION.md`.
- [x] Moving armies and parties across the map, with travel costs by terrain [W9]. Port `travel.py`
      and `flight.py`.
- [x] Map camera, picking things on the map, and town and army markers.
- [x] Game clock and time passing (port `clock.py`). The town events in `time_runtime.py` come
      with the towns in step 6.
- [x] Fog of war.
- [x] Hostile armies meeting: play the 26×26 battle or auto-resolve, with the auto-resolve result
      shown before you choose.
- [x] The leaderless "march home only" rule from step 4.
- [ ] **Checkpoint:** you play the world map and judge the feel before step 6.

**Smaller choices I made (say if you want any changed):**
- The map doesn't wrap from east to west yet (the research suggested it; easy to add later).
- Your party can't fight yet: it walks, sees and explores. Party fights, and visiting ruins,
  dungeons and camps, come with step 9.
- Warbands use the step 4 test armies (`test_army_fight.json`), and your army and party are the
  step 3 and 4 test ones. Saving the world comes with step 10.
- A warband that gets within 4 hexes of your army marches at it; otherwise it goes back to its
  camp. A beaten warband is removed; a beaten or retreating army of yours falls back one hex.
- Your army heals at home (its home town), a day's worth per turn.
- The F key on the map lifts the fog, as a testing aid.

**Decided (your answers to the 5 step 5 questions):**
1. **Map size:** much larger than Civ's. Sizes in data: Small 96×60, Standard 128×80 (the
   default), Large 160×100, Huge 200×125. Generated like Civ VII and the PerfectWorld script:
   tectonic plates, elevation, temperature, wind and rainfall, biomes, rivers and lakes, features,
   resources, then towns. Research in `docs/research/WORLD_MAP_RESEARCH.md`.
2. **Time:** turn-based like Civ: End Turn = 1 day, not real time.
3. **Movement:** movement points per day; hills, forest and wetlands cost 2. Mountains can be
   crossed but take an extra day for heroes and parties and 3 extra days for armies. Water can't be
   crossed except by flyers. All costs in data.
4. **Fog of war:** you see around your towns, armies and parties; explored land stays revealed.
5. **Battles on the map:** when hostile armies meet you choose Fight (the 26×26 battle) or
   Auto-resolve. The battle is simulated once first, and its result (the winner and every
   regiment's and hero's dead, wounded and fled) is shown on the choice panel. Auto-resolve
   applies exactly that result.

### Step 6: Towns, districts and the economy

- [ ] Towns are made of districts, each on its own hex [W4].
- [ ] Every town starts with a government district, and has only one [W5].
- [ ] The 11 district types [W6]: government, residential, agricultural, industrial, commercial,
      cultural, religious, military, arcane, alchemical, maritime.
- [ ] Placement rules [W7]:
  - industrial goes on a ranch, mine or forest;
  - agricultural needs farmable land;
  - residential must be within N tiles of the government district;
  - rules for the rest still to be decided.
- [ ] Each building belongs to a district type, and new buildings fill the types that have none yet
      [W8].
- [ ] City management on the world map [W9].
- [ ] Port the economy:
  - resources, materials and population;
  - construction and its quality;
  - upkeep and treasury;
  - processing recipes and crafting;
  - research;
  - herb beds;
  - town levels.
- [ ] Trade between towns.

**Open questions:**
- Placement rules for every district.
- What N is for residential.
- Can districts be moved or demolished?
- Do districts have their own levels?

### Step 7: Adventurers, NPC parties and NPC towns

- [ ] Adventurers are NPCs with classes, items and skills, like the player [A1].
- [ ] Adventurers found towns or already rule them [A2], using NPC town growth and build AI.
- [ ] Champions and Adventurers can join the player's party, or form their own NPC parties that act on
      the world map [A3].
- [ ] Adventurers can have their own Champions [A4].
- [ ] NPC town growth and build AI (port `town_growth.py`, `npc_build_ai.py` and `npc_town_runtime.py`).
- [ ] Diplomacy between towns and factions.
- [ ] Warfare: declaring war, conquest, occupation, raids.
- [ ] Governance, succession and elections (port `governance_runtime.py` and `champion_elections.py`).
- [ ] World events.

**Open questions:**
- How Adventurers decide things: found a town, join the player, go adventuring.
- How many Adventurers exist at the start, and do new ones appear?

### Step 8: Champions overhaul

- [ ] Rename the old word "councillor" to "Champion" and "council" to "champion council". Government
      types ("merchant council", "elder council") keep their names.
- [ ] Every Champion has a building type and a military type that follow from their class or classes,
      and these decide which buildings they can work in [C5].
- [ ] Place a Champion in one or more buildings to boost that building and the town [C1]:
  - work buildings (blacksmith, mine) raise production or quality [C6];
  - military buildings (archery range) give faster training, lower upkeep or bonus stats [C6].
- [ ] The building bonus applies only while the Champion is in the town [C7].
- [ ] A player or Adventurer can put a Champion in charge of a conquered vassal town [C3].
- [ ] **Champion cap** [C4]:
  - every town has a Champion limit;
  - your cap is the sum of the 3 highest limits among the towns you hold;
  - so towns with limits 10, 9, 8 and 7 give 27.
- [ ] Recruiting: guild, tavern and tokens, kept or reworked.
- [ ] Decide what stays from loyalty, ties and bonds, legend and feats, ambitions, retirement, captives
      and occupation. Port it slimmed down, with a single model of what a Champion wants.

**Open questions:**
- Does placing a Champion in a building conflict with being in an army or party?
- Where does each town's Champion limit come from (town level, districts)?
- What happens to Champions over the cap after losing a town?

### Step 9: Location maps and exploration

- [ ] Walkable maps for dungeons, cities, buildings and outdoors, with free 8-direction movement like
      Stardew Valley [L1].
- [ ] Moving between the world map and location maps.
- [ ] Dungeons and their rewards, encounters (which lead into step 3 battles), kill drops.
- [ ] Outposts, missions and strategic missions.

### Step 10: Saving, DM tools and release

- [ ] Save and load, using versioned save files.
- [ ] DM tools and the DM API, ported alongside each system and gathered here into a DM screen.
- [ ] Main menu, settings and new game setup.
- [ ] Windows export (a single `.exe` build).

---

## 2. Feature list coverage

| Tag | Feature (from the user's list) | Step |
|---|---|---|
| A1 | Adventurers are NPCs with classes, items and skills like the player | 7 |
| A2 | Adventurers create, or have created, towns | 7 |
| A3 | Champions and Adventurers join the player's party or form NPC parties | 7 |
| A4 | Adventurers can have their own Champions | 7 |
| C1 | Champions placed in one or more buildings boost that building and the town | 8 |
| C2 | Champions work like Total War lords: strong units, abilities, army buffs, XP | 4 |
| C3 | A Champion can be put in charge of a conquered vassal town | 8 |
| C4 | The Champion cap is the sum of your 3 highest town limits | 8 |
| C5 | Every Champion has a building type and a military type that follow from their class | 8 |
| C6 | Work buildings raise production or quality; military buildings raise training, upkeep or stats | 8 |
| C7 | The building bonus applies only while the Champion is in town | 8 |
| R1 | Armies are assembled from troop types | 4 |
| R2 | An army needs a commander and at least 2 troops | 4 |
| R3 | A commander can be a Champion, Adventurer, the player or a generic commander | 4 |
| R4 | Generic commanders give bonuses from the building that trained them | 4 |
| R5 | Several heroes can share an army | 4 |
| R6 | 15 army slots; each hero takes 1 slot | 4 |
| R7 | Every troop and commander has its own HP bar | 4 |
| R8 | Damage kills a share of a troop's units | 4 |
| R9 | Troops have set unit counts that differ by type | 4 |
| R10 | Injured troops lose combat strength | 4 |
| R11 | Dead commanders and troops leave the army | 4 |
| R12 | Healing from commander abilities or from stationing in a town | 4 |
| R13 | Refills cost a share of the full price, at a town of equal or higher rarity | 4 |
| B1 | RPG combat works like army combat | 3 |
| B2 | Army battles on a 26×26 hex grid | 2, 4 |
| B3 | Party battles on a 12×12 hex grid | 2, 3 |
| B4 | One occupant per tile | 2 |
| B5 | Tiles labelled letter + number; labels outside the map are rejected | 2 |
| B6 | Move through neighbouring tiles, up to the unit's speed | 2 |
| B7 | Default speed is 1 tile | 2 |
| B8 | Melee reaches neighbouring tiles only | 2 |
| B9 | Ranged attacks reach up to 4 tiles | 2 |
| W1 | Hex world map like Civ 6 | 5 |
| W2 | Terrain types | 5 |
| W3 | Minimum distance between towns | 5 |
| W4 | Towns are made of one-hex districts | 6 |
| W5 | Every town starts with exactly one government district | 6 |
| W6 | The 11 district types | 6 |
| W7 | Each district needs suitable land | 6 |
| W8 | Buildings belong to district types; new buildings fill the gaps | 6 |
| W9 | The world map is used for moving armies and managing cities | 5, 6 |
| L1 | Walkable location maps with 8-direction free movement | 9 |
| S1 | One stat system for the player, Adventurers and Champions | 1 |
| S2 | Leadership added as the sixth secondary stat; lowers the chance troops flee | 1, 4 |
| S3 | Renown moved into the RPG stats | 1 |

---

## 3. Where the data lives

All game data lives in one place: **`res://data/`**, which is the `OmniChefGodot\data` folder. It's
sorted by area:

| Folder | What goes there |
|---|---|
| `data/rpg/` | Class path, items, enemies, gear perks, consumables, RPG tables, True Words |
| `data/army/` | Troops, troop lineages and progression, army and combat rules, warfare |
| `data/world/` | World generation, biomes and terrain, travel, flight, world events |
| `data/town/` | Buildings, districts, resources, materials, processing, population, economy, upkeep, research, town levels, outposts |
| `data/npc/` | NPC content, NPC build AI, NPC town growth |
| `data/champions/` | All the `champion_*.json` rules |
| `data/encounters/` | Encounter generation and outcomes, dungeon rewards, missions |

The Python project stays where it is, unchanged, as the reference.
