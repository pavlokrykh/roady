extends SceneTree
## Empirical check of VehicleBody3D.engine_force sign convention:
## positive force — does the body move toward -Z or +Z?

func _initialize() -> void:
	var ground := StaticBody3D.new()
	var gshape := CollisionShape3D.new()
	gshape.shape = WorldBoundaryShape3D.new()
	ground.add_child(gshape)
	root.add_child(ground)

	var car := VehicleBody3D.new()
	car.mass = 1050.0
	var cshape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.55, 4.0)
	cshape.shape = box
	cshape.position = Vector3(0, 0.62, 0)
	car.add_child(cshape)
	for pos in [Vector3(-0.82, 0.42, -1.45), Vector3(0.82, 0.42, -1.45),
			Vector3(-0.82, 0.42, 1.45), Vector3(0.82, 0.42, 1.45)]:
		var w := VehicleWheel3D.new()
		w.position = pos
		w.use_as_traction = true
		w.wheel_radius = 0.34
		w.wheel_rest_length = 0.22
		w.suspension_travel = 0.28
		w.suspension_stiffness = 42.0
		w.suspension_max_force = 9000.0
		car.add_child(w)
	root.add_child(car)
	car.global_position = Vector3(0, 0.6, 0)
	car.engine_force = -1500.0
	_car = car

var _car: VehicleBody3D
var _frames := 0

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames % 60 == 0:
		var w: VehicleWheel3D = _car.get_child(1)
		print("PROBE t=%ds: z=%.2f y=%.2f vel=%s contact=%s wheel_rpm=%.0f force=%.0f" %
				[_frames / 60, _car.global_position.z, _car.global_position.y,
				str(_car.linear_velocity.snappedf(0.01)), str(w.is_in_contact()),
				w.get_rpm(), _car.engine_force])
	if _frames == 180:
		_car.engine_force = 3000.0
		print("PROBE: rolling north, now engine_force=+3000 (expect slow, stop, reverse)")
	if _frames == 600:
		var moved_back: bool = _car.linear_velocity.z > 0.5
		print("PROBE: final z=%.2f vel_z=%.2f -> positive force while rolling %s" %
				[_car.global_position.z, _car.linear_velocity.z,
				"reverses OK" if moved_back else "DOES NOT reverse"])
		quit(0)
	return false
