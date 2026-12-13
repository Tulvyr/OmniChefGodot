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

Right now the game is only a placeholder screen that says "OmniChef". Press **F5** and you should see
it in its own window. That confirms everything works.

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
  | `constants.json` | stats, levels, HP and damage formulas, class stat weights, where Leadership can roll |
  | `items.json` and `rpg_tables.json` | gear: names, damage, armour, prices, rarity odds, gear perks |
  | `enemies.json` | the eight enemy types and their stat weights |
  | `consumables.json` and `loot.json` | potions and what enemies drop |
  | `class_passives.json` | each class's passive |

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
