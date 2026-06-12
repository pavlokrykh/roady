extends Node
## AUDIO module: everything the game says out loud, synthesized at runtime.
##  - Engine/crank loop following the active car (AudioStreamGenerator)
##  - Wind ambience scaling with speed, sparse crickets at night
##  - The radio (R while seated): off / static / numbers station / Desert FM
##  - Pre-baked WAV one-shots for crashes, wrenching, horn, stings, chimes.
## Must no-op cleanly headless: when there is no audio device nothing is
## baked or played, but radio state/toasts keep working.

const SfxBank := preload("res://src/audio/sfx_bank.gd")
const EngineVoice := preload("res://src/audio/engine_voice.gd")
const WindVoice := preload("res://src/audio/wind_voice.gd")
const RadioVoice := preload("res://src/audio/radio.gd")

const POOL_3D := 8
const POOL_2D := 4

const STATION_NAMES := [
	"radio off",
	"radio: 88.1 STATIC",
	"radio: UVB-67 numbers station",
	"radio: DESERT FM 102.9",
]

var _enabled := false
var _bank = null
var _engine = null
var _wind = null
var _radio = null

var _pool3d: Array = []
var _pool2d: Array = []
var _pool3d_i := 0
var _pool2d_i := 0

var _rng := RandomNumberGenerator.new()
var _cricket_t := 3.0
var _toast_cd := 0.0
var _stall_cd := 0.0
var _station := 0
var _radio_car: Node = null


func _ready() -> void:
	_rng.randomize()
	_enabled = DisplayServer.get_name() != "headless"
	if _enabled:
		_bank = SfxBank.new()
		_bank.bake()
		for i in POOL_3D:
			var p3 := AudioStreamPlayer3D.new()
			p3.name = "OneShot3D_%d" % i
			p3.max_distance = 130.0
			p3.unit_size = 10.0
			add_child(p3)
			_pool3d.append(p3)
		for i in POOL_2D:
			var p2 := AudioStreamPlayer.new()
			p2.name = "OneShot2D_%d" % i
			add_child(p2)
			_pool2d.append(p2)
		_engine = EngineVoice.new()
		_engine.setup(self)
		_wind = WindVoice.new()
		_wind.setup(self)
		_radio = RadioVoice.new()
		_radio.setup(self)

	Bus.car_crashed.connect(_on_car_crashed)
	Bus.part_installed.connect(_on_part_installed)
	Bus.part_removed.connect(_on_part_removed)
	Bus.part_torn_off.connect(_on_part_torn_off)
	Bus.part_broke.connect(_on_part_broke)
	Bus.car_horn.connect(_on_horn)
	Bus.car_started.connect(_on_started)
	Bus.car_stalled.connect(_on_stalled)
	Bus.player_entered_car.connect(_on_entered)
	Bus.player_exited_car.connect(_on_exited)
	Bus.player_died.connect(_on_died)
	Bus.player_slept.connect(_on_slept)
	Bus.item_consumed.connect(_on_consumed)
	Bus.distance_milestone.connect(_on_milestone)
	Bus.ufo_sighted.connect(_on_ufo)
	Bus.toast.connect(_on_toast)


func _process(delta: float) -> void:
	_toast_cd = maxf(_toast_cd - delta, 0.0)
	_stall_cd = maxf(_stall_cd - delta, 0.0)
	_update_radio_state()
	if not _enabled:
		return

	_engine.update(delta, _active_car())

	var speed := 0.0
	var seated := false
	var p = Game.player
	if p != null and is_instance_valid(p):
		if p.mode == Player.PMode.SEATED and Game.current_car != null:
			seated = true
			speed = Game.current_car.speed_kmh()
		else:
			speed = p.velocity.length() * 3.6
	_wind.update(delta, speed, seated, Game.is_night())
	_radio.update(delta, _radio_car)
	_update_crickets(delta, p, seated)


## The car whose engine we should be rendering: the one the player sits in,
## otherwise the nearest car with a live (or spinning-down) engine.
func _active_car() -> Node:
	var c = Game.current_car
	if c != null and is_instance_valid(c):
		return c
	var p = Game.player
	if p == null or not is_instance_valid(p):
		return null
	var best: Node = null
	var best_d := 70.0
	for car in get_tree().get_nodes_in_group("cars"):
		if not is_instance_valid(car) or not (car is Car):
			continue
		if not (car.sim.running or car.sim.rpm > 40.0):
			continue
		var d: float = car.global_position.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = car
	return best


# ----------------------------------------------------------------- radio

func _update_radio_state() -> void:
	# Auto shutoff: car gone or battery flat kills the radio.
	if _station != 0:
		var ok := _radio_car != null and is_instance_valid(_radio_car)
		if ok:
			var b = _radio_car.get_part("battery")
			ok = b != null and b.fluid > 1.0
		if not ok:
			_set_station(0, null, false)
			Bus.toast.emit("the radio dies")

	if Game.state != Game.State.PLAYING:
		return
	var p = Game.player
	if p == null or not is_instance_valid(p) or p.mode != Player.PMode.SEATED:
		return
	var car = Game.current_car
	if car == null or not is_instance_valid(car):
		return
	if not Input.is_action_just_pressed("radio"):
		return
	var batt = car.get_part("battery")
	if batt == null or batt.fluid <= 1.0:
		Bus.toast.emit("radio needs battery")
		return
	_set_station((_station + 1) % 4, car, true)


func _set_station(s: int, car: Node, with_toast: bool) -> void:
	_station = s
	_radio_car = car if s != 0 else null
	if _radio != null:
		_radio.set_station(s)
	if with_toast:
		Bus.toast.emit(STATION_NAMES[s])


# ----------------------------------------------------------------- crickets

func _update_crickets(delta: float, p, seated: bool) -> void:
	if p == null or not is_instance_valid(p) or not Game.is_night():
		return
	_cricket_t -= delta
	if _cricket_t > 0.0:
		return
	_cricket_t = _rng.randf_range(1.1, 3.4)
	var ang := _rng.randf() * TAU
	var r := _rng.randf_range(7.0, 20.0)
	var pos: Vector3 = p.global_position + Vector3(cos(ang) * r, 0.4, sin(ang) * r)
	_play3d("chirp", pos, (-18.0 if seated else -10.0) + _rng.randf_range(-3.0, 2.0),
			_rng.randf_range(0.85, 1.2))


# ----------------------------------------------------------------- one-shots

func _on_car_crashed(_car: Node, impulse: float, pos: Vector3) -> void:
	var vol := clampf(-20.0 + impulse * 1.2, -18.0, 4.0)
	var key := "crash_big" if impulse > 9.0 else "crash_small"
	_play3d(key, pos, vol, _rng.randf_range(0.85, 1.12))


func _on_part_installed(car: Node, part: Node) -> void:
	_play3d("clunk", _node_pos(part, car), -5.0, _rng.randf_range(0.95, 1.15))


func _on_part_removed(car: Node, part: Node) -> void:
	_play3d("clunk", _node_pos(part, car), -6.0, _rng.randf_range(0.78, 0.95))


func _on_part_torn_off(car: Node, part: Node) -> void:
	_play3d("clatter", _node_pos(part, car), -3.0, _rng.randf_range(0.85, 1.15))


func _on_part_broke(car: Node, _part_id: String) -> void:
	_play3d("clunk", _node_pos(car), -7.0, 0.55)


func _on_horn(car: Node) -> void:
	_play3d("horn", _node_pos(car), -2.0, _rng.randf_range(0.97, 1.03))


func _on_started(car: Node) -> void:
	_play3d("cough", _node_pos(car), -4.0, _rng.randf_range(0.92, 1.06))


func _on_stalled(car: Node, reason: String) -> void:
	if _stall_cd > 0.0:
		return
	_stall_cd = 1.5
	if reason == "engine off":
		_play3d("clunk", _node_pos(car), -14.0, 0.5)
	else:
		_play3d("sputter", _node_pos(car), -4.0, _rng.randf_range(0.9, 1.08))


func _on_entered(car: Node) -> void:
	_play3d("clunk", _node_pos(car), -10.0, 0.72)


func _on_exited(car: Node) -> void:
	_play3d("clunk", _node_pos(car), -10.0, 0.78)


func _on_died(_cause: String) -> void:
	_set_station(0, null, false)
	_play2d("death", -2.0, 1.0)


func _on_slept() -> void:
	_play2d("chime", -12.0, 0.62)


func _on_consumed(_item_id: String) -> void:
	_play2d("gulp", -8.0, _rng.randf_range(0.9, 1.1))


func _on_milestone(_meters: int) -> void:
	_play2d("chime", -7.0, 1.0)


func _on_ufo() -> void:
	_play2d("ufo", -10.0, 1.0)


func _on_toast(_text: String) -> void:
	if _toast_cd > 0.0:
		return
	_toast_cd = 0.35
	_play2d("blip", -16.0, _rng.randf_range(0.96, 1.04))


# ----------------------------------------------------------------- helpers

func _node_pos(n: Node, fallback: Node = null) -> Vector3:
	if n != null and is_instance_valid(n) and n is Node3D and n.is_inside_tree():
		return n.global_position
	if fallback != null and is_instance_valid(fallback) and fallback is Node3D \
			and fallback.is_inside_tree():
		return fallback.global_position
	return Vector3.ZERO


func _play3d(key: String, pos: Vector3, vol_db := 0.0, pitch := 1.0) -> void:
	if not _enabled or _pool3d.is_empty():
		return
	var stream = _bank.get_stream(key)
	if stream == null:
		return
	var p: AudioStreamPlayer3D = _pool3d[_pool3d_i]
	_pool3d_i = (_pool3d_i + 1) % _pool3d.size()
	p.stop()
	p.stream = stream
	p.global_position = pos
	p.volume_db = vol_db
	p.pitch_scale = clampf(pitch, 0.1, 3.0)
	p.play()


func _play2d(key: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not _enabled or _pool2d.is_empty():
		return
	var stream = _bank.get_stream(key)
	if stream == null:
		return
	var p: AudioStreamPlayer = _pool2d[_pool2d_i]
	_pool2d_i = (_pool2d_i + 1) % _pool2d.size()
	p.stop()
	p.stream = stream
	p.volume_db = vol_db
	p.pitch_scale = clampf(pitch, 0.1, 3.0)
	p.play()
