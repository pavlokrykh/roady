class_name ItemsDB
## Definitions + procedural visuals for non-part items.
## "small" items fit in pockets; big ones are carried in hands.

const DEFS := {
	"jerry_can": {
		"name": "Jerry can", "small": false, "mass": 4.0,
		"fluid": "fuel", "fluid_cap": 10.0,
	},
	"water_bottle": {
		"name": "Water bottle", "small": true, "mass": 1.0,
		"charges": 4, "food": 0.0, "water": 26.0,
	},
	"soda_can": {
		"name": "Lukewarm soda", "small": true, "mass": 0.4,
		"charges": 1, "food": 5.0, "water": 20.0,
	},
	"canned_food": {
		"name": "Canned mystery meat", "small": true, "mass": 0.6,
		"charges": 2, "food": 30.0, "water": 2.0,
	},
	"jerky": {
		"name": "Gas station jerky", "small": true, "mass": 0.2,
		"charges": 1, "food": 18.0, "water": -3.0,
	},
	"oil_can": {
		"name": "Motor oil (2L)", "small": true, "mass": 2.0,
		"fluid": "oil", "fluid_cap": 2.0,
	},
	"coolant_jug": {
		"name": "Coolant jug (4L)", "small": false, "mass": 4.0,
		"fluid": "coolant", "fluid_cap": 4.0,
	},
	"bandage": {
		"name": "Bandage", "small": true, "mass": 0.2,
		"charges": 1, "heal": 35.0,
	},
	"gnome": {
		"name": "Garden gnome", "small": false, "mass": 3.0,
		"charges": 0,
	},
}


static func get_def(item_id: String) -> Dictionary:
	return DEFS.get(item_id, {})


static func build_visual(item_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	match item_id:
		"jerry_can":
			MeshLib.box(Vector3(0.32, 0.42, 0.16), Color(0.6, 0.12, 0.1), Vector3.ZERO, root, 0.4, 0.55)
			MeshLib.box(Vector3(0.16, 0.05, 0.05), Color(0.4, 0.08, 0.07), Vector3(0, 0.26, 0), root, 0.4, 0.55)
			MeshLib.cyl(0.035, 0.07, Palette.METAL_GREY, Vector3(0.1, 0.24, 0), root, 0.6, 0.4)
		"water_bottle":
			MeshLib.cyl(0.05, 0.26, Color(0.4, 0.6, 0.85, 0.7), Vector3.ZERO, root, 0.0, 0.2)
			MeshLib.cyl(0.022, 0.03, Color(0.9, 0.9, 0.9), Vector3(0, 0.145, 0), root)
		"soda_can":
			MeshLib.cyl(0.034, 0.12, Color(0.75, 0.15, 0.2), Vector3.ZERO, root, 0.6, 0.3)
		"canned_food":
			MeshLib.cyl(0.05, 0.11, Color(0.7, 0.7, 0.68), Vector3.ZERO, root, 0.7, 0.35)
			MeshLib.box(Vector3(0.085, 0.06, 0.001), Color(0.85, 0.75, 0.5), Vector3(0, 0, 0.051), root)
		"jerky":
			MeshLib.box(Vector3(0.16, 0.03, 0.22), Color(0.45, 0.28, 0.18), Vector3.ZERO, root)
		"oil_can":
			MeshLib.box(Vector3(0.16, 0.24, 0.1), Color(0.85, 0.7, 0.15), Vector3.ZERO, root, 0.3, 0.5)
			MeshLib.cyl(0.025, 0.05, Color(0.2, 0.2, 0.2), Vector3(0.05, 0.14, 0), root)
		"coolant_jug":
			MeshLib.box(Vector3(0.2, 0.3, 0.14), Color(0.2, 0.6, 0.3), Vector3.ZERO, root, 0.1, 0.5)
			MeshLib.cyl(0.03, 0.05, Color(0.9, 0.9, 0.9), Vector3(0, 0.17, 0), root)
		"bandage":
			MeshLib.box(Vector3(0.14, 0.05, 0.1), Color(0.92, 0.92, 0.88), Vector3.ZERO, root)
			MeshLib.box(Vector3(0.14, 0.051, 0.03), Color(0.8, 0.2, 0.2), Vector3.ZERO, root)
		"gnome":
			MeshLib.cyl(0.09, 0.2, Color(0.3, 0.5, 0.8), Vector3(0, 0.0, 0), root)
			MeshLib.sphere(0.06, Color(0.9, 0.75, 0.65), Vector3(0, 0.14, 0), root)
			var hat := MeshLib.cyl(0.001, 0.14, Color(0.8, 0.15, 0.1), Vector3(0, 0.26, 0), root)
			(hat.mesh as CylinderMesh).bottom_radius = 0.055
		_:
			MeshLib.box(Vector3(0.2, 0.2, 0.2), Color(0.8, 0.3, 0.8), Vector3.ZERO, root)
	return root


static func collision_size(item_id: String) -> Vector3:
	match item_id:
		"jerry_can": return Vector3(0.32, 0.52, 0.18)
		"water_bottle": return Vector3(0.11, 0.3, 0.11)
		"soda_can": return Vector3(0.08, 0.13, 0.08)
		"canned_food": return Vector3(0.11, 0.12, 0.11)
		"jerky": return Vector3(0.16, 0.04, 0.22)
		"oil_can": return Vector3(0.16, 0.27, 0.11)
		"coolant_jug": return Vector3(0.2, 0.34, 0.15)
		"bandage": return Vector3(0.14, 0.06, 0.1)
		"gnome": return Vector3(0.18, 0.34, 0.18)
	return Vector3(0.2, 0.2, 0.2)
