class_name GameRng
extends RefCounted
## Seeded random numbers: the same seed and the same calls always give the same results.
##
## Rules never call Godot's global randi() or randf(); they're handed a GameRng instead. That
## keeps tests repeatable and lets a save file store exactly where the dice are.
##
## Ported from the Python rng.py: a stream can be made from a text key ([method from_key]), so
## "loot:goblin_camp:3" always rolls the same. The numbers differ from the Python game's,
## because Godot's generator isn't Python's; only the rules match, not individual rolls.
##
## Tests that need a particular outcome use [method scripted]: it plays back the given rolls
## instead of searching for a seed that happens to produce them.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _scripted: Array[float] = []
var _is_scripted: bool = false


## A stream from a number seed.
static func from_seed(seed_value: int) -> GameRng:
	var stream: GameRng = GameRng.new()
	stream._rng.seed = seed_value
	return stream


## A stream from a text key: the first 8 bytes of its SHA-256 digest become the seed.
static func from_key(key: String) -> GameRng:
	return from_seed(seed_for_key(key))


static func seed_for_key(key: String) -> int:
	return key.sha256_buffer().decode_s64(0)


## A stream that plays back [param rolls], each a number from 0 up to (not including) 1, as the
## results of [method next_float]. Every other method is built on it, so a roll of 0.0 always
## gives the lowest result and 0.999 the highest. Running out of rolls is an error.
static func scripted(rolls: Array[float]) -> GameRng:
	var stream: GameRng = GameRng.new()
	stream._is_scripted = true
	stream._scripted = rolls.duplicate()
	return stream


## A number from 0 up to (not including) 1.
func next_float() -> float:
	if _is_scripted:
		if _scripted.is_empty():
			push_error("GameRng.scripted ran out of rolls")
			return 0.0
		return clampf(_scripted.pop_front(), 0.0, 0.9999999)
	return _rng.randf()


## A whole number from [param low] to [param high], both included (Python's randint).
## (Not called randi_range: inside this class that name would call Godot's global, unseeded one.)
func roll_int(low: int, high: int) -> int:
	if high < low:
		var swap: int = low
		low = high
		high = swap
	return mini(high, low + int(floor(next_float() * float(high - low + 1))))


## A number from [param low] to [param high] (Python's uniform).
func roll_float(low: float, high: float) -> float:
	return low + (high - low) * next_float()


## True with probability [param probability] (0 to 1).
func chance(probability: float) -> bool:
	return next_float() < probability


## True with [param percent] chance (0 to 100).
func chance_percent(percent: float) -> bool:
	return next_float() * 100.0 < percent


## One item of a non-empty list, each equally likely.
func pick(items: Array) -> Variant:
	if items.is_empty():
		push_error("GameRng.pick from an empty list")
		return null
	return items[roll_int(0, items.size() - 1)]


## A key of [param weights] (key -> weight), picked in proportion to its weight. Keys are
## tried in the order the dictionary holds them, so results are repeatable.
func pick_weighted(weights: Dictionary) -> Variant:
	var total: float = 0.0
	for key: Variant in weights:
		total += maxf(0.0, float(weights[key]))
	if total <= 0.0:
		push_error("GameRng.pick_weighted needs at least one positive weight")
		return null
	var roll: float = next_float() * total
	var last: Variant = null
	for key: Variant in weights:
		var weight: float = maxf(0.0, float(weights[key]))
		if weight <= 0.0:
			continue
		last = key
		if roll < weight:
			return key
		roll -= weight
	return last


## A shuffled copy of [param items] (Fisher-Yates).
func shuffled(items: Array) -> Array:
	var result: Array = items.duplicate()
	for i: int in range(result.size() - 1, 0, -1):
		var j: int = roll_int(0, i)
		var swap: Variant = result[i]
		result[i] = result[j]
		result[j] = swap
	return result


## Everything needed to carry on exactly where this stream is, for saving.
func to_dict() -> Dictionary:
	return {"seed": str(_rng.seed), "state": str(_rng.state)}


static func from_dict(data: Dictionary) -> GameRng:
	var stream: GameRng = GameRng.new()
	stream._rng.seed = int(str(data.get("seed", "0")))
	stream._rng.state = int(str(data.get("state", "0")))
	return stream
