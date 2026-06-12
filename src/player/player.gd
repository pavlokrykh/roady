class_name Player
extends CharacterBody3D
## First-person player: walking, mouse look, hands + pockets, the interaction
## ray, fluid pouring/siphoning, entering cars, sleeping.

const WALK_SPEED := 4.3
const SPRINT_SPEED := 6.6
const JUMP_VEL := 4.4
const GRAVITY := 9.8
const MOUSE_SENS := 0.0023
const POCKET_SLOTS := 6

enum PMode { WALKING, SEATED }

var mode: int = PMode.WALKING
var seat_car: Car = null
var hands: Node3D = null                 # CarPart or Item, or null
var pockets: Array = []                  # [{id, charges, fluid}]

# HUD reads these every frame.
var current_prompt := ""
var inspect_text := ""
var hold_progress := 0.0                 # 0..1 while holding E on something

var camera: Camera3D = null
var third_person := false                # chase cam while driving (V toggles)
var _hand_anchor: Node3D = null
var _ray: RayCast3D = null
var _pitch := 0.0
var _chase_pos := Vector3.ZERO
var _hold_target: Node = null
var _hold_time := 0.0
var _consume_cooldown := 0.0
var _prev_vy := 0.0
var _toast_cd := 0.0


func _ready() -> void:
	name = "Player"
	collision_layer = 1 << 3
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 5)
	add_child(MeshLib.col_box(Vector3(0.5, 1.7, 0.5), Vector3(0, 0.85, 0)))

	camera = Camera3D.new()
	camera.position = Vector3(0, 1.62, 0)
	camera.fov = 80.0
	camera.current = true
	add_child(camera)

	_hand_anchor = Node3D.new()
	_hand_anchor.name = "HandAnchor"
	_hand_anchor.position = Vector3(0.38, -0.38, -0.8)
	camera.add_child(_hand_anchor)

	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, 0, -3.2)
	_ray.collision_mask = (1 << 2) | (1 << 4)     # items + interact
	_ray.collide_with_areas = false
	camera.add_child(_ray)


func _input(event: InputEvent) -> void:
	if Game.state != Game.State.PLAYING:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if third_person:
			return        # chase cam owns the camera transform
		rotate_y(-event.relative.x * MOUSE_SENS)
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, -1.45, 1.45)
		camera.rotation.x = _pitch


func _process(delta: float) -> void:
	if third_person and mode == PMode.SEATED and is_instance_valid(seat_car):
		_update_chase_cam(delta)


func _physics_process(delta: float) -> void:
	if Game.state != Game.State.PLAYING:
		current_prompt = ""
		return
	_consume_cooldown = maxf(_consume_cooldown - delta, 0.0)
	_toast_cd = maxf(_toast_cd - delta, 0.0)

	match mode:
		PMode.WALKING:
			_walk(delta)
			_interaction(delta)
		PMode.SEATED:
			_seated(delta)
	_common_actions(delta)


# -------------------------------------------------------------- locomotion

func _walk(delta: float) -> void:
	var carry_mult := 1.0
	if hands is CarPart:
		carry_mult = (hands as CarPart).get_def().get("carry_mult", 1.0)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VEL * carry_mult

	var dir2 := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var speed := (SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED) * carry_mult
	speed *= lerpf(0.7, 1.0, clampf(Game.fatigue / 60.0, 0.0, 1.0))
	var dir := (global_basis * Vector3(dir2.x, 0, dir2.y)).normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	move_and_slide()

	# Fall damage
	if is_on_floor() and _prev_vy < -9.0:
		Game.damage_player((-_prev_vy - 9.0) * 6.0, "fell hard")
	_prev_vy = velocity.y


func _seated(_delta: float) -> void:
	if Input.is_action_just_pressed("interact") and seat_car:
		seat_car.exit()
		return
	if Input.is_action_just_pressed("camera_view"):
		set_third_person(not third_person)
	current_prompt = "E get out · C start/stop · F lights · H horn · R radio · V view · Space brake · Z sleep"
	if seat_car and not seat_car.sim.running and seat_car.sim.stall_reason != "":
		pass
	inspect_text = ""


# ------------------------------------------------------------- chase camera

func set_third_person(on: bool) -> void:
	third_person = on and mode == PMode.SEATED and is_instance_valid(seat_car)
	camera.top_level = third_person
	if third_person:
		_chase_pos = _chase_anchor()    # snap behind the car, no swoop-in
		_update_chase_cam(0.0)
	else:
		# Back to the head: local transform relative to the player again.
		camera.position = Vector3(0, 0.38 if mode == PMode.SEATED else 1.62, 0)
		camera.rotation = Vector3(_pitch, 0, 0)


func _chase_anchor() -> Vector3:
	# Behind and above the car (car forward is -Z).
	return seat_car.global_position + seat_car.global_basis.z * 6.5 + Vector3.UP * 2.8


func _update_chase_cam(delta: float) -> void:
	var desired := _chase_anchor()
	# Keep the camera out of the dirt on dips and crests.
	var floor_y := seat_car.global_position.y + 1.2
	desired.y = maxf(desired.y, floor_y)
	_chase_pos = desired if delta <= 0.0 else _chase_pos.lerp(desired, 1.0 - pow(0.002, delta))
	_chase_pos.y = maxf(_chase_pos.y, floor_y)
	camera.global_position = _chase_pos
	camera.look_at(seat_car.global_position + Vector3.UP * 1.1)


func sit_in(car: Car) -> void:
	# A door on your lap blocks the windshield: leave big parts outside.
	if hands is CarPart and (hands as CarPart).get_def().get("carry_mult", 1.0) < 0.95:
		var part_name := (hands as CarPart).display_name()
		_drop_hands(false)
		Bus.toast.emit("Left the %s outside" % part_name)
	mode = PMode.SEATED
	seat_car = car
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	camera.position.y = 0.38   # seated eye height (player origin sits at the seat)
	call_deferred("_deferred_reparent_to_car", car)


func _deferred_reparent_to_car(car: Car) -> void:
	if get_parent():
		get_parent().remove_child(self)
	car.add_child(self)
	position = car.to_local(car.seat_global_position())
	rotation = Vector3.ZERO


func stand_at(world_pos: Vector3) -> void:
	mode = PMode.WALKING
	var car := seat_car
	seat_car = null
	if third_person:
		set_third_person(false)
	camera.position.y = 1.62
	call_deferred("_deferred_reparent_to_world", world_pos, car)


func _deferred_reparent_to_world(world_pos: Vector3, car: Car) -> void:
	var world := get_tree().current_scene
	var yaw := global_basis.get_euler().y     # keep facing direction in world space
	if get_parent():
		get_parent().remove_child(self)
	# The transform must be right BEFORE the body re-enters the physics
	# space: re-adding it with the stale seat transform makes the solver
	# depenetrate the (kinematic, immovable) player out of the cabin by
	# hammering the car a meter into the ground.
	transform = Transform3D(Basis(Vector3.UP, yaw), world_pos)
	world.add_child(self)
	velocity = car.linear_velocity if car else Vector3.ZERO
	# Re-enable collision one physics tick later, once move_and_slide has
	# synced the new transform to the server — same stale-overlap hazard.
	await get_tree().physics_frame
	if mode == PMode.WALKING:
		collision_layer = 1 << 3
		collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 5)


# -------------------------------------------------------------- interaction

func _interaction(delta: float) -> void:
	current_prompt = ""
	inspect_text = ""
	var target: Node = _ray.get_collider() if _ray.is_colliding() else null

	# Priority 1: installing the part in your hands.
	if hands is CarPart:
		var part := hands as CarPart
		var probe := global_position + global_basis * Vector3(0, 1.2, -1.2)
		if _ray.is_colliding():
			probe = _ray.get_collision_point()
		for car in get_tree().get_nodes_in_group("cars"):
			if car.global_position.distance_to(global_position) > 7.0:
				continue
			var sid: String = car.nearest_empty_slot(part.part_id, probe)
			if sid != "":
				current_prompt = "E — install %s" % part.display_name()
				if Input.is_action_just_pressed("interact"):
					var p := part
					hands = null
					Bus.hands_changed.emit(null)
					if not car.install_part(p, sid):
						take_in_hands(p)
				return

	# Priority 2: the thing under the crosshair.
	if target == null:
		_reset_hold()
		_use_item_hints(null, delta)
		return

	if target.has_method("interact_label"):
		current_prompt = target.interact_label()
	if Input.is_action_pressed("inspect") and target.has_method("inspect_text"):
		inspect_text = target.inspect_text()

	var hold_needed := 0.0
	if target.has_method("interact_hold_seconds"):
		hold_needed = target.interact_hold_seconds()

	if Input.is_action_just_pressed("interact") and target.has_method("tap_interact"):
		target.tap_interact(self)
	if hold_needed > 0.0 and target.has_method("interact"):
		if Input.is_action_pressed("interact"):
			if _hold_target != target:
				_hold_target = target
				_hold_time = 0.0
			_hold_time += delta
			hold_progress = _hold_time / hold_needed
			if _hold_time >= hold_needed:
				_reset_hold()
				target.interact(self)
		else:
			_reset_hold()
	elif hold_needed == 0.0 and Input.is_action_just_pressed("interact") \
			and target.has_method("interact") and not target.has_method("tap_interact"):
		target.interact(self)

	_use_item_hints(target, delta)


func _reset_hold() -> void:
	_hold_target = null
	_hold_time = 0.0
	hold_progress = 0.0


## Contextual LMB/RMB actions for the item in hands.
func _use_item_hints(target: Node, delta: float) -> void:
	if not (hands is Item):
		return
	var item := hands as Item
	var lmb := Input.is_action_pressed("use_item")
	var rmb := Input.is_action_pressed("inspect")

	match item.item_id:
		"jerry_can":
			if target is InteractZone and target.zone_kind == "fuel_cap" and target.owner_node is Car:
				var car := target.owner_node as Car
				current_prompt += "\nLMB pour into tank · hold RMB siphon"
				if lmb and item.fluid > 0.0:
					var poured := car.add_fuel(minf(2.5 * delta, item.fluid))
					item.fluid -= poured
				elif rmb:
					var tank := car.get_part("fuel_tank")
					if tank and tank.fluid > 0.0 and item.fluid < item.fluid_cap():
						var amt := minf(minf(2.0 * delta, tank.fluid), item.fluid_cap() - item.fluid)
						tank.fluid -= amt
						item.fluid += amt
			elif target is InteractZone and target.zone_kind == "fuel_pump":
				current_prompt += "\nhold LMB — fill jerry can"
				if lmb and item.fluid < item.fluid_cap() and target.owner_node \
						and target.owner_node.has_method("draw_fuel"):
					var got: float = target.owner_node.draw_fuel(minf(2.5 * delta, item.fluid_cap() - item.fluid))
					item.fluid += got
		"oil_can":
			var engine := _aimed_engine_part("engine")
			if engine:
				current_prompt += "\nhold LMB — pour oil (%.1f L left)" % item.fluid
				if lmb and item.fluid > 0.0:
					var amt2 := minf(minf(0.6 * delta, item.fluid), engine.fluid_cap() - engine.fluid)
					engine.fluid += amt2
					item.fluid -= amt2
		"coolant_jug":
			var rad := _aimed_engine_part("radiator")
			if rad:
				current_prompt += "\nhold LMB — pour coolant (%.1f L left)" % item.fluid
				if lmb and item.fluid > 0.0:
					var amt3 := minf(minf(1.0 * delta, item.fluid), rad.fluid_cap() - rad.fluid)
					rad.fluid += amt3
					item.fluid -= amt3
		"water_bottle", "soda_can", "canned_food", "jerky", "bandage":
			current_prompt += "\nLMB — use"
			if Input.is_action_just_pressed("use_item") and _consume_cooldown <= 0.0:
				_consume_in_hands(item)


## The engine-bay part the ray lands near (for pouring fluids).
func _aimed_engine_part(slot: String) -> CarPart:
	if not _ray.is_colliding():
		return null
	var hit := _ray.get_collision_point()
	for car in get_tree().get_nodes_in_group("cars"):
		if car.global_position.distance_to(global_position) > 7.0:
			continue
		var part: CarPart = car.get_part(slot)
		if part and hit.distance_to(part.global_position) < 1.0:
			return part
	return null


func _consume_in_hands(item: Item) -> void:
	_consume_cooldown = 0.9
	var def := item.get_def()
	Game.eat(def.get("food", 0.0), def.get("water", 0.0))
	if def.get("heal", 0.0) > 0.0:
		Game.health = minf(Game.health + def["heal"], 100.0)
	Bus.item_consumed.emit(item.item_id)
	item.charges -= 1
	if item.charges <= 0:
		hands = null
		Bus.hands_changed.emit(null)
		item.queue_free()


# -------------------------------------------------------------- hands/pockets

func take_in_hands(thing: Node3D) -> void:
	if hands and is_instance_valid(hands):
		_drop_hands(false)
	hands = thing
	if thing is CarPart:
		(thing as CarPart).set_carried(_hand_anchor)
	elif thing is Item:
		(thing as Item).set_carried(_hand_anchor)
	Bus.hands_changed.emit(thing)


func pick_up_item(item: Item) -> void:
	if item.is_small() and pockets.size() < POCKET_SLOTS:
		pockets.append({"id": item.item_id, "charges": item.charges, "fluid": item.fluid})
		Bus.pockets_changed.emit()
		Bus.toast.emit("Pocketed: " + item.display_name())
		item.queue_free()
	else:
		take_in_hands(item)


func _drop_hands(with_toss: bool) -> void:
	if hands == null or not is_instance_valid(hands):
		hands = null
		return
	var thing := hands
	hands = null
	var world := get_tree().current_scene
	var drop_pos := camera.global_position + camera.global_basis * Vector3(0.2, -0.2, -0.9)
	var vel := velocity
	if seat_car:
		# Toss out the driver's window, never inside the chassis collider.
		drop_pos = seat_car.global_position - seat_car.global_basis.x * 2.0 + Vector3.UP * 1.1
		vel = seat_car.linear_velocity
	var xform := Transform3D(Basis(), drop_pos)
	if with_toss:
		vel += -camera.global_basis.z * 2.0
	if thing is CarPart:
		(thing as CarPart).set_free(world, xform, vel)
	elif thing is Item:
		(thing as Item).set_free(world, xform, vel)
	Bus.hands_changed.emit(null)


func _common_actions(delta: float) -> void:
	if Input.is_action_just_pressed("drop") and hands:
		_drop_hands(true)

	for i in range(POCKET_SLOTS):
		if Input.is_action_just_pressed("slot_%d" % (i + 1)) and i < pockets.size():
			_use_pocket(i)

	if Input.is_action_just_pressed("sleep"):
		_try_sleep()

	# Consumables in hands work while seated too.
	if mode == PMode.SEATED and hands is Item and _consume_cooldown <= 0.0 \
			and Input.is_action_just_pressed("use_item"):
		var item := hands as Item
		if item.get_def().get("charges", 0) > 0:
			_consume_in_hands(item)


func _use_pocket(i: int) -> void:
	var entry: Dictionary = pockets[i]
	var def := ItemsDB.get_def(entry["id"])
	# Direct consumables: use straight from the pocket.
	if def.get("charges", 0) > 0 and (def.get("food", 0.0) != 0.0
			or def.get("water", 0.0) != 0.0 or def.get("heal", 0.0) > 0.0):
		Game.eat(def.get("food", 0.0), def.get("water", 0.0))
		if def.get("heal", 0.0) > 0.0:
			Game.health = minf(Game.health + def["heal"], 100.0)
		Bus.item_consumed.emit(entry["id"])
		entry["charges"] -= 1
		if entry["charges"] <= 0:
			pockets.remove_at(i)
		Bus.pockets_changed.emit()
		return
	# Everything else: equip to hands.
	if mode == PMode.SEATED:
		return
	var item := Item.create(entry["id"], entry.get("fluid", -1.0))
	item.charges = entry.get("charges", item.charges)
	get_tree().current_scene.add_child(item)
	pockets.remove_at(i)
	Bus.pockets_changed.emit()
	take_in_hands(item)


func _try_sleep() -> void:
	var can_sleep := Game.is_night() or Game.fatigue < 30.0
	if not can_sleep:
		if _toast_cd <= 0.0:
			_toast_cd = 2.0
			Bus.toast.emit("Not tired enough — sleep at night or when exhausted")
		return
	if mode == PMode.SEATED and seat_car and seat_car.linear_velocity.length() > 1.5:
		Bus.toast.emit("Stop the car first")
		return
	Game.sleep_until_dawn()
	Bus.toast.emit("You slept. Dawn, day %d." % Game.day)
