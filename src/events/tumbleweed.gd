extends RigidBody3D
## A tumbleweed: light rigid ball of scraggly sticks that the wind rolls
## across the road. Bounces off cars, hops along the ground, despawns after
## 30 s or once it is far from the player. Layer 6 (debris).

const LIFE_MAX := 30.0
const MAX_RANGE := 150.0
const MAX_HSPEED := 13.0

var wind := Vector3(4.0, 0.0, 0.0)      # set by the director before add_child
var radius := 0.5

var _life := 0.0
var _hop := 0.6
var _vr := RandomNumberGenerator.new()


## Call before add_child. Pulls visual variety from the director's RNG.
func setup(rng: RandomNumberGenerator) -> void:
	radius = rng.randf_range(0.34, 0.62)
	_vr.seed = rng.randi()


func _ready() -> void:
	name = "Tumbleweed"
	mass = 1.1
	gravity_scale = 0.85
	can_sleep = false
	collision_layer = 1 << 5                    # debris (layer 6)
	collision_mask = 1 | (1 << 1)               # world + cars
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.55
	pm.friction = 0.6
	physics_material_override = pm
	add_child(MeshLib.col_sphere(radius))
	_build_visual()
	_hop = _vr.randf_range(0.3, 1.0)
	# Start rolling along the wind right away.
	var axis := wind.normalized().cross(Vector3.UP)
	if axis.length() > 0.01:
		angular_velocity = -axis.normalized() * (wind.length() / maxf(radius, 0.1))


func _build_visual() -> void:
	for i in range(9):
		var col := Palette.BRUSH if i % 2 == 0 else Palette.WOOD_DARK
		var stick := MeshLib.box(Vector3(radius * 2.15, 0.04, 0.04), col, Vector3.ZERO, self, 0.0, 1.0)
		stick.rotation = Vector3(
				_vr.randf_range(0.0, TAU),
				_vr.randf_range(0.0, TAU),
				_vr.randf_range(0.0, TAU))


func _physics_process(delta: float) -> void:
	_life += delta
	var p := Game.player
	var too_far := true
	if p != null and is_instance_valid(p):
		too_far = global_position.distance_to(p.global_position) > MAX_RANGE
	if _life > LIFE_MAX or (too_far and _life > 3.0) or global_position.y < -50.0:
		queue_free()
		return

	apply_central_force(wind * mass * 1.6)

	# Occasional hop when (roughly) grounded — reads as a bouncing tumble.
	_hop -= delta
	if _hop <= 0.0 and absf(linear_velocity.y) < 0.8:
		_hop = _vr.randf_range(0.7, 1.5)
		apply_central_impulse(Vector3(0, _vr.randf_range(1.3, 2.4), 0) * mass)

	# Keep wind from accelerating it into a cannonball.
	var hv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if hv.length() > MAX_HSPEED:
		hv = hv.normalized() * MAX_HSPEED
		linear_velocity.x = hv.x
		linear_velocity.z = hv.z
