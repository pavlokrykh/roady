extends Node
## Global run state: seed, clock, survival needs, distance, best-distance record.
## Also registers the whole input map in code so project.godot stays clean.

const DAY_LENGTH_SEC := 60.0 * 16.0      # one full in-game day = 16 real minutes
const SAVE_PATH := "user://record.cfg"

enum State { MENU, PLAYING, DEAD, PAUSED }

var state: int = State.MENU
var world_seed: int = 0
var rng := RandomNumberGenerator.new()

# Survival needs, 0..100 (100 = fine)
var health := 100.0
var hunger := 100.0
var thirst := 100.0
var fatigue := 100.0

# Clock: hour in [0, 24). Start mid-morning.
var hour := 9.0
var day := 1

# Distance: meters traveled north (world -Z), the score.
var distance := 0.0
var best_distance := 0.0

var player: Node3D = null               # set by main.gd
var current_car: Node3D = null          # car the player sits in (null on foot)

var _last_hour_int := -1


func _enter_tree() -> void:
	_register_inputs()
	_load_record()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func start_run(seed_value: int = 0) -> void:
	world_seed = seed_value if seed_value != 0 else randi()
	rng.seed = world_seed
	player = null        # stale after scene reload; main.gd reassigns
	current_car = null
	health = 100.0
	hunger = 100.0
	thirst = 100.0
	fatigue = 100.0
	hour = 9.0
	day = 1
	distance = 0.0
	state = State.PLAYING
	Bus.run_started.emit()


func _process(delta: float) -> void:
	if state != State.PLAYING:
		return

	# Clock
	hour += delta * 24.0 / DAY_LENGTH_SEC
	if hour >= 24.0:
		hour -= 24.0
		day += 1
	if int(hour) != _last_hour_int:
		_last_hour_int = int(hour)
		Bus.hour_changed.emit(hour)

	# Needs drain (tuned forgiving: ~1.5 days of thirst from full)
	hunger = maxf(hunger - delta * 100.0 / (DAY_LENGTH_SEC * 2.2), 0.0)
	thirst = maxf(thirst - delta * 100.0 / (DAY_LENGTH_SEC * 1.5), 0.0)
	fatigue = maxf(fatigue - delta * 100.0 / (DAY_LENGTH_SEC * 2.8), 0.0)

	# Health: drains when a need is empty, regenerates when all are decent.
	var drain := 0.0
	if hunger <= 0.0:
		drain += 1.2
	if thirst <= 0.0:
		drain += 2.0
	if drain > 0.0:
		damage_player(drain * delta, "starved" if thirst > 0.0 else "died of thirst")
	elif health < 100.0 and hunger > 30.0 and thirst > 30.0:
		health = minf(health + delta * 1.5, 100.0)


func damage_player(amount: float, cause: String) -> void:
	if state != State.PLAYING:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		state = State.DEAD
		best_distance = maxf(best_distance, distance)
		_save_record()
		Bus.player_died.emit(cause)


func eat(food: float, water: float) -> void:
	hunger = clampf(hunger + food, 0.0, 100.0)
	thirst = clampf(thirst + water, 0.0, 100.0)


func sleep_until_dawn() -> void:
	var target := 6.5
	if hour > target:     # only crossing midnight advances the calendar
		day += 1
	hour = target
	fatigue = 100.0
	# Healing in your sleep requires being fed and watered, and is modest —
	# sleep shouldn't dominate eating.
	if hunger > 25.0 and thirst > 25.0:
		health = minf(health + 12.0, 100.0)
	hunger = maxf(hunger - 14.0, 5.0)
	thirst = maxf(thirst - 18.0, 5.0)
	Bus.player_slept.emit()


func report_distance(meters: float) -> void:
	if state != State.PLAYING:
		return
	var prev_km := int(distance / 1000.0)
	distance = maxf(distance, meters)
	if int(distance / 1000.0) > prev_km:
		Bus.distance_milestone.emit(int(distance / 1000.0) * 1000)


func is_night() -> bool:
	return hour < 6.0 or hour > 20.0


func _save_record() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("record", "best_distance", best_distance)
	cfg.save(SAVE_PATH)


func _load_record() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_distance = cfg.get_value("record", "best_distance", 0.0)


# ------------------------------------------------------------------ input map

func _register_inputs() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("sprint", KEY_SHIFT)
	_key("jump", KEY_SPACE)        # also handbrake while driving
	_key("interact", KEY_E)
	_key("drop", KEY_G)
	_key("crank", KEY_C)           # start/stop engine while seated
	_key("headlights", KEY_F)
	_key("horn", KEY_H)
	_key("radio", KEY_R)
	_key("sleep", KEY_Z)
	_key("camera_view", KEY_V)     # first/third person while driving
	_key("pause", KEY_ESCAPE)
	for i in range(6):
		_key("slot_%d" % (i + 1), KEY_1 + i)
	_mouse("use_item", MOUSE_BUTTON_LEFT)
	_mouse("inspect", MOUSE_BUTTON_RIGHT)


func _key(action: String, keycode: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
