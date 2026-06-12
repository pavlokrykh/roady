extends Node3D
## A retro gas pump. The structure builder sets `stock` (liters; 0 = dry)
## and `body_color`, then adds the pump to its scene — visuals, collision
## and the "fuel_pump" InteractZone are built in _ready().
##
## Player flow (already implemented player-side): look at the zone while
## holding a jerry can, hold LMB → `draw_fuel()` is called per-frame.

var stock := 40.0
var body_color := Color(0.72, 0.2, 0.16)

var _built := false
var _dry_toasted := false


func _ready() -> void:
	if _built:
		return
	_built = true
	name = "GasPump"
	_build()


func draw_fuel(liters: float) -> float:
	var got := clampf(liters, 0.0, stock)
	stock -= got
	if got > 0.0 and stock <= 0.05 and not _dry_toasted:
		_dry_toasted = true
		_toast("The pump sputters, coughs, and runs dry.")
	return got


func _toast(text: String) -> void:
	if not is_inside_tree():
		return
	var bus := get_tree().root.get_node_or_null("Bus")
	if bus:
		bus.toast.emit(text)


func _build() -> void:
	var dark := Palette.METAL_DARK
	var cream := Color(0.88, 0.85, 0.78)

	# Base plinth + body + cap (nozzle side faces local -X, toward the road).
	MeshLib.box(Vector3(0.62, 0.08, 0.5), dark, Vector3(0, 0.04, 0), self, 0.4, 0.7)
	MeshLib.box(Vector3(0.5, 1.5, 0.42), body_color, Vector3(0, 0.83, 0), self, 0.25, 0.55)
	MeshLib.box(Vector3(0.54, 0.12, 0.46), cream, Vector3(0, 1.64, 0), self, 0.1, 0.7)
	# Globe on top — the classic touch.
	MeshLib.sphere(0.13, cream, Vector3(0, 1.82, 0), self)

	# Price/face window (lit so pumps read at night).
	MeshLib.glow_box(Vector3(0.04, 0.34, 0.28), Color(0.95, 0.92, 0.8),
			Vector3(-0.255, 1.32, 0), self, 0.55)
	MeshLib.box(Vector3(0.03, 0.1, 0.26), dark, Vector3(-0.262, 1.02, 0), self, 0.3, 0.6)

	# Nozzle holster + nozzle + drooping hose impression.
	MeshLib.box(Vector3(0.1, 0.26, 0.12), dark, Vector3(-0.28, 0.78, 0.13), self, 0.5, 0.5)
	MeshLib.box(Vector3(0.07, 0.2, 0.07), Color(0.35, 0.08, 0.07), Vector3(-0.3, 0.92, 0.13), self, 0.3, 0.6)
	var hose1 := MeshLib.box(Vector3(0.045, 0.55, 0.045), Palette.TIRE, Vector3(0.05, 1.35, 0.24), self)
	hose1.rotation_degrees = Vector3(18, 0, 32)
	var hose2 := MeshLib.box(Vector3(0.045, 0.5, 0.045), Palette.TIRE, Vector3(-0.18, 1.05, 0.21), self)
	hose2.rotation_degrees = Vector3(-10, 0, -24)

	# Tiny brand text on the face.
	var lbl := MeshLib.text3d("FUEL", 40, Color(0.95, 0.92, 0.85), Vector3(-0.27, 1.55, 0), self)
	lbl.rotation.y = -PI / 2.0

	# Solid body the car can crash into.
	MeshLib.static_box(Vector3(0.64, 1.78, 0.52), Vector3(0, 0.89, 0), self)

	# Interaction.
	var zone := InteractZone.create("fuel_pump", Vector3(1.0, 1.9, 0.95),
			Vector3(0, 0.95, 0), "Fuel pump", self, self)
	zone.label_provider = func() -> String:
		if stock <= 0.05:
			return "Fuel pump — dry as bone"
		return "Fuel pump — %.0f L in the tank" % stock
