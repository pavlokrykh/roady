extends SceneTree
## Standalone STRUCTURES validation (no --import needed):
##   godot --headless --script res://tools/check_structures.gd
## Builds every kind several times, walks the trees, and asserts each
## structure carries collision, loot and interactions per the spec.

const REQUIRED := ["gas_station", "house", "garage", "motel", "diner",
	"billboard", "crate_drop", "attraction"]


func _initialize() -> void:
	# Defer to the first frame: nodes added during _initialize are not yet
	# inside the active tree (no _ready, no global transforms).
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var fails: Array[String] = []
	var s = load("res://src/world/structures.gd")
	if s == null:
		print("CHECK FAIL: cannot load structures.gd")
		quit(1)
		return

	# --- kinds() contract ------------------------------------------------
	var kinds: Array = s.kinds()
	var ids: Array[String] = []
	for k in kinds:
		if not (k is Dictionary) or not k.has("id") or not k.has("weight"):
			fails.append("kinds() entry malformed: %s" % str(k))
			continue
		ids.append(k["id"])
		if float(k["weight"]) <= 0.0:
			fails.append("kind %s has non-positive weight" % k["id"])
	for req in REQUIRED:
		if req not in ids:
			fails.append("missing required kind: " + req)
	print("kinds: %s" % str(ids))

	# --- build() every kind, multiple rolls to hit variants ---------------
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var slot := 0
	for id in ids:
		for i in range(8):
			var node = s.build(id, rng)
			if not (node is Node3D):
				fails.append("%s: build() did not return Node3D" % id)
				continue
			root.add_child(node)
			node.position = Vector3(slot * 80.0, 0, 0)
			slot += 1
			var st := _stats(node)
			print("%-12s #%d  mesh:%-3d solid:%-2d zones:%-2d items:%-2d parts:%-2d labels:%-2d pumps:%d beds:%d cars:%d" % [
				id, i, st.meshes, st.solids, st.zones, st.items, st.parts, st.labels, st.pumps, st.beds, st.cars])
			fails.append_array(_check_kind(id, st, node))

	# --- billboard text pool variety --------------------------------------
	var texts := {}
	for i in range(14):
		var bb = s.build("billboard", rng)
		root.add_child(bb)
		for lbl in _find_labels(bb):
			if lbl.text.length() > 8:
				texts[lbl.text] = true
		bb.queue_free()
	if texts.size() < 7:
		fails.append("billboard pool too samey: only %d unique texts in 14 builds" % texts.size())
	else:
		print("billboard texts in 14 builds: %d unique" % texts.size())

	# --- pump stock + draw_fuel behavior ----------------------------------
	var pump: Node = null
	for attempt in range(6):
		var gs = s.build("gas_station", rng)
		root.add_child(gs)
		for p in _find_pumps(gs):
			if p.stock > 5.0:
				pump = p
				break
		if pump:
			break
	if pump == null:
		fails.append("no wet pump found in 6 gas stations")
	else:
		var before: float = pump.stock
		var got: float = pump.draw_fuel(2.0)
		if absf(got - 2.0) > 0.001 or absf(pump.stock - (before - 2.0)) > 0.001:
			fails.append("draw_fuel(2.0) returned %f, stock %f -> %f" % [got, before, pump.stock])
		var drained: float = pump.draw_fuel(99999.0)
		if absf(drained - (before - 2.0)) > 0.001 or pump.stock > 0.001:
			fails.append("drain-to-dry broke: got %f, stock left %f" % [drained, pump.stock])
		if pump.draw_fuel(1.0) != 0.0:
			fails.append("dry pump still gives fuel")
		print("pump draw_fuel OK (started %.1f L)" % before)

	# --- verdict -----------------------------------------------------------
	if fails.is_empty():
		print("STRUCTURES CHECK OK")
		quit(0)
	else:
		for f in fails:
			print("CHECK FAIL: " + f)
		quit(1)


func _check_kind(id: String, st: Dictionary, node: Node3D) -> Array[String]:
	var fails: Array[String] = []
	if st.solids == 0:
		fails.append("%s: no StaticBody3D collision (layer 1)" % id)
	if st.meshes < 3:
		fails.append("%s: suspiciously few meshes (%d)" % [id, st.meshes])
	match id:
		"gas_station":
			if st.pumps < 2:
				fails.append("gas_station: expected 2 pumps, found %d" % st.pumps)
			if st.fuel_zones < 2:
				fails.append("gas_station: missing fuel_pump zones")
			if st.items < 1:
				fails.append("gas_station: no shop loot")
		"house":
			if st.beds < 1:
				fails.append("house: no bed zone")
			if st.items < 2:
				fails.append("house: not enough loot (%d)" % st.items)
		"motel":
			if st.beds < 3:
				fails.append("motel: expected 3 beds, found %d" % st.beds)
		"garage":
			if st.parts < 1 and st.cars < 1:
				fails.append("garage: no parts and no car")
		"diner":
			if st.items < 2:
				fails.append("diner: not enough loot (%d)" % st.items)
		"billboard":
			var ok := false
			for lbl in _find_labels(node):
				if lbl.text.strip_edges().length() >= 6:
					ok = true
			if not ok:
				fails.append("billboard: no readable Label3D text")
		"crate_drop":
			if st.items < 2:
				fails.append("crate_drop: expected 2+ items, found %d" % st.items)
		"attraction":
			if st.items + st.parts < 1:
				fails.append("attraction: no loot at all")
			if st.labels < 1:
				fails.append("attraction: no sign")
	# Footprint sanity: everything within a 30x30 m envelope.
	var span := _xz_extent(node)
	if span.x > 30.5 or span.y > 30.5:
		fails.append("%s: footprint %.1f x %.1f exceeds 30x30" % [id, span.x, span.y])
	return fails


## Local-space XZ extent of all visuals (footprint check).
func _xz_extent(node: Node3D) -> Vector2:
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	var stack: Array = [node]
	while not stack.is_empty():
		var n = stack.pop_back()
		if n is MeshInstance3D and n.mesh != null:
			var aabb: AABB = n.get_aabb()
			for i in range(8):
				var p: Vector3 = node.to_local(n.global_transform * aabb.get_endpoint(i))
				min_v = min_v.min(p)
				max_v = max_v.max(p)
		for c in n.get_children():
			stack.append(c)
	if min_v.x == INF:
		return Vector2.ZERO
	return Vector2(max_v.x - min_v.x, max_v.z - min_v.z)


func _stats(node: Node) -> Dictionary:
	var st := {"meshes": 0, "solids": 0, "zones": 0, "fuel_zones": 0, "beds": 0,
		"items": 0, "parts": 0, "labels": 0, "pumps": 0, "cars": 0}
	_walk(node, st)
	return st


func _walk(n: Node, st: Dictionary) -> void:
	if n is MeshInstance3D:
		st.meshes += 1
	if n is Label3D:
		st.labels += 1
	if n.has_method("draw_fuel"):
		st.pumps += 1
	if "zone_kind" in n:
		st.zones += 1
		if n.zone_kind == "fuel_pump":
			st.fuel_zones += 1
		elif n.zone_kind == "bed":
			st.beds += 1
	elif n is StaticBody3D and (n.collision_layer & 1) != 0:
		st.solids += 1
	if "item_id" in n:
		st.items += 1
	if "part_id" in n and n is RigidBody3D and not (n is VehicleBody3D):
		st.parts += 1
	if n is VehicleBody3D:
		st.cars += 1
		return  # don't count the car's own installed parts/zones
	for c in n.get_children():
		_walk(c, st)


func _find_labels(node: Node) -> Array:
	var out := []
	if node is Label3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_find_labels(c))
	return out


func _find_pumps(node: Node) -> Array:
	var out := []
	if node.has_method("draw_fuel"):
		out.append(node)
	for c in node.get_children():
		out.append_array(_find_pumps(c))
	return out
