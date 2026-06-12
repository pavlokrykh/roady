extends RefCounted
## Desert wind ambience: double-filtered noise that gets louder and brighter
## with speed, with slow random gusts so standing still never sounds static.

const RATE := 22050.0

var _player: AudioStreamPlayer = null
var _buf := PackedVector2Array()
var _rng := RandomNumberGenerator.new()

var _lp1 := 0.0
var _lp2 := 0.0
var _amp := 0.0
var _cut := 400.0
var _gust := 1.0
var _gust_t := 1.0
var _gust_timer := 0.0


func setup(parent: Node) -> void:
	_rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_player = AudioStreamPlayer.new()
	_player.name = "WindVoice"
	_player.stream = gen
	_player.volume_db = -8.0
	parent.add_child(_player)


func update(delta: float, speed_kmh: float, seated: bool, night: bool) -> void:
	if _player == null:
		return
	_gust_timer -= delta
	if _gust_timer <= 0.0:
		_gust_timer = _rng.randf_range(1.4, 3.8)
		_gust_t = _rng.randf_range(0.5, 1.4)
	_gust = lerpf(_gust, _gust_t, minf(delta * 0.7, 1.0))

	var sp := clampf(speed_kmh / 120.0, 0.0, 1.0)
	var base := 0.045 if night else 0.06
	var amp_t := (base * _gust + sp * (0.5 + 0.1 * _gust)) * (0.55 if seated else 1.0)
	var cut_t := 260.0 + 260.0 * _gust + sp * sp * 2600.0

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

	var kc := TAU / RATE
	var amp := _amp
	var cut := _cut
	var lp1 := _lp1
	var lp2 := _lp2
	for i in n:
		amp += (amp_t - amp) * 0.0008
		cut += (cut_t - cut) * 0.0004
		var k := minf(cut * kc, 0.85)
		var nz := _rng.randf() * 2.0 - 1.0
		lp1 += (nz - lp1) * k
		lp2 += (lp1 - lp2) * k
		var out := clampf(lp2 * amp * 4.0, -1.0, 1.0)
		_buf[i] = Vector2(out, out)
	_amp = amp
	_cut = cut
	_lp1 = lp1
	_lp2 = lp2
	pb.push_buffer(_buf)
