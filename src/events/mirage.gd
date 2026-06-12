extends Node3D
## Daytime mirage: the pale, shimmering silhouette of a gas station that was
## never there. Fades out when approached within 60 m (with a dry toast),
## or quietly if ignored, abandoned, or overtaken by nightfall.

const FADE_TIME := 1.6
const APPROACH_DIST := 60.0
const PASS_DESPAWN := 150.0
const LIFE_MAX := 240.0

var _mat := StandardMaterial3D.new()
var _label: Label3D = null
var _base_alpha := 0.4
var _t := 0.0
var _fading := false
var _fade := 0.0
var _toasted := false


## Call before add_child.
func setup(rng: RandomNumberGenerator) -> void:
	_base_alpha = rng.randf_range(0.3, 0.44)


func _ready() -> void:
	name = "Mirage"
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.93, 0.96, 1.0, _base_alpha)
	_mat.emission_enabled = true
	_mat.emission = Color(0.85, 0.9, 1.0)
	_mat.emission_energy_multiplier = 0.35
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Canopy on two posts.
	_ghost(MeshLib.box(Vector3(9.0, 0.5, 5.0), Color.WHITE, Vector3(0, 4.6, 0), self))
	_ghost(MeshLib.cyl(0.16, 4.4, Color.WHITE, Vector3(-3.2, 2.2, -1.6), self))
	_ghost(MeshLib.cyl(0.16, 4.4, Color.WHITE, Vector3(3.2, 2.2, 1.6), self))
	# Kiosk.
	_ghost(MeshLib.box(Vector3(3.2, 2.6, 2.6), Color.WHITE, Vector3(2.4, 1.3, 0.6), self))
	# Two pumps.
	_ghost(MeshLib.box(Vector3(0.5, 1.5, 0.9), Color.WHITE, Vector3(-0.8, 0.75, -0.6), self))
	_ghost(MeshLib.box(Vector3(0.5, 1.5, 0.9), Color.WHITE, Vector3(-0.8, 0.75, 1.2), self))
	# Tall road sign.
	_ghost(MeshLib.cyl(0.12, 7.2, Color.WHITE, Vector3(-1.4, 3.6, 3.4), self))
	_ghost(MeshLib.box(Vector3(2.8, 1.5, 0.3), Color.WHITE, Vector3(-1.4, 7.6, 3.4), self))
	_label = MeshLib.text3d("GAS", 200, Color(1, 1, 1, 0.85), Vector3(-1.4, 7.6, 3.2), self)
	_label.rotation.y = PI


func _ghost(mi: MeshInstance3D) -> void:
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _physics_process(delta: float) -> void:
	_t += delta

	if _fading:
		_fade += delta
		var k := 1.0 - _fade / FADE_TIME
		if k <= 0.0:
			if _toasted:
				Bus.toast.emit("it was never there.")
			queue_free()
			return
		_set_alpha(_base_alpha * k, 0.85 * k)
		return

	# Heat shimmer: alpha flicker plus a faint horizontal waver.
	var a := _base_alpha + sin(_t * 3.1) * 0.07 + sin(_t * 7.7) * 0.03
	_set_alpha(clampf(a, 0.1, 0.6), clampf(a + 0.25, 0.0, 0.85))
	scale.x = 1.0 + sin(_t * 2.1) * 0.015
	position.y += (sin(_t * 1.3) * 0.0015)

	var p := Game.player
	if p == null or not is_instance_valid(p):
		if _t > 120.0:
			queue_free()
		return
	var d := global_position.distance_to(p.global_position)
	if d < APPROACH_DIST:
		_fading = true
		_toasted = true
	elif p.global_position.z < global_position.z - PASS_DESPAWN \
			or _t > LIFE_MAX or Game.is_night():
		_fading = true


func _set_alpha(a: float, label_a: float) -> void:
	var c := _mat.albedo_color
	c.a = a
	_mat.albedo_color = c
	if _label != null:
		_label.modulate = Color(1, 1, 1, label_a)
