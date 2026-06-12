extends Node3D
## WORLD module — endless desert terrain streamer.
## Streams 160 m terrain chunks around the player: FastNoiseLite dunes with
## trimesh collision, the winding road ribbon, MultiMesh props (cacti, rocks,
## brush, telegraph poles + sagging wires, delineator posts), derelict cars,
## roadside loot and structure placement (via src/world/structures.gd when it
## exists). Loaded by main.gd via load().new(); initial chunks are built
## synchronously in _ready so the player always spawns on solid ground.

const CHUNK_LEN := 160.0
const CHUNK_W := 368.0
const GRID := 4.0
const ROAD_HALF := 4.5
const ROAD_TOP := 0.02
const ROAD_BED := -0.06
const AHEAD := 5                       # chunks kept ahead of the player
const BEHIND := 2                      # chunks kept behind
const POLE_SPACING := 40.0
const POLE_OFFSET := 8.6               # poles east of the centerline
const DASH_SPACING := 9.0
const POST_SPACING := 90.0
const DERELICT_CAP := 7
const STRUCTURES_PATH := "res://src/world/structures.gd"

const DIRT := Color(0.68, 0.56, 0.41)
const STONE := Color(0.55, 0.47, 0.4)
const STONE_DARK := Color(0.46, 0.39, 0.33)
const STONE_LIGHT := Color(0.62, 0.55, 0.47)

const LOOT_ITEMS := [
	["water_bottle", 3.0], ["soda_can", 2.6], ["jerky", 2.2],
	["canned_food", 1.4], ["oil_can", 1.5], ["coolant_jug", 0.8],
	["bandage", 0.7],
]

var _chunks := {}                      # chunk index -> Node3D
var _n_big := FastNoiseLite.new()      # broad dune swells
var _n_ridge := FastNoiseLite.new()    # dune crest lines
var _n_detail := FastNoiseLite.new()   # ripples + color variation

var _pads: Array = []                  # {x, z, r, h} flattened circles
var _planned: Array = []               # planned spawns {type, z, x, ...}
var _planned_cars := 0
var _derelicts: Array = []
var _live_loot: Array = []

var _structures_script: GDScript = null
var _struct_kinds: Array = []          # {id, weight}

var _srng := RandomNumberGenerator.new()
var _drng := RandomNumberGenerator.new()
var _lrng := RandomNumberGenerator.new()
var _next_struct_z := 0.0
var _next_derelict_z := 0.0
var _next_loot_z := 0.0
var _despawn_t := 0.0
var _smoke := false

var _vc_mat: StandardMaterial3D
var _terrain_mat: StandardMaterial3D
var _mesa_mat: StandardMaterial3D
var _cactus_mesh: ArrayMesh
var _rock_mesh: ArrayMesh
var _brush_mesh: ArrayMesh
var _pole_mesh: ArrayMesh
var _post_mesh: ArrayMesh
var _dash_mesh: BoxMesh
var _wire_mesh: BoxMesh
var _decal_mesh: BoxMesh


## The road centerline. Other modules may call this through
## load("res://src/world/world_streamer.gd").road_x(z).
static func road_x(z: float) -> float:
	return 18.0 * sin(z * 0.004) + 30.0 * sin(z * 0.0013)


## Unit travel direction of the road at z (roughly -Z, "north").
static func road_dir(z: float) -> Vector3:
	return Vector3(road_x(z - 1.0) - road_x(z + 1.0), 0.0, -2.0).normalized()


## Terrain height at a world position (includes road/pad flattening).
func height_at(x: float, z: float) -> float:
	return _height_at(x, z, _pads)


func _ready() -> void:
	name = "WorldStreamer"
	# The smoke run regression-tests the core car sim: keep terrain/road but
	# don't inject extra cars/structures/loot that would race its checks.
	_smoke = "--smoke" in OS.get_cmdline_user_args()
	_setup_noise()
	_setup_materials()
	_build_prop_meshes()
	_setup_structures()
	_srng.seed = Game.world_seed * 31 + 101
	_drng.seed = Game.world_seed * 31 + 202
	_lrng.seed = Game.world_seed * 31 + 303
	# Spawn pad: flat ground around z in [+20 .. -40] for the starter car/items.
	_pads.append({"x": road_x(-10.0), "z": -10.0, "r": 34.0, "h": 0.0})
	_next_struct_z = -_srng.randf_range(250.0, 700.0)
	_next_derelict_z = -_drng.randf_range(150.0, 400.0)
	_next_loot_z = -_lrng.randf_range(60.0, 200.0)
	# Synchronous initial window: spawn chunk, two south, two north.
	for i in range(-2, 3):
		_build_chunk(i)


func _process(delta: float) -> void:
	if Game.player == null or not is_instance_valid(Game.player):
		return
	var pz: float = Game.player.global_position.z
	var ci := floori(-pz / CHUNK_LEN)
	# Free chunks outside the window.
	for key in _chunks.keys():
		if key < ci - BEHIND or key > ci + AHEAD:
			_chunks[key].queue_free()
			_chunks.erase(key)
	# Build at most one missing chunk per frame, nearest-ahead first.
	var built := false
	for i in range(ci, ci + AHEAD + 1):
		if not _chunks.has(i):
			_build_chunk(i)
			built = true
			break
	if not built:
		for i in range(ci - 1, ci - BEHIND - 1, -1):
			if not _chunks.has(i):
				_build_chunk(i)
				break
	_despawn_t += delta
	if _despawn_t >= 0.7:
		_despawn_t = 0.0
		_despawn_pass(pz)


# ------------------------------------------------------------------- setup

func _setup_noise() -> void:
	_n_big.seed = Game.world_seed
	_n_big.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_n_big.frequency = 0.0062
	_n_big.fractal_octaves = 2
	_n_ridge.seed = Game.world_seed + 17
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_n_ridge.frequency = 0.0036
	_n_ridge.fractal_octaves = 1
	_n_detail.seed = Game.world_seed + 41
	_n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_n_detail.frequency = 0.045
	_n_detail.fractal_octaves = 2


func _setup_materials() -> void:
	_vc_mat = StandardMaterial3D.new()
	_vc_mat.vertex_color_use_as_albedo = true
	_vc_mat.roughness = 1.0
	_terrain_mat = _vc_mat.duplicate()
	_terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesa_mat = _vc_mat.duplicate()
	_mesa_mat.albedo_color = Color(0.96, 0.74, 0.62)   # red-rock tint


func _setup_structures() -> void:
	if not ResourceLoader.exists(STRUCTURES_PATH):
		return
	var s = load(STRUCTURES_PATH)
	if s == null or not (s is GDScript) or not s.can_instantiate():
		return
	var has_kinds := false
	var has_build := false
	for m in s.get_script_method_list():
		if m.name == "kinds":
			has_kinds = true
		elif m.name == "build":
			has_build = true
	if not (has_kinds and has_build):
		return
	var ks = s.kinds()
	if ks is Array:
		for k in ks:
			if k is Dictionary and k.has("id"):
				_struct_kinds.append({
					"id": str(k["id"]),
					"weight": maxf(float(k.get("weight", 1.0)), 0.01),
				})
	if not _struct_kinds.is_empty():
		_structures_script = s


# ------------------------------------------------------------------ height

func _height_at(x: float, z: float, pads: Array) -> float:
	var d := absf(x - road_x(z))
	var big := _n_big.get_noise_2d(x, z)
	var ridge := 1.0 - absf(_n_ridge.get_noise_2d(x, z))
	var det := _n_detail.get_noise_2d(x, z)
	var far_amp: float = smoothstep(14.0, 150.0, d)
	var h := big * 2.6 + det * 0.8
	h += ridge * ridge * ridge * (1.6 + 10.0 * far_amp) * (0.55 + 0.45 * big)
	h += far_amp * 1.5
	h = maxf(h, -1.6)
	for p in pads:
		var pd := Vector2(x - p.x, z - p.z).length()
		if pd < p.r + 14.0:
			var w: float = 1.0 - smoothstep(p.r, p.r + 14.0, pd)
			h = lerpf(h, p.h, w)
	if d < 25.0:
		var rw: float = 1.0 - smoothstep(10.0, 25.0, d)
		h = lerpf(h, ROAD_BED, rw)
	return h


func _terrain_color(x: float, z: float, d: float, ny: float) -> Color:
	var cn := _n_detail.get_noise_2d(x * 0.4 + 503.1, z * 0.4 - 117.7)
	var c := Palette.SAND.lerp(Palette.SAND_DARK, clampf(0.5 + 0.65 * cn, 0.0, 1.0))
	# Windswept stripes running diagonally over the dunes.
	var stripe := 0.5 + 0.5 * sin(x * 0.23 + z * 0.06 + cn * 4.0)
	c = c.darkened(stripe * 0.08)
	# Compacted dirt shoulder near the asphalt.
	if d < 13.0:
		c = c.lerp(DIRT, (1.0 - smoothstep(5.0, 13.0, d)) * 0.8)
	# Slope shading: lee faces darker, crests bright.
	var k := 0.78 + 0.22 * clampf(ny, 0.0, 1.0)
	return Color(c.r * k, c.g * k, c.b * k)


# ----------------------------------------------------------------- chunks

func _build_chunk(i: int) -> void:
	if _chunks.has(i):
		return
	var zn := -(i + 1) * CHUNK_LEN     # north edge (more negative z)
	var zs := -float(i) * CHUNK_LEN    # south edge (exclusive)
	_ensure_planned(zn - 64.0)
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d" % i
	add_child(chunk)
	_chunks[i] = chunk
	var pads := _pads_near(zn, zs)
	var crng := RandomNumberGenerator.new()
	crng.seed = Game.world_seed * 1013904223 + i * 769
	_build_terrain(chunk, zn, pads)
	_build_road(chunk, zn, zs, crng)
	_build_poles_and_posts(chunk, zn, zs, pads)
	_build_props(chunk, zn, crng, pads, _struct_points_near(zn, zs))
	# Deferred so boot-time chunks never insert cars into the "cars" group
	# before main.gd has registered the player's starter car.
	_spawn_planned.call_deferred(chunk, zn, zs)


func _pads_near(zn: float, zs: float) -> Array:
	var out := []
	for p in _pads:
		if p.z > zn - 64.0 and p.z < zs + 64.0:
			out.append(p)
	return out


func _struct_points_near(zn: float, zs: float) -> Array:
	var pts := []
	for rec in _planned:
		if rec.type == "struct" and rec.z > zn - 30.0 and rec.z < zs + 30.0:
			pts.append(Vector2(rec.x, rec.z))
	return pts


func _near_any(pts: Array, x: float, z: float, r: float) -> bool:
	for p in pts:
		if Vector2(x - p.x, z - p.y).length_squared() < r * r:
			return true
	return false


# ---------------------------------------------------------------- terrain

func _build_terrain(chunk: Node3D, zn: float, pads: Array) -> void:
	var cols := int(CHUNK_W / GRID)
	var rows := int(CHUNK_LEN / GRID)
	var x0 := -CHUNK_W * 0.5
	# Height grid padded one cell on every side for normal estimation.
	var hw := cols + 3
	var heights := PackedFloat32Array()
	heights.resize(hw * (rows + 3))
	for r in range(rows + 3):
		var z := zn + (r - 1) * GRID
		var row0 := r * hw
		for cc in range(cols + 3):
			heights[row0 + cc] = _height_at(x0 + (cc - 1) * GRID, z, pads)

	var nverts := (cols + 1) * (rows + 1)
	var v := PackedVector3Array()
	v.resize(nverts)
	var n := PackedVector3Array()
	n.resize(nverts)
	var col := PackedColorArray()
	col.resize(nverts)
	var idx := PackedInt32Array()
	idx.resize(rows * cols * 6)

	var vi := 0
	for r in range(rows + 1):
		var z := zn + r * GRID
		var rx := road_x(z)
		for cc in range(cols + 1):
			var x := x0 + cc * GRID
			var hc := heights[(r + 1) * hw + (cc + 1)]
			var hl := heights[(r + 1) * hw + cc]
			var hr := heights[(r + 1) * hw + (cc + 2)]
			var hn := heights[r * hw + (cc + 1)]
			var hs := heights[(r + 2) * hw + (cc + 1)]
			var nv := Vector3(hl - hr, GRID * 2.0, hn - hs).normalized()
			v[vi] = Vector3(x, hc, z)
			n[vi] = nv
			col[vi] = _terrain_color(x, z, absf(x - rx), nv.y)
			vi += 1

	var ii := 0
	for r in range(rows):
		var row0 := r * (cols + 1)
		for cc in range(cols):
			var a := row0 + cc
			var b := a + cols + 1
			idx[ii] = a
			idx[ii + 1] = a + 1
			idx[ii + 2] = b + 1
			idx[ii + 3] = a
			idx[ii + 4] = b + 1
			idx[ii + 5] = b
			ii += 6

	var mesh := _mesh_from(v, n, col, idx)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(mi)
	chunk.add_child(_trimesh_body(mesh))


# ------------------------------------------------------------------- road

func _build_road(chunk: Node3D, zn: float, zs: float, crng: RandomNumberGenerator) -> void:
	var rows := int(CHUNK_LEN / GRID)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var xs := [-ROAD_HALF - 1.2, -ROAD_HALF, ROAD_HALF, ROAD_HALF + 1.2]
	var ys := [ROAD_BED - 0.01, ROAD_TOP, ROAD_TOP, ROAD_BED - 0.01]
	for r in range(rows + 1):
		var z := zn + r * GRID
		var rx := road_x(z)
		var wob := _n_detail.get_noise_2d(z * 0.8, 7.0)
		for k in range(4):
			v.append(Vector3(rx + xs[k], ys[k], z))
			n.append(Vector3.UP)
			if k == 0 or k == 3:
				c.append(DIRT.lerp(Palette.ASPHALT, 0.45))
			else:
				c.append(Palette.ASPHALT.lightened(0.04 + 0.05 * absf(wob)))
	for r in range(rows):
		for k in range(3):
			var a := r * 4 + k
			var b := (r + 1) * 4 + k
			ix.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	var mesh := _mesh_from(v, n, c, ix)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _vc_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(mi)
	chunk.add_child(_trimesh_body(mesh))

	# Dashed center line — globally snapped so the pattern is continuous.
	var dxf := []
	var dcol := []
	var z := snappedf(zn, DASH_SPACING)
	while z < zn:
		z += DASH_SPACING
	while z < zs:
		dxf.append(Transform3D(Basis.looking_at(road_dir(z)),
				Vector3(road_x(z), ROAD_TOP + 0.02, z)))
		dcol.append(Palette.ASPHALT_LINE.darkened(crng.randf_range(0.0, 0.3)))
		z += DASH_SPACING
	_make_mmi(_dash_mesh, dxf, dcol, chunk, false)

	# Shoulder cracks, faded skid marks, sand drifts creeping over the edge.
	var exf := []
	var ecol := []
	for j in range(crng.randi_range(2, 6)):
		var cz := crng.randf_range(zn + 4.0, zs - 4.0)
		var side := 1.0 if crng.randf() < 0.5 else -1.0
		var b := Basis.looking_at(road_dir(cz)).rotated(Vector3.UP, crng.randf_range(-0.35, 0.35)) \
				* Basis.from_scale(Vector3(crng.randf_range(0.1, 0.28), 0.02, crng.randf_range(0.8, 2.6)))
		exf.append(Transform3D(b, Vector3(road_x(cz) + side * crng.randf_range(2.9, 4.3),
				ROAD_TOP + 0.012, cz)))
		ecol.append(Color(0.1, 0.1, 0.11))
	if crng.randf() < 0.55:
		var sz := crng.randf_range(zn + 10.0, zs - 10.0)
		var b2 := Basis.looking_at(road_dir(sz)).rotated(Vector3.UP, crng.randf_range(-0.1, 0.1)) \
				* Basis.from_scale(Vector3(crng.randf_range(0.25, 0.4), 0.02, crng.randf_range(6.0, 14.0)))
		exf.append(Transform3D(b2, Vector3(road_x(sz) + crng.randf_range(-1.8, 1.8),
				ROAD_TOP + 0.012, sz)))
		ecol.append(Color(0.12, 0.11, 0.11))
	for j in range(crng.randi_range(0, 3)):
		var dz := crng.randf_range(zn + 4.0, zs - 4.0)
		var side2 := 1.0 if crng.randf() < 0.5 else -1.0
		var b3 := Basis.looking_at(road_dir(dz)).rotated(Vector3.UP, crng.randf_range(-0.6, 0.6)) \
				* Basis.from_scale(Vector3(crng.randf_range(1.6, 3.6), 0.07, crng.randf_range(0.9, 2.2)))
		exf.append(Transform3D(b3, Vector3(road_x(dz) + side2 * crng.randf_range(3.4, 5.0),
				ROAD_TOP + 0.02, dz)))
		ecol.append(Palette.SAND.lightened(0.04))
	_make_mmi(_decal_mesh, exf, ecol, chunk, false)


# ------------------------------------------------- poles, wires and posts

func _build_poles_and_posts(chunk: Node3D, zn: float, zs: float, pads: Array) -> void:
	var pxf := []
	var pcol := []
	var wxf := []
	var wcol := []
	var z := snappedf(zn, POLE_SPACING)
	while z < zn:
		z += POLE_SPACING
	while z < zs:
		var base := _pole_base(z, pads)
		var dirn := road_dir(z)
		pxf.append(Transform3D(Basis.looking_at(dirn), base))
		var tone := 0.85 + 0.15 * absf(_n_detail.get_noise_2d(z, 33.0))
		pcol.append(Color(tone, tone, tone))
		# Two sagging wires to the southern neighbour pole.
		var base2 := _pole_base(z + POLE_SPACING, pads)
		var lat := dirn.cross(Vector3.UP).normalized()
		for w: float in [-0.62, 0.62]:
			var a := base + Vector3(0, 6.32, 0) + lat * w
			var b := base2 + Vector3(0, 6.32, 0) + lat * w
			var mid := (a + b) * 0.5 + Vector3(0, -0.55, 0)
			wxf.append(_wire_xform(a, mid))
			wxf.append(_wire_xform(mid, b))
			wcol.append(Color(0.08, 0.08, 0.09))
			wcol.append(Color(0.08, 0.08, 0.09))
		z += POLE_SPACING
	_make_mmi(_pole_mesh, pxf, pcol, chunk, true)
	_make_mmi(_wire_mesh, wxf, wcol, chunk, false)

	# Little white delineator posts, alternating sides.
	var sxf := []
	var scol := []
	z = snappedf(zn, POST_SPACING)
	while z < zn:
		z += POST_SPACING
	while z < zs:
		var side := 1.0 if int(roundf(absf(z) / POST_SPACING)) % 2 == 0 else -1.0
		var x := road_x(z) + side * 5.9
		sxf.append(Transform3D(Basis.looking_at(road_dir(z)),
				Vector3(x, _height_at(x, z, pads), z)))
		scol.append(Color.WHITE)
		z += POST_SPACING
	_make_mmi(_post_mesh, sxf, scol, chunk, true)


func _pole_base(z: float, pads: Array) -> Vector3:
	var x := road_x(z) + POLE_OFFSET
	return Vector3(x, _height_at(x, z, pads) - 0.35, z)


func _wire_xform(a: Vector3, b: Vector3) -> Transform3D:
	var d := b - a
	var basis := Basis.looking_at(d.normalized()) * Basis.from_scale(Vector3(1, 1, d.length()))
	return Transform3D(basis, (a + b) * 0.5)


# ------------------------------------------------------------------ props

func _build_props(chunk: Node3D, zn: float, crng: RandomNumberGenerator,
		pads: Array, excl: Array) -> void:
	var zs := zn + CHUNK_LEN
	# Cacti.
	var cxf := []
	var ccol := []
	for j in range(crng.randi_range(5, 12)):
		var z := crng.randf_range(zn, zs)
		var side := 1.0 if crng.randf() < 0.5 else -1.0
		var x := clampf(road_x(z) + side * (9.0 + 110.0 * pow(crng.randf(), 1.8)), -176.0, 176.0)
		if _near_any(excl, x, z, 17.0):
			continue
		var s := crng.randf_range(0.65, 1.5)
		var b := Basis(Vector3.UP, crng.randf_range(0.0, TAU)) \
				* Basis.from_scale(Vector3(s, s * crng.randf_range(0.85, 1.3), s))
		cxf.append(Transform3D(b, Vector3(x, _height_at(x, z, pads) - 0.12, z)))
		var t := crng.randf_range(0.8, 1.05)
		ccol.append(Color(t * crng.randf_range(0.9, 1.1), t, t * crng.randf_range(0.85, 1.0)))
	_make_mmi(_cactus_mesh, cxf, ccol, chunk, true)

	# Small rocks.
	var rxf := []
	var rcol := []
	for j in range(crng.randi_range(12, 24)):
		var z := crng.randf_range(zn, zs)
		var side := 1.0 if crng.randf() < 0.5 else -1.0
		var x := clampf(road_x(z) + side * (7.0 + 150.0 * pow(crng.randf(), 1.6)), -178.0, 178.0)
		if _near_any(excl, x, z, 15.0):
			continue
		var sy := crng.randf_range(0.3, 1.1)
		var b := Basis(Vector3.UP, crng.randf_range(0.0, TAU)) \
				* Basis(Vector3.RIGHT, crng.randf_range(-0.15, 0.15)) \
				* Basis.from_scale(Vector3(crng.randf_range(0.35, 1.7), sy, crng.randf_range(0.35, 1.7)))
		rxf.append(Transform3D(b, Vector3(x, _height_at(x, z, pads) - 0.18 * sy, z)))
		var t := crng.randf_range(0.75, 1.1)
		rcol.append(Color(t, t, t))
	_make_mmi(_rock_mesh, rxf, rcol, chunk, true)

	# Dry brush.
	var bxf := []
	var bcol := []
	for j in range(crng.randi_range(18, 36)):
		var z := crng.randf_range(zn, zs)
		var side := 1.0 if crng.randf() < 0.5 else -1.0
		var x := clampf(road_x(z) + side * (6.5 + 140.0 * pow(crng.randf(), 1.5)), -178.0, 178.0)
		if _near_any(excl, x, z, 14.0):
			continue
		var s := crng.randf_range(0.5, 1.35)
		var b := Basis(Vector3.UP, crng.randf_range(0.0, TAU)) * Basis.from_scale(Vector3(s, s, s))
		bxf.append(Transform3D(b, Vector3(x, _height_at(x, z, pads) - 0.05, z)))
		var t := crng.randf_range(0.8, 1.15)
		bcol.append(Color(t * 1.05, t, t * crng.randf_range(0.7, 0.95)))
	_make_mmi(_brush_mesh, bxf, bcol, chunk, true)

	# A few big rocks with real collision.
	for j in range(crng.randi_range(0, 2)):
		var z := crng.randf_range(zn + 12.0, zs - 12.0)
		var side := 1.0 if crng.randf() < 0.5 else -1.0
		var x := clampf(road_x(z) + side * crng.randf_range(28.0, 140.0), -172.0, 172.0)
		if _near_any(excl, x, z, 22.0):
			continue
		var s := crng.randf_range(2.2, 4.5)
		var sv := Vector3(s * crng.randf_range(0.8, 1.3), s * crng.randf_range(0.5, 0.85),
				s * crng.randf_range(0.8, 1.3))
		var y := _height_at(x, z, pads)
		var mi := MeshInstance3D.new()
		mi.mesh = _rock_mesh
		mi.material_override = _vc_mat
		chunk.add_child(mi)
		mi.scale = sv
		mi.rotation.y = crng.randf_range(0.0, TAU)
		mi.position = Vector3(x, y - sv.y * 0.12, z)
		MeshLib.static_box(Vector3(1.4 * sv.x, 0.9 * sv.y, 1.3 * sv.z),
				Vector3(x, y + 0.32 * sv.y, z), chunk)

	# Rare distant mesa silhouette.
	if crng.randf() < 0.3:
		var z := crng.randf_range(zn + 20.0, zs - 20.0)
		var side := 1.0 if crng.randf() < 0.5 else -1.0
		var x := clampf(road_x(z) + side * crng.randf_range(115.0, 168.0), -172.0, 172.0)
		var sv := Vector3(crng.randf_range(9.0, 16.0), crng.randf_range(5.0, 9.0),
				crng.randf_range(9.0, 16.0))
		var y := _height_at(x, z, pads)
		var mi := MeshInstance3D.new()
		mi.mesh = _rock_mesh
		mi.material_override = _mesa_mat
		chunk.add_child(mi)
		mi.scale = sv
		mi.rotation.y = crng.randf_range(0.0, TAU)
		mi.position = Vector3(x, y - sv.y * 0.1, z)
		MeshLib.static_box(Vector3(1.3 * sv.x, 0.9 * sv.y, 1.2 * sv.z),
				Vector3(x, y + 0.3 * sv.y, z), chunk)


# --------------------------------------------------------------- planning

func _ensure_planned(zt: float) -> void:
	if _structures_script:
		while _next_struct_z < 0.0 and _next_struct_z > zt:
			var z := _next_struct_z
			var side := 1.0 if _srng.randf() < 0.5 else -1.0
			var x := road_x(z) + side * _srng.randf_range(16.0, 26.0)
			_planned.append({
				"type": "struct", "z": z, "x": x, "id": _pick_struct_kind(),
				"yaw": 0.0 if side > 0.0 else PI,
				"seed": Game.world_seed + int(absf(z)) * 13, "spawned": false,
			})
			_pads.append({"x": x, "z": z, "r": 16.0, "h": 0.0})
			_next_struct_z -= _srng.randf_range(250.0, 700.0)
	while _next_derelict_z < 0.0 and _next_derelict_z > zt:
		var z := _next_derelict_z
		var rec := {
			"type": "car", "z": z, "x": 0.0, "spawned": false, "buried": false,
			"align": false, "seed": Game.world_seed + int(absf(z)) * 7 + 3,
		}
		var side := 1.0 if _drng.randf() < 0.5 else -1.0
		var roll := _drng.randf()
		if _planned_cars == 0 or roll < 0.5:
			rec.x = road_x(z) + side * _drng.randf_range(5.6, 8.5)   # shoulder
			rec.align = true
		elif roll < 0.65:
			rec.x = road_x(z) + _drng.randf_range(-2.2, 2.2)         # dead on the road
			rec.align = true
		else:
			rec.x = road_x(z) + side * _drng.randf_range(11.0, 30.0) # out in the sand
			rec.buried = true
		_planned.append(rec)
		_planned_cars += 1
		_next_derelict_z -= _drng.randf_range(350.0, 800.0)
	while _next_loot_z < 0.0 and _next_loot_z > zt:
		var z := _next_loot_z
		var side := 1.0 if _lrng.randf() < 0.5 else -1.0
		var rec := {
			"type": "loot", "z": z, "x": road_x(z) + side * _lrng.randf_range(5.0, 9.0),
			"spawned": false, "kind": "item", "id": "", "cond": 50.0,
		}
		if _lrng.randf() < 0.16:
			rec.kind = "part"
			rec.id = _pick_part_id()
			rec.cond = _lrng.randf_range(25.0, 80.0)
		else:
			rec.id = _pick_loot_item()
		_planned.append(rec)
		_next_loot_z -= _lrng.randf_range(450.0, 1100.0)


func _pick_struct_kind() -> String:
	var total := 0.0
	for k in _struct_kinds:
		total += k.weight
	var r := _srng.randf() * total
	for k in _struct_kinds:
		r -= k.weight
		if r <= 0.0:
			return k.id
	return _struct_kinds[0].id


func _pick_part_id() -> String:
	var total := 0.0
	for pid in PartsDB.DEFS:
		total += PartsDB.DEFS[pid].get("rarity", 1.0)
	var r := _lrng.randf() * total
	for pid in PartsDB.DEFS:
		r -= PartsDB.DEFS[pid].get("rarity", 1.0)
		if r <= 0.0:
			return pid
	return "wheel"


func _pick_loot_item() -> String:
	var total := 0.0
	for e in LOOT_ITEMS:
		total += e[1]
	var r := _lrng.randf() * total
	for e in LOOT_ITEMS:
		r -= e[1]
		if r <= 0.0:
			return e[0]
	return "water_bottle"


# --------------------------------------------------------------- spawning

func _spawn_planned(chunk: Node3D, zn: float, zs: float) -> void:
	if _smoke or not is_instance_valid(chunk) or not chunk.is_inside_tree():
		return
	for rec in _planned:
		if rec.spawned or rec.z < zn or rec.z >= zs:
			continue
		rec.spawned = true
		match rec.type:
			"struct":
				_spawn_structure(rec, chunk)
			"car":
				_spawn_derelict(rec)
			"loot":
				_spawn_loot(rec)


func _spawn_structure(rec: Dictionary, chunk: Node3D) -> void:
	if _structures_script == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = rec.seed
	var node = _structures_script.build(rec.id, rng)
	if node is Node3D:
		chunk.add_child(node)
		node.global_position = Vector3(rec.x, 0.0, rec.z)
		node.rotation.y = rec.yaw
		# Cars built inside structures (garage project car) must not be freed
		# with their chunk — the player may be driving them by then. Hand them
		# to the streamer's derelict pass, which protects Game.current_car and
		# has_driver before despawning anything.
		for c in node.find_children("*", "", true, false):
			if c is Car:
				var xf: Transform3D = c.global_transform
				c.get_parent().remove_child(c)
				add_child(c)
				c.global_transform = xf
				_derelicts.append(c)


func _spawn_derelict(rec: Dictionary) -> void:
	if _live_derelict_count() >= DERELICT_CAP:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = rec.seed
	var style := "pickup" if rng.randf() < 0.45 else "sedan"
	var quality := rng.randf_range(0.2, 0.9)
	var car := CarFactory.build(style, CarFactory.random_paint(rng),
			CarFactory.derelict_config(rng, quality), rng)
	add_child(car)
	var y := _height_at(rec.x, rec.z, _pads) + 0.8
	car.global_position = Vector3(rec.x, y, rec.z)
	if rec.align:
		var d := road_dir(rec.z)
		car.rotation.y = atan2(-d.x, -d.z) + rng.randf_range(-0.45, 0.45) \
				+ (PI if rng.randf() < 0.4 else 0.0)
	else:
		car.rotation.y = rng.randf_range(0.0, TAU)
	if rec.buried:
		car.global_position.y -= 0.3
		car.rotation.z = rng.randf_range(-0.1, 0.1)
	_derelicts.append(car)


func _spawn_loot(rec: Dictionary) -> void:
	var node: RigidBody3D
	if rec.kind == "part":
		node = CarPart.create(rec.id, rec.cond)
	else:
		node = Item.create(rec.id)
	add_child(node)
	node.global_position = Vector3(rec.x, _height_at(rec.x, rec.z, _pads) + 0.45, rec.z)
	node.rotation.y = fmod(absf(rec.z) * 0.737, TAU)
	_live_loot.append(node)


func _live_derelict_count() -> int:
	var cnt := 0
	for car in _derelicts:
		if is_instance_valid(car):
			cnt += 1
	return cnt


# -------------------------------------------------------------- despawning

func _despawn_pass(pz: float) -> void:
	var p: Node3D = Game.player
	for j in range(_derelicts.size() - 1, -1, -1):
		var car = _derelicts[j]
		if not is_instance_valid(car):
			_derelicts.remove_at(j)
			continue
		if car == Game.current_car or car.has_driver:
			continue
		if car.global_position.z > pz + 400.0 \
				and car.global_position.distance_to(p.global_position) > 60.0:
			_derelicts.remove_at(j)
			car.queue_free()
	for j in range(_live_loot.size() - 1, -1, -1):
		var it = _live_loot[j]
		if not is_instance_valid(it) or it.get_parent() != self:
			_live_loot.remove_at(j)   # picked up / reparented — stop tracking
			continue
		if it.global_position.z > pz + 450.0:
			_live_loot.remove_at(j)
			it.queue_free()
	# Forget plans and pads far behind so endless runs don't leak memory.
	for j in range(_planned.size() - 1, -1, -1):
		if _planned[j].spawned and _planned[j].z > pz + 900.0:
			_planned.remove_at(j)
	for j in range(_pads.size() - 1, -1, -1):
		if _pads[j].z > pz + 1500.0:
			_pads.remove_at(j)


# ------------------------------------------------------------ mesh helpers

func _mesh_from(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray,
		ix: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _trimesh_body(mesh: ArrayMesh) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	return body


func _make_mmi(mesh: Mesh, xforms: Array, colors: Array, parent: Node, shadows: bool) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for j in range(xforms.size()):
		mm.set_instance_transform(j, xforms[j])
		mm.set_instance_color(j, colors[j] if j < colors.size() else Color.WHITE)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _vc_mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


## Append a colored box (origin-relative, optional rotation) into mesh arrays.
## Winding is clockwise as seen from outside each face (Godot front faces).
func _box_into(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray,
		ix: PackedInt32Array, size: Vector3, pos: Vector3, color: Color,
		basis := Basis()) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3.UP, Vector3(h.x, 0, 0), Vector3(0, 0, h.z), Vector3(0, h.y, 0)],
		[Vector3.DOWN, Vector3(0, 0, h.z), Vector3(h.x, 0, 0), Vector3(0, -h.y, 0)],
		[Vector3.RIGHT, Vector3(0, 0, h.z), Vector3(0, h.y, 0), Vector3(h.x, 0, 0)],
		[Vector3.LEFT, Vector3(0, h.y, 0), Vector3(0, 0, h.z), Vector3(-h.x, 0, 0)],
		[Vector3.BACK, Vector3(0, h.y, 0), Vector3(h.x, 0, 0), Vector3(0, 0, h.z)],
		[Vector3.FORWARD, Vector3(h.x, 0, 0), Vector3(0, h.y, 0), Vector3(0, 0, -h.z)],
	]
	for f in faces:
		var base := v.size()
		var fn: Vector3 = basis * f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var ctr: Vector3 = f[3]
		for corner in [ctr - u - w, ctr + u - w, ctr + u + w, ctr - u + w]:
			v.append(pos + basis * corner)
			n.append(fn)
			c.append(color)
		ix.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


func _build_prop_meshes() -> void:
	var green := Palette.CACTUS
	var green_d := Color(0.25, 0.42, 0.21)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	# Saguaro: trunk + two arms.
	_box_into(v, n, c, ix, Vector3(0.4, 2.7, 0.4), Vector3(0, 1.35, 0), green)
	_box_into(v, n, c, ix, Vector3(0.62, 0.28, 0.28), Vector3(-0.48, 1.5, 0), green_d)
	_box_into(v, n, c, ix, Vector3(0.28, 1.05, 0.28), Vector3(-0.74, 2.1, 0), green)
	_box_into(v, n, c, ix, Vector3(0.56, 0.26, 0.26), Vector3(0.45, 1.05, 0), green_d)
	_box_into(v, n, c, ix, Vector3(0.26, 0.8, 0.26), Vector3(0.68, 1.5, 0), green)
	_cactus_mesh = _mesh_from(v, n, c, ix)

	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	ix = PackedInt32Array()
	_box_into(v, n, c, ix, Vector3(1.0, 0.62, 0.86), Vector3(0, 0.22, 0), STONE)
	_box_into(v, n, c, ix, Vector3(0.66, 0.5, 0.6), Vector3(0.3, 0.34, 0.18), STONE_DARK,
			Basis(Vector3.UP, 0.7))
	_box_into(v, n, c, ix, Vector3(0.5, 0.42, 0.52), Vector3(-0.28, 0.26, -0.2), STONE_LIGHT,
			Basis(Vector3.UP, 1.2))
	_rock_mesh = _mesh_from(v, n, c, ix)

	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	ix = PackedInt32Array()
	_box_into(v, n, c, ix, Vector3(1.0, 0.4, 0.08), Vector3(0, 0.18, 0), Palette.BRUSH)
	_box_into(v, n, c, ix, Vector3(0.08, 0.42, 1.0), Vector3(0, 0.18, 0),
			Palette.BRUSH.darkened(0.15))
	_box_into(v, n, c, ix, Vector3(0.8, 0.34, 0.07), Vector3(0, 0.16, 0),
			Palette.BRUSH.lightened(0.12), Basis(Vector3.UP, 0.7))
	_box_into(v, n, c, ix, Vector3(0.07, 0.46, 0.72), Vector3(0, 0.2, 0),
			Palette.BRUSH.darkened(0.05), Basis(Vector3.UP, 2.2))
	_brush_mesh = _mesh_from(v, n, c, ix)

	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	ix = PackedInt32Array()
	_box_into(v, n, c, ix, Vector3(0.22, 6.8, 0.22), Vector3(0, 3.4, 0), Palette.WOOD_DARK)
	_box_into(v, n, c, ix, Vector3(1.7, 0.12, 0.12), Vector3(0, 6.3, 0), Palette.WOOD)
	_box_into(v, n, c, ix, Vector3(0.07, 0.14, 0.07), Vector3(-0.6, 6.44, 0), Color(0.2, 0.2, 0.22))
	_box_into(v, n, c, ix, Vector3(0.07, 0.14, 0.07), Vector3(0.6, 6.44, 0), Color(0.2, 0.2, 0.22))
	_pole_mesh = _mesh_from(v, n, c, ix)

	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	ix = PackedInt32Array()
	_box_into(v, n, c, ix, Vector3(0.09, 0.85, 0.09), Vector3(0, 0.42, 0), Color(0.92, 0.92, 0.88))
	_box_into(v, n, c, ix, Vector3(0.11, 0.13, 0.11), Vector3(0, 0.74, 0), Color(0.72, 0.12, 0.1))
	_post_mesh = _mesh_from(v, n, c, ix)

	_dash_mesh = BoxMesh.new()
	_dash_mesh.size = Vector3(0.18, 0.03, 3.2)
	_wire_mesh = BoxMesh.new()
	_wire_mesh.size = Vector3(0.04, 0.04, 1.0)
	_decal_mesh = BoxMesh.new()
	_decal_mesh.size = Vector3(1, 1, 1)
