extends RefCounted
## Bakes every one-shot sound effect into an AudioStreamWAV at startup.
## Pure DSP in GDScript — no asset files needed. Only called when an audio
## device exists (the director skips baking when headless).

const RATE := 22050

var _streams: Dictionary = {}


func get_stream(key: String) -> AudioStreamWAV:
	return _streams.get(key)


func bake() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xA0D10
	_streams["clunk"] = _wav(_bake_clunk(rng))
	_streams["clatter"] = _wav(_bake_clatter(rng))
	_streams["crash_small"] = _wav(_bake_crash(rng, false))
	_streams["crash_big"] = _wav(_bake_crash(rng, true))
	_streams["horn"] = _wav(_bake_horn())
	_streams["cough"] = _wav(_bake_cough(rng))
	_streams["sputter"] = _wav(_bake_sputter(rng))
	_streams["death"] = _wav(_bake_death(rng))
	_streams["chime"] = _wav(_bake_chime())
	_streams["blip"] = _wav(_bake_blip())
	_streams["chirp"] = _wav(_bake_chirp())
	_streams["ufo"] = _wav(_bake_ufo())
	_streams["gulp"] = _wav(_bake_gulp())


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav


## Short metallic hit: a few inharmonic ringing partials + a noise transient.
func _bake_clunk(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(RATE * 0.3)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * 171.0 * t) * exp(-t * 15.0) * 0.9
		v += sin(TAU * 318.0 * t) * exp(-t * 21.0) * 0.55
		v += sin(TAU * 527.0 * t) * exp(-t * 27.0) * 0.4
		v += sin(TAU * 856.0 * t) * exp(-t * 36.0) * 0.25
		if t < 0.014:
			v += (rng.randf() * 2.0 - 1.0) * (1.0 - t / 0.014) * 0.8
		s[i] = v * 0.85
	return s


## A panel bouncing down the road: clunks with shrinking gaps and amplitude.
func _bake_clatter(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(RATE * 1.05)
	var s := PackedFloat32Array()
	s.resize(n)
	var t0 := 0.0
	var amp := 1.0
	var gap := 0.17
	while t0 < 0.85 and amp > 0.06:
		var start := int(t0 * RATE)
		var pf := rng.randf_range(0.8, 1.35)
		var dur := int(RATE * 0.12)
		for i in dur:
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / RATE
			var v := sin(TAU * 236.0 * pf * t) * exp(-t * 34.0) * 0.8
			v += sin(TAU * 512.0 * pf * t) * exp(-t * 44.0) * 0.5
			if t < 0.008:
				v += (rng.randf() * 2.0 - 1.0) * 0.7
			s[idx] += v * amp
		amp *= rng.randf_range(0.55, 0.72)
		t0 += gap
		gap *= rng.randf_range(0.7, 0.9)
	return s


## Crash bang: low boom sweep + noise burst (+ ring and debris when big).
func _bake_crash(rng: RandomNumberGenerator, big: bool) -> PackedFloat32Array:
	var dur := 1.25 if big else 0.5
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := maxf((84.0 if big else 108.0) * exp(-t * 2.2), 33.0)
		ph += f / RATE
		var v := sin(ph * TAU) * exp(-t * (2.6 if big else 6.0)) * 0.95
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * 0.32
		v += lp * exp(-t * (4.5 if big else 10.0)) * 1.1
		if big:
			v += sin(TAU * 313.0 * t) * exp(-t * 3.2) * 0.16
			v += sin(TAU * 492.0 * t) * exp(-t * 3.8) * 0.12
			v += sin(TAU * 745.0 * t) * exp(-t * 4.4) * 0.09
		s[i] = v * 0.9
	if big:
		for k in 5:
			var st := int(RATE * rng.randf_range(0.35, 1.0))
			var pf := rng.randf_range(0.9, 1.9)
			for i in int(RATE * 0.05):
				var idx := st + i
				if idx >= n:
					break
				var t2 := float(i) / RATE
				s[idx] += sin(TAU * 620.0 * pf * t2) * exp(-t2 * 60.0) * 0.3
	return s


## Two-tone honk, brassy harmonic stack with a quick attack/release.
func _bake_horn() -> PackedFloat32Array:
	var n := int(RATE * 0.72)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := clampf(t / 0.018, 0.0, 1.0) * clampf((0.72 - t) / 0.08, 0.0, 1.0)
		var v := 0.0
		for h in range(1, 6):
			var a := 1.0 / pow(float(h), 1.15)
			v += sin(TAU * 425.0 * h * t) * a
			v += sin(TAU * 512.0 * h * t) * a
		s[i] = v * env * 0.16
	return s


## Start cough: accelerating pops that resolve into a rising idle rumble.
func _bake_cough(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(RATE * 0.85)
	var s := PackedFloat32Array()
	s.resize(n)
	var times := [0.0, 0.14, 0.26, 0.36, 0.44, 0.5, 0.55, 0.595, 0.635, 0.67, 0.7, 0.73]
	for tt in times:
		var st := int(float(tt) * RATE)
		for i in int(RATE * 0.05):
			var idx := st + i
			if idx >= n:
				break
			var t2 := float(i) / RATE
			s[idx] += sin(TAU * 72.0 * t2) * exp(-t2 * 50.0) * 0.85 \
					+ (rng.randf() * 2.0 - 1.0) * exp(-t2 * 70.0) * 0.5
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		if t > 0.58:
			var k := (t - 0.58) / 0.27
			ph += (36.0 + 26.0 * k) / RATE
			var saw := fmod(ph, 1.0) * 2.0 - 1.0
			s[i] += (saw * 0.5 + sin(ph * TAU) * 0.5) * minf(k * 1.4, 1.0) * 0.55
	return s


## Engine dying: pops spreading out, pitch sagging, a last sigh of noise.
func _bake_sputter(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(RATE * 0.95)
	var s := PackedFloat32Array()
	s.resize(n)
	var times := [0.0, 0.07, 0.15, 0.25, 0.37, 0.52, 0.72]
	for k in times.size():
		var st := int(float(times[k]) * RATE)
		var f := 82.0 * (1.0 - float(k) * 0.07)
		var amp := 1.0 - float(k) * 0.1
		for i in int(RATE * 0.06):
			var idx := st + i
			if idx >= n:
				break
			var t2 := float(i) / RATE
			s[idx] += (sin(TAU * f * t2) * exp(-t2 * 42.0) * 0.85 \
					+ (rng.randf() * 2.0 - 1.0) * exp(-t2 * 60.0) * 0.45) * amp
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * 0.12
		s[i] += lp * exp(-t * 4.0) * 0.18
	return s


## Death sting: a slow minor dyad that droops flat and fades into dust.
func _bake_death(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 1.8
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph1 := 0.0
	var ph2 := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var droop := 1.0 - 0.07 * (t / dur)
		ph1 += 110.0 * droop / RATE
		ph2 += 130.8 * droop / RATE
		var env := clampf(t / 0.25, 0.0, 1.0) * clampf((dur - t) / 0.9, 0.0, 1.0)
		var v := sin(ph1 * TAU) * 0.5 + sin(ph1 * 2.0 * TAU) * 0.18
		v += sin(ph2 * TAU) * 0.45 + sin(ph2 * 2.0 * TAU) * 0.15
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * 0.06
		s[i] = (v * 0.5 + lp * 0.5) * env
	return s


## Milestone chime: two soft bell notes, low then high.
func _bake_chime() -> PackedFloat32Array:
	var n := int(RATE * 1.0)
	var s := PackedFloat32Array()
	s.resize(n)
	var notes := [[660.0, 0.0], [880.0, 0.16]]
	for note in notes:
		var f: float = note[0]
		var st := int(float(note[1]) * RATE)
		for i in n - st:
			var t := float(i) / RATE
			s[st + i] += sin(TAU * f * t) * exp(-t * 4.5) * 0.42 \
					+ sin(TAU * f * 2.756 * t) * exp(-t * 7.0) * 0.15
	return s


## Tiny soft blip for toasts.
func _bake_blip() -> PackedFloat32Array:
	var n := int(RATE * 0.07)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * 1250.0 * t) * exp(-t * 55.0) * 0.5
	return s


## Cricket chirp: three short AM bursts of a high carrier.
func _bake_chirp() -> PackedFloat32Array:
	var n := int(RATE * 0.34)
	var s := PackedFloat32Array()
	s.resize(n)
	for b in 3:
		var st := int(float(b) * 0.115 * RATE)
		for i in int(RATE * 0.08):
			var idx := st + i
			if idx >= n:
				break
			var t2 := float(i) / RATE
			var am := 0.5 + 0.5 * sin(TAU * 31.0 * t2)
			s[idx] += sin(TAU * 4250.0 * t2) * am * am * exp(-t2 * 22.0) * 0.5
	return s


## Eerie theremin warble for UFO sightings.
func _bake_ufo() -> PackedFloat32Array:
	var dur := 1.4
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 640.0 + 170.0 * sin(TAU * 1.3 * t) + 90.0 * sin(TAU * 0.31 * t)
		ph += f / RATE
		var trem := 0.6 + 0.4 * sin(TAU * 6.8 * t)
		var env := clampf(t / 0.35, 0.0, 1.0) * clampf((dur - t) / 0.4, 0.0, 1.0)
		s[i] = (sin(ph * TAU) * 0.4 + sin(ph * 2.0 * TAU) * 0.12) * trem * env
	return s


## Two descending swallows for eating/drinking.
func _bake_gulp() -> PackedFloat32Array:
	var n := int(RATE * 0.3)
	var s := PackedFloat32Array()
	s.resize(n)
	for b in 2:
		var st := int(float(b) * 0.14 * RATE)
		var ph := 0.0
		for i in int(RATE * 0.09):
			var idx := st + i
			if idx >= n:
				break
			var t2 := float(i) / RATE
			ph += (320.0 - 1700.0 * t2) / RATE
			s[idx] += sin(ph * TAU) * exp(-t2 * 26.0) * 0.5
	return s
