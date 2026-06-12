class_name Item
extends RigidBody3D
## A loose item in the world (food, fluids, tools, treasures).
## Small items go into pockets when picked up; big ones into hands.

const LAYER_ITEMS := 1 << 2
const MASK_FREE := 1 | (1 << 1) | (1 << 2) | (1 << 5)

var item_id := ""
var charges := 0
var fluid := 0.0

var _def: Dictionary = {}


static func create(id: String, fluid_amount := -1.0) -> Item:
	var it := Item.new()
	it.item_id = id
	it._def = ItemsDB.get_def(id)
	it.charges = it._def.get("charges", 0)
	var cap: float = it._def.get("fluid_cap", 0.0)
	it.fluid = cap if fluid_amount < 0.0 else minf(fluid_amount, cap)
	it.name = "Item_" + id
	it.mass = maxf(it._def.get("mass", 1.0), 0.2)
	it.add_child(ItemsDB.build_visual(id))
	it.add_child(MeshLib.col_box(ItemsDB.collision_size(id)))
	it.collision_layer = LAYER_ITEMS
	it.collision_mask = MASK_FREE
	it.continuous_cd = true
	return it


func get_def() -> Dictionary:
	return _def


func is_small() -> bool:
	return _def.get("small", true)


func display_name() -> String:
	return _def.get("name", item_id)


func fluid_kind() -> String:
	return _def.get("fluid", "")


func fluid_cap() -> float:
	return _def.get("fluid_cap", 0.0)


func set_carried(hand_anchor: Node3D) -> void:
	if get_parent():
		get_parent().remove_child(self)
	freeze = true
	collision_layer = 0
	collision_mask = 0
	hand_anchor.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO


func set_free(world: Node, xform: Transform3D, inherit_velocity := Vector3.ZERO) -> void:
	if get_parent():
		get_parent().remove_child(self)
	world.add_child(self)
	global_transform = xform
	freeze = false
	collision_layer = LAYER_ITEMS
	collision_mask = MASK_FREE
	linear_velocity = inherit_velocity
	angular_velocity = Vector3.ZERO


func interact_label() -> String:
	var extra := ""
	if fluid_kind() != "":
		extra = " (%.1f L)" % fluid
	elif charges > 1:
		extra = " (x%d)" % charges
	return "%s%s — E to take" % [display_name(), extra]


func tap_interact(player: Node) -> void:
	if player.has_method("pick_up_item"):
		player.pick_up_item(self)


func inspect_text() -> String:
	var s := display_name()
	if fluid_kind() != "":
		s += "\n%s: %.1f / %.1f L" % [PartsDB.fluid_label(fluid_kind()), fluid, fluid_cap()]
	if charges > 0:
		s += "\nUses left: %d" % charges
	if item_id == "gnome":
		s += "\nHe is watching the road."
	return s
