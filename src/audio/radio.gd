extends RefCounted
## The in-car radio: one generator voice positioned at the car whose radio is
## on. Three synthesized stations:
##   ST_STATIC  — band noise with wobble and crackle
##   ST_NUMBERS — eerie shortwave numbers station (vibrato tones in groups
##                of five over hiss and a faint carrier whine)
##   ST_FM      — "Desert FM": seeded lo-fi chiptune loop (square lead,
##                triangle bass, kick, hat) with wow and vinyl crackle.

const RATE := 22050.0

const ST_OFF := 0
const ST_STATIC := 1
const ST_NUMBERS := 2
const ST_FM := 3

var _player: AudioStreamPlayer3D = null
var _buf := PackedVector2Array()
var _rng := RandomNumberGenerator.new()
var _station := ST_OFF
var _amp := 0.0
var _lp := 0.0
var _pop := 0.0
var _wob := 0.0

# Numbers station state.
var _n_mode := 0          # 0 = gap, 1 = tone
var _n_left := 1
var _n_total := 1
var _n_freq := 600.0
var _n_ph := 0.0
var _n_vib := 0.0
var _n_digits := 5
var _n_special := 0
var _car_ph := 0.0

# Desert FM state.
var _step_len := 8000
var _step_left := 1
var _step := -1
var _prog: Array = []
var _lead_seq: Array = []
var _lead_f := 220.0
var _lead_env := 0.0
var _lead_ph := 0.0
var _bass_f := 55.0
var _bass_env := 0.0
var _bass_ph := 0.0
var _kick_f := 130.0
var _kick_env := 0.0
var _kick_ph := 0.0
var _hat_env := 0.0
var _wow := 0.0


func setup(parent: Node) -> void:
	_rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_player = AudioStreamPlayer3D.new()
	_player.name = "RadioVoice"
	_player.stream = gen
	_player.max_distance = 45.0
	_player.unit_size = 5.0
	_player.volume_db = -7.0
	parent.add_child(_player)
	_gen_song()


## Seed the chiptune from the world seed so each run has its own tune.
func _gen_song() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Game.world_seed) + 1027
	var progs := [
		[0, -4, 3, -2],
		[0, 8, 5, 7],
		[0, 5, 3, 7],
		[0, -2, 5, -4],
	]
	_prog = progs[rng.randi_range(0, progs.size() - 1)]
	var penta := [0, 3, 5, 7, 10, 12, 15]
	_lead_seq.clear()
	for i in 16:
		if rng.randf() < 0.32:
			_lead_seq.append(-99)
		else:
			_lead_seq.append(penta[rng.randi_range(0, penta.size() - 1)])
	var bpm := rng.randf_range(74.0, 92.0)
	_step_len = int(RATE * 30.0 / bpm)    # one 8th note
	_step_left = _step_len


func set_station(s: int) -> void:
	_station = s
	_pop = 1.0    # little switching click/crackle
	if _player != null and s != ST_OFF and not _player.playing:
		_player.play()


func update(_delta: float, car) -> void:
	if _player == null:
		return
	if car != null and is_instance_valid(car):
		_player.global_position = car.global_position
	if _station == ST_OFF and _amp < 0.002:
		if _player.playing:
			_player.stop()
		return
	if not _player.playing:
		_player.play()
	var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var n := pb.get_frames_available()
	if n <= 0:
		return
	if n > 2048:
		n = 2048
	_buf.resize(n)
	match _station:
		ST_STATIC:
			_fill_static(n)
		ST_NUMBERS:
			_fill_numbers(n)
		ST_FM:
			_fill_fm(n)
		_:
			_fill_off(n)
	pb.push_buffer(_buf)


func _fill_off(n: int) -> void:
	for i in n:
		_amp += (0.0 - _amp) * 0.003
		var nz := _rng.randf() * 2.0 - 1.0
		var v := nz * _pop * 0.6
		_pop *= 0.995
		_lp += (v - _lp) * 0.35
		var out := clampf(_lp * _amp, -1.0, 1.0)
		_buf[i] = Vector2(out, out)


func _fill_static(n: int) -> void:
	var k := 1.0 - exp(-TAU * 2800.0 / RATE)
	for i in n:
		_amp += (1.0 - _amp) * 0.002
		_wob += 0.31 / RATE
		if _wob >= 1.0: _wob -= 1.0
		var nz := _rng.randf() * 2.0 - 1.0
		var v := nz * (0.30 + 0.10 * sin(_wob * TAU))
		if _rng.randf() < 0.00035:
			_pop = 1.0
		v += nz * _pop * 0.9
		_pop *= 0.992
		_lp += (v - _lp) * k
		var out := clampf(_lp * _amp * 1.2, -1.0, 1.0)
		_buf[i] = Vector2(out, out)


func _fill_numbers(n: int) -> void:
	var inv := 1.0 / RATE
	var k := 1.0 - exp(-TAU * 2600.0 * inv)
	for i in n:
		_amp += (1.0 - _amp) * 0.002
		_n_left -= 1
		if _n_left <= 0:
			_advance_numbers()
		var nz := _rng.randf() * 2.0 - 1.0
		var v := nz * 0.05
		_car_ph += 1042.0 * inv
		if _car_ph >= 1.0: _car_ph -= 1.0
		v += sin(_car_ph * TAU) * 0.02
		if _n_mode == 1:
			_n_vib += 5.7 * inv
			if _n_vib >= 1.0: _n_vib -= 1.0
			_n_ph += _n_freq * (1.0 + 0.013 * sin(_n_vib * TAU)) * inv
			if _n_ph >= 1.0: _n_ph -= 1.0
			var el := float(_n_total - _n_left)
			var env := minf(minf(el / (0.02 * RATE), float(_n_left) / (0.06 * RATE)), 1.0)
			v += (sin(_n_ph * TAU) + sin(_n_ph * 2.0 * TAU) * 0.25) * env * 0.42
		v += nz * _pop * 0.8
		_pop *= 0.992
		_lp += (v - _lp) * k
		var out := clampf(_lp * _amp * 1.1, -1.0, 1.0)
		_buf[i] = Vector2(out, out)


func _advance_numbers() -> void:
	if _n_mode == 1:
		_n_mode = 0
		_n_digits -= 1
		if _n_digits <= 0:
			_n_digits = 5
			_n_left = int(RATE * _rng.randf_range(1.4, 2.2))
			if _rng.randf() < 0.35:
				_n_special = 3    # attention beeps before the next group
		else:
			_n_left = int(RATE * 0.16)
	else:
		_n_mode = 1
		if _n_special > 0:
			_n_special -= 1
			_n_freq = 988.0
			_n_total = int(RATE * 0.15)
		else:
			var degs := [0, 2, 3, 5, 7, 8, 10, 12, -2, -4]
			_n_freq = 540.0 * pow(2.0, float(degs[_rng.randi_range(0, degs.size() - 1)]) / 12.0)
			_n_total = int(RATE * 0.34)
		_n_left = _n_total


func _fill_fm(n: int) -> void:
	var inv := 1.0 / RATE
	var k := 1.0 - exp(-TAU * 3100.0 * inv)
	for i in n:
		_amp += (1.0 - _amp) * 0.002
		_step_left -= 1
		if _step_left <= 0:
			_step_left = _step_len
			_advance_step()
		_wow += 0.55 * inv
		if _wow >= 1.0: _wow -= 1.0
		var wow := 1.0 + 0.0045 * sin(_wow * TAU)
		_lead_ph += _lead_f * wow * inv
		if _lead_ph >= 1.0: _lead_ph -= 1.0
		_bass_ph += _bass_f * wow * inv
		if _bass_ph >= 1.0: _bass_ph -= 1.0
		var v := (0.12 if _lead_ph < 0.5 else -0.12) * _lead_env
		_lead_env *= 0.99962
		v += (4.0 * absf(_bass_ph - 0.5) - 1.0) * 0.17 * _bass_env
		_bass_env *= 0.99985
		_kick_ph += _kick_f * inv
		if _kick_ph >= 1.0: _kick_ph -= 1.0
		_kick_f = maxf(_kick_f * 0.99935, 42.0)
		v += sin(_kick_ph * TAU) * _kick_env * 0.5
		_kick_env *= 0.99945
		var nz := _rng.randf() * 2.0 - 1.0
		v += nz * _hat_env * 0.05
		_hat_env *= 0.9975
		if _rng.randf() < 0.0002:
			_pop = 0.7
		v += nz * _pop * 0.8
		_pop *= 0.993
		_lp += (v - _lp) * k
		var out := clampf(_lp * _amp * 1.1, -1.0, 1.0)
		_buf[i] = Vector2(out, out)


func _advance_step() -> void:
	_step = (_step + 1) % 32          # 4 bars of 8 eighths
	var bar := _step >> 3
	var root: int = _prog[bar]
	var ln: int = _lead_seq[_step % 16]
	if ln > -50:
		_lead_f = 220.0 * pow(2.0, float(root + ln) / 12.0)
		_lead_env = 1.0
	_bass_f = 55.0 * pow(2.0, float(root) / 12.0) * (2.0 if _step % 4 == 2 else 1.0)
	_bass_env = 1.0
	if _step % 8 == 0:
		_kick_env = 1.0
		_kick_f = 140.0
	if _step % 2 == 1:
		_hat_env = 1.0
