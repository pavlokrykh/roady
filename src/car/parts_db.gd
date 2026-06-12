class_name PartsDB
## Static definitions for every car part: stats, fluids, and procedural visuals.
##
## Fluid meaning per part:
##   engine     -> "oil" (liters)
##   radiator   -> "coolant" (liters)
##   battery    -> "charge" (percent 0..100)
##   fuel_tank  -> "fuel" (liters)

const DEFS := {
	"engine": {
		"name": "Engine block", "mass": 90.0, "carry_mult": 0.45,
		"fluid": "oil", "fluid_cap": 4.0,
		"rarity": 4.0, "zone": "front",
	},
	"carburetor": {
		"name": "Carburetor", "mass": 6.0, "carry_mult": 0.95,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.6, "zone": "front",
	},
	"air_filter": {
		"name": "Air filter", "mass": 1.5, "carry_mult": 1.0,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.0, "zone": "front",
	},
	"battery": {
		"name": "Battery", "mass": 14.0, "carry_mult": 0.85,
		"fluid": "charge", "fluid_cap": 100.0,
		"rarity": 1.4, "zone": "front",
	},
	"spark_plugs": {
		"name": "Spark plugs", "mass": 0.8, "carry_mult": 1.0,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.0, "zone": "front",
	},
	"fuel_pump": {
		"name": "Fuel pump", "mass": 3.0, "carry_mult": 1.0,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.5, "zone": "front",
	},
	"radiator": {
		"name": "Radiator", "mass": 9.0, "carry_mult": 0.9,
		"fluid": "coolant", "fluid_cap": 5.0,
		"rarity": 1.6, "zone": "front",
	},
	"alternator": {
		"name": "Alternator", "mass": 6.0, "carry_mult": 0.95,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.5, "zone": "front",
	},
	"fuel_tank": {
		"name": "Fuel tank", "mass": 12.0, "carry_mult": 0.8,
		"fluid": "fuel", "fluid_cap": 40.0,
		"rarity": 2.0, "zone": "rear",
	},
	"muffler": {
		"name": "Muffler", "mass": 7.0, "carry_mult": 0.9,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.2, "zone": "rear",
	},
	"wheel": {
		"name": "Wheel", "mass": 16.0, "carry_mult": 0.8,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.2, "zone": "side",
	},
	"headlight": {
		"name": "Headlight", "mass": 1.2, "carry_mult": 1.0,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.0, "zone": "front",
	},
	"door": {
		"name": "Door", "mass": 22.0, "carry_mult": 0.7,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.3, "zone": "side",
	},
	"hood": {
		"name": "Hood", "mass": 16.0, "carry_mult": 0.75,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.2, "zone": "front",
	},
	"bumper": {
		"name": "Bumper", "mass": 10.0, "carry_mult": 0.85,
		"fluid": "", "fluid_cap": 0.0,
		"rarity": 1.0, "zone": "any",
	},
}


static func get_def(part_id: String) -> Dictionary:
	return DEFS.get(part_id, {})


static func fluid_label(fluid: String) -> String:
	match fluid:
		"oil": return "Oil"
		"coolant": return "Coolant"
		"charge": return "Charge"
		"fuel": return "Fuel"
	return ""


## Build the procedural visual for a part. `paint` is used by body panels.
static func build_visual(part_id: String, paint: Color = Palette.METAL_GREY) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	match part_id:
		"engine":
			MeshLib.box(Vector3(0.6, 0.45, 0.55), Palette.METAL_DARK, Vector3(0, 0, 0), root, 0.6, 0.55)
			MeshLib.box(Vector3(0.42, 0.12, 0.5), Color(0.5, 0.1, 0.1), Vector3(0, 0.28, 0), root, 0.3, 0.6)
			for i in range(4):
				MeshLib.cyl(0.045, 0.1, Palette.METAL_GREY, Vector3(-0.18 + i * 0.12, 0.38, 0), root, 0.7, 0.4)
			MeshLib.cyl(0.12, 0.25, Palette.METAL_GREY, Vector3(0, -0.3, 0.05), root, 0.6, 0.5)
		"carburetor":
			MeshLib.box(Vector3(0.18, 0.14, 0.18), Palette.METAL_GREY, Vector3.ZERO, root, 0.8, 0.35)
			MeshLib.cyl(0.06, 0.1, Palette.METAL_DARK, Vector3(0, 0.12, 0), root, 0.7, 0.4)
		"air_filter":
			MeshLib.cyl(0.17, 0.11, Color(0.75, 0.72, 0.65), Vector3.ZERO, root, 0.2, 0.8)
			MeshLib.cyl(0.18, 0.025, Palette.METAL_DARK, Vector3(0, 0.065, 0), root, 0.7, 0.4)
		"battery":
			MeshLib.box(Vector3(0.3, 0.2, 0.2), Color(0.1, 0.1, 0.12), Vector3.ZERO, root, 0.1, 0.7)
			MeshLib.cyl(0.025, 0.05, Color(0.8, 0.2, 0.2), Vector3(-0.09, 0.12, 0), root)
			MeshLib.cyl(0.025, 0.05, Color(0.2, 0.2, 0.8), Vector3(0.09, 0.12, 0), root)
		"spark_plugs":
			for i in range(4):
				MeshLib.cyl(0.018, 0.09, Color(0.9, 0.9, 0.88), Vector3(-0.08 + i * 0.053, 0, 0), root, 0.3, 0.5)
		"fuel_pump":
			MeshLib.cyl(0.06, 0.14, Palette.METAL_GREY, Vector3.ZERO, root, 0.7, 0.4)
			MeshLib.box(Vector3(0.1, 0.07, 0.07), Palette.METAL_DARK, Vector3(0, 0.1, 0), root, 0.6, 0.5)
		"radiator":
			MeshLib.box(Vector3(0.62, 0.45, 0.07), Color(0.25, 0.27, 0.3), Vector3.ZERO, root, 0.6, 0.6)
			MeshLib.box(Vector3(0.62, 0.05, 0.09), Palette.METAL_DARK, Vector3(0, 0.25, 0), root, 0.6, 0.5)
		"alternator":
			var c := MeshLib.cyl(0.11, 0.16, Palette.METAL_GREY, Vector3.ZERO, root, 0.75, 0.4)
			c.rotation_degrees.z = 90.0
			MeshLib.cyl(0.05, 0.04, Palette.METAL_DARK, Vector3(0.1, 0, 0), root, 0.6, 0.5).rotation_degrees.z = 90.0
		"fuel_tank":
			MeshLib.box(Vector3(0.8, 0.24, 0.6), Color(0.45, 0.42, 0.35), Vector3.ZERO, root, 0.5, 0.6)
			MeshLib.cyl(0.04, 0.06, Palette.METAL_DARK, Vector3(0.3, 0.14, 0.2), root, 0.6, 0.5)
		"muffler":
			var m := MeshLib.cyl(0.11, 0.5, Palette.METAL_GREY, Vector3.ZERO, root, 0.5, 0.6)
			m.rotation_degrees.x = 90.0
			var pipe := MeshLib.cyl(0.035, 0.4, Palette.METAL_DARK, Vector3(0, 0, 0.42), root, 0.5, 0.6)
			pipe.rotation_degrees.x = 90.0
		"wheel":
			var tire := MeshLib.cyl(0.34, 0.23, Palette.TIRE, Vector3.ZERO, root, 0.0, 0.95)
			tire.rotation_degrees.z = 90.0
			var hub := MeshLib.cyl(0.16, 0.24, Palette.METAL_GREY, Vector3.ZERO, root, 0.7, 0.4)
			hub.rotation_degrees.z = 90.0
		"headlight":
			MeshLib.box(Vector3(0.2, 0.14, 0.1), Palette.METAL_GREY, Vector3.ZERO, root, 0.6, 0.5)
			MeshLib.glow_box(Vector3(0.16, 0.1, 0.02), Color(0.95, 0.95, 0.8), Vector3(0, 0, -0.055), root, 0.4)
		"door":
			MeshLib.box(Vector3(0.06, 0.55, 1.05), paint, Vector3(0, -0.18, 0), root, 0.25, 0.6)
			MeshLib.box(Vector3(0.05, 0.4, 0.95), Palette.GLASS, Vector3(0, 0.3, 0), root, 0.1, 0.2)
			MeshLib.box(Vector3(0.07, 0.04, 0.18), Palette.METAL_GREY, Vector3(0, -0.02, -0.3), root, 0.7, 0.4)
		"hood":
			MeshLib.box(Vector3(1.14, 0.05, 1.05), paint, Vector3.ZERO, root, 0.25, 0.6)
		"bumper":
			MeshLib.box(Vector3(1.75, 0.16, 0.14), Palette.METAL_GREY, Vector3.ZERO, root, 0.8, 0.35)
	return root


## Approximate collision extents for the free-floating rigid body.
static func collision_size(part_id: String) -> Vector3:
	match part_id:
		"engine": return Vector3(0.65, 0.6, 0.6)
		"carburetor": return Vector3(0.2, 0.25, 0.2)
		"air_filter": return Vector3(0.36, 0.13, 0.36)
		"battery": return Vector3(0.3, 0.26, 0.2)
		"spark_plugs": return Vector3(0.26, 0.1, 0.08)
		"fuel_pump": return Vector3(0.14, 0.22, 0.14)
		"radiator": return Vector3(0.62, 0.5, 0.1)
		"alternator": return Vector3(0.24, 0.22, 0.22)
		"fuel_tank": return Vector3(0.8, 0.26, 0.6)
		"muffler": return Vector3(0.22, 0.22, 0.7)
		"wheel": return Vector3(0.24, 0.68, 0.68)
		"headlight": return Vector3(0.2, 0.15, 0.12)
		"door": return Vector3(0.08, 1.0, 1.05)
		"hood": return Vector3(1.14, 0.07, 1.05)
		"bumper": return Vector3(1.75, 0.16, 0.15)
	return Vector3(0.3, 0.3, 0.3)
