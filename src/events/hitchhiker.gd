extends Node3D
## The Hitchhiker: a mannequin on the shoulder, thumb out, proportions just
## slightly wrong. If the player stops within 25 m it waits — and vanishes
## the moment it has been out of the camera frustum for 2 s. Never hostile.

const ENGAGE_DIST := 25.0
const ENGAGE_SPEED := 0.9
const UNSEEN_VANISH := 2.0
const PASS_DESPAWN := 220.0
const LIFE_MAX := 900.0

var _engaged := false
var _unseen := 0.0
var _t := 0.0
var _head: Node3D = null


func _ready() -> void:
	name = "Hitchhiker"
	var pale := Color(0.87, 0.85, 0.8)
	var seam := Color(0.78, 0.75, 0.7)

	# Legs — a touch too thin.
	MeshLib.box(Vector3(0.12, 0.82, 0.12), pale, Vector3(-0.1, 0.41, 0), self, 0.0, 1.0)
	MeshLib.box(Vector3(0.12, 0.82, 0.12), pale, Vector3(0.1, 0.41, 0), self, 0.0, 1.0)
	# Torso — a touch too long.
	MeshLib.box(Vector3(0.36, 0.68, 0.2), pale, Vector3(0, 1.16, 0), self, 0.0, 1.0)
	# Left arm hangs lower than it should.
	MeshLib.box(Vector3(0.09, 0.78, 0.09), seam, Vector3(-0.27, 1.05, 0), self, 0.0, 1.0)
	# Right arm out, thumb up. The classic. Held very still.
	var arm := Node3D.new()
	arm.position = Vector3(0.25, 1.42, 0)
	arm.rotation_degrees = Vector3(0, 0, -64)
	add_child(arm)
	MeshLib.box(Vector3(0.09, 0.72, 0.09), seam, Vector3(0, -0.3, 0), arm, 0.0, 1.0)
	MeshLib.box(Vector3(0.07, 0.2, 0.07), pale, Vector3(0.09, -0.6, 0), arm, 0.0, 1.0)
	# Head — slightly too large, slightly tilted, entirely featureless.
	_head = Node3D.new()
	_head.position = Vector3(0, 1.71, 0)
	add_child(_head)
	var skull := MeshLib.sphere(0.19, pale, Vector3.ZERO, _head)
	skull.scale = Vector3(0.95, 1.18, 0.95)
	_head.rotation.z = 0.08


func _physics_process(delta: float) -> void:
	_t += delta
	var p := Game.player
	if p == null or not is_instance_valid(p):
		if _t > 60.0:
			queue_free()
		return

	var d := global_position.distance_to(p.global_position)

	# The head turns to follow you. Slowly. It's fine.
	if d < 45.0 and _head != null:
		var to_p := global_position.direction_to(p.global_position)
		var local := global_basis.inverse() * to_p
		var target_yaw := clampf(atan2(-local.x, -local.z), -1.2, 1.2)
		_head.rotation.y = lerp_angle(_head.rotation.y, target_yaw, minf(delta * 0.8, 1.0))

	if not _engaged:
		# Driven past without stopping, or simply forgotten: leave quietly.
		if p.global_position.z < global_position.z - PASS_DESPAWN \
				or d > 800.0 or _t > LIFE_MAX:
			queue_free()
			return
		if d < ENGAGE_DIST and _player_speed(p) < ENGAGE_SPEED:
			_engaged = true
		return

	# Engaged: stays exactly as long as someone is watching.
	if _observed(p):
		_unseen = 0.0
	else:
		_unseen += delta
		if _unseen >= UNSEEN_VANISH:
			Bus.toast.emit("they had somewhere to be.")
			queue_free()


func _player_speed(p: Node3D) -> float:
	var car := Game.current_car
	if car != null and is_instance_valid(car) and car is RigidBody3D:
		return (car as RigidBody3D).linear_velocity.length()
	if p is CharacterBody3D:
		return (p as CharacterBody3D).velocity.length()
	return 0.0


func _observed(p: Node3D) -> bool:
	var cam: Camera3D = null
	if "camera" in p:
		cam = p.camera
	if cam == null or not is_instance_valid(cam):
		return false
	for off in [Vector3(0, 1.7, 0), Vector3(0, 0.6, 0)]:
		if cam.is_position_in_frustum(global_position + off):
			return true
	return false
