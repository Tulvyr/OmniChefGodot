# Class Redesign: Implementation Plan for Godot

December 16, 2026; revised December 17 with Colin's answers. Goes with **RPG_Class_Progression_Design_Record_v6.md** (the cleaned-up design record). Everything marked *proposal* needs Colin's yes. The questions in §14 need answers before building starts.

## Contents
1. Your decisions so far
2. Tier names: rarities or something else
3. Subclass overlap: Ownership + Resonance
4. Pearlescent: subclass ultimates
5. Legendary: class ultimates
6. Artifact through Divine
7. Resource sprawl
8. Flow: Momentum and Rhythm folded together
9. Combat model
10. Companion system
11. AI updates
12. Saves
13. Build phases
14. Questions before building

---

## 1. Your decisions so far

| Topic | Decision |
|---|---|
| Old saves | Wiped. No migration code. |
| Uneven disciplines | Fine as is. |
| Pearlescent | A subclass ultimate ability (57 in total). (Dec 17) |
| Class passives | Replaced by Class Signatures; each Class Ultimate builds on its Signature. (Dec 17) |
| Legendary | A class ultimate ability (18 in total). (Dec 17) |
| Combat model | Reactions approved (Dec 17). Positions come from the 12×12 hex grid the port already has, not from rows (see §9). |
| Python code | Being phased out. Godot is the only target; Python is reference only. (Dec 17) |
| True Words | Arcane and Spiritual Exotics modify True Word spells. Any character, Martial included, can cast a True Word spell they have. Later on Dec 17: Martial and Primal Exotics may modify them too; it is optional for every Exotic. |
| Godot project | `Godot Stuff\OmniChefGodot`: typed GDScript, gdUnit4 6.2, GitHub `Tulvyr/OmniChefGodot`. Porting steps 0–5 are built; step 3b (True Words), 7 (Adventurers) and 8 (Champions) aren't. (Read Dec 17) |
| Overlap | Optional pairing bonuses; not every ability is paired. |
| Tier names | Rarities, unless something better comes up (see §2). |

---

## 2. Tier names: rarities or something else

**Recommendation: keep the rarities, and give each tier a slot name.**

The rarity is the tier's *badge* (color, glow, level gate). The slot name says *what you picked*. The UI and ability text always show both, never the rarity alone.

| Badge | Level | Slot name | Example shown to the player |
|---|---|---|---|
| Common | 1 | Origin | Common Origin: Adventurer |
| Uncommon | 5 | Discipline | Uncommon Discipline: Martial |
| Rare | 10 | Class | Rare Class: Scout |
| Epic | 20 | Path | Epic Path: Marksman |
| Exotic | 30 | Specialization | Exotic Specialization: Flow |
| Pearlescent | 40 | Path Ultimate | Pearlescent Path Ultimate: Killshot |
| Legendary | 50 | Class Ultimate | Legendary Class Ultimate: Perfect Ambush |
| Artifact | 60 | Evolution | |
| Mythic | 70 | Ultimate Echo | |
| Transcendent | 80 | Crossing | |
| Divine | 90 | Apotheosis | |

Why this works:
- You keep your rarity plan, and players already read rarity colors as "how far along".
- "Exotic sword" and "Exotic Specialization" stop colliding because the noun is always there.
- The levels are the existing gear level gates, so a level-30 hero unlocks Exotic about when Exotic gear starts dropping. Progression and loot rise together.

---

## 3. Subclass overlap: Ownership + Resonance

Pairing bonuses alone treat the symptom. This approach has three parts.

### Part 1: The ownership rule
> **A subclass decides *who you are and what you work with*. An Exotic decides *how you fight*.**

When a subclass and an Exotic both claim the same *mechanic* (not just the same theme), one gives it up. Only two pairs in the current catalogue fail this test badly enough to change:

| Pair | Fix (in v6) |
|---|---|
| Oracle Luckbender vs Fateweaving | Luckbender becomes **Fortune's Favored**: a reroll economy for yourself and your party. Fateweaving keeps conditional outcomes placed on others. |
| Wizard Alterationist vs Transmutation | Alterationist becomes **Conjurer** (creates matter, barriers, constructs). Wizard gains a creation school it lacked, and Transmutation keeps "change properties". |

The other overlaps (Nullblade/Nullification, Manaweaver/Mana Reservoir, Hexwright/Malediction and so on) share a *theme* but use different mechanics. Those get Resonance.

### Part 2: Resonance (optional pairing bonuses)
- A Resonance line changes **how** the Exotic works for one subclass. It never just adds numbers, so a paired build feels different instead of being strictly stronger.
- 24 are drafted in v6 across all four pools. Not every Exotic has one, and most subclasses have none.
- Rule of thumb: add a Resonance only where the pairing is thematically obvious, or where the build would otherwise feel redundant.

### Part 3: Mechanic tags, checked by a tool
Every subclass and Exotic gets 2–4 mechanic tags in the data files (`mark`, `curse`, `probability`, `companion`, `zone`, `counter`, and so on). A small validator runs in tests:
- **Tags overlap but there's no Resonance:** warning ("review this pair").
- **Same primary tag:** error (ownership rule broken).

That keeps overlap from creeping back as you write Pearlescent, ultimates and later tiers.

---

## 4. Pearlescent: subclass ultimates

Colin's answer (Dec 17): Pearlescent is a **subclass ultimate** and Legendary is a **class ultimate**. That settles the old Pearlescent-vs-Epic overlap: Epic picks your Path, and Pearlescent is that Path's ultimate. Neither tier is an extra menu of class options any more. (Options A and B from the Dec 16 draft are retired.)

- **57 Path Ultimates**, one per subclass, unlocked at level 40. There's no choice at this tier: your Path decides it. *(See question 6: should each Path have 2 ultimates to pick from instead?)*
- **Surge meter (shared by everyone):** fills from dealing damage, taking damage, an ally falling, and Exotic finishers. Surge is the only new universal meter (see §7).
- **Built from templates** so the engine handles 5 kinds, not 57 one-offs:

| Template | What it does | Example Path Ultimates |
|---|---|---|
| Strike | One enormous action | Marksman *Killshot*; Spellsteel *Thousand-Edge Strike* |
| Transformation | Several turns as a powered-up form | Shifter *Apex Form*; Furybound *Unending Rage* |
| Field | A battlefield-wide rule for several turns (covers the whole grid or a large radius) | Storm Shepherd *Tempest Crown*; Field Marshal *Grand Maneuver* |
| Summon | A huge temporary ally (uses the companion system) | Necromancer *Army of the Fallen*; Commander *Host Unbound* |
| Salvation | A party-wide save | Mercy Bearer *Miracle*; Bulwark *Unbreakable Line* |

- Each ultimate counts as an Exotic finisher, so it feeds Flow, Harvest and so on. That ties the path together without writing 57 × 33 versions.
- Arcane and Spiritual Path Ultimates can be True Word spells in their own right, so Arcane and Spiritual Exotics modify them like any other True Word (see §9b).

## 5. Legendary: class ultimates

- **18 Class Ultimates**, one per class, unlocked at level 50. Every member of the class gets the same one, whatever their Path. It's the class's defining moment: bigger in scope than a Path Ultimate, but less specialized.
- **How it fires (proposal): a two-stage Surge meter.** Before level 50, Surge caps at 100 and spending it fires your Path Ultimate. At Legendary, the cap rises to 200:
  - spend 100 → Path Ultimate (and keep building);
  - spend 200 → Class Ultimate.
  So every battle asks: fire the Path Ultimate now, or hold for the bigger Class Ultimate? No second meter is needed. *(Question 7.)*
- **Built on a Class Signature** [Approved Dec 17]. Each class gets one signature mechanic at Rare that replaces its current small passive, and the Class Ultimate is that signature taken to its limit. This gives every class an identity from level 10 and makes the level-50 payoff feel earned. Draft pairs:

| Class | Signature (Rare) | Class Ultimate (Legendary) |
|---|---|---|
| Fighter | Technique: one maneuver a round alongside your action | *Hundred Techniques*: a maneuver with every action for 3 turns |
| Monk | Centering: a self-reset that cleanses and refocuses | *Perfect Stillness*: party-wide cleanse plus a free action |
| Paladin | Vow: declare a vow at battle start for a bonus | *Unbroken Oath*: every ally takes your vow, and it can't be broken |
| Scout | Preparation: set one trap, mark or ambush | *Perfect Ambush*: every preparation triggers at once |
| Artificer | Creation: a crafted item that deploys in battle | *Grand Device*: deploy a battlefield-scale construct |
| Bard | Performance: an ongoing song that affects the party | *Magnum Opus*: all performances at full power, party-wide |
| Magus | Spellstrike: a spell delivered through a weapon hit | *Spellstorm Blade*: each hit for 3 turns casts a free spell |
| Sorcerer | Overflow: empower a spell at some HP cost | *Wellspring*: no costs for 2 turns |
| Wizard | Prepared Spell: one spell cheaper and stronger | *Grand Formula*: cast three prepared spells as one action |
| Cleric | Channel: spend mana to bless or smite an area | *Divine Intervention*: heal every ally and smite every enemy in sight |
| Occultist | Attunement: power from your bound object or spirit | *Legion of Echoes*: every attuned spirit manifests |
| Oracle | Vision: see one enemy's next action | *Foretold End*: see and rewrite every enemy's next action |
| Summoner | Bond: empower your summoned entity | *Covenant Ascendant*: your entity reaches true form |
| Witch | Brew: a crafted hex or charm item | *Coven's Cauldron*: every brew applied to every enemy |
| Warlock | Pact Call: draw on your source for a surge | *Final Bargain*: full power of your source, at a price |
| Barbarian | Fury: gain power as HP drops | *Deathless Fury*: can't fall below 1 HP for 3 turns |
| Druid | Wild Aspect: take on a nature trait for a few turns | *Heart of the Wild*: every aspect at once |
| Shaman | Spirit Call: ask a spirit for a minor favor | *Spirit Host*: all spirits answer for 2 turns |

## 6. Artifact through Divine (proposal)

Design rule: **each later tier upgrades something you already chose, instead of adding another system.** That keeps complexity and content cost under control.

| Tier | Level | Slot | What it does | Content to write |
|---|---|---|---|---|
| **Artifact** | 60 | Evolution | Pick one of two evolutions of your Exotic. For example, Flow: *Torrent* (Flow cap 7) or *Undertow* (finishers also restore Flow to an ally). | 33 Exotics × 2 = 66 |
| **Mythic** | 70 | Ultimate Echo | Add one modifier to your Path Ultimate or your Class Ultimate (your choice), from options per template: Echo (fires a weaker second time), Share (an ally gets a copy), Linger (leaves an aftereffect), Overcharge (Surge cap +50). | ~4 per template × 5 = ~20 |
| **Transcendent** | 80 | Crossing | Learn a second Exotic **from another discipline**, in its base form. It runs on your existing Exotic resource (see §7), so there's no second gauge. "Transcending" the discipline boundary is the fantasy. | Adapter rules only |
| **Divine** | 90 | Apotheosis | A permanent final transformation of your class: a visual change, a title, and a passive that changes how your Class Signature works. It's always on, so it doesn't compete with the Class Ultimate. | 18 (or 1–2 per class) |

**Alternative for Artifact:** a **Signature Artifact**, a bound weapon or relic that grows with you. It would tie into the existing Artifact gear tier and the Living Arsenal effect already in the code. It's thematic, but it's a second item system to build and balance. I'd keep Evolution and consider a Signature Artifact as late-game loot instead.

---

## 7. Resource sprawl

**The rule: every character has HP, Mana, Surge, and exactly one Exotic resource. Nothing else ever adds a gauge.**

1. **Universal resources:** HP, Mana (exists), Surge (new, for ultimates).
2. **One Exotic resource**, built on one of **four archetypes**. The engine implements four mechanisms, not 33.

| Archetype | How it works | Exotics using it |
|---|---|---|
| **Stacks** | A number that builds and is spent (cap, decay, spend rules) | Flow, Soul Dominion, Soul Harvest, Adaptive Evolution, Primal Cataclysm |
| **Marks** | Tags placed on targets that do something when triggered or consumed | Counterforce, Nullification, Transmutation, Arcane Binding, Fateweaving, Oathbinding, Benediction, Malediction, Growth, Symbiotic Network |
| **States** | You're in one of several modes or have an active zone | Overdrive, Presence, Enchantment Field, Spirit Confluence, Death's Threshold, Primal Physiology, Wild Domain, Primal Cycle |
| **Charges** | A few uses that refill per round or per battle | Kinetic Mastery, Instinct, Spatial Combat, Spellweaving, Mana Reservoir, Replication, Spell Conversion, Ecosystem Dominion |

(Spellshape uses mana only.)

3. **Everything else rides on those.** Class Signatures use mana and cooldowns. Path and Class Ultimates both use Surge (one meter, two thresholds). Artifact upgrades your Exotic's resource. Transcendent's second Exotic is **converted** to your archetype: a Marks-based Exotic learned by a Flow user places marks by spending Flow stacks.
4. **The UI matches.** One standard widget per archetype (a pip bar, mark icons on targets, a mode badge, charge dots), so players learn four visuals.
5. **Secondary costs like Overdrive's Strain become effects, not resources.** Strain is a debuff applied when the state ends, using the shared status system.

---

## 8. Flow: Momentum and Rhythm folded together

Full entry in the v6 record (Martial #1). In short:
- **Rhythm builds it:** every action of a *different category* than your last adds 1 Flow (cap 5). Repeating the same category halves it. Being stunned or heavily hit breaks it.
- **Momentum spends it:** a **Finisher** whose *strength* is your Flow and whose *effect* depends on the category of the action you finish with. Finish on an attack for burst damage, on defend for a counter-guard, on move to pursue or escape, on feint to break the enemy's next action.
- **Team play:** an ally acting in a different category right after you adds 1 Flow to both of you.
- Why it works: Momentum's "build and spend" and Rhythm's "vary your actions" become one decision each turn: *what do I do next to keep the chain going, and what do I want to finish on?*

---

## 9. Combat model

**Correction (Dec 17).** My earlier "two rows per side" suggestion assumed the Python battle, which has no positions. The Godot port already fights party battles on a **12×12 hex grid** with movement (speed 3), melee to adjacent hexes, ranged to 4 hexes, line of sight and terrain. That gives every spatial Exotic real space to work with, so **rows are dropped** and the grid is used directly. The reaction system you approved still gets added.

How the spatial ideas map onto the hex grid:
- **Knockback / pull:** push or pull a target N hexes along a line; hitting a blocking tile or unit adds damage.
- **Cone:** the 3-hex-wide wedge spreading from the caster. **Line:** a straight hex line up to range. **Radius:** all hexes within N.
- **Zones** (Enchantment Field, Wild Domain, Presence aura): a set of hexes. "Crossing a boundary" means moving into or out of it, which the grid already tracks per step.
- **Root:** can't move. **Slow:** speed −1. Both become meaningful because movement exists.
- **Spatial Combat:** blink to a hex within range, swap with a unit, attack from any hex adjacent to a "fold" point.
- **Flow's move category:** moving at least 1 hex before your action counts as a move.

Added on top of the grid:
- **One reaction per round per unit.** Spent by Instinct, Counterforce, intercepts and Aegis Knight's Resonance. The port's Defend and Guard can stay as actions, with reaction versions offered by specific Exotics.
- **Telegraphs:** big enemy abilities mark their target hexes a turn ahead, which gives reactions, Far-Seer and interrupts something to answer and makes "step out of the marked hexes" a real choice.
- **Opportunity reaction** [Approved Dec 17]: leaving a hex adjacent to an enemy lets it spend its reaction on a free strike. That makes positioning and Spatial Combat's escapes matter.

## 9b. Exotics and True Word spells

Colin's answer (Dec 17): Arcane and Spiritual Exotics modify True Word spells, and any character can cast a True Word spell they have. He later opened this to Martial and Primal Exotics as well: any Exotic may modify True Words, and none has to.

- **Arcane Exotics act on the spell itself.** Spellshape changes its delivery (single hex, line, cone, radius). Spellweaving combines two True Words into one cast. Spell Conversion changes a True Word's category. Replication copies an observed True Word or enemy technique into a stored True Word. Mana Reservoir banks mana for True Word costs. Nullification suppresses enemy True Words.
- **Spiritual Exotics attach their mechanic to the spell.** A True Word cast by a Malediction user can carry a curse. Benediction attaches a blessing to protective Words. Oathbinding can make a Word's effect conditional. Soul Harvest drains through Word damage. Fateweaving can place a thread with a cast.
- **Martial and Primal characters** cast True Words normally, without modification (unless question 4 says Primal should modify them too).
- **Engine consequence:** True Word casting needs a modifier pipeline: `cast → Exotic modifiers → resolve`. Each Arcane and Spiritual Exotic registers a hook there instead of patching the spell code. The Python `true_words` package (engine, casting, unique_effects) is the reference to port from.

---

## 10. Companion system

One framework for all six-plus companion paths (Beastwarden, Familiar Keeper, Commander, Haunted, Elemental Companion, Callbinder) and the summon-like Exotics (Ecosystem Dominion, the Summon ultimates).

**Three kinds:**

| Kind | Examples | Rules |
|---|---|---|
| **Persistent companion** | Beastwarden, Familiar Keeper, Commander (single), Haunted, Elemental Companion | A real unit on its own hex, with HP scaled from the owner. It knocks out instead of dying, comes back after battle, and levels with its owner. Max 1 per character. |
| **Temporary summon** | Callbinder, Commander (lesser swarm), Ecosystem Dominion, Summon ultimates | A short-lived unit lasting N rounds or until defeated. Uses Charges. Max ~3 per side, so the AI can still handle the board. |
| **Aspect** | Conduit, Beastbound, Spirit Confluence | Not a unit: a set of traits applied to the owner (a State). No targeting or AI needed. |

**Turn rules:**
- Persistent companions act **on their owner's turn**, after the owner. They have a default behavior (attack the owner's target, guard the owner, and so on), and the owner can spend a free **Command** each turn to pick a specific companion action instead. This keeps battles from getting slower as companions are added.
- Temporary summons act on their own simple script.

**Making each companion path different** (the verb each one owns):
- **Beastwarden:** *coordinate*. Paired combo attacks with you.
- **Familiar Keeper:** *extend*. Delivers your spells and hexes from its position; scouts.
- **Commander:** *direct*. One strong companion or a squad of lesser ones.
- **Haunted:** *manifest*. The ghost is untargetable until it manifests to attack at mid-range, then becomes vulnerable.
- **Elemental Companion:** *borrow*. Lend the spirit's element to your own abilities.
- **Callbinder:** *call*. Brief task summons, borrowing their abilities while present.

**Data model:** a companion template (stats as % of owner, a list of actions, default behavior, preferred distance from its owner, how it scales by tier). Subclasses reference templates, so new companions are data, not code.

---

## 11. AI updates

Today `battle_ai.py` (and its Godot port `systems/battle/battle_ai.gd`, which adds movement and positioning) has a hand-written rule per enemy type (Soldier, Brute, Rogue, Caster, Healer and so on). That won't cope with marks, oaths, zones, reactions and companions. The plan:

1. **Utility scoring.** For each candidate action (attack X, cast Y, move, use reaction…), the AI scores expected value: damage, healing, control. Then it adds **awareness terms**:
   - avoid actions forbidden by an **Oath**, weighted by risk vs reward;
   - focus targets that are **Marked** or Vulnerable;
   - **interrupt** telegraphs and channels;
   - kill or ignore **companions** depending on threat;
   - pick **hexes**: step out of telegraphed areas, avoid zones, stay out of reaction range, protect fragile allies;
   - respect **Fate threads** and curses that trigger on specific actions.
   The existing enemy types become **weight profiles** on one shared scorer (a Brute weighs damage, a Controller weighs control), not separate code.
2. **Intelligence tiers per enemy:** *Mindless* ignores oaths and marks (beasts, undead), *Cunning* reads them, *Tactical* also plays around telegraphs and reactions (bosses, elites). The tier is part of the enemy's difficulty and gives players a reason to choose different Exotics per fight.
3. **Ally AI.** The same scorer drives companions' default behavior, AI-controlled party members, and champions in battle.
4. **Build AI.** Champions and NPC heroes get a class path (discipline → class → subclass → Exotic …) picked from their stat weights and a role preference. This replaces the current class weights in champion generation.
5. **Enemies with specializations.** Elites and bosses can carry an Exotic (an Oathbinding cultist, a Counterforce duelist). That tests the systems from the other side and adds variety.
6. **DM API.** Expose the class path, current Exotic resource, marks, oaths and Surge, so the AI game master can describe and react to them.
7. **Balance simulator.** A headless auto-battler runs thousands of seeded fights across path combinations and flags outliers by win rate and turns to kill. It reuses the utility AI on both sides.

---

## 12. Saves

- Old saves are wiped. Bump the save version; any older save is refused with a clear message instead of a crash.
- The new character save stores the class path as **stable ids**, for example `class: "scout"`, `subclass: "scout.marksman"`, `exotic: "martial.flow"`. Display names live in the data files, so renaming Beastwarden or Furybound later doesn't touch saves.
- Discipline is derived from the class and not saved separately.
- "Rogue" stays as an **enemy type**. It's unrelated to the removed player class.

---

## 13. Build phases

Godot only, in typed GDScript, with gdUnit4 tests and one commit per finished piece (the port's existing rules). Python is the reference to port from, not something to keep in sync. Class data goes in `data/rpg/` next to the existing `class_passives.json` and `constants.json`, checked by the existing data loader.

**Where this fits in the porting to-do list.** The redesign touches the character model (step 1, done), party battle (step 3, done), True Words (step 3b, not started), Adventurers (step 7) and Champions (step 8). Recommendation: build phases 1–3 below **together with step 3b**, because True Words is the next unbuilt RPG step and the Exotic modifier pipeline belongs inside it. Building 3b first and retrofitting the pipeline would mean doing it twice. Steps 7 and 8 then use the finished class paths from day one.

**What changes in the existing Godot code:**
- `systems/character/class_catalog.gd` (20 classes, one passive each) is replaced by a class-path catalog: disciplines, classes, subclasses, Exotics, Signatures and ultimates, all read from data.
- `CharacterState.class_id` becomes a class path (origin, discipline derived from class, class, subclass, exotic, later tiers) using stable ids.
- `data/rpg/class_passives.json` and `CLASSES` / `CLASS_STAT_WEIGHTS` in `constants.json` are replaced. Journeyman, Ranger and Rogue go; Rogue stays as an enemy type.
- `BattleUnit` gains the Exotic resource (Stacks, Marks, States or Charges), Surge, a reaction flag and marks placed on it. It already has afflictions, stuns, barrier and binding, so the shared status list extends what's there.
- `PartyBattle` gains reactions, telegraphs, finishers and the ultimate actions. `BattleAI` becomes the utility scorer (§11).
- `data/champions/champion_character_generation.json` switches from class weights to class-path generation.
- Old saves are wiped, so `systems/save/` only needs the new format.

| Phase | Builds | Done when |
|---|---|---|
| **0. Decisions** | Answers to §14; v6 proposals approved or changed | Record marked v7 |
| **0b. True Words port** | Porting step 3b, built with the modifier hook points from the start | True Word tests pass on the grid |
| **1. Data** | JSON files for disciplines, classes, subclasses, Exotics, Signatures, Path and Class Ultimates; ids, tags, status field; validator for tags, Resonance and missing content | Validator runs in tests; provisional content allowed but flagged |
| **2. Combat core** | Shared statuses and stacking; timing categories; hex areas (cone, line, radius, zone), knockback and pull; reactions; telegraphs; the four resource archetypes; two-stage Surge; True Word modifier pipeline | Unit tests per status, archetype and reaction |
| **3. Progression** | Class path on the character; level gates; choice flow and UI; Class Signatures replacing the old passives; respec rules | A character can be taken from level 1 to 50 in tests |
| **4. Vertical slice** | Fighter (all 4 Paths), Flow, Counterforce, Presence, Fighter's Signature, 4 Path Ultimates and the Fighter Class Ultimate; plus one Arcane Exotic (Spellshape) to prove the True Word modifier pipeline; utility AI v1 | Playable fights with the slice; sim harness runs |
| **5. Companions** | Framework, then Beastwarden first | Persistent and temporary companions in battle |
| **6. AI** | Utility scorer for all enemies; intelligence tiers; ally AI; champion build AI | Old enemy behaviors reproduced as weight profiles |
| **7. Content rollout** | The remaining Martial, Arcane, Spiritual and Primal content, one discipline per batch | Validator clean; sim shows no outliers |
| **8. Late tiers** | Artifact, Mythic, Transcendent, Divine | Level 100 characters in sim |
| **9. Balance pass** | Numbers, using the simulator | Target win rates and turns-to-kill met |

Design and build can overlap: phases 1–3 need only the *structure*, not finished content, so they can start as soon as the §14 answers are in.

---

## 14. Questions before building

**Answered on Dec 17:** Class Signatures replace the class passives; build together with True Words (step 3b); opportunity reactions yes; reactions, Python phased out, True Words and Exotics, Pearlescent and Legendary as ultimates, where the Godot project lives.

**Blocking: needed before phase 1:** none left.

**Needed before phase 3**
4. **Respec:** permanent choices, a paid respec, or free respec outside battle?
5. **Primal and True Words:** should Primal Exotics also modify True Word spells, or only Arcane and Spiritual?
6. **Unlocks:** level alone, or level plus a trial, quest or trainer?
7. **Path Ultimate choice:** exactly one ultimate per Path, or two to pick from?
8. **Surge:** one meter with two thresholds (100 for the Path Ultimate, 200 for the Class Ultimate), as in §5? And once per battle each, or reusable when refilled?
9. **Origin and Discipline:** what does an Adventurer (levels 1–4) and a discipline-only character (5–9) get? I'd suggest a small discipline passive.
10. **Champions and Adventurers:** full class paths, or only up to a tier? And should a commander's class path affect army battles on the 26×26 grid?

**Needed before content**
11. Approve or change **Flow**, the **Conjurer** swap and **Fortune's Favored**.
12. Approve the **24 Resonance** drafts, or pick which to keep.
13. Approve the **Artifact through Divine** framework (§6), or the Signature Artifact alternative.
14. **Growth:** keep its control option?
15. **Stun vs Daze:** merge them, or make Daze lighter (for example, it loses your reaction)?
16. Names still marked provisional: Beastwarden, Augmentor, Weakness Seer, Familiar Keeper, Furybound, Shifter, Elemental Companion, Spirit Healer.
