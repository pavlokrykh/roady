extends Node3D
## Game bootstrap. Wires together whichever systems exist on disk —
## optional modules (world streamer, day/night, HUD, audio, events) are
## loaded by path so the core game boots even while they're being built.

const OPTIONAL := {
	"world": "res://src/world/world_streamer.gd",
	"daynight": "res://src/env/day_night.gd",
	"hud": "res://src/ui/hud.gd",
	"menus": "res://src/ui/menus.gd",
	"audio": "res://src/audio/audio_director.gd",
	"events": "res://src/events/director.gd",
}

var player: Player = null
var starter_car: Car = null
var modules: Dictionary = {}
var _smoke_mode := false
var _fallback_prompt: Label = null
var _fallback_info: Label = null


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_smoke_mode = "--smoke" in args
	var seed_val := 0
	for a in args:
		if a.begins_with("--seed="):
			seed_val = int(a.trim_prefix("--seed="))

	Game.start_run(seed_val)

	if "--shots" in args:
		Game.set_meta("ui_splash_seen", true)   # skip the title splash overlay

	_setup_optional_modules()
	if not modules.has("daynight"):
		_fallback_environment()
	if not modules.has("world"):
		_fallback_ground()

	_spawn_player_and_car()

	if not modules.has("hud"):
		_fallback_hud()
	if not _smoke_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _smoke_mode:
		_run_smoke_test()
	elif "--boottest" in args:
		_run_boot_test()
	elif "--shots" in args:
		_run_shots()
	elif "--drivetest" in args:
		_run_drive_test()
	elif "--longdrive" in args:
		_run_long_drive()
	elif "--exittest" in args:
		_run_exit_test()


func _setup_optional_modules() -> void:
	for key in OPTIONAL:
		var path: String = OPTIONAL[key]
		if ResourceLoader.exists(path):
			var script = load(path)
			if script:
				var node = script.new()
				node.name = "Module_" + key
				add_child(node)
				modules[key] = node


func _spawn_player_and_car() -> void:
	player = Player.new()
	add_child(player)
	player.global_position = Vector3(3.5, 1.2, -4.0)
	Game.player = player

	var car := CarFactory.build("sedan", Palette.CAR_COLORS[0], CarFactory.starter_config(), Game.rng)
	add_child(car)
	car.global_position = Vector3(0, 1.0, -8.0)
	starter_car = car

	# Starting supplies scattered by the car.
	_spawn_item("jerry_can", Vector3(2.2, 0.8, -6.5), 4.0)
	_spawn_item("water_bottle", Vector3(2.6, 0.8, -7.2))
	_spawn_item("canned_food", Vector3(2.9, 0.8, -6.8))
	_spawn_item("oil_can", Vector3(2.0, 0.8, -7.6))
	_spawn_item("gnome", Vector3(4.2, 0.8, -6.0))


func _spawn_item(id: String, pos: Vector3, fluid := -1.0) -> Item:
	var it := Item.create(id, fluid)
	add_child(it)
	it.global_position = pos
	return it


func _process(_delta: float) -> void:
	if Game.state == Game.State.PLAYING and player and player.mode == Player.PMode.WALKING:
		Game.report_distance(-player.global_position.z)
	_update_fallback_hud()
	if Input.is_action_just_pressed("pause") and not modules.has("menus"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE \
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


# --------------------------------------------------------------- fallbacks
# Minimal stand-ins so the core loop is playable before the full modules land.

func _fallback_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.8)
	sky_mat.sky_horizon_color = Color(0.85, 0.8, 0.65)
	sky_mat.ground_bottom_color = Color(0.7, 0.6, 0.45)
	sky_mat.ground_horizon_color = Color(0.85, 0.8, 0.65)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.78, 0.62)
	env.fog_density = 0.0015
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _fallback_ground() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	add_child(ground)
	var plane := PlaneMesh.new()
	plane.size = Vector2(800, 4000)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = Palette.mat(Palette.SAND)
	mi.position = Vector3(0, 0.01, -1800)
	add_child(mi)
	var road := MeshLib.box(Vector3(9.0, 0.05, 4000), Palette.ASPHALT, Vector3(0, 0.03, -1800), self)
	road.material_override = Palette.mat(Palette.ASPHALT, 0.0, 1.0)
	# A couple of derelicts to loot during early testing.
	for i in range(3):
		var z := -60.0 - i * 90.0
		var car := CarFactory.build("pickup" if i % 2 == 0 else "sedan",
				CarFactory.random_paint(Game.rng),
				CarFactory.derelict_config(Game.rng, 0.5), Game.rng)
		add_child(car)
		car.global_position = Vector3(8.0 + (i % 2) * -19.0, 1.0, z)
		car.rotation_degrees.y = Game.rng.randf_range(0, 360)


func _fallback_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.7)
	dot.size = Vector2(4, 4)
	dot.anchor_left = 0.5
	dot.anchor_top = 0.5
	dot.anchor_right = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = -2
	dot.offset_top = -2
	dot.offset_right = 2
	dot.offset_bottom = 2
	layer.add_child(dot)
	_fallback_prompt = Label.new()
	_fallback_prompt.anchor_left = 0.5
	_fallback_prompt.anchor_right = 0.5
	_fallback_prompt.anchor_top = 0.62
	_fallback_prompt.anchor_bottom = 0.62
	_fallback_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_fallback_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_fallback_prompt)
	_fallback_info = Label.new()
	_fallback_info.position = Vector2(16, 16)
	layer.add_child(_fallback_info)


func _update_fallback_hud() -> void:
	if _fallback_prompt == null or player == null:
		return
	var txt := player.current_prompt
	if player.inspect_text != "":
		txt += "\n" + player.inspect_text
	_fallback_prompt.text = txt
	var car := Game.current_car
	var car_txt := ""
	if car:
		car_txt = "\n%d km/h  rpm %d  fuel %.1fL  heat %d°C  %s" % [
			int(car.speed_kmh()), int(car.sim.rpm), car.fuel_amount(),
			int(car.sim.heat), "RUNNING" if car.sim.running else "OFF"]
	_fallback_info.text = "HP %d  food %d  water %d  rest %d\n%.0f m  day %d  %02d:%02d%s" % [
		int(Game.health), int(Game.hunger), int(Game.thirst), int(Game.fatigue),
		Game.distance, Game.day, int(Game.hour), int(fmod(Game.hour, 1.0) * 60), car_txt]


## Boot, run a few seconds, quit clean. Script errors show up in the output.
func _run_boot_test() -> void:
	print("BOOTTEST: started, modules: %s" % str(modules.keys()))
	await get_tree().create_timer(4.0).timeout
	print("BOOTTEST OK (fps ~%d)" % int(Engine.get_frames_per_second()))
	get_tree().quit(0)


# --------------------------------------------------------------- long drive
# Streams several km of world at 5x time: catches chunk spawn/despawn bugs,
# structure-embedded car handling, and long-haul sim drift.

func _run_long_drive() -> void:
	print("LONGDRIVE: starting")
	Bus.car_stalled.connect(func(_c, r): print("LONGDRIVE: stall: %s at %.0f m" % [r, Game.distance]))
	Bus.car_crashed.connect(func(_c, i, _p): print("LONGDRIVE: crash %.1f at %.0f m" % [i, Game.distance]))
	Bus.part_torn_off.connect(func(_c, p): print("LONGDRIVE: tore off %s at %.0f m" % [p.part_id, Game.distance]))
	await get_tree().create_timer(1.5).timeout
	starter_car.enter(player)
	await get_tree().create_timer(0.3).timeout
	starter_car.get_part("fuel_tank").fluid = 30.0

	var ws = modules.get("world")
	var frames := 0
	var stuck_frames := 0
	var reverse_frames := 0
	Input.action_press("move_forward")
	while Game.distance < 1800.0 and frames < 60 * 60 * 8:
		await get_tree().physics_frame
		frames += 1
		if frames % 1800 == 0:
			print("LONGDRIVE: ... %.0f m, %.0f km/h, running=%s" % [Game.distance,
					starter_car.speed_kmh() if is_instance_valid(starter_car) else -1.0,
					str(starter_car.sim.running) if is_instance_valid(starter_car) else "?"])
		if not is_instance_valid(starter_car) or not is_instance_valid(player):
			break
		# A seized engine is unrecoverable: bail with diagnostics.
		var eng := starter_car.get_part("engine")
		if eng == null or eng.condition <= 0.0:
			print("LONGDRIVE: engine seized/destroyed, aborting")
			break
		# Re-crank after any stall.
		if not starter_car.sim.running:
			if not Input.is_action_pressed("crank"):
				Input.action_press("crank")
		elif Input.is_action_pressed("crank"):
			Input.action_release("crank")
		# Back away from whatever we're pinned against.
		if reverse_frames > 0:
			reverse_frames -= 1
			Input.action_press("move_back")
			Input.action_release("move_forward")
			Input.action_press("move_right")
			if reverse_frames == 0:
				Input.action_release("move_back")
				Input.action_release("move_right")
			continue
		# Limp mode: don't cook a damaged engine.
		if starter_car.sim.heat > 112.0:
			Input.action_release("move_forward")
			continue
		# Stuck against an obstacle: schedule a reverse burst.
		if starter_car.sim.running and Input.is_action_pressed("move_forward") \
				and starter_car.speed_kmh() < 3.0:
			stuck_frames += 1
			if stuck_frames > 240:
				stuck_frames = 0
				reverse_frames = 130
				continue
		else:
			stuck_frames = 0
		# Crashes can spin the car around: U-turn until heading north again.
		var heading_north: bool = (-starter_car.global_basis.z).z < -0.2
		if not heading_north:
			if starter_car.speed_kmh() > 20.0:
				Input.action_release("move_forward")
			elif starter_car.sim.running and not Input.is_action_pressed("move_forward"):
				Input.action_press("move_forward")
			Input.action_press("move_left")
			Input.action_release("move_right")
			continue
		# Cruise control: cap speed so crashes stay survivable.
		if starter_car.speed_kmh() > 58.0:
			Input.action_release("move_forward")
		elif starter_car.sim.running and not Input.is_action_pressed("move_forward"):
			Input.action_press("move_forward")
		# Duty-cycled steering toward the road centerline (gentler than
		# full-frame bang-bang, avoids high-speed weave).
		var err: float = (ws.road_x(starter_car.global_position.z) if ws else 0.0) \
				- starter_car.global_position.x
		var steer_on := frames % 4 < 2
		if err < -2.5 and steer_on:
			Input.action_press("move_left")
			Input.action_release("move_right")
		elif err > 2.5 and steer_on:
			Input.action_press("move_right")
			Input.action_release("move_left")
		else:
			Input.action_release("move_left")
			Input.action_release("move_right")
	Input.action_release("move_forward")
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("crank")
	Engine.time_scale = 1.0

	var failures: Array[String] = []
	if not is_instance_valid(player):
		failures.append("player node was freed mid-drive")
	if not is_instance_valid(starter_car):
		failures.append("car node was freed mid-drive")
	if Game.distance < 1800.0:
		failures.append("only covered %.0f m" % Game.distance)
	if is_instance_valid(starter_car):
		print("LONGDRIVE: %.0f m, fuel %.1f L left, engine %d%%, heat %d°C" % [
			Game.distance, starter_car.fuel_amount(),
			int(starter_car.get_part("engine").condition if starter_car.get_part("engine") else -1),
			int(starter_car.sim.heat)])
	if failures.is_empty():
		print("LONGDRIVE OK")
		get_tree().quit(0)
	else:
		for f in failures:
			print("LONGDRIVE FAIL: " + f)
		get_tree().quit(1)


# ---------------------------------------------------------------- exit test
# Repro probe for "car sinks into the ground after getting out": enter the
# starter car, idle, exit, then watch the car's Y for several seconds.

func _run_exit_test() -> void:
	print("EXITTEST: starting")
	await get_tree().create_timer(1.5).timeout
	var y0 := starter_car.global_position.y
	print("EXITTEST: settled car y=%.3f" % y0)

	starter_car.enter(player)
	for i in range(180):
		await get_tree().physics_frame
		if i % 60 == 0:
			print("EXITTEST seated f=%d: car y=%.3f" % [i, starter_car.global_position.y])

	print("EXITTEST: exiting — car y=%.3f" % starter_car.global_position.y)
	starter_car.exit()
	var min_y := starter_car.global_position.y
	for i in range(480):
		await get_tree().physics_frame
		min_y = minf(min_y, starter_car.global_position.y)
		if i % 30 == 0:
			var w: VehicleWheel3D = starter_car.wheel_nodes.values()[0]
			print("EXITTEST after-exit f=%d: car y=%.3f vel_y=%.2f contact=%s player_y=%.2f" % [
				i, starter_car.global_position.y, starter_car.linear_velocity.y,
				str(w.is_in_contact()), player.global_position.y])

	var drop := y0 - starter_car.global_position.y
	print("EXITTEST: final car y=%.3f (min %.3f), drop from settled: %.3f m" % [
		starter_car.global_position.y, min_y, drop])
	var failures: Array[String] = []
	if drop > 0.35 or min_y < y0 - 0.5:
		failures.append("car sank %.2f m after exit" % drop)
	if player.mode != Player.PMode.WALKING:
		failures.append("player not walking after exit")
	if player.collision_layer == 0:
		failures.append("player collision never re-enabled")

	# Full cycle: get back in and out once more.
	starter_car.enter(player)
	for i in range(60):
		await get_tree().physics_frame
	if player.mode != Player.PMode.SEATED:
		failures.append("re-enter failed")
	starter_car.exit()
	for i in range(120):
		await get_tree().physics_frame
	var drop2 := y0 - starter_car.global_position.y
	print("EXITTEST: after 2nd cycle car y=%.3f (drop %.3f)" % [
		starter_car.global_position.y, drop2])
	if drop2 > 0.35:
		failures.append("car sank %.2f m after second exit" % drop2)

	if failures.is_empty():
		print("EXITTEST OK")
		get_tree().quit(0)
	else:
		for f in failures:
			print("EXITTEST FAIL: " + f)
		get_tree().quit(1)


# --------------------------------------------------------------- drive test
# End-to-end driving loop through the REAL input path: enter, crank with C,
# hold W, verify speed/distance/fuel burn, brake, get out.

func _run_drive_test() -> void:
	print("DRIVETEST: starting")
	var failures: Array[String] = []
	await get_tree().create_timer(1.5).timeout

	starter_car.enter(player)
	await get_tree().create_timer(0.4).timeout
	if Game.current_car != starter_car or player.mode != Player.PMode.SEATED:
		failures.append("enter car failed")

	var fuel0 := starter_car.fuel_amount()
	Input.action_press("crank")
	var waited := 0.0
	while not starter_car.sim.running and waited < 15.0:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	Input.action_release("crank")
	if not starter_car.sim.running:
		failures.append("engine never started via crank action")
	else:
		print("DRIVETEST: engine caught after %.1f s" % waited)
		var max_speed := 0.0
		var x_before_turn := 0.0
		Input.action_press("move_forward")
		for i in range(60 * 12):
			await get_tree().physics_frame
			max_speed = maxf(max_speed, starter_car.speed_kmh())
			if i == 120:
				Input.action_press("camera_view")
			elif i == 126:
				Input.action_release("camera_view")
			elif i == 200:
				if not player.third_person or player.camera.global_position\
						.distance_to(starter_car.global_position) < 4.0:
					failures.append("V did not switch to chase camera")
				Input.action_press("camera_view")
			elif i == 206:
				Input.action_release("camera_view")
			elif i == 280:
				if player.third_person or player.camera.global_position\
						.distance_to(starter_car.seat_global_position()) > 2.0:
					failures.append("V did not restore cabin camera")
			elif i == 420:
				x_before_turn = starter_car.global_position.x
				Input.action_press("move_left")
			elif i == 540:
				Input.action_release("move_left")
		Input.action_release("move_forward")
		if starter_car.global_position.x > x_before_turn - 1.0:
			failures.append("steering left did not move car left (dx=%.1f)" %
					(starter_car.global_position.x - x_before_turn))
		print("DRIVETEST: max speed %.1f km/h, distance %.1f m, rpm %d, gear %d" %
				[max_speed, Game.distance, int(starter_car.sim.rpm), starter_car.sim.gear])
		if max_speed < 30.0:
			failures.append("max speed only %.1f km/h" % max_speed)
		if Game.distance < 50.0:
			failures.append("distance only %.1f m" % Game.distance)
		if starter_car.fuel_amount() >= fuel0:
			failures.append("no fuel burned while driving")
		# Hold the brake until the car stops (holding S past zero means
		# reverse, so release like a player would), then verify it stays put.
		Input.action_press("move_back")
		var brake_frames := 0
		while starter_car.speed_kmh() > 2.0 and brake_frames < 60 * 8:
			await get_tree().physics_frame
			brake_frames += 1
		Input.action_release("move_back")
		print("DRIVETEST: braked to %.1f km/h in %.1f s" %
				[starter_car.speed_kmh(), brake_frames / 60.0])
		if brake_frames >= 60 * 8:
			failures.append("brakes failed (still %.1f km/h after 8 s)" %
					starter_car.speed_kmh())
		for i in range(60):
			await get_tree().physics_frame
		if starter_car.speed_kmh() > 6.0:
			failures.append("car did not stay stopped (%.1f km/h)" %
					starter_car.speed_kmh())

	starter_car.exit()
	await get_tree().create_timer(0.4).timeout
	if player.mode != Player.PMode.WALKING:
		failures.append("exit car failed")

	if failures.is_empty():
		print("DRIVETEST OK")
		get_tree().quit(0)
	else:
		for f in failures:
			print("DRIVETEST FAIL: " + f)
		get_tree().quit(1)


# --------------------------------------------------------------- screenshots
# Windowed-only: flies a camera through scripted viewpoints and saves PNGs
# to /tmp/road_shots for visual verification.

func _ground_y(x: float, z: float) -> float:
	var ws = modules.get("world")
	if ws and ws.has_method("height_at"):
		return ws.height_at(x, z)
	return 0.0


func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/road_shots")
	await get_tree().create_timer(2.0).timeout

	# Controlled structure placements for framing.
	var spots := {"gas_station": -70.0, "billboard": -120.0, "attraction": -160.0}
	if ResourceLoader.exists("res://src/world/structures.gd"):
		var structures = load("res://src/world/structures.gd")
		for kind in spots:
			var z: float = spots[kind]
			var node: Node3D = structures.build(kind, Game.rng)
			add_child(node)
			var ws = modules.get("world")
			var rx: float = ws.road_x(z) if ws else 0.0
			node.global_position = Vector3(rx + 19.0, _ground_y(rx + 19.0, z), z)

	var cam := Camera3D.new()
	cam.fov = 75.0
	add_child(cam)
	cam.current = true

	var car_pos: Vector3 = starter_car.global_position
	starter_car.toggle_hood()
	var shots := [
		{"n": "01_spawn", "h": 10.5, "pos": Vector3(5.5, 2.6, -2.5), "at": car_pos + Vector3(0, 0.6, 0)},
		{"n": "02_road_north", "h": 10.5, "pos": Vector3(2.0, 3.2, 6.0), "at": Vector3(0, 1.0, -90)},
		{"n": "03_engine_bay", "h": 10.5, "pos": car_pos + Vector3(1.7, 1.5, -2.6), "at": car_pos + Vector3(0, 0.4, -1.6)},
		{"n": "04_interior", "h": 10.5, "seated": true},
		{"n": "05_gas_station", "h": 11.0, "pos": Vector3(2.0, 3.0, -52), "at": Vector3(22, 2.0, -72)},
		{"n": "06_billboard", "h": 11.0, "pos": Vector3(0.0, 2.6, -103), "at": Vector3(20, 5.0, -122)},
		{"n": "07_attraction", "h": 11.0, "pos": Vector3(1.0, 3.0, -140), "at": Vector3(20, 4.0, -162)},
		{"n": "08_crash_aftermath", "h": 12.0, "pos": car_pos + Vector3(4.5, 2.2, 3.5), "at": car_pos + Vector3(0, 0.5, 0)},
		{"n": "09_dawn_dunes", "h": 6.9, "pos": Vector3(36.0, 14.0, -240), "at": Vector3(-20, 0, -310)},
		{"n": "10_night_lights", "h": 22.4, "pos": car_pos + Vector3(3.4, 1.8, -6.5), "at": car_pos + Vector3(-0.5, 0.7, -1.5)},
	]
	for s in shots:
		Game.hour = s["h"]
		if s.get("seated", false):
			starter_car.enter(player)
			await get_tree().create_timer(1.0).timeout
			player.camera.current = true
			await get_tree().create_timer(0.2).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/road_shots/%s.png" % s["n"])
			print("SHOT %s" % s["n"])
			starter_car.exit()
			await get_tree().create_timer(0.5).timeout
			cam.current = true
			continue
		if s["n"] == "08_crash_aftermath":
			starter_car._apply_crash("left", 55.0, Vector3(7, 0, 0))
			starter_car._apply_crash("front", 45.0, Vector3(0, 0, 9))
			await get_tree().create_timer(2.0).timeout
		if s["n"] == "10_night_lights":
			starter_car.set_lights(true)
		if player:
			player.global_position = (s["pos"] as Vector3) + Vector3(2, 0.5, 2)
			player.velocity = Vector3.ZERO
		cam.global_position = s["pos"]
		cam.look_at(s["at"])
		await get_tree().create_timer(0.9).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/road_shots/%s.png" % s["n"])
		print("SHOT %s" % s["n"])
	print("SHOTS DONE")
	get_tree().quit(0)


# --------------------------------------------------------------- smoke test

func _run_smoke_test() -> void:
	print("SMOKE: starting")
	await get_tree().create_timer(1.0).timeout
	var failures: Array[String] = []

	if get_tree().get_nodes_in_group("cars").is_empty():
		failures.append("no cars spawned")
	var car := starter_car
	if car == null:
		failures.append("no starter car")
	else:
		# Engine should crank with a healthy battery and fuel in the tank.
		car.get_part("battery").fluid = 100.0
		car.get_part("fuel_tank").fluid = maxf(car.get_part("fuel_tank").fluid, 10.0)
		var caught := false
		for i in range(400):
			if car.sim.try_crank(0.1, car.parts_for_sim()):
				caught = true
				break
		if not caught:
			failures.append("engine never caught")
		else:
			# Tick the sim, expect force and fuel burn.
			var fuel0: float = car.get_part("fuel_tank").fluid
			var force := 0.0
			for i in range(120):
				force = car.sim.tick(1.0 / 60.0, 1.0, car.parts_for_sim(), 10.0)
			if force <= 0.0:
				failures.append("engine produced no force")
			if car.get_part("fuel_tank").fluid >= fuel0:
				failures.append("no fuel burned")
		# Part removal/installation round-trip.
		var carb := car.remove_part("carburetor")
		if carb == null:
			failures.append("remove_part failed")
		else:
			carb.set_free(self, Transform3D(Basis(), Vector3(5, 2, -5)))
			await get_tree().physics_frame
			if not car.install_part(carb, "carburetor"):
				failures.append("install_part failed")
		# Crash damage: simulate a frontal hit.
		var rad_cond: float = car.get_part("radiator").condition
		car._apply_crash("front", 40.0, Vector3(0, 0, 8))
		if car.get_part("radiator") and car.get_part("radiator").condition >= rad_cond:
			failures.append("crash did no damage")

	if player == null:
		failures.append("no player")
	else:
		var can := _spawn_item("water_bottle", player.global_position + Vector3(0, 1, -1))
		await get_tree().physics_frame
		player.pick_up_item(can)
		if player.pockets.is_empty():
			failures.append("pocket pickup failed")

	await get_tree().create_timer(0.5).timeout
	if failures.is_empty():
		print("SMOKE OK")
		get_tree().quit(0)
	else:
		for f in failures:
			print("SMOKE FAIL: " + f)
		get_tree().quit(1)
