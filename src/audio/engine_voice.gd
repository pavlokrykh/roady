extends RefCounted
## The engine/crank loop: one AudioStreamGenerator voice that follows the
## active car. Renders rpm (layered sub-sine + two detuned saws + breath
## noise), load, misfire pops, lumpy sick idle, gear-change dips and the
## rhythmic starter whirr while cranking. This is the game's main feedback
## channel, so the mapping rpm -> pitch/volume is deliberately wide.

const RATE := 22050.0

var _player: AudioStreamPlayer3D = null
var _buf := PackedVector2Array()
var _rng := RandomNumberGenerator.new()

# Oscillator phases (0..1).
var _ph_sub := 0.0
var _ph1 := 0.0
var _ph2 := 0.0
var _ph_lump := 0.0
var _ph_pop := 0.0
var _ph_whirr := 0.0
var _ph_wmod := 0.0

# Per-sample smoothed parameters.
var _f := 45.0
var _amp := 0.0
var _crank := 0.0
var _lump := 0.0
var _rasp := 0.1
var _lp := 0.0
var _pop := 0.0
var _dip := 0.0

# Telemetry latches.
var _last_misfire := -1
var _last_attempts := -1
var _last_gear := 1
var _last_car: Node = null
var _quiet_time := 0.0


func setup(parent: Node) -> void:
	_rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.12
	_player = AudioStreamPlayer3D.new()
	_player.name = "EngineVoice"
	_player.stream = gen
	_player.max_distance = 95.0
	_player.unit_size = 8.0
	_player.volume_db = -4.0
	parent.add_child(_player)


func update(delta: float, car) -> void:
	if _player == null:
		return
	if car != _last_car:
		_last_car = car
		_last_misfire = -1
		_last_attempts = -1

	var rpm := 0.0
	var running := false
	var cranking := false
	var cond := 1.0
	var heat := 26.0
	var straight := false
	if car != null and is_instance_valid(car):
		_player.global_position = car.global_position
		var sim = car.sim
		rpm = sim.rpm
		running = sim.running
		cranking = (not running) and rpm > 100.0
		heat = sim.heat
		var mp: int = sim.misfire_pulse
		if _last_misfire < 0:
			_last_misfire = mp
		elif mp > _last_misfire:
			_pop = 1.0
		_last_misfire = mp
		var sa: int = sim.start_attempts
		if _last_attempts < 0:
			_last_attempts = sa
		elif sa > _last_attempts:
			_pop = maxf(_pop, 0.8)   # almost-caught cough while cranking
		_last_attempts = sa
		if running and sim.gear != _last_gear:
			_dip = 1.0
		_last_gear = sim.gear
		var eng = car.get_part("engine")
		if eng != null:
			cond = eng.condition / 100.0
		var muf = car.get_part("muffler")
		straight = muf == null or muf.condition <= 15.0

	# Power down the voice entirely once everything has gone quiet.
	if running or cranking or rpm > 40.0 or _pop > 0.02:
		_quiet_time = 0.0
	else:
		_quiet_time += delta
	if _quiet_time > 0.7:
		if _player.playing:
			_player.stop()
		return
	if not _player.playing:
		_player.play()
	var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return

	var load := clampf((rpm - 850.0) / 5350.0, 0.0, 1.0)
	var f_t := 30.0 + rpm / 45.0
	var amp_t := (0.32 + 0.68 * load) if running else 0.0
	var crank_t := 0.55 if cranking else 0.0
	var lump_t := 0.0
	if running:
		# Sick engines (and overheating ones) idle lumpy; smooths out with revs.
		lump_t = clampf((1.0 - cond) * 0.65 + clampf((heat - 110.0) / 45.0, 0.0, 0.3), 0.0, 0.8)
		lump_t *= 1.0 - load * 0.75
	var rasp_t := 0.10 + (1.0 - cond) * 0.14 + (0.22 if straight else 0.0)
	_player.volume_db = -4.0 + (2.5 if straight else 0.0)
	_fill(pb, f_t, amp_t, crank_t, lump_t, rasp_t, load, straight)


func _fill(pb: AudioStreamGeneratorPlayback, f_t: float, amp_t: float, crank_t: float,
		lump_t: float, rasp_t: float, load: float, straight: bool) -> void:
	var n := pb.get_frames_available()
	if n <= 0:
		return
	if n > 2048:
		n = 2048
	_buf.resize(n)
	var inv := 1.0 / RATE
	var cut := 650.0 + 2900.0 * load + (1500.0 if straight else 0.0)
	var lp_k := 1.0 - exp(-TAU * cut * inv)
	var pop_decay := exp(-inv / 0.045)
	var dip_decay := exp(-inv / 0.10)

	var f := _f
	var amp := _amp
	var crank := _crank
	var lump := _lump
	var rasp := _rasp
	var lp := _lp
	var pop := _pop
	var dip := _dip
	var ph_sub := _ph_sub
	var ph1 := _ph1
	var ph2 := _ph2
	var ph_lump := _ph_lump
	var ph_pop := _ph_pop
	var ph_whirr := _ph_whirr
	var ph_wmod := _ph_wmod

	for i in n:
		f += (f_t - f) * 0.0009
		amp += (amp_t - amp) * 0.0012
		crank += (crank_t - crank) * 0.002
		lump += (lump_t - lump) * 0.0005
		rasp += (rasp_t - rasp) * 0.0005

		ph_sub += f * 0.5 * inv
		if ph_sub >= 1.0: ph_sub -= 1.0
		ph1 += f * inv
		if ph1 >= 1.0: ph1 -= 1.0
		ph2 += f * 2.017 * inv
		if ph2 >= 1.0: ph2 -= 1.0
		ph_lump += f * 0.25 * inv
		if ph_lump >= 1.0: ph_lump -= 1.0

		var nz := _rng.randf() * 2.0 - 1.0
		var v := sin(ph_sub * TAU) * 0.58 + (ph1 * 2.0 - 1.0) * 0.34 \
				+ (ph2 * 2.0 - 1.0) * 0.20 + nz * rasp
		v *= amp * (1.0 - lump * (0.5 + 0.5 * sin(ph_lump * TAU))) * (1.0 - 0.45 * dip)
		dip *= dip_decay

		if pop > 0.001:
			ph_pop += 54.0 * inv
			if ph_pop >= 1.0: ph_pop -= 1.0
			v = v * (1.0 - 0.7 * pop) + (nz * 0.8 + sin(ph_pop * TAU)) * pop * pop * 0.9
			pop *= pop_decay

		if crank > 0.002:
			ph_whirr += 62.0 * inv
			if ph_whirr >= 1.0: ph_whirr -= 1.0
			ph_wmod += 8.7 * inv
			if ph_wmod >= 1.0: ph_wmod -= 1.0
			var gate := 0.40 + 0.60 * maxf(sin(ph_wmod * TAU), -0.2)
			v += ((ph_whirr * 2.0 - 1.0) * 0.45 + nz * 0.3 \
					+ sin(ph_whirr * TAU * 7.0) * 0.2) * gate * crank

		lp += (v - lp) * lp_k
		var out := clampf(lp * 1.6, -1.0, 1.0)
		_buf[i] = Vector2(out, out)

	_f = f
	_amp = amp
	_crank = crank
	_lump = lump
	_rasp = rasp
	_lp = lp
	_pop = pop
	_dip = dip
	_ph_sub = ph_sub
	_ph1 = ph1
	_ph2 = ph2
	_ph_lump = ph_lump
	_ph_pop = ph_pop
	_ph_whirr = ph_whirr
	_ph_wmod = ph_wmod
	pb.push_buffer(_buf)
