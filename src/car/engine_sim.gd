class_name EngineSim
extends RefCounted
## Semi-realistic drivetrain simulation. Owned by a Car; ticked every physics
## frame with the throttle input and the dictionary of installed parts.
##
## Reads/writes part conditions and fluids (oil burns and leaks, coolant
## boils off, the battery charges and drains, the air filter clogs with
## desert dust). Produces engine force for the VehicleBody3D plus rpm/heat
## telemetry for the dashboard and audio.

const IDLE_RPM := 850.0
const MAX_RPM := 6200.0
const BASE_FORCE := 4400.0
const AMBIENT := 26.0

var running := false
var rpm := 0.0
var heat := AMBIENT
var stall_reason := ""

# Telemetry for audio/VFX (consumers read and reset the counters they want).
var misfire_pulse := 0          # incremented on each misfire pop
var start_attempts := 0         # incremented on each crank attempt
var smoke := 0.0                # 0..1 engine bay smoke amount
var steam := 0.0                # 0..1 radiator steam amount
var gear := 1

var _crank_timer := 0.0
var _misfire_left := 0.0
var _rng := RandomNumberGenerator.new()

# Fake gearbox: rpm-per-(m/s) ratio for each gear.
# Shift points at 5400 rpm -> gear tops of roughly 20/34/52/72/97 km/h.
const GEAR_RATIOS := [950.0, 570.0, 372.0, 270.0, 200.0]


func _part(parts: Dictionary, id: String) -> CarPart:
	var p = parts.get(id)
	return p if is_instance_valid(p) else null


## Returns engine force (N). `speed` is forward speed in m/s (signed).
func tick(delta: float, throttle: float, parts: Dictionary, speed: float) -> float:
	var engine := _part(parts, "engine")
	var carb := _part(parts, "carburetor")
	var filter := _part(parts, "air_filter")
	var battery := _part(parts, "battery")
	var plugs := _part(parts, "spark_plugs")
	var pump := _part(parts, "fuel_pump")
	var radiator := _part(parts, "radiator")
	var alternator := _part(parts, "alternator")
	var tank := _part(parts, "fuel_tank")
	var muffler := _part(parts, "muffler")

	stall_reason = ""
	var abs_speed: float = absf(speed)

	# Leaks happen whether or not the engine runs.
	if radiator and radiator.condition < 40.0 and radiator.fluid > 0.0:
		radiator.fluid = maxf(radiator.fluid - (40.0 - radiator.condition) * 0.0004 * delta, 0.0)
	if tank and tank.condition < 50.0 and tank.fluid > 0.0:
		tank.fluid = maxf(tank.fluid - (50.0 - tank.condition) * 0.0018 * delta, 0.0)
	if engine and engine.condition < 45.0 and engine.fluid > 0.0:
		engine.fluid = maxf(engine.fluid - (45.0 - engine.condition) * 0.0003 * delta, 0.0)

	if not running:
		rpm = move_toward(rpm, 0.0, delta * 2200.0)
		heat = move_toward(heat, AMBIENT, delta * 0.8)
		smoke = move_toward(smoke, 0.0, delta * 0.3)
		steam = move_toward(steam, 0.0, delta * 0.3)
		return 0.0

	# --- Hard requirements while running ---
	if engine == null or engine.condition <= 0.0:
		_stall("engine gave out")
		return 0.0
	if tank == null or tank.fluid <= 0.0:
		_stall("out of fuel")
		return 0.0
	if pump == null or pump.condition <= 8.0:
		_stall("fuel pump dead")
		return 0.0
	if carb == null:
		_stall("no carburetor")
		return 0.0
	if plugs == null or plugs.condition <= 0.0:
		_stall("no spark")
		return 0.0

	var engine_c := engine.condition / 100.0
	var carb_c := carb.condition / 100.0
	var filter_c := filter.condition / 100.0 if filter else 0.0
	var plugs_c := plugs.condition / 100.0

	# --- Misfires (bad plugs / bad carb sputter) ---
	var misfire_prob := lerpf(0.5, 0.0, plugs_c) + lerpf(0.25, 0.0, carb_c)
	if _rng.randf() < misfire_prob * delta:
		_misfire_left = 0.22
		misfire_pulse += 1
	if carb.condition < 12.0 and _rng.randf() < 0.06 * delta:
		_stall("carburetor flooded")
		return 0.0
	var misfire_mult := 0.35 if _misfire_left > 0.0 else 1.0
	_misfire_left = maxf(_misfire_left - delta, 0.0)

	# --- Gearbox & rpm ---
	gear = 1
	for g in range(GEAR_RATIOS.size()):
		gear = g + 1
		if abs_speed * GEAR_RATIOS[g] < 5400.0:
			break
	var load_rpm: float = abs_speed * GEAR_RATIOS[gear - 1]
	var target_rpm: float = clampf(maxf(IDLE_RPM + throttle * 900.0, load_rpm), IDLE_RPM, MAX_RPM)
	rpm = lerpf(rpm, target_rpm * misfire_mult, 1.0 - pow(0.02, delta))

	# --- Power ---
	var power_mult := lerpf(0.22, 1.0, engine_c)
	power_mult *= lerpf(0.65, 1.0, carb_c)
	power_mult *= lerpf(0.7, 1.0, filter_c) if filter else 0.62   # no filter: dusty air, runs rough
	power_mult *= lerpf(0.85, 1.0, pump.condition / 100.0)
	if muffler == null or muffler.condition <= 15.0:
		power_mult *= 1.04                                        # straight pipe bonus
	if heat > 112.0:
		power_mult *= clampf(1.0 - (heat - 112.0) * 0.03, 0.3, 1.0)
	var force := throttle * BASE_FORCE * power_mult * misfire_mult
	if load_rpm > MAX_RPM:    # rev limiter caps top speed
		force *= clampf(1.0 - (load_rpm - MAX_RPM) / 500.0, 0.0, 1.0)

	# --- Fuel ---
	# ~1.3 L/km at cruise with a decent carb: a full 40 L tank is ~30 km,
	# so fuel stays a real concern between gas stations.
	var burn := (0.004 + 0.028 * throttle * (rpm / MAX_RPM)) * lerpf(1.8, 1.0, carb_c)
	tank.fluid = maxf(tank.fluid - burn * delta, 0.0)

	# --- Oil ---
	var oil := engine.fluid
	var oil_ok := oil > 0.4
	engine.fluid = maxf(engine.fluid - 0.00012 * delta * (rpm / 1000.0), 0.0)

	# --- Heat ---
	var cooling := 0.15
	if radiator:
		cooling = lerpf(0.18, 1.0, radiator.condition / 100.0)
		if radiator.fluid < 0.3:
			cooling *= 0.18
	var airflow := 1.0 + abs_speed * 0.025
	heat += delta * (3.0 + 16.0 * throttle * (rpm / MAX_RPM) + (0.0 if oil_ok else 9.0))
	heat -= delta * 14.0 * cooling * airflow * clampf((heat - AMBIENT) / 70.0, 0.0, 1.5)
	heat = maxf(heat, AMBIENT)
	if heat > 104.0 and radiator and radiator.fluid > 0.0:
		radiator.fluid = maxf(radiator.fluid - (heat - 104.0) * 0.004 * delta, 0.0)
		steam = clampf(steam + delta * 0.4, 0.0, 1.0)
	else:
		steam = move_toward(steam, 0.0, delta * 0.2)

	# --- Wear ---
	var wear_mult := 1.0 if oil_ok else 7.0
	if heat > 118.0:
		wear_mult += (heat - 118.0) * 0.25
	engine.wear(delta * 0.006 * (rpm / 3000.0) * wear_mult)
	plugs.wear(delta * 0.005 * (rpm / 3000.0))
	carb.wear(delta * 0.0035 * (rpm / 3000.0))
	if filter:
		filter.wear(delta * 0.010 * (abs_speed / 20.0))          # desert dust
	if muffler:
		muffler.wear(delta * 0.002)

	smoke = clampf((1.0 - engine_c) * 0.9 + (0.0 if oil_ok else 0.5), 0.0, 1.0)

	# --- Catastrophic overheat ---
	if heat > 132.0:
		engine.wear(8.0)
		_stall("overheated")
		return 0.0

	# --- Alternator charges battery ---
	if battery and alternator and alternator.condition > 20.0:
		battery.fluid = minf(battery.fluid + delta * lerpf(0.3, 1.4, alternator.condition / 100.0), 100.0)

	return force


## Hold-to-crank. Returns true the moment the engine catches.
func try_crank(delta: float, parts: Dictionary) -> bool:
	if running:
		return false
	var engine := _part(parts, "engine")
	var battery := _part(parts, "battery")
	var plugs := _part(parts, "spark_plugs")
	var pump := _part(parts, "fuel_pump")
	var tank := _part(parts, "fuel_tank")
	var carb := _part(parts, "carburetor")

	if battery == null or battery.fluid <= 3.0:
		stall_reason = "battery dead" if battery else "no battery"
		return false
	if engine == null or engine.condition <= 0.0:
		stall_reason = "engine seized" if engine else "no engine"
		return false

	battery.fluid = maxf(battery.fluid - 4.5 * delta, 0.0)
	rpm = 320.0 + sin(Time.get_ticks_msec() * 0.02) * 60.0

	_crank_timer += delta
	if _crank_timer < 0.45:
		return false
	_crank_timer = 0.0
	start_attempts += 1

	# No fuel reaching the carb -> it will never catch.
	if tank == null or tank.fluid <= 0.05 or pump == null or pump.condition <= 8.0 or carb == null:
		return false
	if plugs == null or plugs.condition <= 0.0:
		return false

	var chance := 0.2 + 0.45 * (engine.condition / 100.0) + 0.3 * (plugs.condition / 100.0)
	if _rng.randf() < chance:
		running = true
		rpm = 1150.0
		stall_reason = ""
		return true
	return false


func stop() -> void:
	running = false


func reset_crank() -> void:
	_crank_timer = 0.0


func _stall(reason: String) -> void:
	running = false
	stall_reason = reason
