extends Node3D
## Soft green pillar of light marking a UFO part-drop on the shoulder.
## Pulses gently, fades out once the player walks up to it (or wanders
## hundreds of meters past), then frees itself.

const FADE_TIME := 1.2
const TRIGGER_DIST := 6.0
const ABANDON_DIST := 450.0
const LIFE_MAX := 300.0

var _mat := StandardMaterial3D.new()
var _light: OmniLight3D = null
var _t := 0.0
var _fading := false
var _fade := 0.0


func _ready() -> void:
	name = "GiftMarker"
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_color = Color(0.4, 1.0, 0.55, 0.3)
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.45
	mesh.bottom_radius = 0.75
	mesh.height = 7.0
	mesh.radial_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.position = Vector3(0, 3.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	_light = OmniLight3D.new()
	_light.light_color = Color(0.45, 1.0, 0.6)
	_light.light_energy = 1.6
	_light.omni_range = 9.0
	_light.shadow_enabled = false
	_light.position = Vector3(0, 1.4, 0)
	add_child(_light)


func _physics_process(delta: float) -> void:
	_t += delta
	if _fading:
		_fade += delta
		var k := 1.0 - _fade / FADE_TIME
		if k <= 0.0:
			queue_free()
			return
		_set_alpha(0.3 * k)
		_light.light_energy = 1.6 * k
		return

	# Gentle pulse while waiting.
	_set_alpha(0.26 + sin(_t * 2.2) * 0.1)
	_light.light_energy = 1.5 + sin(_t * 2.2) * 0.5

	var p := Game.player
	if p == null or not is_instance_valid(p):
		if _t > 120.0:
			queue_free()
		return
	if global_position.distance_to(p.global_position) < TRIGGER_DIST \
			or p.global_position.z < global_position.z - ABANDON_DIST \
			or _t > LIFE_MAX:
		_fading = true


func _set_alpha(a: float) -> void:
	var c := _mat.albedo_color
	c.a = clampf(a, 0.0, 1.0)
	_mat.albedo_color = c
