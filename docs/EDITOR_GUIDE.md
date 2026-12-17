# How to open and use OmniChef in the Godot editor

This guide is for you, the designer. Claude writes most of the code. You open the project, play it,
change numbers and report what feels wrong. You don't need to know how to program to follow it.

## 1. Get Godot running

1. Open `C:\Users\ckell\Desktop\Godot Stuff`. Godot is already unzipped there.
2. Open the **folder** called `Godot_v4.8-stable_win64.exe`. It's named like the program, but it's a
   folder that holds the program.
3. Inside you'll find two programs:
   - `Godot_v4.8-stable_win64.exe`: **the one you use.** It opens the editor.
   - `Godot_v4.8-stable_win64_console.exe`: the same editor plus a black text window that shows extra
     messages. It's handy when something crashes; otherwise ignore it.
4. Double-click the first one. Godot doesn't install anything; the `.exe` *is* the program.
   - If Windows shows "Windows protected your PC", click **More info**, then **Run anyway**. That
     happens because the file came from the internet.
5. Optional: right-click the `.exe` and choose **Pin to Start** or **Show more options → Pin to
   taskbar**, so you can find it later.

## 2. Open the OmniChef project

Godot starts in the **Project Manager**, a list of your projects.

**The first time:**

1. Click **Import**.
2. Browse to `C:\Users\ckell\Desktop\Godot Stuff\OmniChefGodot` and pick the file
   `project.godot`.
3. Click **Import** (or **Import & Edit**). The editor opens.

**After that:** OmniChef stays in the Project Manager list. Double-click it to open.

The first opening takes a little longer, because Godot builds a hidden cache folder called `.godot`.
That's normal.

Press **F5** and the battle menu opens in its own window: pick the party fight (step 3) or the
army battle (step 4); see section 4. That confirms everything works.

**The hex grid debug view (step 2).** In the FileSystem panel, open `scenes/hexgrid/` and
double-click `hex_grid_debug.tscn`, then press **F6** (run this scene). You'll see the 12×12 party
grid with every tile labelled, a Hero (H) and a Goblin (G):
- Blue tiles are where the Hero can move this turn (speed 3). Click one to move there.
- Brown tiles are rough ground (cost 2 movement); dark tiles are blocked.
- A yellow ring around the Goblin means the Hero can attack it. Click the Goblin to attack (melee
  next to it, ranged up to 4 tiles with a clear view). Attacking ends the turn.
- Click any other tile to see its label, terrain, distance and whether the Hero can see it.
- **Enter** starts a new turn; **Space** switches to the 26×26 army grid and back.

It's only a test view of the rules, not the real battle screen; that comes in step 3.

## 3. A quick tour of the editor

| Area | Where | What it's for |
|---|---|---|
| **Workspace buttons** | Top middle (2D, 3D, Script, …) | Switch between the visual scene view, the code editor and the add-on store. OmniChef is 2D, so you'll mostly use **2D** and **Script**. |
| **FileSystem** | Bottom left | Every file in the project. `res://` means "the project folder". |
| **Scene** | Top left | The parts (called *nodes*) of whatever scene is open, in a tree. |
| **Inspector** | Right | The settings of the selected node or file. **This is where you tweak numbers.** |
| **Bottom panel** | Bottom (Output, Debugger, …) | Messages and errors. If something goes wrong, look here first. |
| **Play buttons** | Top right | Run the game. |

### Words you'll see

- **Node:** one building block, such as a sprite, a label, a button or a camera.
- **Scene:** a saved tree of nodes (a `.tscn` file). For example, the hex battle screen is one scene
  and a single unit token might be another.
- **Script:** code attached to a node (a `.gd` file, written in GDScript).
- **Resource:** a saved bundle of data (`.tres`), such as a character class or a troop type.
- **Main scene:** the scene that runs when you press Play.

## 4. Playing the game

| Key | What it does |
|---|---|
| **F5** | Run the whole game from its main scene. |
| **F6** | Run only the scene you have open. Useful for testing one screen, like a single battle. |
| **F8** | Stop the game. You can also just close the game window. |

The game opens in its own window. When you close it, you're back in the editor.

### The real-time combat test (a prototype)

This is only on the git branch `prototype/action-combat`. On the battle menu, pick **Real-time combat
test (3D)**: one level 3 Fighter you control against three goblins, in the style of Dark Souls. The
turn-based battles are unchanged.

| To | Do this |
|---|---|
| Move, look | **WASD**, mouse |
| Light attack | left click; click again for a chain of three |
| Heavy attack | **E**, or **Shift** + left click; slower, staggers most goblins |
| Block | hold right click; only from the front, and it costs stamina |
| Roll | **Space**; nothing can hit you for most of it |
| Sprint | hold **Shift** while moving |
| Lock on, change target | **Q**, mouse wheel |
| Pause | **Esc** (also when you switch to another window) |

- The green bar is **stamina**: attacks, rolls, sprinting and blocked blows use it. With none left you
  can't attack or roll, and a blocked blow breaks your guard.
- **Stats:** Agility makes swings faster (+1% per 2 points, at most +40%) and refills stamina faster.
  Vitality gives more stamina and HP. Strength hits harder, staggers more and makes blocking cheaper.
  Nothing changes the roll. Enemies get at most +15% speed, so their warnings stay readable.
- **Weapons:** daggers are quick but light, maces stagger more, greatswords and polearms are slow, long
  and heavy. Two-handers leave no room for a shield; blocking with the weapon stops about half the damage.
- **Trying builds:** press **Esc** for the brown testing panel. Its sliders and weapon list change your
  hero on the spot, healed, and stay for the next fight. It only appears when the game runs from the
  editor, like the level bar on the character sheet.
- A goblin's weapon **glows hot pink** before it strikes. Roll, block, or step out of the way, then hit back
  while it recovers. At most two attack at once.
- Every number is in `data/action/action_combat.json`: damage, stamina, roll timing, each attack's wind-up
  and recovery, and each goblin's speed and patience. HP, armour, weapons and critical hits come from the
  normal game. `DAMAGE_SCALE` is the quickest way to make it easier or harder.
- The rules are in `systems/action/`, the arena and figures in `scenes/action/`.

**The art style** (cel shaded, inked, low-poly) is in `scenes/action/look/`:

| To change | Edit |
|---|---|
| Any colour | `data/art/palette.json` |
| Bands of light, brush marks, rim light | `toon.gdshader` |
| Thickness and number of ink lines | `width`, `outline_at`, `crease_at` in `ink.gdshader` |
| Sky and clouds | `painted_sky.gdshader` |
| Sun, haze, bloom | `art_look.gd` |
| Pillars, trees, castle | `scenes/action/arena_scenery.gd` |

In code, `ArtLook.paint(ArtLook.color("red"))` makes a material in this style for any mesh. The ink lines
need Godot's Forward+ renderer, which the project uses.

### The party battle (step 3)

**F5** opens the battle menu (`scenes/battle/battle_menu.tscn` is the main scene for now); pick
**Party fight (12×12)**. Every battle screen has a **Menu** button (top right, and on the end
screen) that takes you back to the menu. The fight: your
party of three at the bottom of the 12×12 grid against 3-5 goblins at the top. Each fight has a
seed (shown top left); a new one is picked every time you start.

- **Turn order** runs along the top, the fighter acting now first. It's 60% Sense + 40% Agility,
  worked out once at the start. New characters have 0 Sense, so Agility decides at first.
- **Auto battle and Orders:** the same as in the army battle (see "Letting units act on their
  own" in the army battle section). Only heroes with a bow can Kite.
- **Your turn** (the glowing blue token): blue tiles are where you can still walk (3 tiles; rough
  ground costs 2; walking next to an enemy stops you). Click one to move. You can move in several
  hops.
- **Then one action**, which ends the turn:
  - **Attack:** click an enemy with a red ring. Pressing the Attack button first does the same: it
    always waits for you to click the enemy, even when only one is in reach. Swords and staffs reach the next tile; Wren's bow
    reaches 4 tiles if nothing dark (blocked) is in the way.
  - **Skill:** pick a combat skill from the list, then click a red-ringed enemy. Heavy Swing hits
    hard; Twin Shot fires twice; Second Breath heals Brother Aldo at once. Skills then cool down.
  - **Cast:** speak a True Word spell. Pick a ready-made phrase or type your own, and the panel shows
    its mana cost and what it does. A spell about yourself ("Dral heals me") goes off at once;
    otherwise click a ringed target. If it covers several, click each one, or press **Enter** to cast
    with fewer. Spells reach 4 tiles. A light blue ring is a barrier; crossed yellow bars mean bound.
    A Wizard with Spellshape also picks a shape in the panel; the tiles it covers light up as you point.
  - **Item:** pick a potion, then click yourself or an ally on the next tile (green ring).
  - **Defend:** half damage until your next turn, and a better shield block.
  - **Flee:** only from a tile on the map's edge. If everyone left standing gets away, the battle
    ends as "escaped".
  - **End turn:** do nothing more.
  - **Abilities:** what the hero's class, Exotic and ultimates can do, and why something isn't ready.
    Maneuvers and Presence come on top of your action. Finishers spend Flow and ultimates spend Surge.
  - **Walking away** from an enemy next to you lets it strike you, once a round. The hint says who would.
  - **Orange tiles** are about to be hit by a big enemy attack: leave before that enemy's next turn.
  - **Esc** cancels an Attack, Skill, Ability, Cast or Item choice.
- **Clicking a token** without attacking shows its HP, mana, skills and potions on the right.
- The **goblins** play themselves, with a short pause each. Melee goblins close in, the crossbow
  goblin keeps its distance, and they go for whoever is weakest that they can reach.
- On a token, the green bar is HP, a purple dot means bleeding, burning or poisoned, and a "z" means
  dazed (it loses its next turn).
- The **combat log** on the right lists every roll's result: hits, dodges, blocks, parries, crits.
- At the end you get Victory, Defeat or You escaped, with the XP, loot and injuries. **Restart**
  starts a new fight.

**Tuning the fight** (open the file, change a number, save, press F5 again):

| File | What's in it |
|---|---|
| `data/battle/test_fight.json` | the test fight: party level, gear quality, each hero's class, weapon, skill, potions and True Words, the goblin list (type, rank, crossbow), how many goblins, how much rough and blocked ground |
| `data/battle/test_fight_fighters.json` | the "Fighter trial (level 50)" on the menu: one Fighter of each Path and a Spellshape Wizard. Same layout, plus each hero's path, spare weapons and starting Surge |
| `data/battle/combat_core.json` | reactions, Surge, the Exotic resources, and the big announced attacks with who has them |
| `data/battle/abilities.json` | every Fighter maneuver, Finisher, Presence and ultimate, Counterforce and the spell shapes: names, text and numbers |
| `data/rpg/spell_phrases.json` | the ready-made phrases in the Cast panel |
| `data/battle/battle_grid.json` | turn order weights (`INITIATIVE_WEIGHTS`), speed (`UNIT_SPEED`), flee from the edge only, spell and item reach, how far ranged goblins like to stay |
| `data/rpg/battle.json` | combat numbers: crit, dodge, block and parry chances, defend, afflictions, skill moves, enemy techniques, flee chance |
| `data/rpg/battle_ai.json` | when the AI drinks potions, heals, guards or uses its tricks |
| `data/hexgrid/hex_rules.json` | terrain costs, melee and ranged reach |

### The army battle (step 4)

Pick **Army battle (26×26)** in the battle menu. Your army (blue, at the bottom) is your commander
"Hero" and 6 regiments: Swordsman, Spearman, Militia, two Archers and Scout Riders. Against you
(red, at the top) is a goblin warband: its Warchief, two Rabble, Axes, Spears, two Archers and
Wolf Riders.

- **Tokens:** a circle is a regiment; the number on it is how many soldiers are still standing,
  and the small letter above says what it is (I infantry, A archers, C cavalry). A diamond is a
  hero; a gold edge marks the army's commander. The green bar is HP. A grey "fled" ring marks
  where a regiment ran off the field.
- **Turn order** runs along the top. Heroes from both armies go by initiative (60% Sense + 40%
  Agility). Regiments have no stats of their own, so all of an army's regiments act right after
  that army's first hero to act: cavalry first, then archers, then infantry (the numbers are
  "initiative" under TYPES in `data/army/troop_combat.json`). The army's other heroes act at their
  own place. An army with no hero left has its regiments act at the end of the round. If the first
  hero falls, the regiments follow the next one.
- **Your turn** (the glowing token): blue tiles are where it can walk. Infantry and archers move
  2, cavalry 4, heroes 3; rough ground costs 2, and walking next to an enemy stops you.
- **Then one action:**
  - **Attack:** click a red-ringed enemy (or press Attack, then click). Infantry and cavalry hit
    the next tile; archers reach 4 tiles if nothing dark is in the way. A regiment you hit in
    melee hits back at half strength. Cavalry that moved 2 or more tiles first **charges** for
    30% more. Spears hit cavalry 50% harder.
  - **Skill** (heroes): Heavy Swing on an enemy in reach.
  - **Item** (heroes): a potion or bandage from the hero's pack, on themselves or on another hero
    of yours on the next tile (green ring). Items work on heroes only; to bring a regiment's
    soldiers back, use Rally. Your Hero carries a healing potion and a bandage; the Warchief has
    two potions. The AI (and a hero on a standing order) drinks one when badly hurt.
  - **Rally** (heroes): click a green-ringed regiment of yours within 3 tiles; some of its fallen
    soldiers get back up (15% of its full strength). Then Rally rests for 3 rounds.
  - **Defend:** the token takes less damage until its next turn.
  - **End turn:** do nothing more.
  - **Retreat:** your whole army leaves the field and loses 5% of its soldiers on the way. The
    battle ends as "You retreated".
  - **Esc** cancels an Attack, Skill or Rally choice.
- **Letting units act on their own** (works the same in the party fight):
  - **Auto battle** (button, or the **A** key) hands your whole side to the same AI the enemy
    uses. Press it again any time to take control back. Tokens on auto show a yellow "A".
  - **Orders...** gives the selected unit a standing order. Click one of your tokens first to
    select it (a white ring; you can do this even when it isn't your turn). While it has an order
    it plays its own turns, with a short pause so you can follow it. Its letter shows on the token:
    - **H Hold:** stays where it is; attacks an enemy in reach, otherwise defends.
    - **G Guard area:** guards the tile it stood on. It attacks enemies that come within 3 tiles
      of that spot, never leaving the area, and walks back to the spot when none are near.
      (The 3 is `GUARD_RADIUS` in `data/battle/battle_grid.json`.)
    - **T Target:** click an enemy after choosing it; the unit hunts that enemy every turn. When
      the enemy is gone the order ends and the unit waits for you.
    - **K Kite** (archers and other ranged units only): steps back from the nearest enemy and
      then shoots, so it keeps its distance.
    - **Manual** clears the order. An order also beats auto battle: a unit with one follows it.
- **How damage works:** a regiment hits with all its standing soldiers, so a battered one hits
  weaker. When one attack kills half or more of a regiment, it may **flee**: 50% with no
  Leadership, less with more (your Hero has 40 Leadership, so about 36%).
- **Commanders:** if your commander falls, the next hero takes command. With no hero left the
  army fights on with no Leadership, and afterwards it can only march home.
- **The end screen** shows Victory, Defeat, You retreated or Stalemate (after 60 rounds), each
  army's losses, who fled, the XP your heroes earned and who is gone from your army. Of the
  soldiers lost, 40% are wounded (they heal in a town) and the rest are dead (they need a
  refill from a town).

**Tuning the army battle:**

| File | What's in it |
|---|---|
| `data/army/troop_combat.json` | soldiers, speed, reach and turn order by troop type; HP and damage per soldier and armour by type and tier; role bonuses (spears on horses), charge, hitting back, hero strength, hero buffs, generic commanders, Rally, wounded share, XP |
| `data/battle/test_army_fight.json` | the test battle: both armies (heroes, regiments, sizes), where they stand, how much rough and blocked ground |
| `data/army/army_rules.json` | the flee chance and how Leadership lowers it |
| `data/army/troops.json` | every troop's role, tier, cost, training time and upkeep |
| `data/army/warfare.json` | `retreat_casualty_percent`, the share lost when retreating |

If you have the project open in the editor while Claude changes `project.godot`, Godot may ask to
reload it; pick **Reload**, or the main scene may go back to the old one.

### The world map (step 5)

Press **F5**, pick a size next to **New world map** (Standard is the default), and press it.
A new world is made from a random seed. While you play, **Continue world** in the menu brings you
back to it. Saving comes later.

- **Look around:** drag with the right or middle mouse button, or use WASD or the arrow keys. The
  mouse wheel zooms.
- **Select:** click your army (the blue **A**) or party (the blue **P**). **Tab** picks the next
  one.
- **Move:** click a hex to see the way there and how many days it takes. Click it again, press
  **Go**, or right-click it to set off. They walk what they can today and carry on by themselves
  on later days. **Go home** heads back to the home town, and **Stop** stays put.
- **End Turn** (or **Enter**) ends the day. Warbands (the red **W**) move first.
- **Hovering** over a hex shows what it is, who is there, and what it costs to enter.
- **Fog:** black is unexplored. Greyed-out land is explored but out of sight; warbands there are
  hidden. **F** lifts the fog to show the whole map (a testing aid).
- **Battles:** when your army and a warband meet, a panel shows exactly what auto-resolve would
  do. **Auto-resolve** fights that very battle. **Fight** opens the 26×26 battle with the same
  armies, and when it ends, **Back to the world map** settles it. The **Map** button at the top of
  that battle retreats, on your own turn.

| File | What's in it |
|---|---|
| `data/world/world_map.json` | map sizes and every number the world generator uses (land share, mountains, climate, rivers, towns, sites) |
| `data/world/world_travel.json` | movement per day, terrain costs, mountain days, flying, how far you see, warbands |

How the world is made, in plain words: `docs/WORLD_GENERATION.md`.

### The character sheet

Two ways in:
- **Character sheet (test hero)** in the menu opens a level 1 hero with no class. The hero keeps its
  levels and choices until you close the game. Change who it is in `data/rpg/test_character.json`.
- **Heroes (C)** on the world map shows every hero in your army and party, one tab each. If a battle
  is waiting, settle it first.

What's on it:
- **Left:** HP, mana, XP, title, Renown, money and stats. With free points, **+** sets a point aside;
  **Confirm points** spends them and **Undo** takes them back.
- **Middle:** equipment, bag, potions, skills and True Words. You can look, but not change gear here yet.
- **Right:** the class path. A locked tier shows the level that opens it. An open one has a **Choose**
  button: pick an option to read about it, then confirm. Choices are final.
- **Back** or **Esc** returns to where you came from.

**Adding levels (testing only).** When you run the game from the Godot editor (F5 or F6), an orange
bar on the sheet adds 1, 5 or 10 levels, or enough to reach the next unlock. It also works on your
world map heroes. The bar doesn't exist in an exported game, not even in a debug export, so players
can't reach it. The code is in `scenes/dm/level_tester.gd`.

## 5. Changing things safely

**Where things live:** `docs/ARCHITECTURE.md` explains how the project is organized. Game numbers
are in `data/`, the rules code in `systems/`, and what you see in `scenes/`. Its last section is a
"Where do I put X?" table.

**Numbers and settings**
- Select a node or a `.tres` file and change values in the **Inspector**.
- Press **Ctrl+S** to save. A `(*)` on a tab means it has unsaved changes.

**Game data**
- Balance data (troops, buildings, classes and so on) lives in `res://data/`, as `.json` text files
  sorted by area.
- Double-clicking a `.json` file opens it in Godot's text editor.
- The character and RPG numbers are in `res://data/rpg/`. The ones you're most likely to change:

  | File | What's in it |
  |---|---|
  | `constants.json` | stats, levels, HP and damage formulas, where Leadership can roll |
  | `items.json` and `rpg_tables.json` | gear: names, damage, armour, prices, rarity odds, gear perks |
  | `enemies.json` | the eight enemy types and their stat weights |
  | `consumables.json` and `loot.json` | potions and what enemies drop |
  | `class_path/classes.json` | the 18 classes: discipline, resource and the stats their gear favours |
  | `class_path/` (the other files) | level gates, disciplines, subclasses, Exotics, Class Signatures, Path Ultimates and Class Ultimates |
  | `test_character.json` | the test hero on the character sheet |
  | `class_passives.json` | the old passives, kept only until the Class Signatures have rules |
  | `true_words.json` | how a spoken True Word spell is read and priced (copied from the Python game, so it's best left alone) |

- The class path files are checked when the game starts and by the tests in `tests/character`. A wrong
  id or a missing field shows as a red error in the **Output** panel that names the entry. Don't
  change an `id` once it's in use; change the `name` instead.

- Run the tests after changing numbers (see section 6). A few tests check numbers against the Python
  game, so a deliberate balance change can make one fail; tell Claude and it updates the test.

**Code**
- Double-click a `.gd` file to open it in the Script workspace. Feel free to look around.
- If you change code, tell Claude what you changed, so nothing gets overwritten.

**Avoid these**
- **Don't move or rename files in Windows Explorer.** Do it in Godot's FileSystem dock (right-click →
  Rename / Move To…). Godot then fixes the links between files; Explorer doesn't, and scenes break.
- **Don't keep a file open with unsaved changes while Claude is working on it.** If Godot says a file
  changed on disk, pick **Reload** to get Claude's version, unless you meant to keep your own edits.
- The `.godot` folder is only a cache. Deleting it is safe, but the next startup will be slow.

## 6. Running the tests

The project uses **gdUnit4** for tests, the Godot version of the Python pytest suite.

- In the editor there's a **GdUnit** panel. Click its run-all button to run every test; green means
  pass, red means fail.
- Claude also runs the tests from the command line after every change, so you don't have to.

## 7. Undoing mistakes

The project is a **git** repository: a saved history of every change.

- A **commit** is a checkpoint saved on your computer. Claude makes one after each finished piece of
  work.
- A **push** uploads those checkpoints to GitHub, at
  <https://github.com/Tulvyr/OmniChefGodot>. That's your online backup: if this computer dies, the
  whole project and its history can be downloaded again from there. Claude pushes after finishing
  work.

If something you changed went wrong, or you want an earlier version of a file back, just ask Claude
something like "undo my changes to the troop data" or "go back to how the battle worked yesterday".

## 8. When something breaks

1. Look at the **Output** and **Debugger** tabs in the bottom panel. Errors show in red.
2. Copy the error text (or take a screenshot) and paste it to Claude, along with what you were doing
   when it happened.
3. If the editor itself crashes, open the `_console.exe` version instead. It keeps a text window open
   that shows what went wrong.
