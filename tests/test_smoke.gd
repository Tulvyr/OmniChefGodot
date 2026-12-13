# Smoke test: proves gdUnit4 runs and the main scene loads.
extends GdUnitTestSuite


func test_truth() -> void:
	assert_bool(true).is_true()


func test_main_scene_loads() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	assert_object(packed).is_not_null()
	var scene: Node = auto_free(packed.instantiate())
	assert_object(scene).is_not_null()
