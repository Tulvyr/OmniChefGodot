extends GdUnitTestSuite
## The 3D art style: its palette and materials.


func test_every_palette_entry_is_a_real_colour() -> void:
	var colors: Dictionary = GameDataStore.shared().dict_value(ArtLook.TABLE, "COLORS")
	assert_bool(colors.is_empty()).is_false()
	for name: Variant in colors:
		assert_bool(Color.html_is_valid(str(colors[name]))).override_failure_message(str(name)).is_true()


func test_paint_takes_its_colours_from_the_palette() -> void:
	var made: ShaderMaterial = ArtLook.paint(ArtLook.color("red"))
	assert_that(made.get_shader_parameter("paint")).is_equal(ArtLook.color("red"))
	assert_that(made.get_shader_parameter("shadow_tint")).is_equal(ArtLook.color("shadow"))


func test_the_scenery_is_solid_where_it_should_be_and_puts_the_window_back() -> void:
	var before: Viewport.ScreenSpaceAA = get_viewport().screen_space_aa
	var scenery: ArenaScenery = ArenaScenery.create(13.0, [Vector3(4, 0, 0)], [Vector3(-4, 0, 0)], [Vector3(0, 0, 6)])
	add_child(scenery)
	var solids: int = scenery.find_children("*", "StaticBody3D", true, false).size()
	assert_int(solids).is_equal(28 + 3)
	assert_object(scenery.find_child("InkLines", true, false)).is_not_null()
	remove_child(scenery)
	scenery.free()
	assert_int(get_viewport().screen_space_aa).is_equal(before)
