extends Node3D
## Night UFO flyby: a glowing disc with a wobbling green beam that sweeps
## along the road for ~20 s, then departs steeply upward and frees itself.
## Optionally signals a drop point mid-flight (the director spawns the gift).

signal drop_point_reached(pos: Vector3)

var road_x_fn: Callable = Callable()
var duration := 20.0
var start_z := 0.0
var end_z := -500.0
var altitude := 38.0
var want_drop := false

var _t := 0.0
var _drop_t := 0.45      # fraction of flight at which the gift falls
var _dropped := false
var _wobble := 0.0
var _disc: Node3D = null
var _beam_pivot: Node3D = null
var _spot: SpotLight3D = null


## Call before add_child.
func setup(rng: RandomNumberGenerator, road_fn: Callable, do_drop: bool, player_z: float) -> void:
	road_x_fn = road_fn
	want_drop = do_drop
	start_z = player_z + rng.randf_range(120.0, 180.0)
	end_z = player_z - rng.randf_range(380.0, 480.0)
	duration = rng.randf_range(18.0, 23.0)
	altitude = rng.randf_range(34.0, 44.0)
	_wobble = rng.randf_range(0.0, TAU)
	_drop_t = rng.randf_range(0.35, 0.6)


func _ready() -> void:
	name = "UFO"
	var green := Color(0.45, 1.0, 0.6)

	_disc = Node3D.new()
	add_child(_disc)
	MeshLib.cyl(3.6, 0.5, Palette.METAL_DARK, Vector3.ZERO, _disc, 0.8, 0.35)
	MeshLib.cyl(2.5, 0.45, Palette.METAL_GREY, Vector3(0, 0.42, 0), _disc, 0.8, 0.4)
	var dome := MeshLib.sphere(1.25, green, Vector3(0, 0.85, 0), _disc)
	dome.material_override = Palette.glow_mat(green, 2.2)
	dome.scale = Vector3(1.0, 0.62, 1.0)
	var under := MeshLib.cyl(1.4, 0.12, green, Vector3(0, -0.3, 0), _disc)
	under.material_override = Palette.glow_mat(green, 3.0)
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var bulb := MeshLib.sphere(0.17, green, Vector3(cos(ang) * 3.1, -0.1, sin(ang) * 3.1), _disc)
		bulb.material_override = Palette.glow_mat(Color(0.6, 1.0, 0.7), 3.5)

	_beam_pivot = Node3D.new()
	_beam_pivot.position = Vector3(0, -0.4, 0)
	_beam_pivot.rotation.x = -PI / 2.0
	add_child(_beam_pivot)

	_spot = SpotLight3D.new()
	_spot.light_color = Color(0.4, 1.0, 0.5)
	_spot.light_energy = 12.0
	_spot.spot_range = altitude + 20.0
	_spot.spot_angle = 13.0
	_spot.spot_angle_attenuation = 0.8
	_spot.shadow_enabled = false
	_beam_pivot.add_child(_spot)

	# Faint additive cone so the beam reads even when it hits nothing.
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.5
	cone_mesh.bottom_radius = 6.5
	cone_mesh.height = altitude
	cone_mesh.radial_segments = 12
	var cone_mat := StandardMaterial3D.new()
	cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cone_mat.albedo_color = Color(0.3, 1.0, 0.45, 0.08)
	cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cone := MeshInstance3D.new()
	cone.mesh = cone_mesh
	cone.material_override = cone_mat
	cone.rotation.x = PI / 2.0
	cone.position = Vector3(0, 0, -altitude * 0.5)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_pivot.add_child(cone)

	global_position = _flight_pos(0.0)


func _physics_process(delta: float) -> void:
	_t += delta
	var f := _t / duration
	if f >= 1.0:
		queue_free()
		return

	global_position = _flight_pos(f)
	_disc.rotation.y += delta * 1.4

	# Beam wobble — like it is looking for something. It is.
	_beam_pivot.rotation.x = -PI / 2.0 + sin(_t * 1.7 + _wobble) * 0.1
	_beam_pivot.rotation.z = cos(_t * 1.45 + _wobble) * 0.1
	_beam_pivot.visible = f < 0.85

	if want_drop and not _dropped and f >= _drop_t:
		_dropped = true
		drop_point_reached.emit(global_position)


func _flight_pos(f: float) -> Vector3:
	var z := lerpf(start_z, end_z, f)
	var rx := 0.0
	if road_x_fn.is_valid():
		rx = road_x_fn.call(z)
	var x: float = rx + sin(_t * 1.3 + _wobble) * 7.0
	var y: float = altitude + sin(_t * 2.1 + _wobble) * 2.5
	# Departure: peel off steeply upward at the end of the run.
	if f > 0.86:
		var k := (f - 0.86) / 0.14
		y += k * k * 140.0
	return Vector3(x, y, z)
