extends Node
## EVENTS module — the desert's ambient weirdness, deadpan division.
## Tumbleweeds that bounce off cars, the night UFO flyby (with occasional
## part donation), the Hitchhiker mannequin, milestone one-liners, and the
## rare daytime mirage. Runs on its own RNG (Game.world_seed + 7) so it
## never disturbs anyone else's random streams. Everything it spawns either
## frees itself or is a child of this node, so nothing leaks.

const TumbleweedScript := preload("res://src/events/tumbleweed.gd")
const UfoScript := preload("res://src/events/ufo.gd")
const HitchhikerScript := preload("res://src/events/hitchhiker.gd")
const MirageScript := preload("res://src/events/mirage.gd")
const GiftMarkerScript := preload("res://src/events/gift_marker.gd")

const UFO_TOASTS := [
	"you are being evaluated.",
	"do not wave. it makes it worse.",
	"routine inspection. remain calm.",
	"your mileage has been noted.",
	"overhead traffic. ignore it.",
]

const GIFT_TOASTS := [
	"a donation has been made on your behalf.",
	"something fell on the shoulder. it is probably fine.",
]

const MILESTONE_SPECIAL := {
	1: "1 km. the odometer rolls. it will do this again.",
	2: "2 km. early days.",
	5: "5 km. nothing is wrong.",
	10: "10 km. double digits. the desert is unimpressed.",
	13: "13 km. unlucky for some. not you. probably.",
	21: "21 km. a half marathon, seated.",
	42: "42 km. the answer was a few exits back.",
	50: "50 km. half of a hundred. math still holds.",
	66: "66 km. get your kicks.",
	100: "100 km. the road acknowledges you. once.",
}

const MILESTONE_LINES := [
	"{km} km. the horizon files no complaints.",
	"{km} km. still no mountains. there never were.",
	"{km} km. you are making excellent time toward nothing.",
	"{km} km. the road continues. so do you, apparently.",
	"{km} km. the cacti have stopped waving back.",
	"{km} km. north remains north. reassuring.",
	"{km} km. nobody is counting. except this.",
	"{km} km. the asphalt remembers everything.",
	"{km} km. weather report: yes.",
	"{km} km. you could stop. you won't.",
	"{km} km. the sun did not blink.",
	"{km} km. statistically, you still exist.",
	"{km} km. the desert remains neutral.",
	"{km} km. that is a number.",
	"{km} km. everything behind you is officially behind you.",
	"{km} km. the dashes in the road send their regards.",
	"{km} km. somewhere, a gnome approves.",
	"{km} km. no new bones today.",
]

## What the saucer is willing to part with. Condition always 70–95.
const GIFT_POOL := [
	{"id": "battery", "w": 1.6},
	{"id": "carburetor", "w": 1.4},
	{"id": "fuel_pump", "w": 1.3},
	{"id": "alternator", "w": 1.3},
	{"id": "spark_plugs", "w": 1.2},
	{"id": "radiator", "w": 1.2},
	{"id": "wheel", "w": 1.0},
	{"id": "headlight", "w": 0.9},
	{"id": "air_filter", "w": 0.9},
	{"id": "engine", "w": 0.3},
]

const MAX_WEEDS := 3
const UFO_NIGHT_CHANCE := 0.4
const UFO_DROP_CHANCE := 0.2
const HITCH_CHANCE := 0.3
const MIRAGE_CHANCE := 0.35

var rng := RandomNumberGenerator.new()

var _weed_timer := 14.0
var _weeds: Array = []

var _was_night := false
var _ufo_wait := -1.0
var _ufo: Node3D = null

var _next_hitch_m := 4000.0
var _hitch: Node3D = null

var _next_mirage_m := 3000.0
var _mirage: Node3D = null

var _milestone_bag: Array = []
var _world_node: Node = null
var _world_checked := false
var _has_world_file := false


func _ready() -> void:
	name = "EventsDirector"
	rng.seed = int(Game.world_seed) + 7
	_has_world_file = ResourceLoader.exists("res://src/world/world_streamer.gd")
	_weed_timer = rng.randf_range(10.0, 26.0)
	_next_hitch_m = rng.randf_range(3500.0, 6000.0)
	_next_mirage_m = rng.randf_range(2500.0, 5500.0)
	_was_night = Game.is_night()
	Bus.distance_milestone.connect(_on_milestone)
	if "--events-test" in OS.get_cmdline_user_args():
		_run_event_test()


func _physics_process(delta: float) -> void:
	if Game.state != Game.State.PLAYING:
		return
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return
	_tick_tumbleweeds(delta, p)
	_tick_ufo(delta, p)
	_tick_hitchhiker(p)
	_tick_mirage(p)


# ------------------------------------------------------------- tumbleweeds

func _tick_tumbleweeds(delta: float, p: Node3D) -> void:
	_weed_timer -= delta
	if _weed_timer > 0.0:
		return
	_weed_timer = rng.randf_range(20.0, 60.0)
	_spawn_tumbleweed(p)


func _spawn_tumbleweed(p: Node3D) -> void:
	_weeds = _weeds.filter(func(w): return is_instance_valid(w))
	if _weeds.size() >= MAX_WEEDS:
		return
	var z: float = p.global_position.z - rng.randf_range(18.0, 60.0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var x: float = _road_x(z) + side * rng.randf_range(13.0, 21.0)
	var weed = TumbleweedScript.new()
	weed.setup(rng)
	weed.wind = Vector3(-side, 0.0, rng.randf_range(-0.4, 0.1)).normalized() \
			* rng.randf_range(5.0, 9.5)
	add_child(weed)
	weed.global_position = Vector3(x, _ground_y(x, z) + 0.9, z)
	_weeds.append(weed)


# -------------------------------------------------------------------- ufo

func _tick_ufo(delta: float, p: Node3D) -> void:
	var night := Game.is_night()
	if night and not _was_night:
		# A new night: maybe schedule one visit (night lasts ~400 s).
		_ufo_wait = rng.randf_range(25.0, 260.0) if rng.randf() < UFO_NIGHT_CHANCE else -1.0
	elif _was_night and not night:
		_ufo_wait = -1.0
	_was_night = night
	if not night or _ufo_wait < 0.0:
		return
	_ufo_wait -= delta
	if _ufo_wait > 0.0:
		return
	_ufo_wait = -1.0
	if _ufo == null or not is_instance_valid(_ufo):
		_spawn_ufo(p)


func _spawn_ufo(p: Node3D) -> void:
	var ufo = UfoScript.new()
	ufo.setup(rng, _road_x, rng.randf() < UFO_DROP_CHANCE, p.global_position.z)
	ufo.drop_point_reached.connect(_on_ufo_drop)
	add_child(ufo)
	_ufo = ufo
	Bus.ufo_sighted.emit()
	Bus.toast.emit(UFO_TOASTS[rng.randi() % UFO_TOASTS.size()])


func _on_ufo_drop(pos: Vector3) -> void:
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return
	# Drop near the saucer, but never behind the player.
	var gz := minf(pos.z, p.global_position.z - 45.0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var gx := _road_x(gz) + side * rng.randf_range(5.5, 8.5)
	var gy := _ground_y(gx, gz)

	var gift := _pick_gift()
	var part := CarPart.create(gift["id"], rng.randf_range(70.0, 95.0), gift["fluid"])
	var holder: Node = get_tree().current_scene
	if holder == null:
		holder = self
	holder.add_child(part)
	part.global_position = Vector3(gx, gy + 1.1, gz)

	var marker = GiftMarkerScript.new()
	add_child(marker)
	marker.global_position = Vector3(gx, gy, gz)
	Bus.toast.emit(GIFT_TOASTS[rng.randi() % GIFT_TOASTS.size()])


func _pick_gift() -> Dictionary:
	var total := 0.0
	for g in GIFT_POOL:
		total += g["w"]
	var roll := rng.randf() * total
	var id: String = GIFT_POOL[0]["id"]
	for g in GIFT_POOL:
		roll -= g["w"]
		if roll <= 0.0:
			id = g["id"]
			break
	var fluid := -1.0
	match id:
		"battery":
			fluid = rng.randf_range(60.0, 100.0)
		"radiator":
			fluid = rng.randf_range(2.5, 5.0)
		"engine":
			fluid = rng.randf_range(1.5, 3.5)
	return {"id": id, "fluid": fluid}


# ------------------------------------------------------------- hitchhiker

func _tick_hitchhiker(p: Node3D) -> void:
	if Game.distance < _next_hitch_m:
		return
	_next_hitch_m = Game.distance + rng.randf_range(5000.0, 8000.0)
	if rng.randf() > HITCH_CHANCE:
		return
	if _hitch != null and is_instance_valid(_hitch):
		return
	_spawn_hitchhiker(p)


func _spawn_hitchhiker(p: Node3D) -> void:
	var z: float = p.global_position.z - rng.randf_range(130.0, 210.0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var rx := _road_x(z)
	var x := rx + side * rng.randf_range(6.5, 9.5)
	var h = HitchhikerScript.new()
	add_child(h)
	var y := _ground_y(x, z)
	h.global_position = Vector3(x, y, z)
	h.look_at(Vector3(rx, y, z - 6.0), Vector3.UP)
	h.rotation.x = 0.0
	h.rotation.z = 0.0
	h.rotation.y += rng.randf_range(-0.15, 0.15)
	_hitch = h


# ----------------------------------------------------------------- mirage

func _tick_mirage(p: Node3D) -> void:
	if Game.distance < _next_mirage_m:
		return
	_next_mirage_m = Game.distance + rng.randf_range(4000.0, 7000.0)
	if rng.randf() > MIRAGE_CHANCE:
		return
	if Game.hour < 10.0 or Game.hour > 17.5:
		return
	if _mirage != null and is_instance_valid(_mirage):
		return
	_spawn_mirage(p)


func _spawn_mirage(p: Node3D) -> void:
	var z: float = p.global_position.z - rng.randf_range(230.0, 320.0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var rx := _road_x(z)
	var x := rx + side * rng.randf_range(14.0, 20.0)
	var m = MirageScript.new()
	m.setup(rng)
	add_child(m)
	var y := _ground_y(x, z)
	m.global_position = Vector3(x, y, z)
	m.look_at(Vector3(rx, y, z), Vector3.UP)
	_mirage = m


# ------------------------------------------------------------- milestones

func _on_milestone(meters: int) -> void:
	var km := int(round(float(meters) / 1000.0))
	if MILESTONE_SPECIAL.has(km):
		Bus.toast.emit(MILESTONE_SPECIAL[km])
		return
	if _milestone_bag.is_empty():
		_milestone_bag = MILESTONE_LINES.duplicate()
		for i in range(_milestone_bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = _milestone_bag[i]
			_milestone_bag[i] = _milestone_bag[j]
			_milestone_bag[j] = tmp
	var line: String = _milestone_bag.pop_back()
	Bus.toast.emit(line.replace("{km}", str(km)))


# ---------------------------------------------------------------- helpers

## Road centerline x at z. Prefers the world streamer's own helper; falls
## back to the spec formula, or 0 when no world module exists at all.
func _road_x(z: float) -> float:
	if not _world_checked:
		_world_checked = true
		var scene := get_tree().current_scene
		if scene != null:
			# Name-agnostic: the streamer renames itself, so find any direct
			# child of Main exposing road_x().
			for node in scene.get_children():
				if node.has_method("road_x"):
					_world_node = node
					break
	if _world_node != null and is_instance_valid(_world_node):
		return _world_node.road_x(z)
	if _has_world_file:
		return 18.0 * sin(z * 0.004) + 30.0 * sin(z * 0.0013)
	return 0.0


## Terrain height via downward ray against the world layer.
func _ground_y(x: float, z: float) -> float:
	var vp := get_viewport()
	if vp == null or vp.world_3d == null:
		return 0.0
	var space := vp.world_3d.direct_space_state
	if space == null:
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, 80.0, z), Vector3(x, -40.0, z), 1)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	return (hit["position"] as Vector3).y


# -------------------------------------------------------------- self test

## Hidden hook: `--events-test` force-spawns one of everything right away so
## all code paths run under --boottest. Harmless in normal play (off).
func _run_event_test() -> void:
	await get_tree().create_timer(0.6).timeout
	var p := Game.player
	if p == null or not is_instance_valid(p):
		print("EVENTS TEST: no player")
		return
	_spawn_tumbleweed(p)
	_spawn_hitchhiker(p)
	_spawn_mirage(p)
	_spawn_ufo(p)
	_on_ufo_drop(p.global_position + Vector3(0, 30, -60))
	_on_milestone(1000)
	_on_milestone(3000)
	print("EVENTS TEST: spawned weed/hitchhiker/mirage/ufo/gift, children=%d" % get_child_count())
