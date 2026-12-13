class_name Loot
extends RefCounted
## What defeated enemies drop besides gear (gear is [method ItemGenerator.generate_drop]).
## Ported from the Python loot.py; the numbers live in data/rpg/loot.json.
##
## Consumables: each enemy has a rank-based chance to drop one (a Boss rolls twice), picked by
## weight. Healing Potions need an enemy of level 20+, and some enemy types favour one item
## (Rogues antidotes, Casters mana potions, Healers healing potions).
##
## True Word skill books are not dropped yet: they arrive with True Words magic (step 3b). The
## book chances and quality tables are already in loot.json for then.
##
## An "enemy" here is anything with level, rank ("Minion", "Standard", "Elite", "Boss") and
## enemy_type: an enemy object from step 8, or a Dictionary with those keys.

const TABLE: String = "rpg/loot"


class LootDrop:
	extends RefCounted
	## What one recipient received.
	var consumables: Dictionary = {}
	var items: Array[ItemState] = []

	func is_empty() -> bool:
		return consumables.is_empty() and items.is_empty()

	func add_consumable(consumable_id: String, quantity: int = 1) -> void:
		consumables[consumable_id] = int(consumables.get(consumable_id, 0)) + quantity

	func describe() -> String:
		var parts: PackedStringArray = PackedStringArray()
		var stock: String = Consumables.describe_stock(consumables)
		if not stock.is_empty():
			parts.append(stock)
		for item: ItemState in items:
			parts.append(item.name)
		return ", ".join(parts)


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _field(enemy: Variant, key: String, fallback: Variant) -> Variant:
	if enemy is Dictionary:
		return (enemy as Dictionary).get(key, fallback)
	if enemy is Object:
		var value: Variant = (enemy as Object).get(key)
		return fallback if value == null else value
	return fallback


static func _rank(enemy: Variant) -> String:
	return str(_field(enemy, "rank", "Standard"))


## Which consumable an enemy drops.
static func roll_consumable(enemy: Variant, rng: GameRng) -> String:
	var weights: Dictionary = _data().dict_value(TABLE, "CONSUMABLE_WEIGHTS").duplicate()
	if int(_field(enemy, "level", 1)) < _data().int_value(TABLE, "HEALING_POTION_MIN_ENEMY_LEVEL"):
		weights["minor_healing_potion"] = float(weights["minor_healing_potion"]) + float(weights["healing_potion"])
		weights.erase("healing_potion")
	var favoured: String = str(_data().dict_value(TABLE, "ENEMY_TYPE_FAVOURED_CONSUMABLE").get(str(_field(enemy, "enemy_type", "")), ""))
	if weights.has(favoured):
		weights[favoured] = float(weights[favoured]) * _data().float_value(TABLE, "FAVOURED_WEIGHT_MULTIPLIER")
	return str(rng.pick_weighted(weights))


## Everything one defeated enemy drops (consumables only for now; see the note at the top).
static func roll_enemy_loot(enemy: Variant, rng: GameRng) -> LootDrop:
	var rank: String = _rank(enemy)
	var drop: LootDrop = LootDrop.new()
	var rolls: int = int(_data().dict_value(TABLE, "CONSUMABLE_ROLLS_BY_RANK").get(rank, 1))
	var chance: float = float(_data().dict_value(TABLE, "CONSUMABLE_DROP_CHANCE_BY_RANK").get(rank, 0.0))
	for i: int in rolls:
		if rng.chance(chance):
			drop.add_consumable(roll_consumable(enemy, rng))
	return drop


## Roll each enemy's loot and deal it out in turn, one piece at a time, to [param recipient_count]
## shares (index 0 first). Nothing is given to anyone yet: pass each share to [method grant].
static func distribute(enemies: Array, recipient_count: int, rng: GameRng) -> Array[LootDrop]:
	var shares: Array[LootDrop] = []
	for i: int in maxi(0, recipient_count):
		shares.append(LootDrop.new())
	if shares.is_empty():
		return shares
	var cursor: int = 0
	for enemy: Variant in enemies:
		var drop: LootDrop = roll_enemy_loot(enemy, rng)
		var keys: Array = drop.consumables.keys()
		keys.sort()
		for consumable_id: Variant in keys:
			for n: int in int(drop.consumables[consumable_id]):
				shares[cursor % shares.size()].add_consumable(str(consumable_id))
				cursor += 1
		for item: ItemState in drop.items:
			shares[cursor % shares.size()].items.append(item)
			cursor += 1
	return shares


## Give a character its share: consumables to its stock, items to its bag.
static func grant(character: CharacterState, drop: LootDrop) -> void:
	for consumable_id: String in drop.consumables:
		character.add_consumable(consumable_id, int(drop.consumables[consumable_id]))
	for item: ItemState in drop.items:
		character.add_item(item, true)


## The gear in a dungeon's end chest: one piece per quality at the dungeon's level. (The
## Python chest can also hold a skill book; that comes with True Words in step 3b.)
static func dungeon_chest_items(gear_qualities: Array, level: int, rng: GameRng) -> Array[ItemState]:
	var result: Array[ItemState] = []
	for quality: Variant in gear_qualities:
		var item: ItemState = ItemGenerator.generate_item(rng, {"item_level": maxi(1, level), "quality": str(quality)})
		if item != null:
			result.append(item)
	return result
