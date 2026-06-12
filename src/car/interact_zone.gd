class_name InteractZone
extends StaticBody3D
## Invisible interactable region (layer "interact", collides with nothing).
## Used for car seats, fuel caps, gas pumps, beds — anything the player's
## interaction ray should see that isn't a part or an item.

var zone_kind := ""              # "seat", "fuel_cap", "fuel_pump", "bed", ...
var owner_node: Node3D = null    # e.g. the car this zone belongs to
var label_text := ""
var label_provider: Callable = Callable()
var on_tap: Callable = Callable()
var on_hold: Callable = Callable()
var hold_seconds := 0.0


static func create(kind: String, size: Vector3, pos: Vector3, label: String,
		parent: Node, owner: Node3D = null) -> InteractZone:
	var z := InteractZone.new()
	z.zone_kind = kind
	z.label_text = label
	z.owner_node = owner
	z.collision_layer = 1 << 4
	z.collision_mask = 0
	z.add_child(MeshLib.col_box(size))
	z.position = pos
	z.name = "Zone_" + kind
	parent.add_child(z)
	return z


func interact_label() -> String:
	if label_provider.is_valid():
		return str(label_provider.call())
	return label_text


func interact_hold_seconds() -> float:
	return hold_seconds


func tap_interact(player: Node) -> void:
	if on_tap.is_valid():
		on_tap.call(player)


func interact(player: Node) -> void:
	if on_hold.is_valid():
		on_hold.call(player)
