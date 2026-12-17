# Reading phrases as spells. The golden file holds what the Python engine gives for every True
# Word on its own and for 50 or so phrases; the port must give the same.
extends GdUnitTestSuite

const GOLDEN: String = "res://tests/true_words/golden_spells.json"


func _golden(key: String) -> Array:
	return (JSON.parse_string(FileAccess.get_file_as_string(GOLDEN)) as Dictionary)[key] as Array


func test_every_golden_phrase_reads_like_python() -> void:
	var wrong: PackedStringArray = PackedStringArray()
	assert_int(_golden("spells").size()).is_equal(260)
	for raw: Variant in _golden("spells"):
		var row: Dictionary = raw as Dictionary
		var spell: Spell = Spell.read(str(row["phrase"]))
		if row.has("error") or spell == null:
			if not (row.has("error") and spell == null):
				wrong.append("%s: %s" % [row["phrase"], "should be refused" if row.has("error") else "was refused"])
			continue
		var got: Dictionary = {
			"words": Array(spell.words), "effects": Array(spell.effects), "delivery": spell.delivery, "scale": spell.scale,
			"duration": spell.duration, "complexity": spell.complexity, "targeting": spell.targeting,
			"domains": Array(spell.domains), "missing_domains": Array(spell.missing_domains()), "hostile": spell.hostile,
			"willing": spell.willing, "healing_requirement": spell.healing_requirement,
			"target_load": spell.target_load, "mana_cost": float(spell.mana_cost),
		}
		for key: String in got:
			if got[key] != row[key]:
				wrong.append("%s: %s is %s, should be %s" % [row["phrase"], key, got[key], row[key]])
		for effect: String in row["powers"] as Dictionary:
			if absf(float(spell.powers.get(effect, -1.0)) - float((row["powers"] as Dictionary)[effect])) > 0.001:
				wrong.append("%s: %s power is %s, should be %s" % [row["phrase"], effect, spell.powers.get(effect), row["powers"][effect]])
		if spell.problems.is_empty() != (int(row["problems"]) == 0):
			wrong.append("%s: problems are %s, Python has %d" % [row["phrase"], spell.problems, int(row["problems"])])
	assert_str("\n".join(wrong)).is_empty()


func test_every_word_is_found() -> void:
	assert_int(TrueWords.ids().size()).is_equal(208)
	for id: String in TrueWords.ids():
		assert_str(TrueWords.find_id(TrueWords.word_of(id).to_upper())).is_equal(id)


func test_a_refused_phrase_says_why() -> void:
	var errors: Array[String] = []
	assert_object(Spell.read("fire burns him", errors)).is_null()
	assert_str(errors[0]).contains("True Word")


func test_changing_the_request_changes_cost_and_power() -> void:
	var spell: Spell = Spell.read("Koth strikes the enemy")
	var cost: int = spell.mana_cost
	var power: float = float(spell.powers["damage"])
	spell.delivery = "cone"
	spell.calculate()
	assert_int(spell.mana_cost).is_equal(ceili(cost * 1.35))
	assert_float(float(spell.powers["damage"])).is_equal_approx(power * 0.8, 0.0001)
