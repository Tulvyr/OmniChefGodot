# The class path data (data/rpg/class_path/) and the validator that checks it.
extends GdUnitTestSuite


## A copy of the real files that a test can break on purpose.
func _files() -> Dictionary:
	var files: Dictionary = {}
	for section: String in ClassPathCatalog.LISTS:
		files[section] = GameDataStore.shared().table(ClassPathCatalog.FOLDER + section).duplicate(true)
	return files


func _item(files: Dictionary, section: String, id: String) -> Dictionary:
	return ((files[section] as Dictionary)[ClassPathCatalog.LISTS[section]] as Dictionary)[id]


## Check [param files] and expect an error holding each of [param parts].
func _expect_error(files: Dictionary, parts: Array[String]) -> void:
	var found: PackedStringArray = ClassPathValidator.check(files).errors
	for message: String in found:
		if parts.all(func(part: String) -> bool: return message.contains(part)):
			return
	fail("No error with %s in: %s" % [parts, "\n".join(found)])


func test_the_real_data_has_no_errors() -> void:
	var report: ClassPathValidator = ClassPathValidator.check_store(GameDataStore.shared())
	assert_str("\n".join(report.errors)).is_empty()
	print("Class paths: %d pairs to review, %d unfinished entries." % [report.warnings.size(), report.unfinished.size()])
	for warning: String in report.warnings:
		print("  review: ", warning)


func test_counts_match_the_design_record() -> void:
	var expected: Dictionary = {"tiers": 11, "disciplines": 4, "classes": 18, "subclasses": 57, "exotics": 32,
		"signatures": 18, "path_ultimates": 57, "class_ultimates": 18}
	for section: String in expected:
		assert_int(ClassPathCatalog.ids(section).size()).override_failure_message(section).is_equal(expected[section])
	var sizes: Dictionary = {"martial": [4, 7], "arcane": [5, 9], "spiritual": [6, 8], "primal": [3, 8]}
	for discipline: String in sizes:
		assert_int(ClassPathCatalog.ids_where("classes", "discipline", discipline).size()).is_equal(sizes[discipline][0])
		assert_int(ClassPathCatalog.ids_where("exotics", "discipline", discipline).size()).is_equal(sizes[discipline][1])


func test_tier_levels() -> void:
	var levels: Array[int] = []
	for tier: String in ClassPathCatalog.ids("tiers"):
		levels.append(ClassPathCatalog.tier_level(tier))
	assert_array(levels).contains_exactly([1, 5, 10, 20, 30, 40, 50, 60, 70, 80, 90])
	assert_str(ClassPathCatalog.tier_label("exotic")).is_equal("Exotic Specialization")


func test_lookups() -> void:
	assert_str(ClassPathCatalog.find_id("subclasses", " open-palm adept ")).is_equal("monk.open_palm_adept")
	assert_str(ClassPathCatalog.find_id("classes", "SCOUT")).is_equal("scout")
	assert_str(ClassPathCatalog.find_id("classes", "Ranger")).is_equal("")
	assert_str(ClassPathCatalog.name_of("exotics", "spiritual.deaths_threshold")).is_equal("Death's Threshold")
	assert_str(ClassPathCatalog.name_of("signatures", ClassPathCatalog.signature_of("scout"))).is_equal("Preparation")
	assert_str(ClassPathCatalog.name_of("class_ultimates", ClassPathCatalog.class_ultimate_of("scout"))).is_equal("Perfect Ambush")
	assert_str(ClassPathCatalog.name_of("path_ultimates", ClassPathCatalog.path_ultimate_of("scout.marksman"))).is_equal("Killshot")
	assert_str(ClassPathCatalog.resonance("martial.flow", "fighter.weapon_savant")).contains("weapon type")
	assert_str(ClassPathCatalog.resonance("martial.flow", "scout.marksman")).is_empty()


func test_a_missing_file_is_an_error() -> void:
	var files: Dictionary = _files()
	files.erase("exotics")
	_expect_error(files, ["exotics.json", "missing"])


func test_a_class_needs_a_real_discipline() -> void:
	var files: Dictionary = _files()
	_item(files, "classes", "scout")["discipline"] = "cooking"
	_expect_error(files, ["classes.json", "\"scout\"", "\"cooking\""])


func test_every_class_needs_a_signature_and_an_ultimate() -> void:
	for section: String in ["signatures", "class_ultimates"]:
		var files: Dictionary = _files()
		var id: String = "monk.signature" if section == "signatures" else "monk.ultimate"
		((files[section] as Dictionary)[ClassPathCatalog.LISTS[section]] as Dictionary).erase(id)
		_expect_error(files, ["\"monk\"", "exactly one", section])


func test_every_subclass_needs_a_class_and_a_path_ultimate() -> void:
	var files: Dictionary = _files()
	_item(files, "subclasses", "scout.marksman")["class"] = "ranger"
	_expect_error(files, ["\"scout.marksman\"", "\"ranger\""])
	files = _files()
	((files["path_ultimates"] as Dictionary)["PATH_ULTIMATES"] as Dictionary).erase("scout.marksman.ultimate")
	_expect_error(files, ["\"scout.marksman\"", "exactly one"])


func test_resonance_needs_a_real_subclass_of_the_same_discipline() -> void:
	var files: Dictionary = _files()
	(_item(files, "exotics", "martial.flow")["resonance"] as Array)[0]["subclass"] = "fighter.nobody"
	_expect_error(files, ["\"martial.flow\"", "fighter.nobody"])
	files = _files()
	(_item(files, "exotics", "martial.flow")["resonance"] as Array)[0]["subclass"] = "bard.war_cantor"
	_expect_error(files, ["\"martial.flow\"", "arcane, not martial"])


func test_the_same_primary_tag_is_an_error() -> void:
	var files: Dictionary = _files()
	_item(files, "subclasses", "scout.marksman")["tags"] = ["combo", "ranged"]
	_expect_error(files, ["\"martial.flow\"", "primary tag \"combo\"", "scout.marksman"])


func test_shared_tags_without_resonance_are_only_a_warning() -> void:
	var files: Dictionary = _files()
	_item(files, "subclasses", "scout.marksman")["tags"] = ["precision", "combo"]
	var report: ClassPathValidator = ClassPathValidator.check(files)
	assert_bool(report.is_ok()).is_true()
	assert_bool("\n".join(report.warnings).contains("martial.flow and scout.marksman share \"combo\"")).is_true()
	# Weapon Savant shares the tag too, but has a Resonance with Flow.
	assert_bool("\n".join(report.warnings).contains("martial.flow and fighter.weapon_savant")).is_false()


func test_bad_tags_status_archetype_and_template_are_errors() -> void:
	var files: Dictionary = _files()
	_item(files, "subclasses", "scout.hunter")["tags"] = ["hunt"]
	_item(files, "subclasses", "scout.shadow")["tags"] = ["deception", "sneezing"]
	_item(files, "exotics", "primal.growth")["archetype"] = "vibes"
	_item(files, "path_ultimates", "scout.marksman.ultimate")["template"] = "nuke"
	_expect_error(files, ["\"scout.hunter\"", "2 to 4 tags"])
	_expect_error(files, ["\"scout.shadow\"", "sneezing"])
	_expect_error(files, ["\"primal.growth\"", "vibes"])
	_expect_error(files, ["\"scout.marksman.ultimate\"", "nuke"])
	files = _files()
	_item(files, "classes", "monk")["status"] = "maybe"
	_expect_error(files, ["\"monk\"", "maybe"])


func test_unwritten_content_is_flagged() -> void:
	var report: ClassPathValidator = ClassPathValidator.check_store(GameDataStore.shared())
	assert_bool(report.unfinished.has("scout.shadow.ultimate")).is_true()
	var files: Dictionary = _files()
	_item(files, "path_ultimates", "scout.shadow.ultimate").erase("placeholder")
	_expect_error(files, ["scout.shadow.ultimate", "no description"])
