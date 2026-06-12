class_name Car
extends VehicleBody3D
## A car. Every car in the world (including derelicts) is one of these —
## what state it's in depends entirely on which parts are installed and
## their condition. Parts live in slots; crashes damage parts by zone and
## can tear panels clean off as flying rigid bodies.

const WHEEL_RADIUS := 0.34

var car_name := "Rustbucket"
var paint: Color = Palette.CAR_COLORS[0]
var sim := EngineSim.new()

## slot_id -> {marker: Node3D, accepts: String, zone: String, part: CarPart}
var slots: Dictionary = {}
var wheel_nodes: Dictionary = {}      # slot_id -> VehicleWheel3D

var has_driver := false
var lights_on := false
var hood_open := false
var driver: Node3D = null

var _hood_marker: Node3D = null
var _headlight_spots: Array[SpotLight3D] = []
var _prev_velocity := Vector3.ZERO
var _crash_cooldown := 0.0
var _smoke: GPUParticles3D = null
var _steam: GPUParticles3D = null
var _throttle_in := 0.0

@onready var _world: Node = null


func _ready() -> void:
	add_to_group("cars")
	contact_monitor = false
	can_sleep = false       # sleeping VehicleBody3D ignores engine_force changes
	mass = 1050.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.22, 0)
	collision_layer = 1 << 1
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 5)
	_build_particles()


# ----------------------------------------------------------------- slots

## Called by CarFactory: register a slot with its anchor marker.
func add_slot(slot_id: String, accepts: String, zone: String, marker: Node3D) -> void:
	slots[slot_id] = {"marker": marker, "accepts": accepts, "zone": zone, "part": null}
	if slot_id == "hood":
		_hood_marker = marker


func get_part(slot_id: String) -> CarPart:
	if not slots.has(slot_id):
		return null
	var p = slots[slot_id]["part"]
	return p if is_instance_valid(p) else null


## Installed parts keyed by part_id for the engine sim. Wheels excluded.
func parts_for_sim() -> Dictionary:
	var out := {}
	for sid in slots:
		var p := get_part(sid)
		if p and not sid.begins_with("wheel"):
			out[p.part_id] = p
	return out


func install_part(part: CarPart, slot_id: String) -> bool:
	if not slots.has(slot_id) or get_part(slot_id) != null:
		return false
	if slots[slot_id]["accepts"] != part.part_id:
		return false
	var marker: Node3D = slots[slot_id]["marker"]
	if part.part_id == "wheel":
		var wheel := _make_wheel_node(slot_id, marker)
		part.set_installed(self, wheel, slot_id)
	else:
		part.set_installed(self, marker, slot_id)
		if part.part_id == "hood":
			part.position = Vector3(0, 0, -0.52)
		if part.part_id == "door":
			part.paint = paint
	slots[slot_id]["part"] = part
	Bus.part_installed.emit(self, part)
	return true


func remove_part(slot_id: String) -> CarPart:
	var part := get_part(slot_id)
	if part == null:
		return null
	slots[slot_id]["part"] = null
	if slot_id.begins_with("wheel"):
		_drop_wheel_node(slot_id)
	if slot_id == "hood":
		hood_open = false
		if _hood_marker:
			_hood_marker.rotation = Vector3.ZERO
	Bus.part_removed.emit(self, part)
	return part


## A part tore itself off (crash) — just clear bookkeeping.
func notify_part_gone(part: CarPart) -> void:
	for sid in slots:
		if slots[sid]["part"] == part:
			slots[sid]["part"] = null
			if sid.begins_with("wheel"):
				_drop_wheel_node(sid)
			if sid == "hood":
				hood_open = false
				if _hood_marker:
					_hood_marker.rotation = Vector3.ZERO
			return


## Nearest empty slot accepting `part_id` within reach of `from_pos`.
func nearest_empty_slot(part_id: String, from_pos: Vector3, max_dist := 2.6) -> String:
	var best := ""
	var best_d := max_dist
	for sid in slots:
		if slots[sid]["accepts"] != part_id or get_part(sid) != null:
			continue
		var marker: Node3D = slots[sid]["marker"]
		var d: float = from_pos.distance_to(marker.global_position)
		if d < best_d:
			best_d = d
			best = sid
	return best


func _make_wheel_node(slot_id: String, marker: Node3D) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.name = "VW_" + slot_id
	w.position = marker.position
	w.use_as_traction = slot_id.ends_with("rl") or slot_id.ends_with("rr")
	w.use_as_steering = slot_id.ends_with("fl") or slot_id.ends_with("fr")
	w.wheel_radius = WHEEL_RADIUS
	w.wheel_rest_length = 0.22
	w.suspension_travel = 0.28
	w.suspension_stiffness = 42.0
	w.suspension_max_force = 9000.0
	w.wheel_friction_slip = 3.2
	w.damping_compression = 0.9
	w.damping_relaxation = 1.0
	add_child(w)
	wheel_nodes[slot_id] = w
	return w


func _drop_wheel_node(slot_id: String) -> void:
	var w = wheel_nodes.get(slot_id)
	if is_instance_valid(w):
		w.queue_free()
	wheel_nodes.erase(slot_id)


func installed_wheel_count() -> int:
	var n := 0
	for sid in slots:
		if sid.begins_with("wheel") and get_part(sid):
			n += 1
	return n


# ----------------------------------------------------------------- driving

func _physics_process(delta: float) -> void:
	_crash_cooldown = maxf(_crash_cooldown - delta, 0.0)
	_detect_crash(delta)
	_prev_velocity = linear_velocity

	var throttle := 0.0
	var braking := 0.0
	var steer_axis := 0.0
	var handbrake := false

	if has_driver and Game.state == Game.State.PLAYING:
		var fwd := Input.is_action_pressed("move_forward")
		var back := Input.is_action_pressed("move_back")
		steer_axis = Input.get_axis("move_right", "move_left")
		handbrake = Input.is_action_pressed("jump")
		# Exhausted drivers drift: fatigue has to matter behind the wheel.
		if Game.fatigue < 20.0 and speed_kmh() > 20.0:
			steer_axis += sin(Time.get_ticks_msec() * 0.0011) * 0.22 * (1.0 - Game.fatigue / 20.0)

		var fspeed := forward_speed()
		if fwd:
			throttle = 1.0
		elif back:
			if fspeed > 1.0:
				braking = 1.0
			else:
				throttle = -0.55
		_handle_driver_buttons(delta)

	# Engine simulation
	var fspeed2 := forward_speed()
	var force := sim.tick(delta, absf(throttle), parts_for_sim(), fspeed2)
	if sim.stall_reason != "" and not sim.running:
		Bus.car_stalled.emit(self, sim.stall_reason)
		sim.stall_reason = ""
	# Godot convention: positive engine_force pushes +Z; our forward is -Z.
	engine_force = -force * signf(throttle) if throttle != 0.0 else 0.0

	# Brakes: pedal, handbrake, light engine braking.
	var brake_val := braking * 38.0
	if handbrake:
		brake_val = maxf(brake_val, 42.0)
	if throttle == 0.0 and braking == 0.0:
		brake_val = maxf(brake_val, 0.6 if sim.running else 1.4)
	brake = brake_val

	# Handbrake loosens rear grip for skids.
	for sid in wheel_nodes:
		var w: VehicleWheel3D = wheel_nodes[sid]
		if not is_instance_valid(w):
			continue
		if w.use_as_traction:
			w.wheel_friction_slip = 1.4 if handbrake else 3.2
		var part := get_part(sid)
		if part:
			w.wheel_radius = WHEEL_RADIUS if part.condition > 1.0 else 0.29
			if part.condition <= 1.0:
				w.wheel_friction_slip = 0.9

	# Steering with speed-sensitive limit.
	var max_steer := 0.55 / (1.0 + absf(fspeed2) * 0.045)
	steering = lerpf(steering, steer_axis * max_steer, clampf(7.0 * delta, 0.0, 1.0))

	# Missing wheels: drag the chassis.
	var missing := 4 - installed_wheel_count()
	linear_damp = 0.0 if missing == 0 else 0.8 * missing

	# Lights drain battery when the alternator isn't covering them.
	if lights_on:
		var battery := get_part("battery")
		var alt := get_part("alternator")
		var alt_ok := sim.running and alt and alt.condition > 20.0
		if battery and not alt_ok:
			battery.fluid = maxf(battery.fluid - 0.55 * delta, 0.0)
		if battery == null or battery.fluid <= 0.5:
			set_lights(false)
	_update_light_nodes()

	# Particles
	if _smoke:
		_smoke.emitting = sim.smoke > 0.25
		_smoke.amount_ratio = clampf(sim.smoke, 0.1, 1.0)
	if _steam:
		_steam.emitting = sim.steam > 0.1

	# Score
	if has_driver:
		Game.report_distance(-global_position.z)


func _handle_driver_buttons(delta: float) -> void:
	if Input.is_action_pressed("crank") and not sim.running:
		if sim.try_crank(delta, parts_for_sim()):
			Bus.car_started.emit(self)
	elif Input.is_action_just_released("crank"):
		sim.reset_crank()
	if Input.is_action_just_pressed("crank") and sim.running:
		sim.stop()
		Bus.car_stalled.emit(self, "engine off")
	if Input.is_action_just_pressed("headlights"):
		set_lights(not lights_on)
	if Input.is_action_just_pressed("horn"):
		var battery := get_part("battery")
		if battery and battery.fluid > 0.5:
			Bus.car_horn.emit(self)


func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)


func speed_kmh() -> float:
	return absf(forward_speed()) * 3.6


# ----------------------------------------------------------------- crashes

func _detect_crash(_delta: float) -> void:
	if _crash_cooldown > 0.0:
		return
	var dv := linear_velocity - _prev_velocity
	var imp := dv.length()
	if imp < 3.2:
		return
	_crash_cooldown = 0.35
	# Direction the hit came FROM, in local space.
	var local_dir := (global_basis.inverse() * -dv).normalized()
	var zone := "front"
	var ax := absf(local_dir.x)
	var ay := absf(local_dir.y)
	var az := absf(local_dir.z)
	if ay > ax and ay > az:
		zone = "bottom"
	elif ax > az:
		zone = "left" if local_dir.x < 0.0 else "right"
	else:
		zone = "front" if local_dir.z < 0.0 else "rear"
	_apply_crash(zone, (imp - 2.8) * 7.5, dv)
	Bus.car_crashed.emit(self, imp, global_position)
	if has_driver and imp > 5.0:
		Game.damage_player((imp - 5.0) * 5.0, "car crash")


const ZONE_DAMAGE := {
	"front": {"bumper_f": 2.0, "radiator": 1.5, "headlight_l": 1.1, "headlight_r": 1.1,
		"hood": 0.9, "engine": 0.45, "carburetor": 0.2, "air_filter": 0.2,
		"spark_plugs": 0.12, "alternator": 0.25, "fuel_pump": 0.18, "battery": 0.3,
		"wheel_fl": 0.3, "wheel_fr": 0.3},
	"rear": {"bumper_r": 2.0, "fuel_tank": 1.1, "muffler": 1.0,
		"wheel_rl": 0.3, "wheel_rr": 0.3},
	"left": {"door_l": 1.6, "wheel_fl": 0.6, "wheel_rl": 0.6, "headlight_l": 0.5},
	"right": {"door_r": 1.6, "wheel_fr": 0.6, "wheel_rr": 0.6, "headlight_r": 0.5},
	"bottom": {"wheel_fl": 0.9, "wheel_fr": 0.9, "wheel_rl": 0.9, "wheel_rr": 0.9,
		"muffler": 0.7, "fuel_tank": 0.4, "engine": 0.15},
}

const PANEL_IDS := ["door", "hood", "bumper", "headlight"]


func _apply_crash(zone: String, damage: float, dv: Vector3) -> void:
	var weights: Dictionary = ZONE_DAMAGE.get(zone, {})
	# Bumpers and hood absorb for what's behind them.
	var absorb := 1.0
	if zone == "front" and _part_alive("bumper_f"):
		absorb = 0.5
	elif zone == "rear" and _part_alive("bumper_r"):
		absorb = 0.5
	var hood_absorb := 0.55 if _part_alive("hood") else 1.0

	for sid in weights:
		var part := get_part(sid)
		if part == null:
			continue
		var w: float = weights[sid]
		var dmg: float = damage * w
		if sid.begins_with("bumper"):
			dmg *= 1.0  # bumpers take it raw
		else:
			dmg *= absorb
			if zone == "front" and not sid.begins_with("wheel") and sid != "hood" \
					and not sid.begins_with("headlight") and sid != "radiator":
				dmg *= hood_absorb
		part.wear(dmg * randf_range(0.7, 1.3))
		_maybe_tear(sid, part, dmg, dv)


func _part_alive(slot_id: String) -> bool:
	var p := get_part(slot_id)
	return p != null and p.condition > 0.0


func _maybe_tear(sid: String, part: CarPart, dmg: float, dv: Vector3) -> void:
	# Threshold tuned so panels survive parking-lot bumps (~15 km/h delta-v)
	# but real crashes send them flying.
	if dmg < 28.0:
		return
	var tearable: bool = part.part_id in PANEL_IDS
	if part.part_id == "battery" and dmg > 40.0:
		tearable = true
	if not tearable:
		return
	var prob: float = clampf(dmg / 90.0 + (1.0 - part.condition / 100.0) * 0.35, 0.0, 0.92)
	if randf() > prob:
		return
	var out_dir := (part.global_position - global_position).normalized()
	var imp := out_dir * clampf(dmg * 6.0, 40.0, 320.0) + Vector3.UP * 60.0 - dv * 8.0
	part.tear_off(imp * part.mass * 0.06)


# ----------------------------------------------------------------- misc

func toggle_hood() -> void:
	if _hood_marker == null:
		return
	hood_open = not hood_open
	var tween := create_tween()
	tween.tween_property(_hood_marker, "rotation_degrees:x",
			-62.0 if hood_open else 0.0, 0.35).set_trans(Tween.TRANS_CUBIC)


func set_lights(on: bool) -> void:
	var hl_l := get_part("headlight_l")
	var hl_r := get_part("headlight_r")
	var battery := get_part("battery")
	var any_light := (hl_l and hl_l.condition > 5.0) or (hl_r and hl_r.condition > 5.0)
	lights_on = on and any_light and battery != null and battery.fluid > 0.5


func _update_light_nodes() -> void:
	for i in range(_headlight_spots.size()):
		var spot := _headlight_spots[i]
		if not is_instance_valid(spot):
			continue
		var part := get_part("headlight_l" if i == 0 else "headlight_r")
		spot.visible = lights_on and part != null and part.condition > 5.0


func register_headlight_spot(spot: SpotLight3D) -> void:
	_headlight_spots.append(spot)
	spot.visible = false


func add_fuel(liters: float) -> float:
	var tank := get_part("fuel_tank")
	if tank == null:
		return 0.0
	var space := tank.fluid_cap() - tank.fluid
	var poured := minf(liters, space)
	tank.fluid += poured
	return poured


func fuel_amount() -> float:
	var tank := get_part("fuel_tank")
	return tank.fluid if tank else 0.0


# --- seats ---

func enter(player: Node3D) -> void:
	if has_driver:
		return
	has_driver = true
	driver = player
	Game.current_car = self
	if player.has_method("sit_in"):
		player.sit_in(self)
	Bus.player_entered_car.emit(self)


func exit() -> void:
	if not has_driver:
		return
	has_driver = false
	var p := driver
	driver = null
	Game.current_car = null
	if p and p.has_method("stand_at"):
		var spot := global_position + global_basis.x * -2.2 + Vector3.UP * 0.6
		p.stand_at(spot)
	Bus.player_exited_car.emit(self)


func seat_global_position() -> Vector3:
	return to_global(Vector3(-0.38, 0.95, 0.18))


## Summary rows for the HUD car panel.
func parts_summary() -> Array:
	var rows := []
	for sid in slots:
		var part := get_part(sid)
		rows.append({
			"slot": sid,
			"name": part.display_name() if part else str(slots[sid]["accepts"]),
			"cond": part.condition if part else -1.0,
		})
	return rows


# ----------------------------------------------------------------- particles

func _build_particles() -> void:
	_smoke = _make_puff(Color(0.15, 0.14, 0.13, 0.55), Vector3(0, 0.9, -1.45), 3.0)
	_steam = _make_puff(Color(0.92, 0.92, 0.95, 0.5), Vector3(0, 0.85, -1.9), 2.2)


func _make_puff(color: Color, pos: Vector3, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 18.0
	mat.initial_velocity_min = 0.6
	mat.initial_velocity_max = 1.4
	mat.gravity = Vector3(0, 0.5, 0)
	mat.scale_min = 0.4
	mat.scale_max = 1.1
	mat.color = color
	p.process_material = mat
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var qmat := StandardMaterial3D.new()
	qmat.albedo_color = color
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = qmat
	p.draw_pass_1 = quad
	p.amount = 24
	p.lifetime = life
	p.emitting = false
	p.position = pos
	add_child(p)
	return p
