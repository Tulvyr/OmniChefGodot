# The gear test screen and the character model: putting gear on and taking it off shows and
# hides its 3D model, and hides the body part underneath.
extends GdUnitTestSuite

const SCENE: String = "res://scenes/character/gear_test.tscn"
const SHIRT: String = "Common Shirt"


func after_test() -> void:
	CharacterSheetSession.reset()


func _screen() -> Node3D:
	var screen: Node3D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node3D
	add_child(screen)
	return screen


func _model(screen: Node3D) -> CharacterModel:
	return screen.get("model") as CharacterModel


func _body_part_visible(model: CharacterModel, part: String) -> bool:
	return (model.skeleton.get_node(part) as Node3D).visible


func _gear_meshes(model: CharacterModel) -> int:
	var count: int = 0
	for child: Node in model.skeleton.get_children():
		if child.name.begins_with("Gear_"):
			count += 1
	return count


func test_the_shirt_starts_in_the_bag() -> void:
	var screen: Node3D = _screen()
	var hero: CharacterState = screen.get("character") as CharacterState
	assert_object(hero.find_inventory_item(SHIRT)).is_not_null()
	assert_dict(_model(screen).shown_gear()).is_empty()
	assert_bool(_body_part_visible(_model(screen), "MaleBody")).is_true()
	assert_str((screen.find_child("CommonShirtButton", true, false) as Button).text).is_equal("Put on Common Shirt")


func test_putting_on_the_shirt_shows_its_model_and_hides_the_chest() -> void:
	var screen: Node3D = _screen()
	(screen.find_child("CommonShirtButton", true, false) as Button).pressed.emit()
	var hero: CharacterState = screen.get("character") as CharacterState
	var model: CharacterModel = _model(screen)
	assert_str((hero.equipped["chest"] as ItemState).name).is_equal(SHIRT)
	assert_dict(model.shown_gear()).is_equal({"chest": SHIRT})
	assert_int(_gear_meshes(model)).is_greater(0)
	assert_bool(_body_part_visible(model, "MaleBody")).is_false()
	assert_bool(_body_part_visible(model, "MaleArms")).is_true()
	var mesh: MeshInstance3D = model.skeleton.get_children().filter(
		func(n: Node) -> bool: return n.name.begins_with("Gear_"))[0] as MeshInstance3D
	assert_object(mesh.get_node_or_null(mesh.skeleton)).is_same(model.skeleton)
	assert_str((screen.find_child("CommonShirtButton", true, false) as Button).text).is_equal("Take off Common Shirt")
	assert_str((screen.find_child("WornLabel", true, false) as Label).text).contains("Chest: Common Shirt")


func test_taking_it_off_removes_the_model_and_shows_the_body_again() -> void:
	var screen: Node3D = _screen()
	var button: Button = screen.find_child("CommonShirtButton", true, false) as Button
	button.pressed.emit()
	button.pressed.emit()
	var hero: CharacterState = screen.get("character") as CharacterState
	var model: CharacterModel = _model(screen)
	assert_object(hero.find_inventory_item(SHIRT)).is_not_null()
	assert_dict(model.shown_gear()).is_empty()
	assert_bool(_body_part_visible(model, "MaleBody")).is_true()
	assert_str(button.text).is_equal("Put on Common Shirt")


func test_gear_without_a_model_shows_nothing() -> void:
	var screen: Node3D = _screen()
	var hero: CharacterState = screen.get("character") as CharacterState
	# The test hero starts in a Leather Jerkin, which has no model yet.
	assert_object(hero.equipped["chest"]).is_not_null()
	assert_dict(_model(screen).shown_gear()).is_empty()
	assert_str((screen.find_child("WornLabel", true, false) as Label).text).contains("(no model yet)")


func test_the_model_plays_the_walk_and_run() -> void:
	var model: CharacterModel = _model(_screen())
	assert_bool(model.animations.has_animation("Walking")).is_true()
	assert_bool(model.animations.has_animation("Running")).is_true()
	assert_str(model.animations.current_animation).is_equal("Walking")


func test_the_menu_opens_the_gear_test() -> void:
	var menu: Control = auto_free((load("res://scenes/battle/battle_menu.tscn") as PackedScene).instantiate()) as Control
	add_child(menu)
	assert_object(menu.find_child("GearButton", true, false)).is_not_null()
