class_name MeshLib
## Tiny helpers for building everything out of primitive meshes in code.
## All builders return the created node, already added to `parent` if given.


static func box(size: Vector3, color: Color, pos := Vector3.ZERO, parent: Node = null,
		metallic := 0.0, roughness := 0.9) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _inst(mesh, Palette.mat(color, metallic, roughness), pos, parent)


static func cyl(radius: float, height: float, color: Color, pos := Vector3.ZERO,
		parent: Node = null, metallic := 0.0, roughness := 0.9) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return _inst(mesh, Palette.mat(color, metallic, roughness), pos, parent)


static func sphere(radius: float, color: Color, pos := Vector3.ZERO,
		parent: Node = null) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _inst(mesh, Palette.mat(color), pos, parent)


static func glow_box(size: Vector3, color: Color, pos := Vector3.ZERO,
		parent: Node = null, energy := 1.6) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _inst(mesh, Palette.glow_mat(color, energy), pos, parent)


static func _inst(mesh: Mesh, material: Material, pos: Vector3, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	if parent:
		parent.add_child(mi)
	return mi


## Box-shaped static collider (for buildings, props).
static func static_box(size: Vector3, pos: Vector3, parent: Node) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	body.position = pos
	body.collision_layer = 1
	parent.add_child(body)
	return body


## Convenience: collision shape node for any body.
static func col_box(size: Vector3, pos := Vector3.ZERO) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	shape.position = pos
	return shape


static func col_sphere(radius: float, pos := Vector3.ZERO) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	shape.shape = s
	shape.position = pos
	return shape


## Simple text label in 3D space (billboards, signs).
static func text3d(text: String, size_pt: int, color: Color, pos: Vector3,
		parent: Node, outline := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size_pt
	l.modulate = color
	l.position = pos
	if outline:
		l.outline_size = int(size_pt / 8.0)
		l.outline_modulate = Color(0, 0, 0, 0.8)
	parent.add_child(l)
	return l
