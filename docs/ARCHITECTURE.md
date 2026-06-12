# THE LONG ROAD — Architecture & Module Contracts

A The-Long-Drive-like endless desert driving survival game. Godot 4.6, 100%
procedural (no asset files — all meshes/materials/audio built in GDScript).

## Hard rules for module authors

1. **Never use `class_name` in new files.** The script class cache is not
   regenerated during parallel work. Reference your own files with
   `preload("res://src/...")`. Core classes (list below) ARE in the cache and
   can be referenced by name.
2. **Only create/edit files you own** (ownership list below). Never touch
   core files, `main.gd`, or another module's directory.
3. GDScript with TABS for indentation. Match the style of existing code.
4. Your module is a `Node` (or `Node3D`) instantiated by `main.gd` via
   `load(path).new()` — must work with zero constructor args and build
   everything in `_ready()`. It is added as a child of the Main scene
   (`get_tree().current_scene` is Main, a Node3D).
5. Validate with: `godot --headless -- --boottest --seed=7` from the project
   root (add `2>&1`, look for `SCRIPT ERROR` and `BOOTTEST OK`). Other agents
   work in parallel in this same checkout: **ignore errors that point at files
   you don't own**, and never run `--import` (races the shared cache; it is
   also unnecessary because you must not use class_name).
6. Performance target: 60 fps on Apple Silicon. Use MultiMesh for repeated
   props, keep collision shapes primitive, prefer few draw calls.
7. The game must keep working headless (no rendering / no audio device).

## World conventions

- Travel direction is **-Z** ("north"). Score = `-position.z` meters.
- Y up, ground near y=0. Sun from the east at dawn.
- Physics layers: 1 world/terrain, 2 car, 3 items/parts, 4 player,
  5 interact-only (ray-cast targets, mask 0), 6 debris.
- The player interaction ray has mask `layers 3+5`, length 3.2 m.

## Core API (already built, in the class cache — call freely)

### Autoload `Game`
`Game.state` (Game.State.MENU/PLAYING/DEAD/PAUSED), `health/hunger/thirst/
fatigue` (0..100), `hour` (0..24 float), `day`, `distance` (m), `best_distance`,
`world_seed`, `rng` (seeded RNG — use for anything that should be
reproducible), `player` (Player), `current_car` (Car or null),
`is_night()`, `damage_player(amount, cause)`, `eat(food, water)`,
`sleep_until_dawn()`, `Game.DAY_LENGTH_SEC` (960).

### Autoload `Bus` — signals
`part_installed(car, part)`, `part_removed(car, part)`,
`part_torn_off(car, part)`, `part_broke(car, part_id)`,
`car_crashed(car, impulse: float, pos)`, `car_started(car)`,
`car_stalled(car, reason: String)`, `car_horn(car)`,
`player_entered_car(car)`, `player_exited_car(car)`, `player_died(cause)`,
`player_slept()`, `item_consumed(item_id)`, `hands_changed(item)`,
`pockets_changed()`, `run_started()`, `distance_milestone(meters: int)`,
`hour_changed(hour)`, `ufo_sighted()`, `toast(text)` — emit `Bus.toast.emit()`
for HUD one-liners.

### `Palette` / `MeshLib` (static)
`Palette.mat(color, metallic=0, roughness=0.9)`, `Palette.glow_mat(color,
energy)`, color constants (SAND, ASPHALT, RUST, CONCRETE, BRICK, WOOD, ...,
CAR_COLORS). `MeshLib.box(size, color, pos, parent, metallic=0, rough=0.9)`,
`.cyl(radius, height, ...)`, `.sphere(r, ...)`, `.glow_box(...)`,
`.static_box(size, pos, parent)` (StaticBody3D layer 1), `.col_box(size,
pos=0)`, `.col_sphere(r)`, `.text3d(text, size_pt, color, pos, parent)`.

### `Car` (VehicleBody3D, group `"cars"`)
Telemetry: `speed_kmh()`, `forward_speed()` (m/s), `fuel_amount()`,
`car_name`, `paint`, `lights_on`, `has_driver`, `installed_wheel_count()`,
`parts_summary()` -> `[{slot, name, cond(-1 if empty)}]`,
`get_part(slot_id) -> CarPart|null`, `sim` (EngineSim: `running`, `rpm`,
`heat` °C, `gear`, `smoke` 0..1, `steam` 0..1, `misfire_pulse` (int counter),
`start_attempts` (int counter), `stall_reason`).
Slot ids: engine, carburetor, air_filter, battery, spark_plugs, fuel_pump,
radiator, alternator, fuel_tank, muffler, wheel_fl/fr/rl/rr,
headlight_l/r, door_l/r, hood, bumper_f/r.
Mutation: `add_fuel(liters) -> poured`. Build cars only via
`CarFactory.build(style, paint, parts_cfg, rng)` with style `"sedan"|"pickup"`,
`CarFactory.derelict_config(rng, quality 0..1)`, `CarFactory.random_paint(rng)`.
Add to tree then set `global_position` (y ≈ ground+0.8) and `rotation`.

### `CarPart` / `Item` (RigidBody3D)
`CarPart.create(part_id, condition, fluid=-1, paint)`;
`Item.create(item_id, fluid=-1)` then `add_child` + position. Item ids:
jerry_can, water_bottle, soda_can, canned_food, jerky, oil_can, coolant_jug,
bandage, gnome. Part ids: see slots (door/headlight/bumper/wheel generic).
Part fields: `condition` 0..100, `fluid`, `display_name()`. `PartsDB.DEFS`
has `rarity` weights for loot tables.

### `InteractZone` (StaticBody3D, layer 5)
`InteractZone.create(kind, size, pos, label, parent, owner_node=null)`;
set `.label_provider: Callable`, `.on_tap: Callable(player)`,
`.on_hold: Callable(player)` + `.hold_seconds`. Kinds the player already
understands: `"fuel_cap"`, `"fuel_pump"` (owner_node must implement
`draw_fuel(liters) -> float` actually drawn). New kinds are fine for
tap/hold custom actions (e.g. `"bed"`).

### `Player` (CharacterBody3D)
`player.current_prompt`, `inspect_text`, `hold_progress` (HUD reads these),
`pockets` (Array of `{id, charges, fluid}`), `hands` (CarPart|Item|null),
`mode` (0 walking, 1 seated), `camera`, `pick_up_item(item)`,
`take_in_hands(node)`.

## Module ownership & specs

`main.gd` auto-loads these paths if they exist (in this order):

| module | path (owns whole dir) | spec |
|---|---|---|
| world | `src/world/world_streamer.gd` (+ anything in `src/world/` EXCEPT `structures.gd`, `pump.gd`) | see WORLD |
| structures | `src/world/structures.gd`, `src/world/pump.gd`, `src/world/loot.gd` | see STRUCTURES |
| daynight | `src/env/day_night.gd` (+ `src/env/`) | see DAYNIGHT |
| hud+menus | `src/ui/hud.gd`, `src/ui/menus.gd` (+ `src/ui/`) | see UI |
| audio | `src/audio/audio_director.gd` (+ `src/audio/`) | see AUDIO |
| events | `src/events/director.gd` (+ `src/events/`) | see EVENTS |

When a module is missing, `main.gd` falls back to a placeholder (flat ground,
static sun, debug HUD). Your module REPLACES the fallback automatically.

### WORLD — endless terrain streamer
- Road centerline: `road_x(z) = 18.0 * sin(z * 0.004) + 30.0 * sin(z * 0.0013)`
  — expose exactly this as a static-style helper on the streamer. Asphalt
  ~9 m wide, dashed center line, occasional cracked shoulder detail.
- Chunks 160 m long (z), ≥ 360 m wide, ~4 m grid. FastNoiseLite dunes
  (seed from `Game.world_seed`), terrain flattened to road height within
  ±10 m of centerline (smooth falloff to ±25 m). ArrayMesh + trimesh
  collision (layer 1). Build 5 chunks ahead of the player, free 2+ behind.
  Initial chunks must exist synchronously in `_ready()` (player spawns at
  z≈-4 immediately). Both directions: a couple of chunks south of start too.
- Props per chunk via MultiMesh: cacti, rocks (big ones get StaticBody),
  dry brush, telegraph poles following the road every ~40 m with sagging
  wire impression (thin boxes ok). Sand stripes/variation via vertex color
  or second material — keep cheap.
- Derelict cars: every 350–800 m (rng), on the shoulder or buried-ish in
  sand, random yaw; `CarFactory.build` with `derelict_config(rng,
  quality rng 0.2..0.9)`, style random. Track them; despawn when > 400 m
  behind the player UNLESS `has_driver` or `== Game.current_car` or within
  60 m of player. Cap ~7 live derelicts.
- Loose roadside loot: occasional single Item on the shoulder (water/soda/
  jerky/oil), plus rare lone CarPart.
- Structures: if `res://src/world/structures.gd` exists, every 250–700 m
  pick by its `kinds()` weights and place via its `build(id, rng)` beside
  the road: origin on flattened pad at `road_x(z) ± rng(16..26)`, structure
  local **-X faces the road** (rotate accordingly + flatten terrain pad to
  road height around it, radius ~16 m). Handle the file being absent.
- Keep streaming work per frame bounded (one chunk build per frame is fine).

### STRUCTURES — buildings, loot, weirdness (registry consumed by WORLD)
File `src/world/structures.gd` (NO class_name), static funcs:
- `static func kinds() -> Array` of `{ "id": String, "weight": float }`.
  Include at least: gas_station (w 3), house (3), garage (2.5), motel (1.5),
  diner (1.5), billboard (4), crate_drop (2), attraction (1).
- `static func build(id: String, rng: RandomNumberGenerator) -> Node3D`:
  fully built structure: meshes (MeshLib/Palette), StaticBody3D collision
  (layer 1, use `MeshLib.static_box`), loot placed (`Item.create`,
  `CarPart.create` — add as children, position y +0.5 above floor, they are
  rigid bodies and settle), InteractZones where relevant. Footprint ≤ 30×30 m,
  origin at ground center, door/forecourt side toward local -X.
- Gas station: canopy + 2 pumps. Pump = visual + `src/world/pump.gd` script
  node with `var stock: float` (rng 15–80 L, sometimes 0 — dry pump) and
  `func draw_fuel(liters: float) -> float`; InteractZone kind `"fuel_pump"`,
  `owner_node` = pump node, label shows remaining stock (label_provider).
  Small shop with snack/soda/oil loot.
- House/motel: bed → InteractZone kind `"bed"`, on_tap: if `Game.is_night()
  or Game.fatigue < 35` → `Game.sleep_until_dawn()` + toast, else toast
  "not tired". Food/water/bandage loot, occasional part.
- Garage: 1–3 random parts (weight by `PartsDB.DEFS[id].rarity`, condition
  rng 30–95), oil/coolant, workbench, sometimes a derelict-quality car
  inside (via CarFactory).
- Billboard: tall sign with `Label3D` — funny/unsettling line from a ≥25
  entry pool ("LAST GAS BEFORE THE NEXT GAS", "THE END IS NEAR (47 km)",
  ...) seeded by rng.
- Attraction (rare): WORLD'S LARGEST TIRE / giant gnome / dinosaur statue /
  crashed UFO husk etc. — big silly landmark, small loot, maybe a gnome item.
- crate_drop: lone wooden crate or wrecked trailer with 2–4 random items.
- Loot helper in `src/world/loot.gd` (no class_name) so tables live in one
  place. Variety/condition scale slightly with distance (use pos via rng arg
  only — keep signature; randomness is fine).

### DAYNIGHT — `src/env/day_night.gd`
Owns DirectionalLight3D sun + faint moon light + WorldEnvironment (procedural
sky, fog, filmic tonemap) and updates from `Game.hour` every frame: sun
elevation/azimuth (east 6h → west 20h), warm dawn/dusk horizon tints, real
darkness at night (headlights must matter: night ambient very low), stars at
night (cheap: emissive point sprites or sky energy trick), gentle fog 
(denser at dawn). Desert palette by day. No per-frame allocations.

### UI — `src/ui/hud.gd` + `src/ui/menus.gd`
Style: chunky retro terminal-ish, dark translucent panels, default font, big
readable text. NO textures.
- hud.gd (CanvasLayer): crosshair dot; bottom-center prompt =
  `Game.player.current_prompt` + hold progress bar (`hold_progress`);
  right-bottom inspect panel (`inspect_text`, monospace-ish); left: vertical
  need bars HP/FOOD/WATER/REST with labels, flash when < 20; top-center:
  distance odometer "12 345 m" + day/clock; toast queue (Bus.toast, stack up
  to 3, fade after 4 s); pockets bar bottom (6 slots, name + charges, keys
  1-6); hands label above pockets. Dashboard cluster (only when
  `Game.current_car`): speed km/h big, rpm bar with redline, gear, fuel
  gauge (L + bar), temp gauge (red zone > 110), battery %, lights icon,
  engine state line (stall reason via `Bus.car_stalled` shown 3 s, crank
  hint when off: "hold C to start"). Process mode: works while tree paused
  is NOT required (HUD can freeze under pause menu).
- menus.gd (CanvasLayer, `process_mode = PROCESS_MODE_ALWAYS`): title splash
  on boot (game name + "WASD drive · E interact · ... " + "click to begin",
  waits for click, captures mouse, doesn't pause the sim — keep it light);
  ESC pause menu (get_tree().paused, mouse visible, Game.state PAUSED ↔
  PLAYING; resume / restart / quit buttons + controls reference); death
  screen on `Bus.player_died` (cause, run distance, best distance, restart
  button). Restart = unpause + `get_tree().reload_current_scene()` (Game
  re-inits in main._ready). Don't capture the mouse in `--boottest` runs
  (check `"--boottest" in OS.get_cmdline_user_args()`).

### AUDIO — `src/audio/audio_director.gd`
All sound synthesized at runtime (AudioStreamGenerator and/or
AudioStreamWAV built from PackedByteArray at startup). Must no-op cleanly
headless (no audio device → keep code guarded; never crash).
- Engine loop for `Game.current_car` (when `sim.running`): layered low
  saw/sine at f ≈ 30 + rpm/45 Hz + noise, louder with rpm; misfire pops via
  `sim.misfire_pulse` counter delta; cranking sound when `not running and
  rpm > 100` (rhythmic whirr); idle lumpiness when engine condition poor.
- One-shots via Bus: crash bangs scaled by impulse, metallic clunks on
  part_installed/removed, bouncing clatter on part_torn_off, horn
  (car_horn — two-tone, can hold? simple 0.7 s honk fine), start cough on
  car_started, death sting, milestone chime, toast blip (subtle).
- Ambience: wind loop (filtered noise) scaling with speed; crickets at
  night (Game.is_night()), sparse.
- Radio: when seated and `Input.is_action_just_pressed("radio")` cycle:
  OFF → static → "Numbers" (eerie beeps + spoken-ish tones) → "Desert FM"
  (procedural lo-fi chiptune loop, simple chord pattern, seeded) → OFF.
  Toast the station name. Needs battery with charge > 1 (else toast "radio
  needs battery").
- Keep total CPU light: one or two generator streams + pre-baked WAVs.

### EVENTS — `src/events/director.gd`
Spice. Runs timers/rng off `Game.rng`-independent RNG (its own, seeded from
world_seed + 7).
- Tumbleweeds: every 20–60 s near the player, a light rigid body (sphere
  collider + scraggly ball visual, layer 6 mask world|car) rolls across the
  road with the wind; despawns after 30 s or 150 m. Bounces off cars — fun.
- UFO (night, ~once per night, 40%): glowing disc + green SpotLight beam
  sweeps overhead along the road for ~20 s with wobble; `Bus.ufo_sighted`;
  20% chance it drops a random GOOD CarPart (cond 70–95) on the shoulder
  with a soft glow marker that fades after pickup proximity. Toast something
  dry ("you are being evaluated").
- The Hitchhiker (rare, ~every 5–8 km, 30%): mannequin silhouette on the
  shoulder ahead; if player stops within 25 m, it stays until not in any
  camera frustum + 2 s, then vanishes (toast: "they had somewhere to be").
  Never hostile. Slightly off proportions.
- Distance milestones (Bus.distance_milestone): dry one-liner toasts from a
  pool ("1 km: the odometer rolls.", "5000 m. nothing is wrong.").
- Rare daytime mirage: shimmering fake gas station billboard that fades
  when approached < 60 m (cheap: transparent mesh + fade). Optional.

## Testing

- `godot --headless -- --boottest --seed=7` → expect `BOOTTEST OK`, no
  `SCRIPT ERROR` lines that reference YOUR files.
- `godot --headless -- --smoke` → core regression (don't break it).
