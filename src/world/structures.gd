extends RefCounted
## STRUCTURES — roadside buildings, loot and weirdness for The Long Road.
## Consumed blindly by the world streamer:
##   kinds() -> Array of {id, weight}
##   build(id, rng) -> Node3D  (origin at ground center, local -X faces road)
##
## Everything is chunky low-poly boxes from the shared Palette. Walls carry
## StaticBody3D colliders (layer 1) so the car crashes and the player walks
## inside through real door openings. Floors are visual-only slabs flush with
## the flattened terrain pad so there is never a lip to trip on.

const Pump := preload("res://src/world/pump.gd")
const Loot := preload("res://src/world/loot.gd")

const WALL_T := 0.18

const BILLBOARD_LINES := [
	"LAST GAS BEFORE\nTHE NEXT GAS",
	"THE END IS NEAR\n(47 km)",
	"FREE COFFEE*\n*there is no coffee",
	"YOU ARE STILL\nON THE ROAD",
	"DON'T LOOK AT\nTHE SECOND MOON",
	"EAT AT JOE'S\nJOE LEFT IN '86",
	"HONK IF YOU'RE\nOUT HERE TOO",
	"SLOW DOWN.\nFOR WHAT? JUST SLOW DOWN.",
	"MIRAGES AHEAD ARE\nNOT OUR PROBLEM",
	"NEXT REST STOP:\nEVENTUALLY",
	"THE DESERT\nMISSES YOU ALREADY",
	"WATCH FOR TUMBLEWEEDS\nTHEY WATCH FOR YOU",
	"VOTED #1 ROAD\nBY THIS SIGN",
	"GNOMES ARE FRIENDS\nNOT FUEL",
	"HAVE YOU SEEN THIS CAR?\n(picture faded)",
	"500 MILES TO\nSOMETHING",
	"NO SERVICES\nNO REGRETS",
	"YOUR EXIT WAS\n40 km AGO",
	"DRIVE LIKE YOUR\nMECHANIC IS WATCHING",
	"WELCOME TO NOWHERE\nPOP. YOU",
	"ALIENS WELCOME\nHUMANS TOLERATED",
	"CHECK YOUR OIL.\nIT KNOWS THINGS.",
	"THIS SIGN INTENTIONALLY\nLEFT OMINOUS",
	"MOTEL: CLEAN SHEETS\nSINCE 1974",
	"RADIO SAYS IT'S FINE\nKEEP DRIVING",
	"DO NOT PICK UP\nHITCHHIKERS YOU RECOGNIZE",
	"WORLD'S LARGEST TIRE\nIT GETS BIGGER",
	"SPEED CHECKED\nBY VULTURES",
	"IF YOU LIVED HERE\nYOU'D BE HOME. SORRY.",
	"SAME SKY\nALL THE WAY DOWN",
]

const BRAND_COLORS := [
	Color(0.72, 0.2, 0.16),    # pump red
	Color(0.16, 0.5, 0.5),     # service teal
	Color(0.85, 0.55, 0.1),    # amber
]

const HOUSE_WALLS := [
	Palette.BRICK,
	Color(0.8, 0.78, 0.7),     # cream stucco
	Color(0.55, 0.6, 0.62),    # weathered blue-grey
	Palette.WOOD,
]


static func kinds() -> Array:
	return [
		{"id": "gas_station", "weight": 3.0},
		{"id": "house", "weight": 3.0},
		{"id": "garage", "weight": 2.5},
		{"id": "motel", "weight": 1.5},
		{"id": "diner", "weight": 1.5},
		{"id": "billboard", "weight": 4.0},
		{"id": "crate_drop", "weight": 2.0},
		{"id": "attraction", "weight": 1.0},
	]


static func build(id: String, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Structure_" + id
	match id:
		"gas_station": _gas_station(root, rng)
		"house": _house(root, rng)
		"garage": _garage(root, rng)
		"motel": _motel(root, rng)
		"diner": _diner(root, rng)
		"billboard": _billboard(root, rng)
		"crate_drop": _crate_drop(root, rng)
		"attraction": _attraction(root, rng)
		_: _crate_drop(root, rng)
	return root


# ===================================================================== helpers

## Visual box + matching solid collider in one call.
static func _solid(parent: Node, size: Vector3, pos: Vector3, color: Color,
		metallic := 0.0, rough := 0.9) -> void:
	MeshLib.box(size, color, pos, parent, metallic, rough)
	MeshLib.static_box(size, pos, parent)


## Wall running along Z at fixed x, with a doorway cut into it.
static func _wall_z_door(parent: Node, x: float, z0: float, z1: float, h: float,
		color: Color, door_z: float, door_w: float, door_h: float) -> void:
	var a0 := z0
	var a1 := door_z - door_w * 0.5
	var b0 := door_z + door_w * 0.5
	var b1 := z1
	if a1 - a0 > 0.05:
		_solid(parent, Vector3(WALL_T, h, a1 - a0), Vector3(x, h * 0.5, (a0 + a1) * 0.5), color)
	if b1 - b0 > 0.05:
		_solid(parent, Vector3(WALL_T, h, b1 - b0), Vector3(x, h * 0.5, (b0 + b1) * 0.5), color)
	if h - door_h > 0.05:
		_solid(parent, Vector3(WALL_T, h - door_h, door_w),
				Vector3(x, door_h + (h - door_h) * 0.5, door_z), color)


## Plain full wall along Z at fixed x.
static func _wall_z(parent: Node, x: float, z0: float, z1: float, h: float, color: Color) -> void:
	_solid(parent, Vector3(WALL_T, h, z1 - z0), Vector3(x, h * 0.5, (z0 + z1) * 0.5), color)


## Plain full wall along X at fixed z.
static func _wall_x(parent: Node, z: float, x0: float, x1: float, h: float, color: Color) -> void:
	_solid(parent, Vector3(x1 - x0, h, WALL_T), Vector3((x0 + x1) * 0.5, h * 0.5, z), color)


## A bed the player can sleep in. Length runs along local Z, headboard at -Z.
static func _bed(parent: Node, pos: Vector3, rot_y: float, rng: RandomNumberGenerator) -> void:
	var bed := Node3D.new()
	bed.name = "Bed"
	bed.position = pos
	bed.rotation.y = rot_y
	parent.add_child(bed)

	var sheets: Array = [
		Color(0.85, 0.83, 0.78), Color(0.45, 0.6, 0.6), Color(0.65, 0.45, 0.45),
	]
	var sheet: Color = sheets[rng.randi_range(0, sheets.size() - 1)]
	MeshLib.box(Vector3(1.02, 0.3, 2.1), Palette.WOOD_DARK, Vector3(0, 0.15, 0), bed)
	MeshLib.box(Vector3(1.02, 0.62, 0.08), Palette.WOOD_DARK, Vector3(0, 0.31, -1.07), bed)
	MeshLib.box(Vector3(0.96, 0.14, 1.95), sheet, Vector3(0, 0.37, 0.03), bed)
	MeshLib.box(Vector3(0.62, 0.1, 0.36), Color(0.93, 0.91, 0.86), Vector3(0, 0.47, -0.78), bed)
	MeshLib.static_box(Vector3(1.05, 0.46, 2.15), Vector3(0, 0.23, 0), bed)

	var zone := InteractZone.create("bed", Vector3(1.3, 1.0, 2.3), Vector3(0, 0.7, 0), "Bed", bed)
	zone.label_provider = func() -> String:
		if Game.is_night() or Game.fatigue < 35.0:
			return "Bed — E to sleep until dawn"
		return "Bed — you're not tired yet"
	zone.on_tap = func(_player) -> void:
		if Game.is_night() or Game.fatigue < 35.0:
			Game.sleep_until_dawn()
			Bus.toast.emit("You sleep like a stone. Dawn, day %d." % Game.day)
		else:
			Bus.toast.emit("Not tired. The road can wait, but you can't.")


## Small hand-painted wooden sign (post + panel + text facing -X).
static func _wood_sign(parent: Node, pos: Vector3, text: String, font := 44,
		panel_w := 2.8) -> void:
	var sign := Node3D.new()
	sign.position = pos
	sign.rotation.z = deg_to_rad(2.0)
	parent.add_child(sign)
	MeshLib.box(Vector3(0.12, 2.2, 0.12), Palette.WOOD_DARK, Vector3(0, 1.1, 0), sign)
	MeshLib.static_box(Vector3(0.16, 2.2, 0.16), Vector3(0, 1.1, 0), sign)
	MeshLib.box(Vector3(0.08, 0.85, panel_w), Color(0.82, 0.78, 0.66), Vector3(0, 1.85, 0), sign)
	var lbl := MeshLib.text3d(text, font, Color(0.18, 0.13, 0.1), Vector3(-0.06, 1.85, 0), sign)
	lbl.rotation.y = -PI / 2.0


# ================================================================ gas station

static func _gas_station(root: Node3D, rng: RandomNumberGenerator) -> void:
	var brand: Color = BRAND_COLORS[rng.randi_range(0, BRAND_COLORS.size() - 1)]

	# Forecourt pad with old oil stains (visual only — pad terrain is flat).
	MeshLib.box(Vector3(24, 0.05, 18), Palette.CONCRETE, Vector3(-0.5, 0.025, 0), root)
	for i in range(3):
		MeshLib.box(Vector3(rng.randf_range(0.8, 2.2), 0.055, rng.randf_range(0.6, 1.8)),
				Color(0.15, 0.14, 0.15), Vector3(rng.randf_range(-7.0, 0.0), 0.028, rng.randf_range(-5.0, 5.0)), root)

	# Canopy over the pumps.
	for z in [-3.6, 3.6]:
		MeshLib.cyl(0.2, 4.4, Palette.METAL_GREY, Vector3(-4.5, 2.2, z), root, 0.5, 0.6)
		MeshLib.static_box(Vector3(0.45, 4.4, 0.45), Vector3(-4.5, 2.2, z), root)
	MeshLib.box(Vector3(8.5, 0.3, 11.5), Color(0.88, 0.86, 0.8), Vector3(-4.5, 4.5, 0), root)
	MeshLib.static_box(Vector3(8.5, 0.3, 11.5), Vector3(-4.5, 4.5, 0), root)
	MeshLib.glow_box(Vector3(8.7, 0.16, 11.7), brand, Vector3(-4.5, 4.3, 0), root, 0.9)

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-4.5, 4.0, 0)
	lamp.light_color = Color(1.0, 0.93, 0.78)
	lamp.light_energy = 1.1
	lamp.omni_range = 9.0
	lamp.shadow_enabled = false
	root.add_child(lamp)

	# Pump island (low curb, visual only so the player never trips).
	MeshLib.box(Vector3(1.5, 0.1, 7.6), Color(0.7, 0.68, 0.62), Vector3(-4.5, 0.05, 0), root)
	var any_wet := false
	for z in [-2.3, 2.3]:
		var pump = Pump.new()
		pump.stock = 0.0 if rng.randf() < 0.16 else rng.randf_range(15.0, 80.0)
		pump.body_color = brand
		pump.position = Vector3(-4.5, 0.1, z)
		root.add_child(pump)
		if pump.stock > 0.0:
			any_wet = true
	# Mercy rule: a station with two dry pumps at least leaves fuel in a can.
	if not any_wet:
		Loot.spawn_item(root, "jerry_can", Vector3(-3.5, 0.5, 0), rng).fluid = rng.randf_range(3.0, 7.0)

	# Shop building (x 3..9, z -4.5..4.5).
	var wall := Color(0.8, 0.77, 0.7)
	# Front wall: corner + window band + door.
	_solid(root, Vector3(WALL_T, 3.0, 1.2), Vector3(3.0, 1.5, -3.9), wall)                  # corner
	_solid(root, Vector3(WALL_T, 0.9, 3.0), Vector3(3.0, 0.45, -1.8), wall)                 # sill
	_solid(root, Vector3(0.12, 1.4, 3.0), Vector3(3.0, 1.6, -1.8), Palette.GLASS, 0.1, 0.2) # glass
	_solid(root, Vector3(WALL_T, 0.7, 3.0), Vector3(3.0, 2.65, -1.8), wall)                 # header
	_solid(root, Vector3(WALL_T, 3.0, 1.65), Vector3(3.0, 1.5, 0.53), wall)                 # pier
	_solid(root, Vector3(WALL_T, 0.85, 1.3), Vector3(3.0, 2.58, 2.0), wall)                 # door header
	_solid(root, Vector3(WALL_T, 3.0, 1.85), Vector3(3.0, 1.5, 3.58), wall)
	_wall_z(root, 9.0, -4.5, 4.5, 3.0, wall)
	_wall_x(root, -4.5, 3.0, 9.0, 3.0, wall)
	_wall_x(root, 4.5, 3.0, 9.0, 3.0, wall)
	_solid(root, Vector3(6.4, 0.2, 9.4), Vector3(6.0, 3.1, 0), Palette.ROOF)
	MeshLib.box(Vector3(5.8, 0.04, 8.8), Color(0.5, 0.47, 0.42), Vector3(6.0, 0.02, 0), root)

	# Shop interior: shelf unit with snacks, counter, supplies.
	for y in [0.65, 1.15]:
		_solid(root, Vector3(0.5, 0.06, 3.6), Vector3(8.55, y, 0.6), Palette.WOOD)
	MeshLib.box(Vector3(0.5, 1.3, 0.08), Palette.WOOD_DARK, Vector3(8.55, 0.65, -1.2), root)
	MeshLib.box(Vector3(0.5, 1.3, 0.08), Palette.WOOD_DARK, Vector3(8.55, 0.65, 2.4), root)
	for i in range(rng.randi_range(3, 5)):
		var shelf_y := 1.55 if i % 2 == 0 else 1.05
		Loot.spawn_from(root, Loot.SNACKS, Vector3(8.5, shelf_y, -0.9 + i * 0.75), rng)
	_solid(root, Vector3(0.55, 0.95, 2.2), Vector3(4.3, 0.48, -3.0), Palette.WOOD_DARK)
	MeshLib.box(Vector3(0.34, 0.3, 0.4), Palette.METAL_DARK, Vector3(4.3, 1.1, -3.6), root, 0.4, 0.6)
	if rng.randf() < 0.7:
		Loot.spawn_item(root, "jerry_can", Vector3(5.4, 0.5, 3.4), rng)
	if rng.randf() < 0.8:
		Loot.spawn_item(root, "oil_can", Vector3(8.5, 1.0, 1.9), rng)

	# Soda machine by the door — sometimes someone forgot their can.
	_solid(root, Vector3(0.65, 1.7, 0.6), Vector3(2.55, 0.85, -3.9), Color(0.7, 0.12, 0.12), 0.2, 0.5)
	MeshLib.glow_box(Vector3(0.06, 1.0, 0.36), Color(0.95, 0.9, 0.7), Vector3(2.2, 1.05, -3.9), root, 0.8)
	if rng.randf() < 0.4:
		Loot.spawn_item(root, "soda_can", Vector3(1.9, 0.4, -3.9), rng)

	# Tall road sign: GAS + a price that has seen things.
	var sx := -10.0
	var sz := -6.5
	MeshLib.cyl(0.14, 6.2, Palette.METAL_GREY, Vector3(sx, 3.1, sz), root, 0.5, 0.6)
	MeshLib.static_box(Vector3(0.35, 6.2, 0.35), Vector3(sx, 3.1, sz), root)
	MeshLib.box(Vector3(0.25, 3.0, 2.9), Color(0.9, 0.88, 0.82), Vector3(sx, 5.3, sz), root)
	MeshLib.glow_box(Vector3(0.1, 1.5, 2.6), brand, Vector3(sx - 0.13, 5.85, sz), root, 1.0)
	var gas_lbl := MeshLib.text3d("GAS", 200, Color(0.98, 0.96, 0.9), Vector3(sx - 0.2, 5.85, sz), root)
	gas_lbl.rotation.y = -PI / 2.0
	var price_lbl := MeshLib.text3d("$1.99 9/10", 72, Color(0.2, 0.18, 0.15), Vector3(sx - 0.15, 4.35, sz), root)
	price_lbl.rotation.y = -PI / 2.0


# ====================================================================== house

static func _house(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wall: Color = HOUSE_WALLS[rng.randi_range(0, HOUSE_WALLS.size() - 1)]
	var h := 2.7
	var door_z := 1.8

	# Floor + walls (x -3.5..3.5, z -4..4), doorway and window on -X front.
	MeshLib.box(Vector3(6.9, 0.05, 7.9), Palette.WOOD_DARK, Vector3(0, 0.025, 0), root)
	_solid(root, Vector3(WALL_T, 0.95, 1.7), Vector3(-3.5, 0.48, -1.6), wall)               # window sill
	_solid(root, Vector3(0.12, 1.25, 1.7), Vector3(-3.5, 1.58, -1.6), Palette.GLASS, 0.1, 0.2)
	_solid(root, Vector3(WALL_T, 0.5, 1.7), Vector3(-3.5, 2.45, -1.6), wall)
	_solid(root, Vector3(WALL_T, h, 1.55), Vector3(-3.5, h * 0.5, -3.23), wall)
	_solid(root, Vector3(WALL_T, h, 1.9), Vector3(-3.5, h * 0.5, 0.2), wall)
	_solid(root, Vector3(WALL_T, 0.6, 1.3), Vector3(-3.5, 2.4, door_z), wall)               # door header
	_solid(root, Vector3(WALL_T, h, 1.55), Vector3(-3.5, h * 0.5, 3.23), wall)
	_wall_z(root, 3.5, -4.0, 4.0, h, wall)
	_wall_x(root, -4.0, -3.5, 3.5, h, wall)
	_wall_x(root, 4.0, -3.5, 3.5, h, wall)

	# Chunky stepped-gable pitched roof (ridge along Z).
	var r1 := MeshLib.box(Vector3(4.3, 0.14, 8.7), Palette.ROOF, Vector3(-1.83, 3.32, 0), root)
	r1.rotation_degrees.z = -17.0
	var r2 := MeshLib.box(Vector3(4.3, 0.14, 8.7), Palette.ROOF, Vector3(1.83, 3.32, 0), root)
	r2.rotation_degrees.z = 17.0
	MeshLib.box(Vector3(0.4, 0.18, 8.75), Palette.ROOF, Vector3(0, 3.96, 0), root)
	for gz in [-3.95, 3.95]:
		MeshLib.box(Vector3(6.6, 0.65, WALL_T), wall, Vector3(0, 3.0, gz), root)
		MeshLib.box(Vector3(3.4, 0.62, WALL_T), wall, Vector3(0, 3.6, gz), root)

	# Porch: two posts + little overhang over the door, door panel ajar.
	for pz in [door_z - 0.95, door_z + 0.95]:
		MeshLib.box(Vector3(0.14, 2.3, 0.14), Palette.WOOD_DARK, Vector3(-4.5, 1.15, pz), root)
		MeshLib.static_box(Vector3(0.18, 2.3, 0.18), Vector3(-4.5, 1.15, pz), root)
	MeshLib.box(Vector3(1.5, 0.1, 2.3), Palette.ROOF, Vector3(-4.2, 2.38, door_z), root)
	var door := MeshLib.box(Vector3(0.07, 1.95, 0.95), Color(0.45, 0.25, 0.18), Vector3(-3.35, 0.98, door_z - 0.85), root)
	door.rotation.y = deg_to_rad(-55.0)

	# Bed in the back corner.
	_bed(root, Vector3(2.4, 0.05, -2.6), 0.0, rng)

	# Table with pantry loot.
	_solid(root, Vector3(1.3, 0.74, 0.9), Vector3(0.4, 0.37, 2.2), Palette.WOOD)
	for i in range(rng.randi_range(2, 3)):
		Loot.spawn_from(root, Loot.PANTRY, Vector3(0.1 + i * 0.35, 1.15, 2.0 + (i % 2) * 0.4), rng)
	# Chair + rug for life-once-lived flavor.
	MeshLib.box(Vector3(0.45, 0.45, 0.45), Palette.WOOD_DARK, Vector3(0.4, 0.22, 3.1), root)
	MeshLib.box(Vector3(2.2, 0.015, 1.6), Color(0.5, 0.3, 0.28), Vector3(-0.8, 0.06, -0.5), root)

	# Wall shelf — bandages live here when they live anywhere.
	_solid(root, Vector3(0.4, 0.05, 1.1), Vector3(3.2, 1.5, 1.5), Palette.WOOD)
	if rng.randf() < 0.55:
		Loot.spawn_item(root, "bandage", Vector3(3.15, 1.9, 1.5), rng)
	if rng.randf() < 0.45:
		Loot.spawn_item(root, "water_bottle", Vector3(3.15, 1.9, 1.0), rng)

	# Occasional part somebody dragged home and never fitted.
	if rng.randf() < 0.35:
		Loot.spawn_part(root, Vector3(-1.6, 0.5, -2.8), rng, 25.0, 80.0)
	# And, rarely, a gnome guards the porch.
	if rng.randf() < 0.12:
		Loot.spawn_item(root, "gnome", Vector3(-4.3, 0.5, door_z + 1.6), rng)


# ===================================================================== garage

static func _garage(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wall := Palette.CONCRETE
	var h := 3.3

	# Shell (x -4..4, z -5..5) with a wide vehicle opening on -X.
	MeshLib.box(Vector3(7.9, 0.04, 9.9), Color(0.32, 0.31, 0.32), Vector3(0, 0.02, 0), root)
	MeshLib.box(Vector3(1.6, 0.045, 2.6), Color(0.14, 0.13, 0.14), Vector3(-0.5, 0.024, 0.3), root)
	_solid(root, Vector3(WALL_T, h, 2.0), Vector3(-4.0, h * 0.5, -4.0), wall)
	_solid(root, Vector3(WALL_T, h, 2.0), Vector3(-4.0, h * 0.5, 4.0), wall)
	_solid(root, Vector3(WALL_T, h - 2.9, 6.0), Vector3(-4.0, 2.9 + (h - 2.9) * 0.5, 0), wall)
	_wall_z(root, 4.0, -5.0, 5.0, h, wall)
	_wall_x(root, -5.0, -4.0, 4.0, h, wall)
	_wall_x(root, 5.0, -4.0, 4.0, h, wall)
	_solid(root, Vector3(8.4, 0.18, 10.4), Vector3(0, h + 0.09, 0), Palette.ROOF)
	# Rolled-up door visual above the opening.
	MeshLib.box(Vector3(0.3, 0.3, 6.0), Palette.METAL_GREY, Vector3(-3.7, 2.75, 0), root, 0.5, 0.5)

	# Faded lettering over the door.
	var lbl := MeshLib.text3d("AUTO  REPAIR", 92, Color(0.5, 0.2, 0.16, 0.85), Vector3(-4.12, 3.05, 0), root)
	lbl.rotation.y = -PI / 2.0

	# Workbench along the back wall, parts on top.
	for leg_z in [-1.7, 1.7]:
		MeshLib.box(Vector3(0.65, 0.85, 0.1), Palette.METAL_DARK, Vector3(3.5, 0.43, leg_z), root, 0.4, 0.6)
	_solid(root, Vector3(0.8, 0.08, 3.8), Vector3(3.5, 0.9, 0), Palette.WOOD)
	MeshLib.box(Vector3(0.25, 0.22, 0.3), Palette.METAL_DARK, Vector3(3.6, 1.05, -1.5), root, 0.6, 0.4)

	var part_count := rng.randi_range(1, 3)
	for i in range(part_count):
		Loot.spawn_part(root, Vector3(3.45, 1.35, -0.9 + i * 0.95), rng, 30.0, 95.0)

	# Fluids: oil on the bench, coolant on the floor.
	if rng.randf() < 0.75:
		Loot.spawn_item(root, "oil_can", Vector3(3.5, 1.35, 1.6), rng)
	if rng.randf() < 0.5:
		Loot.spawn_item(root, "coolant_jug", Vector3(2.9, 0.5, 4.0), rng)
	if rng.randf() < 0.3:
		Loot.spawn_from(root, Loot.GARAGE_FLUIDS, Vector3(-2.5, 0.5, 4.2), rng)

	# Tire stack in the corner.
	for i in range(3):
		var t := MeshLib.cyl(0.36, 0.22, Palette.TIRE, Vector3(-3.0, 0.13 + i * 0.23, -4.2), root)
		t.rotation_degrees.y = rng.randf_range(0, 60)
	MeshLib.static_box(Vector3(0.75, 0.72, 0.75), Vector3(-3.0, 0.36, -4.2), root)

	# Junk shelf on the side wall (visual clutter).
	_solid(root, Vector3(0.45, 0.05, 2.4), Vector3(3.2, 1.7, 3.2), Palette.WOOD)
	for i in range(3):
		MeshLib.box(Vector3(0.22, 0.18, 0.25), Color(0.4 + 0.1 * (i % 2), 0.35, 0.3),
				Vector3(3.2, 1.82, 2.4 + i * 0.7), root)

	# Sometimes the project car is still up on its dreams.
	if rng.randf() < 0.4:
		var style := "pickup" if rng.randf() < 0.5 else "sedan"
		var car = CarFactory.build(style, CarFactory.random_paint(rng),
				CarFactory.derelict_config(rng, rng.randf_range(0.25, 0.75)), rng)
		root.add_child(car)
		car.position = Vector3(0.4, 0.85, 0.2)
		car.rotation.y = PI / 2.0 + rng.randf_range(-0.06, 0.06)
	elif rng.randf() < 0.35:
		Loot.spawn_part(root, Vector3(-0.5, 0.6, 0.5), rng, 35.0, 90.0, "wheel")


# ====================================================================== motel

static func _motel(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wall := Color(0.82, 0.79, 0.7)
	var trim := Color(0.2, 0.55, 0.55)
	var h := 2.6

	# Strip: x -3..3, z -12..12. Office z -12..-6, rooms 6 m each after that.
	MeshLib.box(Vector3(5.9, 0.04, 23.9), Color(0.45, 0.4, 0.36), Vector3(0, 0.02, 0), root)
	MeshLib.box(Vector3(1.8, 0.045, 23.9), Palette.CONCRETE, Vector3(-3.9, 0.022, 0), root)  # walkway
	_wall_z(root, 3.0, -12.0, 12.0, h, wall)
	_wall_x(root, -12.0, -3.0, 3.0, h, wall)
	_wall_x(root, 12.0, -3.0, 3.0, h, wall)
	for pz in [-6.0, 0.0, 6.0]:
		_solid(root, Vector3(5.8, h, WALL_T), Vector3(0, h * 0.5, pz), Color(0.75, 0.72, 0.65))

	# Front walls: office gets a big window + door, each room a door + window.
	_solid(root, Vector3(WALL_T, h, 1.2), Vector3(-3.0, h * 0.5, -11.4), wall)              # corner
	_solid(root, Vector3(WALL_T, 0.9, 2.9), Vector3(-3.0, 0.45, -9.35), wall)               # sill
	_solid(root, Vector3(0.12, 1.2, 2.9), Vector3(-3.0, 1.5, -9.35), Palette.GLASS, 0.1, 0.2)
	_solid(root, Vector3(WALL_T, 0.5, 2.9), Vector3(-3.0, 2.35, -9.35), wall)               # header
	_solid(root, Vector3(WALL_T, h, 0.4), Vector3(-3.0, h * 0.5, -7.7), wall)               # pier
	_solid(root, Vector3(WALL_T, 0.55, 1.2), Vector3(-3.0, 2.33, -6.9), wall)               # door header
	_solid(root, Vector3(WALL_T, h, 0.3), Vector3(-3.0, h * 0.5, -6.15), wall)              # corner

	var room_centers := [-3.0, 3.0, 9.0]
	for rc in room_centers:
		var c: float = rc
		_wall_z_door(root, -3.0, c - 3.0, c + 3.0, h, wall, c - 1.2, 1.2, 2.05)
		# Window beside the door + AC unit sometimes.
		_solid(root, Vector3(0.12, 0.9, 1.2), Vector3(-3.05, 1.55, c + 1.2), Palette.GLASS, 0.1, 0.2)
		var ajar := MeshLib.box(Vector3(0.06, 1.9, 0.9), trim, Vector3(-2.85, 0.96, c - 1.65), root)
		ajar.rotation.y = deg_to_rad(rng.randf_range(-70.0, -25.0))
		if rng.randf() < 0.5:
			MeshLib.box(Vector3(0.5, 0.4, 0.7), Palette.METAL_GREY, Vector3(-3.35, 0.85, c + 1.2), root, 0.4, 0.6)

	# Roof slab covering rooms + walkway, posts along the front.
	_solid(root, Vector3(8.2, 0.15, 24.6), Vector3(-0.7, h + 0.08, 0), Palette.ROOF)
	for pz in [-9.0, -3.0, 3.0, 9.0]:
		MeshLib.box(Vector3(0.14, h, 0.14), Palette.WOOD_DARK, Vector3(-4.5, h * 0.5, pz), root)
		MeshLib.static_box(Vector3(0.18, h, 0.18), Vector3(-4.5, h * 0.5, pz), root)

	# Rooms: bed each, modest loot in some.
	for i in range(room_centers.size()):
		var c: float = room_centers[i]
		_bed(root, Vector3(1.5, 0.04, c + 1.3), -PI / 2.0, rng)
		_solid(root, Vector3(0.5, 0.55, 0.5), Vector3(2.6, 0.27, c - 1.6), Palette.WOOD_DARK)  # nightstand
		MeshLib.box(Vector3(0.16, 0.3, 0.16), Color(0.85, 0.8, 0.6), Vector3(2.6, 0.7, c - 1.6), root)
		if rng.randf() < 0.65:
			Loot.spawn_from(root, Loot.PANTRY, Vector3(2.55, 1.0, c - 1.3), rng)
		if rng.randf() < 0.35:
			Loot.spawn_from(root, Loot.PANTRY, Vector3(0.4, 0.5, c - 0.8), rng)
	# One room sometimes hides a part under the bed shadow.
	if rng.randf() < 0.25:
		Loot.spawn_part(root, Vector3(0.0, 0.5, room_centers[rng.randi_range(0, 2)] + 2.2), rng, 25.0, 75.0)

	# Office: counter, bell, jerky someone abandoned at check-in.
	_solid(root, Vector3(0.55, 0.95, 2.6), Vector3(-1.2, 0.48, -9.0), Palette.WOOD_DARK)
	MeshLib.glow_box(Vector3(0.12, 0.1, 0.12), Color(0.9, 0.8, 0.4), Vector3(-1.2, 1.05, -9.6), root, 0.5)
	if rng.randf() < 0.7:
		Loot.spawn_item(root, "jerky", Vector3(-1.15, 1.3, -8.6), rng)
	if rng.randf() < 0.5:
		Loot.spawn_item(root, "bandage", Vector3(1.8, 0.5, -10.5), rng)

	# The sign. Big, cyan, half-honest.
	var sx := -8.5
	var sz := -10.5
	MeshLib.box(Vector3(0.26, 6.8, 0.26), Palette.METAL_GREY, Vector3(sx, 3.4, sz), root, 0.5, 0.6)
	MeshLib.static_box(Vector3(0.32, 6.8, 0.32), Vector3(sx, 3.4, sz), root)
	MeshLib.box(Vector3(0.32, 3.6, 1.7), Color(0.16, 0.16, 0.2), Vector3(sx, 5.1, sz), root)
	MeshLib.glow_box(Vector3(0.12, 3.3, 1.4), Color(0.3, 0.85, 0.85), Vector3(sx - 0.17, 5.1, sz), root, 1.1)
	var motel_lbl := MeshLib.text3d("M\nO\nT\nE\nL", 90, Color(0.07, 0.1, 0.12), Vector3(sx - 0.26, 5.1, sz), root, false)
	motel_lbl.rotation.y = -PI / 2.0
	var vac_text := "NO VACANCY" if rng.randf() < 0.4 else "VACANCY"
	var vac := MeshLib.text3d(vac_text, 54, Color(0.95, 0.3, 0.25), Vector3(sx - 0.2, 3.05, sz), root)
	vac.rotation.y = -PI / 2.0


# ====================================================================== diner

static func _diner(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wall := Color(0.78, 0.76, 0.72)
	var accent := Color(0.75, 0.15, 0.18)
	var h := 3.0

	# Shell x -4..4, z -6..6, big glass band on the road side with a door.
	MeshLib.box(Vector3(7.8, 0.04, 11.8), Color(0.85, 0.83, 0.78), Vector3(0, 0.02, 0), root)
	for i in range(5):
		MeshLib.box(Vector3(7.8, 0.045, 0.8), Color(0.25, 0.25, 0.28), Vector3(0, 0.021, -4.8 + i * 2.4), root)
	for band in [[0.0, 1.0, wall], [1.0, 2.2, Palette.GLASS], [2.2, 3.0, wall]]:
		var y0: float = band[0]
		var y1: float = band[1]
		var col: Color = band[2]
		var t := 0.12 if col == Palette.GLASS else WALL_T
		# Two segments around the centered door (door w 1.4 up to y 2.2).
		if y0 < 2.15:
			_solid(root, Vector3(t, y1 - y0, 5.3), Vector3(-4.0, (y0 + y1) * 0.5, -3.35), col, 0.0, 0.6)
			_solid(root, Vector3(t, y1 - y0, 5.3), Vector3(-4.0, (y0 + y1) * 0.5, 3.35), col, 0.0, 0.6)
		else:
			_solid(root, Vector3(t, y1 - y0, 12.0), Vector3(-4.0, (y0 + y1) * 0.5, 0), col)
	_wall_z(root, 4.0, -6.0, 6.0, h, wall)
	_wall_x(root, -6.0, -4.0, 4.0, h, wall)
	_wall_x(root, 6.0, -4.0, 4.0, h, wall)
	_solid(root, Vector3(8.6, 0.2, 12.6), Vector3(0, h + 0.1, 0), Palette.METAL_GREY, 0.4, 0.6)

	# Neon trim around the roof edge — the diner glows at dusk.
	MeshLib.glow_box(Vector3(8.7, 0.07, 0.07), accent, Vector3(0, h + 0.24, -6.25), root, 1.3)
	MeshLib.glow_box(Vector3(8.7, 0.07, 0.07), accent, Vector3(0, h + 0.24, 6.25), root, 1.3)
	MeshLib.glow_box(Vector3(0.07, 0.07, 12.6), accent, Vector3(-4.3, h + 0.24, 0), root, 1.3)
	MeshLib.glow_box(Vector3(0.07, 0.07, 12.6), accent, Vector3(4.3, h + 0.24, 0), root, 1.3)

	# Roof sign + EAT pole by the road.
	MeshLib.box(Vector3(0.2, 1.1, 4.2), Color(0.92, 0.9, 0.85), Vector3(-3.6, h + 0.85, 0), root)
	MeshLib.glow_box(Vector3(0.08, 0.85, 3.9), accent, Vector3(-3.72, h + 0.85, 0), root, 1.0)
	var d_lbl := MeshLib.text3d("DINER", 190, Color(0.98, 0.95, 0.9), Vector3(-3.8, h + 0.85, 0), root, false)
	d_lbl.rotation.y = -PI / 2.0
	MeshLib.cyl(0.12, 5.0, Palette.METAL_GREY, Vector3(-8.0, 2.5, 4.5), root, 0.5, 0.6)
	MeshLib.static_box(Vector3(0.3, 5.0, 0.3), Vector3(-8.0, 2.5, 4.5), root)
	MeshLib.glow_box(Vector3(0.2, 1.5, 1.5), Color(0.9, 0.75, 0.2), Vector3(-8.0, 5.4, 4.5), root, 1.0)
	var eat := MeshLib.text3d("EAT", 150, Color(0.5, 0.12, 0.1), Vector3(-8.13, 5.4, 4.5), root, false)
	eat.rotation.y = -PI / 2.0

	# Counter with stools, backbar, fridge.
	_solid(root, Vector3(0.7, 0.95, 7.0), Vector3(1.8, 0.48, 0), accent)
	MeshLib.box(Vector3(0.95, 0.06, 7.2), Color(0.9, 0.88, 0.82), Vector3(1.8, 0.99, 0), root)
	for i in range(4):
		var sz := -2.6 + i * 1.7
		MeshLib.cyl(0.07, 0.5, Palette.METAL_GREY, Vector3(0.8, 0.25, sz), root, 0.7, 0.4)
		MeshLib.cyl(0.24, 0.09, accent, Vector3(0.8, 0.54, sz), root, 0.2, 0.6)
	_solid(root, Vector3(0.5, 1.1, 5.0), Vector3(3.6, 0.55, 0.6), Palette.METAL_DARK, 0.4, 0.6)
	MeshLib.box(Vector3(0.4, 0.5, 0.5), Palette.METAL_GREY, Vector3(3.6, 1.35, -0.8), root, 0.6, 0.4)
	_solid(root, Vector3(0.75, 1.9, 0.95), Vector3(3.5, 0.95, -5.3), Color(0.85, 0.84, 0.8), 0.3, 0.5)

	# Booths along the glass.
	for bz in [-4.0, 4.0]:
		_solid(root, Vector3(1.0, 0.75, 0.9), Vector3(-2.4, 0.37, bz), Palette.WOOD)
		_solid(root, Vector3(1.0, 1.0, 0.45), Vector3(-2.4, 0.5, bz - 1.0), accent)
		_solid(root, Vector3(1.0, 1.0, 0.45), Vector3(-2.4, 0.5, bz + 1.0), accent)

	# Loot: counter snacks + a forgotten doggy bag in a booth.
	for i in range(rng.randi_range(2, 3)):
		Loot.spawn_from(root, Loot.SNACKS, Vector3(1.75, 1.4, -1.8 + i * 1.6), rng)
	if rng.randf() < 0.6:
		Loot.spawn_from(root, Loot.SNACKS, Vector3(-2.4, 1.1, 4.0), rng)
	if rng.randf() < 0.5:
		Loot.spawn_item(root, "water_bottle", Vector3(3.0, 1.0, 2.8), rng)
	if rng.randf() < 0.35:
		Loot.spawn_item(root, "canned_food", Vector3(3.55, 1.6, 0.5), rng)


# =================================================================== billboard

static func _billboard(root: Node3D, rng: RandomNumberGenerator) -> void:
	var line: String = BILLBOARD_LINES[rng.randi_range(0, BILLBOARD_LINES.size() - 1)]
	var lean := Node3D.new()
	lean.rotation.z = deg_to_rad(rng.randf_range(-2.5, 2.5))
	root.add_child(lean)

	for pz in [-2.7, 2.7]:
		MeshLib.box(Vector3(0.22, 6.4, 0.22), Palette.WOOD_DARK, Vector3(0, 3.2, pz), lean)
		MeshLib.static_box(Vector3(0.28, 6.4, 0.28), Vector3(0, 3.2, pz), lean)
	# Cross brace + maintenance ladder that maintains nothing.
	var brace := MeshLib.box(Vector3(0.1, 0.12, 5.9), Palette.WOOD_DARK, Vector3(0, 2.2, 0), lean)
	brace.rotation.x = deg_to_rad(14.0)
	for i in range(4):
		MeshLib.box(Vector3(0.05, 0.05, 0.5), Palette.WOOD, Vector3(-0.16, 1.0 + i * 0.7, 2.7), lean)

	# Panel + weathered frame, text facing the road.
	var panel_y := 5.0
	MeshLib.box(Vector3(0.2, 3.1, 7.4), Color(0.84, 0.8, 0.7), Vector3(0, panel_y, 0), lean)
	MeshLib.static_box(Vector3(0.2, 3.1, 7.4), Vector3(0, panel_y, 0), lean)
	MeshLib.box(Vector3(0.26, 0.18, 7.6), Palette.WOOD_DARK, Vector3(0, panel_y + 1.6, 0), lean)
	MeshLib.box(Vector3(0.26, 0.18, 7.6), Palette.WOOD_DARK, Vector3(0, panel_y - 1.6, 0), lean)
	var lbl := MeshLib.text3d(line, 110, Color(0.16, 0.12, 0.1), Vector3(-0.14, panel_y, 0), lean)
	lbl.rotation.y = -PI / 2.0

	# Sun-bleached patch + the occasional crow-sized hole.
	MeshLib.box(Vector3(0.21, rng.randf_range(0.5, 1.2), rng.randf_range(0.8, 2.0)),
			Color(0.9, 0.87, 0.8), Vector3(0, panel_y + rng.randf_range(-0.8, 0.8),
			rng.randf_range(-2.6, 2.6)), lean)
	# Someone always loses a soda at a good billboard.
	if rng.randf() < 0.25:
		Loot.spawn_item(root, "soda_can", Vector3(0.8, 0.4, rng.randf_range(-2.0, 2.0)), rng)


# ================================================================== crate drop

static func _crate_drop(root: Node3D, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.55:
		_crates(root, rng)
	else:
		_wrecked_trailer(root, rng)


static func _crates(root: Node3D, rng: RandomNumberGenerator) -> void:
	# Pallet.
	for i in range(3):
		MeshLib.box(Vector3(1.5, 0.05, 0.34), Palette.WOOD, Vector3(0.2, 0.11, -0.55 + i * 0.55), root)
	MeshLib.box(Vector3(0.12, 0.09, 1.5), Palette.WOOD_DARK, Vector3(-0.4, 0.045, 0), root)
	MeshLib.box(Vector3(0.12, 0.09, 1.5), Palette.WOOD_DARK, Vector3(0.8, 0.045, 0), root)

	# Closed crate on the pallet (still nailed shut — mystery preserved).
	_solid(root, Vector3(1.0, 0.9, 1.0), Vector3(0.2, 0.6, 0), Palette.WOOD)
	for e in [[-0.3, -0.5], [-0.3, 0.5], [0.7, -0.5], [0.7, 0.5]]:
		MeshLib.box(Vector3(0.09, 0.94, 0.09), Palette.WOOD_DARK, Vector3(e[0] + 0.0, 0.6, e[1]), root)
	var stencil := MeshLib.text3d("THIS SIDE UP", 36, Color(0.25, 0.2, 0.15), Vector3(-0.31, 0.62, 0), root)
	stencil.rotation.y = -PI / 2.0
	stencil.rotation.z = deg_to_rad(180.0 if rng.randf() < 0.35 else 0.0)  # sometimes it is not

	# Tipped-open crate, contents spilled toward the road.
	var tip := Node3D.new()
	tip.position = Vector3(-1.3, 0.42, 1.2)
	tip.rotation = Vector3(0, rng.randf_range(-0.5, 0.5), deg_to_rad(-78.0))
	root.add_child(tip)
	MeshLib.box(Vector3(0.9, 0.08, 0.9), Palette.WOOD, Vector3(0, -0.41, 0), tip)
	MeshLib.box(Vector3(0.08, 0.85, 0.9), Palette.WOOD, Vector3(-0.41, 0, 0), tip)
	MeshLib.box(Vector3(0.08, 0.85, 0.9), Palette.WOOD, Vector3(0.41, 0, 0), tip)
	MeshLib.box(Vector3(0.9, 0.85, 0.08), Palette.WOOD, Vector3(0, 0, 0.41), tip)
	MeshLib.static_box(Vector3(0.92, 0.88, 0.92), Vector3.ZERO, tip)

	var n := rng.randi_range(2, 4)
	for i in range(n):
		Loot.spawn_from(root, Loot.SUPPLY,
				Vector3(-2.2 - rng.randf() * 1.2, 0.5, 1.0 + rng.randf_range(-0.9, 0.9)), rng)


static func _wrecked_trailer(root: Node3D, rng: RandomNumberGenerator) -> void:
	# Box trailer on its side, doors burst, cargo strewn down the slope.
	var hull := Node3D.new()
	hull.position = Vector3(0.5, 1.05, 0)
	hull.rotation = Vector3(0, rng.randf_range(-0.4, 0.4), deg_to_rad(-81.0))
	root.add_child(hull)
	MeshLib.box(Vector3(2.0, 2.1, 4.6), Color(0.75, 0.74, 0.7), Vector3.ZERO, hull, 0.3, 0.6)
	MeshLib.box(Vector3(2.02, 0.5, 4.62), Palette.RUST, Vector3(0, -0.6, 0), hull, 0.2, 0.8)
	MeshLib.static_box(Vector3(2.0, 2.1, 4.6), Vector3.ZERO, hull)
	# Faded company name on the sky-facing flank.
	var faded := MeshLib.text3d("LONG HAUL CO.", 70, Color(0.45, 0.4, 0.35), Vector3(0.6, 2.14, 0), root)
	faded.rotation_degrees = Vector3(-90, 90, 0)
	# Door flap hanging open at the rear.
	var flap := MeshLib.box(Vector3(0.06, 1.9, 1.0), Color(0.7, 0.69, 0.65), Vector3(-0.6, -0.2, 2.9), hull)
	flap.rotation.y = deg_to_rad(35.0)
	# Wheels now pointing at the sky, still slowly turning in your mind.
	for wz in [-1.4, 1.2]:
		var w := MeshLib.cyl(0.42, 0.26, Palette.TIRE, Vector3(1.15, 0.2, wz), hull)
		w.rotation_degrees.z = 90.0
	# Skid scar in the dirt.
	MeshLib.box(Vector3(7.0, 0.02, 1.1), Palette.SAND_DARK, Vector3(-3.5, 0.015, -0.6), root)

	var n := rng.randi_range(3, 4)
	for i in range(n):
		Loot.spawn_from(root, Loot.SUPPLY,
				Vector3(rng.randf_range(-2.8, -0.8), 0.5, 2.6 + rng.randf_range(0.0, 1.6)), rng)
	if rng.randf() < 0.3:
		Loot.spawn_part(root, Vector3(-1.8, 0.6, 4.0), rng, 35.0, 85.0)


# ================================================================= attraction

static func _attraction(root: Node3D, rng: RandomNumberGenerator) -> void:
	match rng.randi_range(0, 3):
		0: _giant_tire(root, rng)
		1: _gnome_colossus(root, rng)
		2: _dinosaur(root, rng)
		3: _ufo_husk(root, rng)


static func _giant_tire(root: Node3D, rng: RandomNumberGenerator) -> void:
	var tire := MeshLib.cyl(4.0, 1.7, Palette.TIRE, Vector3(1.5, 3.4, 0), root, 0.0, 0.95)
	tire.rotation_degrees.z = 90.0
	var hub := MeshLib.cyl(1.7, 1.8, Palette.METAL_GREY, Vector3(1.5, 3.4, 0), root, 0.7, 0.4)
	hub.rotation_degrees.z = 90.0
	# Chunky tread blocks around the rim.
	for i in range(10):
		var a := TAU * i / 10.0
		var block := MeshLib.box(Vector3(1.75, 0.5, 0.8), Color(0.09, 0.09, 0.1),
				Vector3(1.5, 3.4 + sin(a) * 3.95, cos(a) * 3.95), root)
		block.rotation.x = -a
	MeshLib.static_box(Vector3(1.9, 7.6, 7.7), Vector3(1.5, 3.5, 0), root)
	# Concrete plinth so it reads intentional, not dropped.
	_solid(root, Vector3(3.2, 0.5, 8.4), Vector3(1.5, 0.18, 0), Palette.CONCRETE)

	_wood_sign(root, Vector3(-3.5, 0, -2.8), "WORLD'S LARGEST TIRE\n(disputed)", 40)
	# Souvenir kiosk, long abandoned, snacks eternal.
	_solid(root, Vector3(1.3, 1.1, 1.5), Vector3(-3.0, 0.55, 2.8), Palette.WOOD)
	MeshLib.box(Vector3(1.5, 0.08, 1.7), Palette.ROOF, Vector3(-3.0, 1.75, 2.8), root)
	for px in [[-3.6, 2.2], [-2.4, 3.4]]:
		MeshLib.box(Vector3(0.1, 1.7, 0.1), Palette.WOOD_DARK, Vector3(px[0], 0.85, px[1]), root)
	for i in range(2):
		Loot.spawn_from(root, Loot.SNACKS, Vector3(-3.0, 1.5, 2.5 + i * 0.6), rng)
	if rng.randf() < 0.35:
		Loot.spawn_item(root, "gnome", Vector3(-2.2, 0.5, 1.6), rng)


static func _gnome_colossus(root: Node3D, rng: RandomNumberGenerator) -> void:
	# Six meters of silent judgement, facing the road.
	var blue := Color(0.28, 0.45, 0.75)
	var skin := Color(0.9, 0.74, 0.62)
	MeshLib.cyl(1.35, 2.8, blue, Vector3(0.5, 1.65, 0), root)
	MeshLib.box(Vector3(0.9, 0.35, 2.4), Color(0.25, 0.2, 0.16), Vector3(0.5, 0.45, 0), root)  # boots
	MeshLib.box(Vector3(1.5, 0.3, 1.5), Color(0.15, 0.12, 0.1), Vector3(0.5, 2.0, 0), root)    # belt
	MeshLib.glow_box(Vector3(0.4, 0.4, 0.4), Color(0.9, 0.78, 0.2), Vector3(-0.25, 2.0, 0), root, 0.4)  # buckle
	MeshLib.sphere(0.95, skin, Vector3(0.5, 3.6, 0), root)
	MeshLib.box(Vector3(0.75, 1.1, 1.1), Color(0.93, 0.92, 0.9), Vector3(0.05, 3.15, 0), root)  # beard
	MeshLib.sphere(0.22, Color(0.85, 0.5, 0.45), Vector3(-0.42, 3.75, 0), root)                 # nose
	var hat := MeshLib.cyl(0.05, 2.4, Color(0.78, 0.16, 0.12), Vector3(0.5, 5.4, 0), root)
	(hat.mesh as CylinderMesh).bottom_radius = 1.0
	MeshLib.static_box(Vector3(2.8, 6.6, 2.8), Vector3(0.5, 3.3, 0), root)
	_solid(root, Vector3(4.0, 0.4, 4.0), Vector3(0.5, 0.14, 0), Palette.CONCRETE)

	# A semicircle of small disciples. They are all real. They are all takeable.
	var n := rng.randi_range(4, 6)
	for i in range(n):
		var t := (float(i) / float(n - 1)) * 2.0 - 1.0
		var a := PI + t * 0.95
		Loot.spawn_item(root, "gnome",
				Vector3(0.5 + cos(a) * 3.2, 0.4, sin(a) * 3.2), rng)
	_wood_sign(root, Vector3(-4.0, 0, -3.0), "THE GNOME\nHE IS WATCHING", 48)
	if rng.randf() < 0.5:
		Loot.spawn_item(root, "water_bottle", Vector3(-3.4, 0.4, -2.2), rng)


static func _dinosaur(root: Node3D, rng: RandomNumberGenerator) -> void:
	var green := Color(0.45, 0.55, 0.35)
	var belly := Color(0.62, 0.65, 0.45)
	# Body broadside to the road (length along Z), neck to -Z, tail to +Z.
	MeshLib.box(Vector3(2.0, 2.2, 4.6), green, Vector3(0.8, 2.9, 0), root)
	MeshLib.box(Vector3(1.6, 1.0, 4.0), belly, Vector3(0.8, 1.85, 0), root)
	for leg in [[0.2, -1.6], [0.2, 1.6], [1.4, -1.6], [1.4, 1.6]]:
		MeshLib.box(Vector3(0.6, 1.9, 0.7), green, Vector3(leg[0], 0.95, leg[1]), root)
	# Neck steps up, head looks down the road like it knows where you're going.
	MeshLib.box(Vector3(1.0, 1.6, 1.0), green, Vector3(0.8, 3.9, -2.6), root)
	MeshLib.box(Vector3(0.85, 1.7, 0.85), green, Vector3(0.8, 5.2, -3.1), root)
	MeshLib.box(Vector3(0.95, 0.75, 1.7), green, Vector3(0.8, 6.0, -3.7), root)
	MeshLib.glow_box(Vector3(0.12, 0.12, 0.12), Color(0.95, 0.9, 0.6), Vector3(0.32, 6.15, -3.95), root, 0.6)
	MeshLib.glow_box(Vector3(0.12, 0.12, 0.12), Color(0.95, 0.9, 0.6), Vector3(1.28, 6.15, -3.95), root, 0.6)
	# Tail steps down.
	MeshLib.box(Vector3(0.9, 1.0, 1.6), green, Vector3(0.8, 2.2, 2.9), root)
	MeshLib.box(Vector3(0.7, 0.7, 1.6), green, Vector3(0.8, 1.4, 4.1), root)
	MeshLib.box(Vector3(0.5, 0.45, 1.3), green, Vector3(0.8, 0.85, 5.2), root)
	# Patched repaint square nobody color-matched.
	MeshLib.box(Vector3(2.02, 0.8, 1.0), Color(0.5, 0.42, 0.5), Vector3(0.8, 3.1, 0.9), root)
	MeshLib.static_box(Vector3(2.2, 4.1, 5.0), Vector3(0.8, 2.05, 0), root)
	MeshLib.static_box(Vector3(1.2, 6.4, 1.4), Vector3(0.8, 3.2, -3.0), root)

	_wood_sign(root, Vector3(-3.2, 0, -2.2), "DINNY\nPREHISTORIC-ISH", 48)
	for i in range(2):
		Loot.spawn_from(root, Loot.SNACKS, Vector3(0.8 + rng.randf_range(-0.5, 0.5), 0.6, -0.6 + i * 1.2), rng)
	if rng.randf() < 0.25:
		Loot.spawn_item(root, "gnome", Vector3(0.8, 0.5, 5.2), rng)


static func _ufo_husk(root: Node3D, rng: RandomNumberGenerator) -> void:
	# It came down years ago. Someone put up a fee sign anyway.
	var hull := Node3D.new()
	hull.position = Vector3(1.0, 0.9, 0)
	hull.rotation = Vector3(deg_to_rad(4.0), rng.randf_range(0, TAU), deg_to_rad(9.0))
	root.add_child(hull)
	MeshLib.cyl(4.2, 0.85, Palette.METAL_DARK, Vector3.ZERO, hull, 0.8, 0.35)
	MeshLib.cyl(2.6, 0.5, Palette.METAL_GREY, Vector3(0, 0.6, 0), hull, 0.8, 0.35)
	MeshLib.sphere(1.3, Palette.GLASS, Vector3(0, 1.1, 0), hull)
	MeshLib.box(Vector3(0.9, 0.7, 0.12), Palette.METAL_DARK, Vector3(0.7, 1.5, 0.6), hull, 0.7, 0.4)  # cracked-open hatch
	# Rim lights: most dead, a few still blinking green after all these years.
	for i in range(8):
		var a := TAU * i / 8.0
		var pos := Vector3(cos(a) * 3.9, 0.1, sin(a) * 3.9)
		if i % 3 == 0:
			MeshLib.glow_box(Vector3(0.3, 0.18, 0.3), Color(0.4, 0.95, 0.5), pos, hull, 1.5)
		else:
			MeshLib.box(Vector3(0.3, 0.18, 0.3), Color(0.2, 0.3, 0.22), pos, hull)
	MeshLib.static_box(Vector3(7.6, 1.7, 7.6), Vector3(1.0, 0.85, 0), root)

	var glow := OmniLight3D.new()
	glow.position = Vector3(1.0, 2.2, 0)
	glow.light_color = Color(0.45, 0.95, 0.55)
	glow.light_energy = 0.9
	glow.omni_range = 8.0
	glow.shadow_enabled = false
	root.add_child(glow)

	# Scorched skid where it ploughed in, plus shed debris.
	MeshLib.box(Vector3(9.0, 0.02, 2.2), Color(0.2, 0.17, 0.14), Vector3(6.5, 0.015, 1.0), root)
	for i in range(3):
		MeshLib.box(Vector3(0.5, 0.25, 0.4), Palette.METAL_DARK,
				Vector3(4.0 + i * 1.8, 0.13, rng.randf_range(-1.0, 2.0)), root, 0.7, 0.4)

	# The salvage: one genuinely good part the scrappers missed.
	Loot.spawn_part(root, Vector3(-2.6, 0.6, 1.8), rng, 60.0, 92.0)
	if rng.randf() < 0.3:
		Loot.spawn_item(root, "gnome", Vector3(-2.0, 0.5, -2.0), rng)
	if rng.randf() < 0.4:
		Loot.spawn_item(root, "soda_can", Vector3(-3.0, 0.4, 0.4), rng)
	_wood_sign(root, Vector3(-4.5, 0, -2.6), "UFO CRASH SITE\nVIEWING $2", 48)
