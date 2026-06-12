extends Node
## DAYNIGHT module — owns the sun, the moon, the WorldEnvironment (procedural
## sky, fog, filmic tonemap) and a star dome. Everything is driven from
## Game.hour every frame.
##
## Design notes:
## - All colors/energies/densities are keyframed over the 24 h clock and
##   smoothstep-interpolated between neighbouring keys, so there is never a
##   pop at hour boundaries.
## - One ProceduralSkyMaterial is created once and mutated per frame (the Sky
##   uses INCREMENTAL radiance updates so this stays cheap).
## - Nights are properly dark: ambient is near-black with a hint of blue and
##   the faint blue moon is the only directional light — headlights matter.
## - Dawn (~6:00–7:30) is the money shot: low orange sun raking the dunes,
##   warm horizon, denser ground haze that burns off by mid-morning.
## - No per-frame heap allocations: only value types (Color/Basis/Vector3)
##   and property writes inside _process.

const STAR_COUNT := 340
const STAR_RADIUS := 330.0
const MAX_SUN_ELEV := 1.19            # rad (~68 deg) — high desert noon sun
const MAX_MOON_ELEV := 0.80           # rad (~46 deg)
const MOON_COLOR := Color(0.62, 0.72, 1.0)
const MOON_ENERGY := 0.13             # faint — just enough to silhouette dunes
const SUNRISE_H := 6.0                # sun crests the eastern horizon
const SUNSET_H := 20.0                # sun drops below the western horizon

var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _star_anchor: Node3D
var _stars: MultiMeshInstance3D
var _star_axis := Vector3(0.0, 0.42, -0.91).normalized()  # tilted polar axis
var _star_spin := 0.0

# Keyframe table + current interpolation state (set once per frame).
var _keys: Array[Dictionary] = []
var _ka: Dictionary
var _kb: Dictionary
var _kt := 0.0


func _ready() -> void:
	_build_keyframes()
	_build_lights()
	_build_environment()
	_build_stars()
	_apply(fposmod(Game.hour, 24.0))


func _process(delta: float) -> void:
	_star_spin += delta * 0.005       # continuous — never snaps at midnight
	_apply(fposmod(Game.hour, 24.0))


# ------------------------------------------------------------------ build

func _build_lights() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.shadow_enabled = true
	_sun.light_angular_distance = 0.7              # soft visible disc + soft shadows
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 160.0
	_sun.directional_shadow_split_1 = 0.18
	_sun.directional_shadow_blend_splits = true
	add_child(_sun)

	_moon = DirectionalLight3D.new()
	_moon.name = "Moon"
	_moon.light_color = MOON_COLOR
	_moon.light_energy = 0.0
	_moon.light_specular = 0.2
	_moon.light_angular_distance = 0.4
	_moon.shadow_enabled = true
	_moon.shadow_opacity = 0.5                     # subtle moon shadows
	_moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_moon.directional_shadow_max_distance = 70.0
	add_child(_moon)


func _build_environment() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sun_angle_max = 38.0                  # wide warm halo at dawn/dusk
	_sky_mat.sun_curve = 0.12
	_sky_mat.sky_curve = 0.12
	_sky_mat.ground_curve = 0.04

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_energy = 1.0
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 6.0
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_sky_affect = 0.25                     # haze never swallows the sky
	_env.fog_aerial_perspective = 0.35
	_env.fog_height = 5.0                          # low ground mist band at dawn
	_env.glow_enabled = true                       # headlights/dawn sun bloom softly
	_env.glow_intensity = 0.45
	_env.glow_strength = 0.95
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 1.0

	var we := WorldEnvironment.new()
	we.name = "WorldEnv"
	we.environment = _env
	add_child(we)


func _build_stars() -> void:
	_star_anchor = Node3D.new()
	_star_anchor.name = "StarDome"
	add_child(_star_anchor)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	quad.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = STAR_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 0xDA1                               # cosmetic, fixed across runs
	for i in range(STAR_COUNT):
		var y := rng.randf_range(0.06, 1.0)
		var az := rng.randf_range(0.0, TAU)
		var flat := sqrt(maxf(1.0 - y * y, 0.0))
		var dir := Vector3(cos(az) * flat, y, sin(az) * flat)
		var s := rng.randf_range(0.55, 1.6)
		if i % 28 == 0:
			s = rng.randf_range(2.2, 2.9)          # a few standout bright ones
		var b := Basis().scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(b, dir * STAR_RADIUS))
		var warm := rng.randf()
		var tint := Color(1.0, 0.9, 0.78) if warm < 0.22 \
				else (Color(0.78, 0.86, 1.0) if warm < 0.5 else Color(1, 1, 1))
		mm.set_instance_color(i, tint * rng.randf_range(0.55, 1.0))

	_stars = MultiMeshInstance3D.new()
	_stars.name = "Stars"
	_stars.multimesh = mm
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stars.visible = false
	_star_anchor.add_child(_stars)


# ----------------------------------------------------------------- per-frame

func _apply(h: float) -> void:
	_sample(h)
	_update_sun(h)
	_update_moon(h)
	_update_sky()
	_update_stars()


## Sun arc: rises due east (+X) at 6:00, peaks due south (+Z) at 13:00,
## sets due west (-X) at 20:00, continues shallowly below the horizon at
## night so there is zero discontinuity at the boundaries.
func _update_sun(h: float) -> void:
	var ang: float
	var elev: float
	if h >= SUNRISE_H and h <= SUNSET_H:
		var t := (h - SUNRISE_H) / (SUNSET_H - SUNRISE_H)
		ang = t * PI
		elev = sin(t * PI) * MAX_SUN_ELEV
	else:
		var nt := fposmod(h - SUNSET_H, 24.0) / (24.0 - (SUNSET_H - SUNRISE_H))
		ang = PI + nt * PI
		elev = -sin(nt * PI) * 0.45
	var sky_pos := Vector3(cos(ang), 0.0, sin(ang)) * cos(elev) + Vector3.UP * sin(elev)
	_sun.basis = Basis.looking_at(-sky_pos, Vector3.UP)
	var e := _kf("sun_e")
	_sun.light_color = _kc("sun_c")
	_sun.light_energy = e
	var on := e > 0.005
	if _sun.visible != on:
		_sun.visible = on


## Moon: opposite phase — rises east at sunset, sets west at sunrise. Energy
## follows the star strength so it fades in/out with twilight (no popping).
func _update_moon(h: float) -> void:
	var nt := fposmod(h - SUNSET_H, 24.0) / (24.0 - (SUNSET_H - SUNRISE_H))
	var ang: float
	var elev: float
	if nt <= 1.0:
		ang = nt * PI
		elev = sin(nt * PI) * MAX_MOON_ELEV
	else:
		var dt := (nt - 1.0) / ((SUNSET_H - SUNRISE_H) / (24.0 - (SUNSET_H - SUNRISE_H)))
		ang = PI + dt * PI
		elev = -sin(clampf(dt, 0.0, 1.0) * PI) * 0.4
	var sky_pos := Vector3(cos(ang), 0.0, sin(ang)) * cos(elev) + Vector3.UP * sin(elev)
	_moon.basis = Basis.looking_at(-sky_pos, Vector3.UP)
	var e := _kf("stars") * MOON_ENERGY
	_moon.light_energy = e
	var on := e > 0.003
	if _moon.visible != on:
		_moon.visible = on
	# Keep a single shadow-casting directional light at a time.
	var moon_shadow := not _sun.visible
	if _moon.shadow_enabled != moon_shadow:
		_moon.shadow_enabled = moon_shadow


func _update_sky() -> void:
	var hor := _kc("hor")
	_sky_mat.sky_top_color = _kc("top")
	_sky_mat.sky_horizon_color = hor
	_sky_mat.ground_horizon_color = hor * 0.85
	_sky_mat.ground_bottom_color = _kc("gnd")
	var sky_e := _kf("sky_e")
	_sky_mat.sky_energy_multiplier = sky_e
	_sky_mat.ground_energy_multiplier = sky_e
	_env.ambient_light_color = _kc("amb")
	_env.fog_light_color = _kc("fog_c")
	_env.fog_density = _kf("fog_d")
	_env.fog_height_density = _kf("fog_hd")


func _update_stars() -> void:
	var s := _kf("stars")
	var on := s > 0.01
	if _stars.visible != on:
		_stars.visible = on
	if on:
		_stars.transparency = 1.0 - s
		_star_anchor.basis = Basis(_star_axis, _star_spin)
	var cam := get_viewport().get_camera_3d()
	if cam:
		_star_anchor.position = cam.global_position


# ----------------------------------------------------------------- keyframes
# Fields: sun_e energy, sun_c color, top/hor/gnd sky colors, amb ambient
# color (energy folded in), fog_c/fog_d/fog_hd fog color/density/height
# density, stars 0..1 strength (also drives moon), sky_e sky energy.

func _build_keyframes() -> void:
	# deep night (00:00) — near-black with a hint of blue; headlights rule
	_k(0.0, 0.0, Color(1.0, 0.5, 0.25),
			Color(0.010, 0.016, 0.038), Color(0.028, 0.040, 0.072), Color(0.010, 0.011, 0.016),
			Color(0.016, 0.022, 0.042),
			Color(0.012, 0.018, 0.034), 0.0006, 0.003, 1.0, 0.35)
	# hold deep night until just before first light
	_k(4.65, 0.0, Color(1.0, 0.5, 0.25),
			Color(0.010, 0.016, 0.038), Color(0.028, 0.040, 0.072), Color(0.010, 0.011, 0.016),
			Color(0.016, 0.022, 0.042),
			Color(0.012, 0.018, 0.034), 0.0006, 0.003, 1.0, 0.35)
	# first light — faint indigo-rose in the east, stars thinning
	_k(5.5, 0.0, Color(1.0, 0.42, 0.18),
			Color(0.022, 0.030, 0.070), Color(0.14, 0.080, 0.10), Color(0.020, 0.018, 0.024),
			Color(0.030, 0.034, 0.055),
			Color(0.070, 0.050, 0.080), 0.0014, 0.008, 0.65, 0.45)
	# sunrise — sun cracks the horizon, hot orange band, thick ground haze
	_k(6.1, 0.55, Color(1.0, 0.40, 0.16),
			Color(0.10, 0.14, 0.30), Color(0.96, 0.44, 0.20), Color(0.24, 0.15, 0.11),
			Color(0.14, 0.11, 0.12),
			Color(0.82, 0.50, 0.32), 0.0044, 0.020, 0.18, 0.70)
	# golden dawn — THE money shot: long warm light raking the dunes
	_k(7.2, 1.2, Color(1.0, 0.62, 0.30),
			Color(0.21, 0.33, 0.55), Color(1.0, 0.64, 0.36), Color(0.50, 0.38, 0.26),
			Color(0.22, 0.18, 0.16),
			Color(0.95, 0.70, 0.46), 0.0034, 0.012, 0.0, 0.90)
	# morning — haze burning off
	_k(9.5, 1.4, Color(1.0, 0.90, 0.74),
			Color(0.27, 0.47, 0.76), Color(0.80, 0.75, 0.62), Color(0.56, 0.48, 0.36),
			Color(0.34, 0.32, 0.29),
			Color(0.86, 0.79, 0.63), 0.0015, 0.0, 0.0, 1.0)
	# noon — bleached desert blue, pale dusty horizon haze
	_k(13.0, 1.55, Color(1.0, 0.97, 0.90),
			Color(0.30, 0.52, 0.83), Color(0.74, 0.75, 0.70), Color(0.62, 0.53, 0.40),
			Color(0.41, 0.40, 0.37),
			Color(0.82, 0.78, 0.68), 0.0011, 0.0, 0.0, 1.0)
	# afternoon — warming up again
	_k(17.0, 1.35, Color(1.0, 0.88, 0.68),
			Color(0.27, 0.45, 0.72), Color(0.80, 0.72, 0.56), Color(0.55, 0.46, 0.34),
			Color(0.33, 0.30, 0.26),
			Color(0.86, 0.76, 0.58), 0.0013, 0.0, 0.0, 1.0)
	# golden hour
	_k(18.9, 1.05, Color(1.0, 0.62, 0.28),
			Color(0.19, 0.28, 0.48), Color(0.98, 0.60, 0.28), Color(0.48, 0.34, 0.22),
			Color(0.24, 0.19, 0.15),
			Color(0.92, 0.62, 0.38), 0.0019, 0.004, 0.0, 0.90)
	# sunset — deep orange ember, first stars
	_k(19.9, 0.40, Color(1.0, 0.36, 0.13),
			Color(0.09, 0.10, 0.26), Color(0.85, 0.33, 0.17), Color(0.18, 0.12, 0.09),
			Color(0.10, 0.08, 0.10),
			Color(0.50, 0.26, 0.18), 0.0020, 0.006, 0.12, 0.65)
	# dusk — purple ember dies on the horizon
	_k(20.8, 0.0, Color(1.0, 0.40, 0.18),
			Color(0.028, 0.035, 0.090), Color(0.20, 0.090, 0.14), Color(0.035, 0.028, 0.040),
			Color(0.040, 0.038, 0.062),
			Color(0.050, 0.040, 0.075), 0.0011, 0.004, 0.55, 0.42)
	# full night
	_k(22.0, 0.0, Color(1.0, 0.5, 0.25),
			Color(0.010, 0.016, 0.038), Color(0.028, 0.040, 0.072), Color(0.010, 0.011, 0.016),
			Color(0.016, 0.022, 0.042),
			Color(0.012, 0.018, 0.034), 0.0006, 0.003, 1.0, 0.35)
	# wrap sentinel: 24:00 == 00:00
	var wrap := _keys[0].duplicate()
	wrap.h = 24.0
	_keys.append(wrap)


func _k(h: float, sun_e: float, sun_c: Color, top: Color, hor: Color, gnd: Color,
		amb: Color, fog_c: Color, fog_d: float, fog_hd: float,
		stars: float, sky_e: float) -> void:
	_keys.append({
		h = h, sun_e = sun_e, sun_c = sun_c, top = top, hor = hor, gnd = gnd,
		amb = amb, fog_c = fog_c, fog_d = fog_d, fog_hd = fog_hd,
		stars = stars, sky_e = sky_e,
	})


## Pick the surrounding pair of keyframes for hour `h` and the smoothed blend
## factor. Stored in members so the _kc/_kf getters allocate nothing.
func _sample(h: float) -> void:
	var n := _keys.size()
	for i in range(n - 1):
		if h < _keys[i + 1].h:
			_ka = _keys[i]
			_kb = _keys[i + 1]
			var span: float = _kb.h - _ka.h
			var t := clampf((h - _ka.h) / span, 0.0, 1.0)
			_kt = t * t * (3.0 - 2.0 * t)
			return
	_ka = _keys[n - 1]
	_kb = _ka
	_kt = 0.0


func _kc(field: String) -> Color:
	return (_ka[field] as Color).lerp(_kb[field], _kt)


func _kf(field: String) -> float:
	return lerpf(_ka[field], _kb[field], _kt)
