# World map: size and generation research (step 5)

Colin asked for a much larger world map and for research into how Civilization-style games
generate maps and terrain. This note covers what those games do, what the Python game does
today, and what I recommend for OmniChef.

## What the Python game has today

- No terrain map at all. Towns, dungeons and resource sites are random points on a grid,
  starting in a 25×25 box around (0, 0) and widening as it fills up (`world.py`,
  `WorldGenerator._unique_coordinates`).
- Regions are just "north / south / east / west / central" around the centre (`node_region`).
- Travel is 60 minutes per map unit (`travel_rules.json`), as the crow flies.
- Biomes exist only as labels on sites and resources (forest, mountain, ...). The world map
  will be the first time they become real terrain.

## Map sizes in Civilization

Civilization VI sizes, from community sources (Firaxis publishes no table):

| Size | Hexes | Total | Players |
|---|---|---|---|
| Duel | 44×26 | 1,144 | 2 |
| Tiny | 60×38 | 2,280 | 4 |
| Small | 74×46 | 3,404 | 6 |
| Standard | 84×54 | 4,536 | 8 |
| Large | 96×60 | 5,760 | 10 |
| Huge | 106×66 | 6,996 | 12 |

Civ V's maps were bigger (Huge 128×80 = 10,240 hexes); players often call Civ VI's maps small.
Civ maps are wider than tall (about 1.6 : 1) and wrap east–west.

## How Civ-style games build a map

Every serious generator runs the same pipeline, in roughly this order:

1. **Land and sea.** Civ V/VI use *fractals*: a seeded noise "height" for every tile, with a
   **sea level** cut so a set share of the map is water. Map types (Continents, Pangaea,
   Archipelago, ...) change the noise and how land is split into separate masses (one mod
   puts each continent in its own grid cell padded with ocean). Civ VII and the popular
   tectonic mods start from **tectonic plates**: seed points split the map into plates
   (Voronoi regions); plates are land or ocean.
2. **Elevation.** Where plates push together you get mountain chains and hills around them;
   where they pull apart you get rifts and seas. Civ's "World Age" setting is simply how many
   hills and mountains there are.
3. **Temperature.** Mostly from latitude (cold poles, hot equator), lowered by height. Civ's
   "Temperature" setting shifts the amount of desert and tundra.
4. **Rainfall.** Noise plus a prevailing wind: wet on the windward side of mountains, a dry
   rain shadow behind them (PerfectWorld for Civ V/VI does this). Civ's "Rainfall" setting
   shifts the amount of forest and jungle.
5. **Biomes.** Each tile's (temperature, rainfall) pair picks its biome from a Whittaker-style
   table: hot and dry is desert, hot and wet is jungle, cold is tundra, and so on. Edges get a
   little noise so borders aren't straight lines.
6. **Rivers and lakes.** Rivers start in high, wet places and run downhill to the sea; a basin
   with no way out becomes a lake. In Civ rivers run along hex edges; Red Blob Games' polygon
   maps show the same idea, using corners for better-looking rivers.
7. **Features and resources.** Forests, marsh, oases and resources are placed by biome.
8. **Start spots.** Civ scores every land tile for start positions (food, water, river, coast,
   resources), keeps starts a minimum distance apart, and then evens out the starts.

Player settings in Civ VI: map type, size, sea level, world age (mountains), temperature,
rainfall and resource amount.

## Recommendation for OmniChef

**Size.** Make the size a setting, with a bigger default than Civ VI's Huge, as you asked:

| Setting | Hexes | Total |
|---|---|---|
| Small | 96×60 | 5,760 |
| Standard (default) | 128×80 | 10,240 (Civ V Huge) |
| Large | 160×100 | 16,000 |
| Huge | 200×125 | 25,000 |

Godot draws maps this size easily with a TileMapLayer and a camera. The world wraps east–west
like Civ (a setting, on by default).

**Generation**, all seeded so a seed always gives the same world, and every number in
`data/world/world_generation.json`:

1. Plates: 10–30 seeded plates (more on bigger maps), each land or ocean, aiming for a
   sea-level share of water (default 60%). Noise roughs up the coasts.
2. Elevation from plate collisions: mountain chains and hills along them, plus noise.
   "World age" sets how rugged it is.
3. Temperature from latitude and height; rainfall from noise and a west-to-east wind with rain
   shadows behind mountains.
4. Biome per hex from a temperature × rainfall table, mapped to OmniChef's existing biomes
   (plains, forest, hills, mountains, swamp, desert, tundra, coast and ocean, and so on) so
   resource nodes and dungeons keep working.
5. Rivers along hex edges from wet highlands to the sea, and lakes in basins. Rivers matter
   later for towns and travel.
6. Resource nodes, dungeons and sites placed by biome, using the Python tables.
7. Towns at good spots (fertile, river, coast, resources), at least the minimum distance apart
   (your answer 2), with every faction's start evened out like Civ's start balancing.

**Travel.** Cost by terrain per hex. Mountains can be crossed: +1 day for a hero or party and
+3 days for an army (your answer 3). Rivers, forests and hills cost a little extra (numbers in
data).

**Testing.** Tests check that a seed always gives the same map, the water share is close to the
setting, towns keep their distance, every town can reach the others by land or along the coast,
and mountains cost what they should. A map-viewer screen lets you regenerate with a new seed and
look at the world from the menu (F5).

## Sources

- [Civilization VII: map generation (Firaxis)](https://civilization.2k.com/civ-vii/from-the-devs/map-generation/):
  tectonic-plate seeds and Voronoi maps.
- [Civ VI map scripts guide (CivFanatics)](https://forums.civfanatics.com/threads/guide-map-scripts.637015/page-2):
  fractals, World Age, Rainfall, Temperature and Sea Level.
- [PerfectWorld6 (CivFanatics)](https://forums.civfanatics.com/threads/perfectworld6.637363):
  elevation, rainfall and drainage-based rivers.
- [Continental drift map script](https://forums.civfanatics.com/resources/continental-drift-map-script.32429):
  plates and rifts.
- [Tectonic Map Script](https://www.github.com/n-core/Tectonic-Map-Script).
- [Map size and game speed (CivFanatics)](https://forums.civfanatics.com/threads/map-size-and-game-speed.654188)
  and [Steam: Civ VI map sizes](https://steamcommunity.com/app/289070/discussions/0/282992646967059621).
- [PCGamesN: Civ 6 map options](https://www.pcgamesn.com/civilization-vi/civ-6-difficulties-speeds-map-types-options).
- [Why are the maps so small? (CivFanatics)](https://forums.civfanatics.com/threads/why-are-the-maps-so-small.600612/page-2).
- [Red Blob Games: polygon map generation](https://www.redblobgames.com/maps/polygon-map-generation/)
  and [terrain from noise](https://www.redblobgames.com/maps/terrain-from-noise/): noise,
  moisture, Whittaker biomes and rivers.
