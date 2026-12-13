# How the world map is made

A new world comes from a single number, the **seed**. The same seed and size always give the
same world. The map is a grid of hexes. The work happens in 10 stages, one after another. Each
stage is one function in `systems/world/world_generator.gd`, and each has its own dice, so
changing one stage doesn't reshuffle the others.

All the numbers below live in `data/world/world_map.json`. Change them there, not in the code.

## Sizes

| Size | Hexes | Roughly |
|---|---|---|
| Small | 96 × 60 | 5,760 hexes |
| Standard (default) | 128 × 80 | 10,240 hexes |
| Large | 160 × 100 | 16,000 hexes |
| Huge | 200 × 125 | 25,000 hexes |

For comparison, Civilization 6's largest standard map is 106 × 66, so even our Standard is
bigger. On my PC a Huge world takes about 1.6 seconds to make, and a Standard one about 0.6.

## The 10 stages

1. **Plates.** The map is split into about 1.6 tectonic plates per 1,000 hexes, with at least 10.
   Each plate is either continental (it will mostly be land) or oceanic, and each drifts in a
   direction. The borders are wobbled so they aren't straight lines.
2. **Height.** Continental plates start high and oceanic ones low. Noise adds hills and dips.
   Where two plates crash together the land is pushed up: these become mountain ranges, and
   island arcs where the plates are oceanic. Where plates pull apart the land drops. The sea
   level is then set so that 38% of the map is land (`LAND_PERCENT`). The map's edges are always
   ocean. Small enclosed seas become lakes.
3. **Hills and mountains.** The steepest and highest land becomes mountains (8% of land) and the
   next steepest becomes hills (16%). A mountain hex completely surrounded by mountains turns into
   hills, so ranges stay crossable lines and not solid blocks.
4. **Temperature.** It is warm at the equator, the middle of the map, and cold at the top and
   bottom. Height makes it colder.
5. **Rain.** Wind blows across the map in bands, like the trade winds and westerlies. It picks up
   rain over the sea and drops it over land, and mountains wring out most of what is left. So the
   far side of a range is dry: this is the **rain shadow**, where deserts form.
6. **Biomes.** Temperature and rain pick each land hex's biome: tundra (cold), desert (hot and
   dry), wetlands (very wet and low), forest (wet) or plains. Coast is sandy land by the sea.
   Hills and mountains keep their own look. A few patches of the magic biomes are painted on:
   volcanic (near plate crashes), leylands, astral and primeval.
7. **Rivers and lakes.** Rain runs downhill to the sea. Rivers start in wet high ground and follow
   the water's path, and pits along the way fill into lakes of up to 6 hexes.
8. **Features.** Woods, jungle (hot and wet), pine (cold and wet) and marsh grow on top of the
   biomes.
9. **Resources.** About 9% of land hexes get a natural material from `materials.json` that suits
   the biome. Its quality is Common, Uncommon, Rare, Epic or Exotic, and the rarer ones are
   rarer.
10. **Towns and places.** Each land hex is scored on how good it is to live on: rivers, the coast,
    and good land nearby. About 6 towns are placed per 1,000 land hexes, at least 6 hexes apart.
    Your home town is picked for a **fair start**: it needs at least 30 good hexes within 4.
    The other towns are split between the factions. Hostile camps, ruins, dungeons and landmarks
    are scattered at least 3 hexes from towns.

## Moving on the map

These numbers are in `data/world/world_travel.json`.

| | Party | Army |
|---|---|---|
| Movement per day | 4 | 3 |
| Open ground | 1 | 1 |
| Hills, woods, jungle, pine, marsh, wetlands | 2 | 2 |
| Mountains | the rest of the day, plus 1 day | the rest of the day, plus 3 days |
| Sea and lakes | can't cross | only if every regiment flies |

Costs don't add up: wooded hills still cost 2. You can always enter a hex at the start of a day,
even one that costs more than your movement.

**Fog of war.** You see 2 hexes around your army and party, and 3 around your towns. Standing on
hills or a mountain adds 1. Land you have seen stays on the map but is greyed out, and you only
see warbands on hexes you can see right now.

**Warbands.** Goblin warbands wait at the hostile camps, and a few are always placed 6 to 18
hexes from your home. A warband that comes within 4 hexes of your army marches at it. When your
army and a warband end a step next to each other, they meet.

**When armies meet,** a panel shows what auto-resolve would do. To get it, the game fights the
battle on copies of both armies with a fixed seed. Auto-resolve then fights exactly that battle
on your real armies, so the result is what you were shown. Fight plays the same battlefield on
the 26 × 26 battle screen instead.

## How this compares with Civilization

Civilization makes maps in much the same order: plates, height, climate, then rivers and
resources. The research is in `docs/research/WORLD_MAP_RESEARCH.md`. One difference for now: the
map doesn't wrap around from east to west.
