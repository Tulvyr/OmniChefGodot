class_name CharacterModel
extends Node3D
## A character's 3D model: the base body plus a model for each worn item that has one
## (data/rpg/gear_models.json). Call [method show_gear] with a character; the model then follows
## that character's equipment as it changes.

const TABLE: String = "rpg/gear_models"

## The character whose gear is shown, or null.
var character: CharacterState = null
var body: Node3D = null
var skeleton: Skeleton3D = null
var animations: AnimationPlayer = null
## Equipment slot -> the gear meshes added to the skeleton for it.
var _gear_meshes: Dictionary = {}
## Equipment slot -> name of the item those meshes belong to.
var _gear_items: Dictionary = {}


func _ready() -> void:
	var data: GameDataStore = GameDataStore.shared()
	var scene: PackedScene = load(data.string_value(TABLE, "BASE_MODEL")) as PackedScene
	body = scene.instantiate() as Node3D
	body.name = "Body"
	add_child(body)
	skeleton = body.get_node(data.string_value(TABLE, "SKELETON_PATH")) as Skeleton3D
	var players: Array[Node] = body.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		animations = players[0] as AnimationPlayer


## Show [param shown]'s gear, and keep showing it as it changes.
func show_gear(shown: CharacterState) -> void:
	if character != null and character.stats_changed.is_connected(refresh):
		character.stats_changed.disconnect(refresh)
	character = shown
	if character != null:
		character.stats_changed.connect(refresh)
	refresh()


## Match the gear meshes to what the character wears now.
func refresh() -> void:
	if skeleton == null:
		return
	var worn: Dictionary = {}
	if character != null:
		worn = character.equipped
	for slot: String in _gear_items.keys():
		var item: ItemState = worn.get(slot) as ItemState
		if item == null or item.name != str(_gear_items[slot]):
			_remove_gear(slot)
	for slot: Variant in worn:
		var item: ItemState = worn[slot] as ItemState
		if item != null and not _gear_items.has(str(slot)):
			_add_gear(str(slot), item)
	_update_body()


## The item names whose models are on the character now, by slot.
func shown_gear() -> Dictionary:
	return _gear_items.duplicate()


func play(animation: String) -> void:
	if animations != null and animations.has_animation(animation):
		animations.play(animation)


static func model_path(item_name: String) -> String:
	return str(GameDataStore.shared().dict_value(TABLE, "ITEM_MODELS").get(item_name, ""))


func _add_gear(slot: String, item: ItemState) -> void:
	var path: String = model_path(item.name)
	if path.is_empty():
		return
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		push_warning("No model at %s for %s." % [path, item.name])
		return
	var holder: Node = scene.instantiate()
	var meshes: Array[MeshInstance3D] = []
	for found: Node in holder.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = found as MeshInstance3D
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		mesh.name = "Gear_%s_%s" % [slot, mesh.name]
		skeleton.add_child(mesh)
		mesh.skeleton = NodePath("..")  # the item moves with the character's own skeleton
		meshes.append(mesh)
	holder.free()
	_gear_meshes[slot] = meshes
	_gear_items[slot] = item.name


func _remove_gear(slot: String) -> void:
	for mesh: MeshInstance3D in _gear_meshes.get(slot, [] as Array[MeshInstance3D]):
		skeleton.remove_child(mesh)
		mesh.queue_free()
	_gear_meshes.erase(slot)
	_gear_items.erase(slot)


func _update_body() -> void:
	var data: GameDataStore = GameDataStore.shared()
	var hides: Dictionary = data.dict_value(TABLE, "HIDE_BODY_PARTS")
	var hidden: Dictionary = {}
	for slot: String in _gear_items.keys():
		for part: Variant in hides.get(slot, []):
			hidden[str(part)] = true
	for part: String in data.string_list(TABLE, "BODY_PARTS"):
		var node: Node3D = skeleton.get_node_or_null(part) as Node3D
		if node != null:
			node.visible = not hidden.has(part)
