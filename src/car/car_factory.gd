class_name CarFactory
## Builds complete cars: chassis visuals, collision, slot markers, lights,
## interact zones — then installs parts from a config dictionary.
##
## parts config: slot_id -> {"cond": float, "fluid": float} or null/absent.

const CAR_NAMES := ["Rustbucket", "Dune Whale", "Old Faithful", "The Regret",
	"Sandworm", "Mirage", "Tin Lizzy", "Road Queen", "Vulture", "Last Legs"]


static func build(style: String, paint: Color, parts: Dictionary,
		rng: RandomNumberGenerator = null) -> Car:
	var car := Car.new()
	car.paint = paint
	if rng:
		car.car_name = CAR_NAMES[rng.randi_range(0, CAR_NAMES.size() - 1)]
	car.name = "Car_" + style

	_build_chassis(car, style, paint)
	_build_slots(car, style)
	_build_zones(car)
	_build_lights(car)

	for sid in parts:
		var cfg = parts[sid]
		if cfg == null:
			continue
		var accepts: String = car.slots[sid]["accepts"]
		var part := CarPart.create(accepts, cfg.get("cond", 50.0), cfg.get("fluid", -1.0), paint)
		car.install_part(part, sid)
	return car


# ------------------------------------------------------------------ visuals

static func _build_chassis(car: Car, style: String, paint: Color) -> void:
	var is_pickup := style == "pickup"
	var body := Node3D.new()
	body.name = "Body"
	car.add_child(body)

	# Rear body shell (front third is the open engine bay).
	if is_pickup:
		# Cab floor + bed
		MeshLib.box(Vector3(1.8, 0.55, 2.0), paint, Vector3(0, 0.62, 0.05), body, 0.25, 0.6)
		MeshLib.box(Vector3(1.8, 0.32, 1.85), paint, Vector3(0, 0.5, 1.4), body, 0.25, 0.6)
		MeshLib.box(Vector3(0.08, 0.32, 1.85), paint, Vector3(-0.86, 0.82, 1.4), body, 0.25, 0.6)
		MeshLib.box(Vector3(0.08, 0.32, 1.85), paint, Vector3(0.86, 0.82, 1.4), body, 0.25, 0.6)
		MeshLib.box(Vector3(1.8, 0.32, 0.08), paint, Vector3(0, 0.82, 2.28), body, 0.25, 0.6)
	else:
		MeshLib.box(Vector3(1.8, 0.55, 3.3), paint, Vector3(0, 0.62, 0.7), body, 0.25, 0.6)
		# Trunk lid
		MeshLib.box(Vector3(1.7, 0.06, 1.1), paint, Vector3(0, 0.93, 1.72), body, 0.25, 0.6)

	# Engine bay: floor, fenders, front panel.
	MeshLib.box(Vector3(1.8, 0.12, 1.4), Palette.METAL_DARK, Vector3(0, 0.38, -1.6), body, 0.4, 0.7)
	MeshLib.box(Vector3(0.18, 0.55, 1.4), paint, Vector3(-0.81, 0.62, -1.6), body, 0.25, 0.6)
	MeshLib.box(Vector3(0.18, 0.55, 1.4), paint, Vector3(0.81, 0.62, -1.6), body, 0.25, 0.6)
	MeshLib.box(Vector3(1.8, 0.55, 0.14), paint, Vector3(0, 0.62, -2.25), body, 0.25, 0.6)
	MeshLib.box(Vector3(0.55, 0.22, 0.05), Palette.METAL_DARK, Vector3(0, 0.6, -2.3), body, 0.6, 0.4)

	# Cabin
	var cab_z := -0.1 if is_pickup else 0.35
	var cab_len := 1.5 if is_pickup else 1.9
	var roof_len := cab_len * 0.78
	MeshLib.box(Vector3(1.7, 0.08, roof_len), paint, Vector3(0, 1.52, cab_z + 0.1), body, 0.25, 0.6)
	# Windshield + rear glass
	var ws := MeshLib.box(Vector3(1.6, 0.05, 0.75), Palette.GLASS, Vector3(0, 1.25, cab_z - cab_len * 0.5 + 0.12), body, 0.1, 0.15)
	ws.rotation_degrees.x = -35.0
	var rg := MeshLib.box(Vector3(1.6, 0.05, 0.6), Palette.GLASS, Vector3(0, 1.28, cab_z + cab_len * 0.5 - 0.1), body, 0.1, 0.15)
	rg.rotation_degrees.x = 30.0
	# Pillars
	for px in [-0.82, 0.82]:
		MeshLib.box(Vector3(0.08, 0.55, 0.1), paint, Vector3(px, 1.22, cab_z - roof_len * 0.5 + 0.05), body, 0.25, 0.6)
		MeshLib.box(Vector3(0.08, 0.55, 0.1), paint, Vector3(px, 1.22, cab_z + roof_len * 0.5 + 0.1), body, 0.25, 0.6)

	# Interior: seats, dash, wheel
	for sx in [-0.4, 0.4]:
		MeshLib.box(Vector3(0.55, 0.14, 0.55), Color(0.3, 0.22, 0.18), Vector3(sx, 0.95, cab_z), body)
		MeshLib.box(Vector3(0.55, 0.55, 0.12), Color(0.3, 0.22, 0.18), Vector3(sx, 1.25, cab_z + 0.3), body)
	MeshLib.box(Vector3(1.6, 0.16, 0.3), Palette.METAL_DARK, Vector3(0, 1.1, cab_z - cab_len * 0.5 + 0.25), body)
	var sw := MeshLib.cyl(0.17, 0.03, Color(0.1, 0.1, 0.1), Vector3(-0.4, 1.12, cab_z - cab_len * 0.5 + 0.42), body)
	sw.rotation_degrees.x = 60.0

	# Taillights
	MeshLib.glow_box(Vector3(0.22, 0.12, 0.04), Color(0.8, 0.1, 0.1), Vector3(-0.65, 0.72, 2.31), body, 0.8)
	MeshLib.glow_box(Vector3(0.22, 0.12, 0.04), Color(0.8, 0.1, 0.1), Vector3(0.65, 0.72, 2.31), body, 0.8)

	# Collision: chassis + cabin
	car.add_child(MeshLib.col_box(Vector3(1.8, 0.58, 4.55), Vector3(0, 0.62, 0)))
	car.add_child(MeshLib.col_box(Vector3(1.7, 0.6, roof_len + 0.2), Vector3(0, 1.25, cab_z + 0.08)))


static func _build_slots(car: Car, style: String) -> void:
	var defs := {
		"engine": ["engine", "front", Vector3(0, 0.66, -1.6)],
		"carburetor": ["carburetor", "front", Vector3(0, 0.98, -1.6)],
		"air_filter": ["air_filter", "front", Vector3(0, 1.1, -1.6)],
		"battery": ["battery", "front", Vector3(-0.58, 0.72, -1.12)],
		"spark_plugs": ["spark_plugs", "front", Vector3(0.26, 0.86, -1.6)],
		"fuel_pump": ["fuel_pump", "front", Vector3(0.56, 0.62, -1.25)],
		"radiator": ["radiator", "front", Vector3(0, 0.7, -2.08)],
		"alternator": ["alternator", "front", Vector3(-0.38, 0.55, -1.8)],
		"fuel_tank": ["fuel_tank", "rear", Vector3(0, 0.34, 1.55 if style == "pickup" else 1.75)],
		"muffler": ["muffler", "rear", Vector3(0.35, 0.28, 2.05)],
		"wheel_fl": ["wheel", "left", Vector3(-0.82, 0.42, -1.45)],
		"wheel_fr": ["wheel", "right", Vector3(0.82, 0.42, -1.45)],
		"wheel_rl": ["wheel", "left", Vector3(-0.82, 0.42, 1.45)],
		"wheel_rr": ["wheel", "right", Vector3(0.82, 0.42, 1.45)],
		"headlight_l": ["headlight", "front", Vector3(-0.6, 0.7, -2.28)],
		"headlight_r": ["headlight", "front", Vector3(0.6, 0.7, -2.28)],
		"door_l": ["door", "left", Vector3(-0.92, 1.08, -0.1 if style == "pickup" else 0.25)],
		"door_r": ["door", "right", Vector3(0.92, 1.08, -0.1 if style == "pickup" else 0.25)],
		"hood": ["hood", "front", Vector3(0, 0.95, -0.95)],
		"bumper_f": ["bumper", "front", Vector3(0, 0.42, -2.38)],
		"bumper_r": ["bumper", "rear", Vector3(0, 0.42, 2.38)],
	}
	for sid in defs:
		var d: Array = defs[sid]
		var marker := Marker3D.new()
		marker.name = "Slot_" + sid
		marker.position = d[2]
		car.add_child(marker)
		car.add_slot(sid, d[0], d[1], marker)


static func _build_zones(car: Car) -> void:
	var seat := InteractZone.create("seat", Vector3(0.5, 0.9, 0.6), Vector3(-0.4, 1.05, 0.15),
			"E — get in", car, car)
	seat.on_tap = func(player): car.enter(player)
	seat.label_provider = func():
		return "%s — E to get in" % car.car_name

	var cap := InteractZone.create("fuel_cap", Vector3(0.18, 0.22, 0.3), Vector3(0.92, 0.72, 1.5),
			"Fuel cap — LMB with jerry can to pour / siphon", car, car)
	cap.label_provider = func():
		var tank := car.get_part("fuel_tank")
		if tank == null:
			return "Fuel cap — no tank installed"
		return "Fuel cap (%.1f L) — LMB with jerry can: pour, hold RMB: siphon" % tank.fluid


static func _build_lights(car: Car) -> void:
	for x in [-0.6, 0.6]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(x, 0.74, -2.3)
		spot.rotation_degrees.x = -6.0
		spot.spot_range = 42.0
		spot.spot_angle = 30.0
		spot.light_energy = 6.0
		spot.light_color = Color(1.0, 0.95, 0.8)
		car.add_child(spot)
		car.register_headlight_spot(spot)
		MeshLib.glow_box(Vector3(0.18, 0.12, 0.03), Color(1.0, 0.97, 0.85),
				Vector3(x, 0.7, -2.33), car).visible = true


# ------------------------------------------------------------------ configs

## The player's starting car: runs, but everything is tired.
static func starter_config() -> Dictionary:
	return {
		"engine": {"cond": 62.0, "fluid": 3.1},
		"carburetor": {"cond": 55.0},
		"air_filter": {"cond": 45.0},
		"battery": {"cond": 70.0, "fluid": 65.0},
		"spark_plugs": {"cond": 58.0},
		"fuel_pump": {"cond": 75.0},
		"radiator": {"cond": 78.0, "fluid": 4.5},
		"alternator": {"cond": 72.0},
		"fuel_tank": {"cond": 88.0, "fluid": 17.0},
		"muffler": {"cond": 35.0},
		"wheel_fl": {"cond": 70.0}, "wheel_fr": {"cond": 64.0},
		"wheel_rl": {"cond": 72.0}, "wheel_rr": {"cond": 58.0},
		"headlight_l": {"cond": 80.0}, "headlight_r": {"cond": 40.0},
		"door_l": {"cond": 60.0}, "door_r": {"cond": 60.0},
		"hood": {"cond": 55.0},
		"bumper_f": {"cond": 50.0}, "bumper_r": {"cond": 45.0},
	}


## A derelict found in the desert. `quality` 0..1 controls how stripped it is.
static func derelict_config(rng: RandomNumberGenerator, quality: float) -> Dictionary:
	var cfg := {}
	var all := ["engine", "carburetor", "air_filter", "battery", "spark_plugs",
		"fuel_pump", "radiator", "alternator", "fuel_tank", "muffler",
		"wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr",
		"headlight_l", "headlight_r", "door_l", "door_r", "hood",
		"bumper_f", "bumper_r"]
	for sid in all:
		var present_chance := 0.35 + quality * 0.55
		if sid.begins_with("wheel"):
			present_chance = 0.5 + quality * 0.45
		if rng.randf() > present_chance:
			continue
		var cond := clampf(rng.randf_range(5.0, 35.0 + quality * 60.0), 1.0, 95.0)
		var entry := {"cond": cond}
		match sid:
			"engine":
				entry["fluid"] = rng.randf_range(0.0, 3.5) * quality
			"radiator":
				entry["fluid"] = rng.randf_range(0.0, 4.5) * quality
			"battery":
				entry["fluid"] = rng.randf_range(0.0, 60.0) * quality
			"fuel_tank":
				entry["fluid"] = rng.randf_range(0.0, 18.0) * (0.3 + quality * 0.7)
		cfg[sid] = entry
	return cfg


static func random_paint(rng: RandomNumberGenerator) -> Color:
	return Palette.CAR_COLORS[rng.randi_range(0, Palette.CAR_COLORS.size() - 1)]
