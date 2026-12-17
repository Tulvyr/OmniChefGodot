# RPG Class Progression & Specialization: Design Record v6

Last updated: December 17, 2026. Replaces v5 (December 15, 2026).

## How to read this record

Every entry has one status tag:

- **[Approved]**: Colin has decided this.
- **[Provisional]**: a direction Colin likes, with details still open.
- **[Proposed v6]**: new in this revision, from the design review. It needs Colin's yes.
- **[Open]**: an unanswered question.

Each specialization now appears **once**. v5 described the Martial and Spiritual pools in two or three places. Those copies are merged here, with the most detailed wording kept.

### What changed from v5 (housekeeping)

- Merged the three repeated layers (initial proposal, per-pool notes, cross-discipline pass) into one entry per specialization.
- Spellshape's "one change per casting" and Spellweaving's "must lose something or cost more" were written as rules in v5's later pass but marked "not finalized" earlier. Both are now tagged **[Provisional]** until Colin confirms them.
- Fixed Primal numbering (v5 skipped 7) and put the disciplines in one order everywhere: Martial, Arcane, Spiritual, Primal.
- Common tier is **Adventurer** everywhere; the code's "Journeyman" will be renamed.
- "Alternationist" was a misspelling of "Alterationist". v6 proposes replacing this subclass entirely (see Wizard).
- Growth's control option is now an explicit **[Open]** question instead of a hidden one.
- Recorded Colin's decisions of December 16: old saves are wiped, uneven disciplines are fine, and overlaps use optional pairing bonuses (Resonance), not one for every ability.
- Recorded Colin's decisions of December 17: Pearlescent is a subclass ultimate and Legendary is a class ultimate; combat gets one reaction per round on the existing 12×12 hex grid (rows were dropped once the hex grid was confirmed); Arcane and Spiritual Exotics modify True Word spells, and any character can cast a True Word they have; Python is being phased out.
- Momentum and Combat Rhythm are merged into **Flow** [Proposed v6].

---

## 1. Progression structure

| Tier | Unlock level [Proposed v6] | Slot name [Proposed v6] | What you choose | Keyed to | Status |
|---|---|---|---|---|---|
| Common | 1 | Origin | Adventurer (everyone) | — | Approved |
| Uncommon | 5 | Discipline | Martial, Arcane, Spiritual or Primal | — | Approved |
| Rare | 10 | Class | One of 18 classes in your discipline | Discipline | Approved |
| Epic | 20 | Path | One subclass of your class | Class | Approved |
| Exotic | 30 | Specialization | One option from your discipline's shared pool | Discipline | Approved |
| Pearlescent | 40 | Path Ultimate | Your subclass's ultimate ability | Subclass | Approved (Dec 17) |
| Legendary | 50 | Class Ultimate | Your class's ultimate ability | Class | Approved (Dec 17) |
| Artifact | 60 | Evolution | One of two evolutions of your Exotic | Exotic | Proposed v6 |
| Mythic | 70 | Ultimate Echo | One modifier for your Path or Class Ultimate | Ultimate | Proposed v6 |
| Transcendent | 80 | Crossing | A second Exotic from another discipline, adapted to your resource | Any discipline | Proposed v6 |
| Divine | 90 | Apotheosis | Your class's final transformation | Class | Proposed v6 |

- Each character makes exactly one choice per tier. [Approved]
- The unlock levels reuse the existing rarity level gates (`QUALITY_MIN_LEVEL`), and the level cap stays at 100. [Proposed v6]
- **Naming** [Proposed v6]: keep the rarity names and colors as each tier's badge. The UI and rules text always pair the badge with the slot name, for example "Exotic Specialization: Flow", never just "Exotic". That keeps your rarity plan and removes the clash with "Exotic sword".
- Is a choice permanent, or can it be respecced? [Open]

### Discipline order and size
Martial (4 classes), Arcane (5), Spiritual (6), Primal (3): 18 classes in all. Uneven sizes are fine. [Approved]

---

## 2. Classes and subclasses (Rare and Epic)

Ranger and Rogue are combined into **Scout**. [Approved]

### MARTIAL

**Fighter.** Combat mastery through training, weapon expertise and battlefield experience.
- Weapon Savant: masters weapons and techniques; adapts to opponents with specialized ways to attack, defend and counter. [Approved]
- Field Marshal: directs allies and manipulates positioning through tactical leadership. [Approved]
- Bulwark: defense, holding ground, absorbing pressure, protecting vulnerable allies. [Approved]
- Magebreaker: fights supernatural foes; interrupts casting and disrupts magical effects. [Approved]

**Monk.** Self-mastery through disciplined refinement of body, mind and internal energy.
- Iron Vessel: resilience, conditioning, internal-energy reinforcement. [Approved]
- Open-Palm Adept: unarmed combat, grappling, locks, throws, physical control. [Approved]
- Wayfarer: movement, balance, mobility, evasion, difficult terrain. [Approved]
- (Stillwater Disciple removed.) [Approved]

**Paladin.** Conviction embodied through action. Vows and ideals grant purpose and power.
- Vowshield: sworn commitments protect allies, withstand threats, intervene for others. [Approved]
- Inquisitor: pursues corruption, broken vows and hidden wrongdoing; judgment against hostile supernatural forces. Absorbs Dawnstriker. [Approved]
- Consecrated Vanguard: leads an advance; martial discipline and sacred rites strengthen companions. [Approved]

**Scout.** Fieldcraft, hunting, infiltration and opportunistic expertise.
- Marksman: ranged precision, distance, carefully placed attacks. [Approved]
- Beastwarden: close working bond with an animal companion. [Provisional: name]
- Hunter: tracking, pursuing, studying and bringing down chosen targets (absorbs Prey Reader and Trailfinder). [Approved]
- Infiltrator: bypasses security, reaches guarded targets undetected. [Approved]
- Shadow: deception, distraction, feints, misdirection. [Approved]
- Scrapper: improvised weapons, dirty tricks, environmental objects, ruthless close quarters. [Approved]

### ARCANE

**Artificer.** Magical creation through crafted objects, materials and enhancements.
- Alchemist: potions, elixirs, mixtures for offense, healing, utility. [Approved]
- Augmentor: enchants weapons, armor and objects. [Provisional: name]
- Glyph Weaver: magical tattoos on self or others. [Approved: name chosen by Colin]

**Bard.** Expression and influence through performance, communication, art and knowledge.
- War Cantor: rhythm, music and coordinated performance strengthen allies. [Approved]
- Heartweaver: art that moves emotion, desire, confidence, fear, relationships; performance that produces magic. [Approved]
- Lorebearer: stories, history and knowledge uncover information and secrets. [Approved]

**Magus.** Integrated magical combat.
- Spellsteel: spells woven into weapon attacks and techniques. [Approved]
- Runebow: prepared magical patterns delivered through ranged weapons. [Approved]
- Aegis Knight: defensive magic plus close combat to protect others. [Approved]
- Nullblade: weapon techniques and counter-magic unravel hostile magic. [Approved]

**Sorcerer.** Innate magical power.
- Elementalist: innate elemental power (absorbs Cinderheart and Tempest Soul). [Approved]
- Manaweaver: direct manipulation of mana's flow, concentration and behavior. [Approved]

**Wizard.** Structured magical knowledge through study and analysis.
- Element Scholar: elemental theory and controlled elemental effects. [Approved]
- Necromancer: death, decay, life-force, bodies and souls. [Approved]
- Illusionist: sensory manipulation, false perceptions, layered illusions. [Approved]
- Diviner: observation and prediction; uncover information, anticipate events. [Approved]
- ~~Alterationist~~ → **Conjurer**: creates matter, barriers, objects and short-lived constructs from magic. [Proposed v6] *Reason: the Arcane Exotic Transmutation already owns "change matter's properties", and Wizard has no creation school.*

### SPIRITUAL

**Cleric.** Divine service and authority.
- Mercy Bearer: restores health, preserves life, cleanses, aids recovery. [Approved]
- War Liturgist: sacred rites and martial discipline strengthen allies and punish enemies. [Approved]
- A third subclass, for example a radiant/judgment path? [Open: low priority, uneven is fine]

**Occultist.** Hidden supernatural ties to objects and lingering spirits.
- Relic Hunter: power from objects with spiritual histories. [Approved]
- Haunted: a former hero's ghost is bound to the Occultist, enhances them and manifests to attack at mid-range. [Approved]

**Oracle.** Supernatural revelation.
- Far-Seer: glimpses of distant places, possible events, future outcomes. [Approved]
- Weakness Seer: reveals vulnerabilities for the Oracle and allies to exploit. [Provisional: name]
- Luckbender → re-scoped as **Fortune's Favored**: personal and party luck as a reroll economy (reroll a miss, a failed resist or an enemy crit). It no longer places conditional outcomes on others, which is Fateweaving's job. [Proposed v6: scope and name]

**Summoner.** Relationships with supernatural entities, brought into the world.
- Commander: one lasting companion or several lesser manifestations. [Approved]
- Callbinder: brief summons for specific tasks; borrows their abilities while called. [Approved]
- Conduit: partially embodies an entity and shares its traits, at a cost. [Approved]

**Witch.** Personal, esoteric practice: charms, curses, familiars, ingredients.
- Hexwright: curses and persistent afflictions. [Approved]
- Familiar Keeper: magical partnership with a familiar that scouts, assists and extends reach. [Provisional: name]
- Hexblade: curses channeled through weapons. [Approved]

**Warlock.** Power through a bond with an external source.
- Beastbound: bond with a supernatural creature. [Approved]
- Relicbound: bond with a significant object. [Approved]
- Sanctumbound: bond with a magical or spiritual place. [Approved]

### PRIMAL

**Barbarian.** Instinctive physical power from emotion, instinct and primal force.
- Furybound: aggression becomes escalating strength, momentum, resilience, pain tolerance. [Provisional: name replaces Rageforged]
- Wildblood: beastlike traits and instincts (absorbs Feral Hide and Totem Bearer). [Approved]

**Druid.** Natural forces and living environments.
- Shifter: transforms into natural creatures. [Provisional: name replaces Manyform]
- Greenwarden: controls and cultivates plant life. [Approved]
- Storm Shepherd: weather and atmospheric forces. [Approved]
- Rotkeeper: decomposition, fungi, disease and decay as renewal. [Approved]

**Shaman.** Spiritual mediation with the spirits of the world.
- Elemental Companion: befriends elemental spirits and borrows their abilities (absorbs Element Speaker, Veilwalker, Totem Carver). [Provisional: name]
- Spirit Healer: spiritual knowledge, medicines, charms and rituals heal. [Provisional: name replaces Bone-and-Bitter Healer]

### Beast identities: one line each [Proposed v6]
- Scout **Beastwarden**: a real animal *partner* fighting beside you.
- Warlock **Beastbound**: you draw on a supernatural creature's *power* through a pact; no separate body.
- Barbarian **Wildblood**: your *own* body and instincts become beastlike.
- Druid **Shifter**: you *become* a whole creature for a time.

---

## 3. Exotic design rules

- Exotic specializations add **new ways to play**; Pearlescent deepens the class. [Approved]
- Broad compatibility within a discipline; hybrids welcome; boundaries flexible; moderate complexity (one central mechanic, several applications); no fixed pool size. [Approved]
- Repeated effect types are fine; identity comes from setup, trigger, targeting, resource, duration, risk and tactical purpose. [Approved]
- Effects use a shared game-wide status list, stacking rules, timing categories and targeting categories (see §8). [Approved]
- Balance numbers are deferred until identity and loops are settled. [Approved]
- **Resource rule** [Proposed v6]: each Exotic uses exactly one of four resource archetypes (Stacks, Marks, States, Charges). No later tier adds a new resource. See the plan for details.
- **Resonance** [Proposed v6]: where an Exotic overlaps a subclass, it may carry a Resonance line. That is a change in *how* the mechanic works for that subclass, not extra power. Not every Exotic has one.

Resonance lines below are [Proposed v6].

---

## 4. Martial Exotic pool

Available to Fighter, Monk, Paladin, Scout. Covers offense, defense, mobility, control and team support, grounded to mythic. Equipment is not a defining mechanic. Supernatural effects are allowed at a hybrid level. [Approved]

1. **Flow** (merges Momentum and Combat Rhythm) [Proposed v6]
   - Archetype: Stacks.
   - Core loop: each action whose **category differs from your last one** (attack, defend, move/reposition, technique, feint, grapple) adds 1 Flow, up to 5. Repeating the same category drops Flow by half. Taking a stun or a heavy hit breaks it.
   - Spend: a **Finisher**. Flow sets *how strong* it is, and the category of the action you finish with sets *what* it does. Finish on an attack for burst damage, on defend for a counter-guard, on move for a pursuit or escape, on feint to break the enemy's next action.
   - Team: an ally's different-category action right after yours adds 1 Flow to both of you.
   - Hook: Rhythm decides the shape of your finisher; Momentum decides its size. Both v5 ideas survive as one loop.
   - Resonance: **Weapon Savant**: each weapon type counts as its own category, so switching weapons builds Flow.
2. **Overdrive** [Provisional]
   - Archetype: States.
   - Loop: activate a high-output state emphasizing strength, speed, reflexes, endurance or resilience. Output builds Strain; when the state ends, Strain becomes a recovery drawback.
   - Uses: empowered attacks, guard breaks, extra follow-through; briefly resist stagger, pain, interruption or damage.
   - Hook: deliberate overexertion that trades future safety for present power.
   - Resonance: **Iron Vessel**: Strain can be vented as damage reduction instead of a drawback.
3. **Counterforce** [Provisional]
   - Archetype: Marks (a "ready" mark on yourself, consumed by enemy actions).
   - Loop: read, receive, redirect. Prepare for or defend against an incoming action, then turn the attacker's commitment into an opening.
   - Uses: parry into riposte, turn a heavy strike into a throw, return force as damage; interrupt, stagger, unbalance; intercept an attack aimed at an ally.
   - Hook: strongest when the enemy acts first.
   - Resonance: **Open-Palm Adept**: redirected attacks can be converted into a grapple.
4. **Kinetic Mastery** [Provisional]
   - Archetype: Charges (stored force).
   - Loop: gather, absorb, concentrate, transfer and release force by deliberate action.
   - Uses: piercing strike, shockwave, line attack; push, pull, launch, knock down; absorb an impact and release it later, brief force barrier.
   - Hook: general force control that doesn't need an enemy to act first.
5. **Instinct** [Provisional]
   - Archetype: Charges (instinct reactions that refill each round).
   - Loop: automatic responses when threatened, surprised, flanked or targeted, limited by reaction charges.
   - Uses: evade a telegraphed attack, strike an exposed enemy, detect ambush, react to a dangerous wind-up; reduce surprise and flanking penalties; sense hidden danger.
   - Hook: reactive, not activated.
   - Resonance: **Wayfarer**: one instinct reaction per round can be a free reposition.
6. **Presence** [Provisional]
   - Archetype: States (a chosen intent: rally, intimidate, challenge, command).
   - Loop: project influence that affects allies and/or enemies.
   - Uses: resolve, resistance to fear and interruption, coordination bonuses; lower enemy accuracy, punish enemies who ignore you; taunt and challenge.
   - Hook: influence through attention and battlefield pressure, not direct attacks.
   - Resonance: **Field Marshal**: Presence can be projected from an ally you command instead of from yourself.
7. **Spatial Combat** [Provisional; uses the hex grid and reactions]
   - Archetype: Charges (spatial steps).
   - Loop: short-range spatial techniques change relative positions, cross gaps and open unusual angles.
   - Uses: blink-step, strike through a short spatial fold, swap with an ally, redirect an enemy into a hazard; pull into reach, strip protection; evade a committed attack, extract an ally.
   - Hook: changes who can reach whom.

**Open Martial questions**, answered as [Proposed v6] pending Colin's yes:
1. Supernatural abilities in Martial (like spatial manipulation): yes, at hybrid level.
2. Momentum vs Combat Rhythm: merged into Flow.
3. Narrow concepts (grappling, displacement, aerial, multi-opponent): these become applications of broader specializations, not separate ones.

---

## 5. Arcane Exotic pool

Available to Artificer, Bard, Magus, Sorcerer, Wizard. Scope: all aspects of magic. Specializations both modify existing spells and add new abilities. Some direct mana manipulation, but not the whole pool. Temporary and persistent effects. Combat-focused. Reality alteration, spatial distortion and duplication are allowed. [Approved]

1. **Spellweaving** [Provisional]
   - Archetype: Charges (weave slots).
   - Loop: weave two or more compatible effects into one working. [Provisional limits: effects must be compatible; woven as one working, not merged after casting; more effects are harder to maintain; combining doesn't multiply power. The result either loses something (strength, size, duration) or costs more than casting separately.]
   - Uses: damage plus slow, bind plus damage pulse, debuff on a projectile; shield plus movement, healing plus ward.
   - Resonance: **Spellsteel**: one woven component can be a weapon strike.
2. **Spellshape** [Provisional]
   - Archetype: none of its own. It modifies the casting and is paid for in mana.
   - Loop: restructure a spell's delivery (shape, area, direction, spread, concentration) without changing its effect. [Provisional limits: keep the fundamental effect; keep overall power, so wider coverage means less intensity; one major change per casting.]
   - Uses: burst into line, split a projectile, narrow an area to spare allies, bend around cover, concentrate a wide effect; reshape healing or shields to reach allies.
   - Resonance: **Element Scholar**: may make two minor changes instead of one major change.
3. **Mana Reservoir** [Provisional]
   - Archetype: Charges (stored mana).
   - Loop: store spare, absorbed or deliberately banked mana and release it later for stronger spells, extra casts or rapid bursts. Stored mana isn't available for ordinary casting, and disruption may spill it.
   - Resonance: **Manaweaver**: stored mana can be handed to an ally's spell as a cost reduction.
4. **Nullification** [Provisional; numeric thresholds deferred]
   - Archetype: Marks (suppression on a target or effect).
   - Loop: contest and suppress. Weaker magic is shut down; equal or stronger magic is weakened or disrupted.
   - Uses: interrupt, weaken enchantments, shorten hostile effects, suppress constructs; brief suppression ward; disable magical locks, traps and wards given time.
   - Resonance: **Nullblade**: suppression marks are applied by weapon hits instead of spells.
5. **Replication** [Provisional]
   - Archetype: Charges (stored copies).
   - Loop: observe, record, reproduce. Copying another caster's ability is allowed once per cooldown, and copies may be weaker, shorter or limited.
   - Note [Proposed v6]: needs a single "copyable ability" format covering enemy techniques and True Word spells.
   - Resonance: **Illusionist**: copies can be illusory, fooling the enemy without their full effect but at no cost.
6. **Transmutation** [Provisional]
   - Archetype: Marks (altered targets and surfaces).
   - Loop: change properties of matter (or a magical effect where it applies), temporarily or persistently by cost.
   - Uses: brittle armor, slippery or adhesive ground, altered weight, hardened barriers, softened terrain; reinforce ally armor; reshape materials, change conductivity or buoyancy.
   - Resonance: **Alchemist**: potions thrown at a target also transmute it.
7. **Arcane Binding** [Provisional]
   - Archetype: Marks (links).
   - Loop: create magical links between creatures, objects, places or effects that restrict, connect or share.
   - Uses: bind in place, tether enemies together, partially transfer damage or conditions, attach a spell to a target; share shields or healing among allies; trip-lines, anchors, remote triggers.
8. **Enchantment Field** [Provisional]
   - Archetype: States (an active field).
   - Loop: create a zone with a rule that pulses, triggers on entry or lasts while maintained.
   - Uses: damage zone, weakening, slow, boundary bursts; allied defense, recovery, spell power, protection against one effect.
   - Resonance: **War Cantor**: fields can follow the Cantor while they perform.
9. **Spell Conversion** [Provisional]
   - Archetype: Charges (conversions).
   - Loop: change an existing magical effect between defined categories (offense↔defense, element↔element, damage→healing, energy→utility) without adding power. It needs an existing effect or energy, and partial conversion may keep some original properties.
   - Resonance: **Aegis Knight**: converting an incoming spell into a shield happens as a reaction.
- **Phasing**: removed for now. [Approved]

---

## 6. Spiritual Exotic pool

Available to Cleric, Occultist, Oracle, Summoner, Witch, Warlock. Scope: souls, spirits, ghosts, divine, infernal and otherworldly forces; fate and prophecy; identity; curses and blessings; bonds and contracts; death and the afterlife. Includes life-steal. Subtle to world-shaking power. No external source required. Possession and Astral Projection are removed. Benediction and Malediction stay separate. [Approved]

1. **Soul Dominion** [Provisional]
   - Archetype: Stacks (Soul Pressure on targets).
   - Loop: build Soul Pressure on a target toward a chosen effect: disruption, weakening, restraint or damage.
   - Uses: spirit damage that ignores some armor, interrupts, suppressed supernatural abilities, stacking soul-wounds that reduce healing; root, silence or stagger with enough setup; ward an ally's soul against possession, curses, fear or displacement.
2. **Fateweaving** [Provisional]
   - Archetype: Marks (fate threads).
   - Loop: place short-lived threads on creatures, actions or places that tilt an outcome when a trigger fires.
   - Uses: make a marked enemy's next attack likelier to miss or its escape likelier to fail; protect an ally against a hit, condition or lethal blow; conditional rewards and punishments.
   - Hook: conditional likelihood, never a guaranteed outcome.
   - Resonance: **Far-Seer**: one thread can show the enemy's next action before it happens.
3. **Spirit Confluence** [Provisional]
   - Archetype: States (configurations).
   - Loop: attune to spiritual aspects or assemble a temporary configuration of traits.
   - Uses: spectral limbs or weapons, spirit damage, a retaliating guardian aspect; incorporeal movement, senses, resistances; share a trait with an ally.
   - Resonance: **Conduit**: the embodied entity's traits count as one free aspect.
4. **Soul Harvest** [Provisional; rename the Warlock's current passive in code]
   - Archetype: Stacks (harvested vitality).
   - Loop: damage extracts vitality that fuels self-healing, empowerment or secondary abilities.
   - Uses: life-drain, weakening, burst pulse; heal or shield from damage dealt; pass harvested energy to an ally.
   - Hook: healing funded by taking vitality (unlike Primal Growth).
5. **Death's Threshold** [Provisional]
   - Archetype: States (the threshold state on a creature).
   - Loop: place a creature between life and death, changing how damage, healing, defeat and recovery work.
   - Uses: delay an ally's death, keep a downed ally acting briefly; withering that punishes healing; sense recent death, speak to impressions, preserve a body; strict-condition revival.
   - Resonance: **Haunted**: the bound ghost can carry an ally through the threshold once per battle.
6. **Oathbinding** [Provisional]
   - Archetype: Marks (oaths).
   - Loop: bind a target, ally or group to a condition with a reward for keeping it and/or a consequence for breaking it.
   - Uses: ally oaths (protect, hold, defeat a mark), enemy prohibitions (don't attack the protected target, don't cross), shared group objectives.
   - Hook: telegraphed, enforceable rules.
   - Resonance: **Sanctumbound**: oaths sworn inside your sanctum last twice as long.
7. **Benediction** [Provisional]
   - Archetype: Marks (blessings on allies).
   - Loop: apply immediate, sustained or triggered positive effects.
   - Uses: damage, accuracy, resistance or speed (turn order instead of attack speed in turn-based combat); barriers and protective triggers; cleanse, better healing received, resource restoration.
   - Resonance: **Mercy Bearer**: blessings can be layered onto a heal at no extra action.
8. **Malediction** [Provisional]
   - Archetype: Marks (curses).
   - Loop: apply persistent curses that can be layered, intensified or triggered by enemy behavior.
   - Uses: damage over time; reduced damage, defense, accuracy or resistance; conditional stuns on a specific action; marks that reward allies for attacking the target.
   - Resonance: **Hexwright**: curses spread to a nearby enemy when the target falls.

---

## 7. Primal Exotic pool

Available to Barbarian, Druid, Shaman, with no class restriction on options. Scope: physical evolution, animal traits, plants and ecosystems, weather and elements, life, growth and decay, nature spirits. Nothing requires nearby nature, terrain, animals, plants or spirits. Covers combat, control, healing, support, environment. Predatory Instinct and Vital Exchange are removed; Growth replaces Vital Exchange. [Approved]

1. **Adaptive Evolution** [Provisional]
   - Archetype: Stacks (adaptation built from exposure).
   - Loop: exposure to a threat or repeated effect grants a matching adaptation.
   - Uses: damage-type resistance, counter-adaptation to an attack pattern, status counters, temporary senses or movement; environmental tolerance.
   - Hook: reactive counter-system, not free-form body design.
2. **Primal Physiology** [Provisional]
   - Archetype: States (body configuration).
   - Loop: choose and manifest a limited number of physical adaptations, swapped between encounters or with an in-combat transformation.
   - Uses: extra limbs, natural weapons, reach; hide, bone, redundant organs, regeneration; climbing, swimming, gliding, senses.
   - Resonance: **Shifter**: adaptations can be added to a shifted form.
3. **Ecosystem Dominion** [Provisional]
   - Archetype: Charges (living manifestations), using the shared companion system as temporary summons.
   - Loop: create and command plant, animal, fungal or swarm manifestations anywhere.
   - Uses: swarms, grasping roots, beasts that flank; entangle, obstruct, herd; scouting, intercepting, protecting.
   - Resonance: **Greenwarden**: plant manifestations last until the end of battle.
4. **Growth** [Provisional]
   - Archetype: Marks (growth effects on allies).
   - Loop: accelerate natural renewal: direct heals, healing over time, group regeneration, wound closure, recovery from conditions, a regenerative buffer.
   - Hook: no draining or transferring vitality.
   - [Open]: keep the control option (uncontrolled growth that restrains or creates terrain)?
   - Resonance: **Spirit Healer**: growth heals also cleanse one spiritual condition.
5. **Symbiotic Network** [Provisional]
   - Archetype: Marks (network links).
   - Loop: link yourself with allies or creatures and choose what the network shares: senses, resistance, cues, healing or harm.
   - Uses: shared adaptations, coordinated strikes; distributed damage and shared shields; shared perception.
6. **Primal Cataclysm** [Provisional]
   - Archetype: Stacks (gathered primal force).
   - Loop: build up force and release it as a localized catastrophe: quake, wind, flood, explosive growth.
   - Uses: big area damage; knockdown, scatter, separate; temporary hazards. Needs charge-up, a telegraph and a recovery window.
   - Resonance: **Storm Shepherd**: charge also builds while the Shepherd's weather is active.
7. **Wild Domain** [Provisional]
   - Archetype: States (an active domain).
   - Loop: claim an area and impose primal rules: hostile, protective, restorative or movement-focused.
   - Uses: hazardous ground, boundary damage, broken formations; strengthen and heal allies, concealment; divide the battlefield.
   - Hook: sustained ownership (Cataclysm is one event).
   - Resonance: **Rotkeeper**: enemies who fall inside the domain feed it, extending its duration.
8. **Primal Cycle** [Provisional]
   - Archetype: States (phases).
   - Loop: rotate between Growth (healing, cleansing), Flourishing (buffs, speed), Harvest (collect or redistribute), Decay (DoT, weaken, anti-heal) and Dormancy (mitigation, recovery).
   - Hook: timing the right phase.

---

## 8. Shared combat vocabulary [Approved in principle; contents Proposed v6]

- **Statuses** (one global definition each): Stun, Daze, Root, Slow, Silence, Fear, Vulnerable, Weakened, Marked, Bleeding, Burning, Poisoned, Regeneration, Shielded, Cursed, Blessed.
  - Stun and Daze currently both mean "lose your next turn" in code. Merge them, or give Daze a lighter meaning.
  - Root (can't move) and Slow (speed −1) work on the hex grid.
- **Stacking**, decided globally: by intensity, extends duration, or refresh/replace.
- **Timing**: immediate action, channelled, reaction, triggered, duration, cooldown-gated.
- **Targeting**: single, multi, chain, cone, line, radius, ground zone, aura, self, ally link, enemy mark. On the hex grid: a cone is a 3-hex-wide wedge, a line is a straight hex line, and a zone is a set of hexes.
- **Counterplay** for strong effects: interruption, resistance, dispel or cleanse, range or line of sight, duration and target limits, setup, telegraphs, costs.

## 9. Pearlescent, Legendary and later tiers

- **Pearlescent (Path Ultimate)** [Approved Dec 17]: one ultimate ability per subclass, 57 in all, built from five templates (Strike, Transformation, Field, Summon, Salvation).
- **Legendary (Class Ultimate)** [Approved Dec 17]: one ultimate per class, 18 in all.
- Both fire from a shared **Surge** meter: 100 for the Path Ultimate, 200 for the Class Ultimate once Legendary is unlocked. [Proposed v6]
- **Class Signature** at Rare replaces each class's passive, and the Class Ultimate is that signature at its limit. [Approved Dec 17; the 18 drafts are Proposed v6]
- **Artifact (Evolution)**, **Mythic (Ultimate Echo)**, **Transcendent (Crossing)**, **Divine (Apotheosis)** [Proposed v6]. Details are in the implementation plan.

## 9b. True Words [Approved Dec 17]

- Arcane and Spiritual Exotics modify True Word spells.
- Any character, Martial included, can cast a True Word spell they have.
- Whether Primal Exotics also modify True Words is [Open].

## 9c. Combat model [Approved Dec 17]

Party battles use the port's 12×12 hex grid (movement, melee to adjacent hexes, ranged to 4, line of sight). Added: one reaction per round per unit [Approved Dec 17]; big enemy abilities telegraph their target hexes a turn ahead [Proposed v6]; opportunity reactions: leaving a hex next to an enemy lets it spend its reaction on a free strike [Approved Dec 17].

## 10. Work order [Updated v6]

1. Confirm the v6 proposals and answer the open questions.
2. Finalize Martial, Arcane, Spiritual, Primal Exotics, in that order.
3. Cross-pool review: coverage, redundancy, Resonance list.
4. Write the 57 Path Ultimates (Pearlescent).
5. Define the 18 Class Signatures and Class Ultimates (Legendary).
6. Write the Artifact through Divine content.
7. Full redundancy and clarity review.

Ask focused questions at each stage. Don't treat provisional ideas as approved, and don't re-ask settled decisions. [Approved]
