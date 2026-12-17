class_name SpellPhrases
extends RefCounted
## Ready-made phrases for the Cast panel, so nobody has to guess how to word a spell. The wording
## comes from data/rpg/spell_phrases.json; {word} is replaced by the True Word.

const TABLE: String = "rpg/spell_phrases"


## The phrases that work for one True Word. A wording the word can't carry out is left out.
static func for_word(id: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var table: Dictionary = GameDataStore.shared().dict_value(TABLE, "PHRASES")
	for kind: String in table:
		if not TrueWords.supports(TrueWords.tags_of(id), kind):
			continue
		for wording: Variant in table[kind] as Array:
			var phrase: String = str(wording).replace("{word}", TrueWords.word_of(id))
			var spell: Spell = Spell.read(phrase)
			if spell != null and spell.problems.is_empty() and spell.effects == PackedStringArray([kind]):
				found.append(phrase)
	return found
