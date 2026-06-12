class_name CarPart
extends RigidBody3D
## A physical car part. Lives in exactly one of three states:
##  - FREE: a rigid body lying in the world (pick it up, kick it around)
##  - CARRIED: frozen, parented to the player's hand anchor
##  - INSTALLED: frozen, parented to a slot marker on a car
##
## Collision layers: free parts sit on "items" (3) so they collide with the
## world; installed parts switch to "interact" (5) with mask 0 so only the
## player's interaction ray can see them and they never fight the car physics.

enum PState { FREE, CARRIED, INSTALLED }

const LAYER_ITEMS := 1 << 2
const LAYER_INTERACT := 1 << 4
const MASK_FREE := 1 | (1 << 1) | (1 << 2) | (1 << 5)   # world, car, items, debris

var part_id := ""
var condition := 100.0
var fluid := 0.0                 # liters or % depending on def
var paint: Color = Palette.METAL_GREY
var p_state: int = PState.FREE
var car: Node3D = null           # Car when installed
var slot_id := ""

var _def: Dictionary = {}
var _visual: Node3D = null


static func create(id: String, cond: float, fluid_amount := -1.0,
		paint_color := Palette.METAL_GREY) -> CarPart:
	var p := CarPart.new()
	p.part_id = id
	p._def = PartsDB.get_def(id)
	p.condition = clampf(cond, 0.0, 100.0)
	p.paint = paint_color
	if fluid_amount >= 0.0:
		p.fluid = minf(fluid_amount, p._def.get("fluid_cap", 0.0))
	p.name = "Part_" + id
	p.mass = maxf(p._def.get("mass", 5.0), 0.5)
	p._build()
	return p


func _build() -> void:
	_visual = PartsDB.build_visual(part_id, paint)
	add_child(_visual)
	add_child(MeshLib.col_box(PartsDB.collision_size(part_id)))
	collision_layer = LAYER_ITEMS
	collision_mask = MASK_FREE
	continuous_cd = true
	can_sleep = true


func get_def() -> Dictionary:
	return _def


func fluid_cap() -> float:
	return _def.get("fluid_cap", 0.0)


func fluid_kind() -> String:
	return _def.get("fluid", "")


func display_name() -> String:
	return _def.get("name", part_id)


func condition_text() -> String:
	var pct := int(condition)
	var grade := "wrecked"
	if pct >= 85: grade = "great"
	elif pct >= 60: grade = "good"
	elif pct >= 35: grade = "worn"
	elif pct >= 10: grade = "bad"
	var s := "%s  [%d%% %s]" % [display_name(), pct, grade]
	if fluid_kind() != "":
		if fluid_kind() == "charge":
			s += "\n%s: %d%%" % [PartsDB.fluid_label(fluid_kind()), int(fluid)]
		else:
			s += "\n%s: %.1f / %.1f L" % [PartsDB.fluid_label(fluid_kind()), fluid, fluid_cap()]
	return s


func wear(amount: float) -> void:
	var was_alive := condition > 0.0
	condition = maxf(condition - amount, 0.0)
	if was_alive and condition <= 0.0 and p_state == PState.INSTALLED and car:
		Bus.part_broke.emit(car, part_id)


# ------------------------------------------------------------- state changes

func set_carried(hand_anchor: Node3D) -> void:
	_detach()
	p_state = PState.CARRIED
	freeze = true
	collision_layer = 0
	collision_mask = 0
	hand_anchor.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO


func set_free(world: Node, xform: Transform3D, inherit_velocity := Vector3.ZERO) -> void:
	_detach()
	p_state = PState.FREE
	world.add_child(self)
	global_transform = xform
	freeze = false
	collision_layer = LAYER_ITEMS
	collision_mask = MASK_FREE
	linear_velocity = inherit_velocity
	angular_velocity = Vector3.ZERO


func set_installed(target_car: Node3D, marker: Node3D, sid: String) -> void:
	_detach()
	p_state = PState.INSTALLED
	car = target_car
	slot_id = sid
	freeze = true
	collision_layer = LAYER_INTERACT
	collision_mask = 0
	marker.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	# Right-side panels mirror their visual.
	_visual.scale.x = -1.0 if sid.ends_with("_r") and part_id in ["door", "headlight"] else 1.0


func tear_off(impulse: Vector3) -> void:
	if p_state != PState.INSTALLED or car == null:
		return
	var the_car := car
	var world := the_car.get_parent()
	var xform := global_transform
	if the_car.has_method("notify_part_gone"):
		the_car.notify_part_gone(self)
	set_free(world, xform, Vector3.ZERO)
	apply_central_impulse(impulse)
	apply_torque_impulse(Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * impulse.length() * 0.3)
	Bus.part_torn_off.emit(the_car, self)


func _detach() -> void:
	if get_parent():
		get_parent().remove_child(self)
	if p_state == PState.INSTALLED and car:
		car = null
		slot_id = ""


# ------------------------------------------------------------- interaction

func interact_label() -> String:
	if p_state == PState.INSTALLED:
		return "%s — hold E to remove" % display_name()
	return "%s — E to take" % display_name()


func interact_hold_seconds() -> float:
	return 1.1 if p_state == PState.INSTALLED else 0.0


func interact(player: Node) -> void:
	if p_state == PState.INSTALLED and car and car.has_method("remove_part"):
		var c := car
		var part: CarPart = c.remove_part(slot_id)
		if part and player.has_method("take_in_hands"):
			player.take_in_hands(part)
	elif p_state == PState.FREE and player.has_method("take_in_hands"):
		player.take_in_hands(self)


func inspect_text() -> String:
	return condition_text()
