extends CanvasLayer
## In-game HUD: crosshair, prompt + hold progress, inspect panel, need bars,
## odometer + clock, toast queue, pockets bar + hands label, and the
## dashboard cluster while driving. All styled in code — no textures.
## Freezes under the pause menu (default pausable process mode) by design.

const UI := preload("res://src/ui/ui_theme.gd")

const TOAST_LIFE := 4.0
const TOAST_FADE := 0.45
const TOAST_MAX := 3
const STALL_SHOW := 3.0
const RPM_MAX := 6500.0
const RPM_REDLINE := 5400.0
const TEMP_LO := 20.0
const TEMP_HI := 140.0
const TEMP_RED := 110.0
const POCKET_SLOTS := 6

const SHORT_NAMES := {
	"water_bottle": "WATER",
	"soda_can": "SODA",
	"canned_food": "MEAT?",
	"jerky": "JERKY",
	"oil_can": "OIL",
	"bandage": "BANDAGE",
	"jerry_can": "JERRY",
	"coolant_jug": "COOLANT",
	"gnome": "GNOME",
}

var _root: Control = null
var _cross: Panel = null

var _prompt_panel: PanelContainer = null
var _prompt: Label = null
var _hold_bar: Dictionary = {}

var _inspect_panel: PanelContainer = null
var _inspect: Label = null

var _needs: Array = []                  # [{bar, label}]

var _odo: Label = null
var _clock: Label = null

var _toast_box: VBoxContainer = null
var _toasts: Array = []                 # [{node, t}]

var _hands_panel: PanelContainer = null
var _hands: Label = null
var _slots: Array = []                  # [{key, name, sub}]

var _dash: PanelContainer = null
var _speed: Label = null
var _gear: Label = null
var _rpm_bar: Dictionary = {}
var _fuel_bar: Dictionary = {}
var _fuel_val: Label = null
var _temp_bar: Dictionary = {}
var _temp_val: Label = null
var _batt: Label = null
var _lights: Label = null
var _engine_line: Label = null

var _stall_reason := ""
var _stall_t := 0.0
var _t := 0.0
var _slow_t := 0.0
var _last_odo := -1
var _last_clock := -1
var _last_speed := -999


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.name = "HUDRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_crosshair()
	_build_needs()
	_build_top()
	_build_toasts()
	_build_prompt()
	_build_inspect()
	_build_bottom()
	_build_dashboard()

	Bus.toast.connect(_on_toast)
	Bus.pockets_changed.connect(_refresh_pockets)
	Bus.car_stalled.connect(_on_stalled)
	_refresh_pockets()


# ------------------------------------------------------------------ builders

func _build_crosshair() -> void:
	_cross = Panel.new()
	_cross.anchor_left = 0.5
	_cross.anchor_right = 0.5
	_cross.anchor_top = 0.5
	_cross.anchor_bottom = 0.5
	_cross.offset_left = -3
	_cross.offset_right = 3
	_cross.offset_top = -3
	_cross.offset_bottom = 3
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.add_theme_stylebox_override("panel",
			UI.panel(Color(1, 1, 0.92, 0.8), Color(0, 0, 0, 0.6), 1, 3, 0))
	_root.add_child(_cross)


func _build_needs() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UI.panel(UI.BG, UI.EDGE, 2, 3, 8))
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 12
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)

	var cfgs := [
		["HP", Color(0.92, 0.32, 0.28)],
		["FOOD", Color(0.95, 0.62, 0.22)],
		["WATER", UI.BLUE],
		["REST", Color(0.72, 0.55, 0.92)],
	]
	for cfg in cfgs:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bar := _make_vbar(22.0, 116.0, cfg[1])
		col.add_child(bar["root"])
		var lab := UI.label(cfg[0], 12, UI.INK_DIM)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(lab)
		row.add_child(col)
		_needs.append({"bar": bar, "label": lab})


func _build_top() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UI.panel(UI.BG, UI.EDGE, 2, 3, 8))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_top = 10
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_END
	_root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	_odo = UI.label("0 m", 30, UI.AMBER)
	_odo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_odo)
	_clock = UI.label("DAY 1  ·  09:00", 14, UI.INK_DIM)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_clock)


func _build_toasts() -> void:
	_toast_box = VBoxContainer.new()
	_toast_box.add_theme_constant_override("separation", 6)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.anchor_top = 0.0
	_toast_box.anchor_bottom = 0.0
	_toast_box.offset_top = 88
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.grow_vertical = Control.GROW_DIRECTION_END
	_root.add_child(_toast_box)


func _build_prompt() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.74
	box.anchor_bottom = 0.74
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(box)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", UI.panel(UI.BG, UI.EDGE, 2, 3, 8))
	_prompt_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_prompt_panel)
	_prompt = UI.label("", 18, UI.INK)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt)

	_hold_bar = _make_hbar(280.0, 10.0, UI.AMBER)
	var hroot: Control = _hold_bar["root"]
	hroot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hroot.visible = false
	box.add_child(hroot)


func _build_inspect() -> void:
	_inspect_panel = PanelContainer.new()
	_inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspect_panel.add_theme_stylebox_override("panel", UI.panel(UI.BG, UI.EDGE, 2, 3, 10))
	_inspect_panel.anchor_left = 1.0
	_inspect_panel.anchor_right = 1.0
	_inspect_panel.anchor_top = 1.0
	_inspect_panel.anchor_bottom = 1.0
	_inspect_panel.offset_right = -14
	_inspect_panel.offset_bottom = -14
	_inspect_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_inspect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_inspect_panel.visible = false
	_root.add_child(_inspect_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspect_panel.add_child(v)
	var head := UI.label("· INSPECT ·", 12, UI.INK_DIM)
	v.add_child(head)
	_inspect = UI.label("", 15, UI.INK, false)
	_inspect.custom_minimum_size = Vector2(240, 0)
	_inspect.add_theme_font_override("font", UI.mono())
	v.add_child(_inspect)


func _build_bottom() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_bottom = -12
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(box)

	_hands_panel = PanelContainer.new()
	_hands_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hands_panel.add_theme_stylebox_override("panel",
			UI.panel(Color(0.09, 0.07, 0.05, 0.85), UI.EDGE_BRIGHT, 2, 3, 6))
	_hands_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hands_panel.visible = false
	box.add_child(_hands_panel)
	_hands = UI.label("", 15, UI.AMBER)
	_hands.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hands_panel.add_child(_hands)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)

	for i in range(POCKET_SLOTS):
		var slot := PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(108, 48)
		slot.add_theme_stylebox_override("panel", UI.panel(UI.BG, UI.EDGE, 2, 3, 6))
		row.add_child(slot)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(v)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		var key := UI.label(str(i + 1), 14, UI.AMBER)
		top.add_child(key)
		var nm := UI.label("—", 14, UI.INK_DIM)
		top.add_child(nm)
		var sub := UI.label("", 11, UI.INK_DIM)
		v.add_child(sub)
		_slots.append({"key": key, "name": nm, "sub": sub})


func _build_dashboard() -> void:
	_dash = PanelContainer.new()
	_dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash.add_theme_stylebox_override("panel",
			UI.panel(Color(0.06, 0.05, 0.04, 0.85), UI.EDGE, 3, 5, 12))
	_dash.anchor_left = 1.0
	_dash.anchor_right = 1.0
	_dash.anchor_top = 1.0
	_dash.anchor_bottom = 1.0
	_dash.offset_right = -14
	_dash.offset_bottom = -14
	_dash.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dash.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dash.visible = false
	_root.add_child(_dash)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash.add_child(v)

	# Speed + gear
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(srow)
	_speed = UI.label("0", 46, UI.INK)
	_speed.custom_minimum_size = Vector2(96, 0)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	srow.add_child(_speed)
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 0)
	scol.size_flags_vertical = Control.SIZE_SHRINK_END
	scol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srow.add_child(scol)
	scol.add_child(UI.label("km/h", 13, UI.INK_DIM))
	_gear = UI.label("GEAR –", 13, UI.AMBER)
	scol.add_child(_gear)

	# RPM bar with redline zone
	_rpm_bar = _make_hbar(228.0, 14.0, UI.AMBER, RPM_REDLINE / RPM_MAX)
	v.add_child(_rpm_bar["root"])

	# Fuel
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 8)
	frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(frow)
	var flab := UI.label("FUEL", 12, UI.INK_DIM)
	flab.custom_minimum_size = Vector2(40, 0)
	frow.add_child(flab)
	_fuel_bar = _make_hbar(118.0, 12.0, UI.GREEN)
	var fb: Control = _fuel_bar["root"]
	fb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frow.add_child(fb)
	_fuel_val = UI.label("0.0 L", 13, UI.INK)
	frow.add_child(_fuel_val)

	# Temp (red zone > 110 of 20..140)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(trow)
	var tlab := UI.label("TEMP", 12, UI.INK_DIM)
	tlab.custom_minimum_size = Vector2(40, 0)
	trow.add_child(tlab)
	_temp_bar = _make_hbar(118.0, 12.0, Color(0.95, 0.62, 0.22), (TEMP_RED - TEMP_LO) / (TEMP_HI - TEMP_LO))
	var tb: Control = _temp_bar["root"]
	tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trow.add_child(tb)
	_temp_val = UI.label("26°C", 13, UI.INK)
	trow.add_child(_temp_val)

	# Battery + lights
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(brow)
	_batt = UI.label("BATT --", 13, UI.INK_DIM)
	brow.add_child(_batt)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brow.add_child(spacer)
	_lights = UI.label("lights off", 13, UI.INK_DIM)
	brow.add_child(_lights)

	# Engine state line
	_engine_line = UI.label("hold C to start", 14, UI.AMBER)
	_engine_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_engine_line)


# ------------------------------------------------------------------ bar kit

func _make_hbar(w: float, h: float, color: Color, zone_from := -1.0) -> Dictionary:
	var root := Control.new()
	root.custom_minimum_size = Vector2(w, h)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", UI.panel(Color(0, 0, 0, 0.55), UI.EDGE, 1, 2, 0))
	root.add_child(bg)
	if zone_from >= 0.0:
		var zone := ColorRect.new()
		zone.color = Color(UI.RED.r, UI.RED.g, UI.RED.b, 0.32)
		zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zone.position = Vector2(2.0 + (w - 4.0) * zone_from, 2.0)
		zone.size = Vector2((w - 4.0) * (1.0 - zone_from), h - 4.0)
		root.add_child(zone)
	var fill := ColorRect.new()
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2(2, 2)
	fill.size = Vector2(0, h - 4.0)
	root.add_child(fill)
	return {"root": root, "fill": fill, "w": w - 4.0, "h": h - 4.0}


func _make_vbar(w: float, h: float, color: Color) -> Dictionary:
	var root := Control.new()
	root.custom_minimum_size = Vector2(w, h)
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", UI.panel(Color(0, 0, 0, 0.55), UI.EDGE, 1, 2, 0))
	root.add_child(bg)
	var fill := ColorRect.new()
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2(2, 2)
	fill.size = Vector2(w - 4.0, h - 4.0)
	root.add_child(fill)
	return {"root": root, "fill": fill, "w": w - 4.0, "h": h - 4.0}


func _set_hfill(bar: Dictionary, frac: float) -> void:
	var fill: ColorRect = bar["fill"]
	fill.size = Vector2(float(bar["w"]) * clampf(frac, 0.0, 1.0), float(bar["h"]))


func _set_vfill(bar: Dictionary, frac: float) -> void:
	var f := clampf(frac, 0.0, 1.0)
	var fill: ColorRect = bar["fill"]
	var h: float = bar["h"]
	fill.position = Vector2(2.0, 2.0 + h * (1.0 - f))
	fill.size = Vector2(float(bar["w"]), h * f)


# ------------------------------------------------------------------ updates

func _process(delta: float) -> void:
	_t += delta
	if Game.state == Game.State.DEAD:
		_root.visible = false
		return
	_root.visible = true
	_update_toasts(delta)

	var pl := Game.player as Player
	if pl == null:
		return
	_cross.visible = pl.mode == Player.PMode.WALKING
	_update_prompt(pl)
	_update_inspect(pl)
	_update_needs()
	_update_hands(pl)
	_update_dash(delta)

	_slow_t -= delta
	if _slow_t <= 0.0:
		_slow_t = 0.12
		_update_top()


func _update_prompt(pl: Player) -> void:
	var txt: String = pl.current_prompt
	_prompt_panel.visible = txt != ""
	if _prompt.text != txt:
		_prompt.text = txt
	var hroot: Control = _hold_bar["root"]
	var hp: float = pl.hold_progress
	hroot.visible = hp > 0.0
	if hp > 0.0:
		_set_hfill(_hold_bar, hp)


func _update_inspect(pl: Player) -> void:
	var txt: String = pl.inspect_text
	_inspect_panel.visible = txt != ""
	if txt != "" and _inspect.text != txt:
		_inspect.text = txt


func _update_needs() -> void:
	var vals := [Game.health, Game.hunger, Game.thirst, Game.fatigue]
	for i in range(4):
		var n: Dictionary = _needs[i]
		var bar: Dictionary = n["bar"]
		var lab: Label = n["label"]
		var fill: ColorRect = bar["fill"]
		_set_vfill(bar, vals[i] / 100.0)
		if vals[i] < 20.0:
			fill.modulate.a = 0.4 + 0.6 * (0.5 + 0.5 * sin(_t * 7.0))
			lab.add_theme_color_override("font_color", UI.RED)
		else:
			fill.modulate.a = 1.0
			lab.add_theme_color_override("font_color", UI.INK_DIM)


func _update_top() -> void:
	var m := int(Game.distance)
	if m != _last_odo:
		_last_odo = m
		_odo.text = UI.group_int(m) + " m"
	var minutes := int(Game.hour * 60.0)
	if minutes != _last_clock:
		_last_clock = minutes
		_clock.text = "DAY %d  ·  %02d:%02d" % [Game.day, int(Game.hour), minutes % 60]


func _update_hands(pl: Player) -> void:
	var h: Node = pl.hands
	if h == null or not is_instance_valid(h):
		_hands_panel.visible = false
		return
	_hands_panel.visible = true
	var txt := ""
	if h is CarPart:
		var p := h as CarPart
		txt = "%s [%d%%]" % [p.display_name(), int(p.condition)]
		if p.fluid_kind() == "charge":
			txt += "  chg %d%%" % int(p.fluid)
		elif p.fluid_kind() != "":
			txt += "  %.1f L" % p.fluid
	elif h is Item:
		var it := h as Item
		txt = it.display_name()
		if it.fluid_kind() != "":
			txt += "  %.1f L" % it.fluid
		elif it.charges > 1:
			txt += "  ×%d" % it.charges
	else:
		txt = str(h.name)
	txt = "IN HANDS:  %s   ·  G drop" % txt
	if _hands.text != txt:
		_hands.text = txt


func _refresh_pockets() -> void:
	var pl := Game.player as Player
	var pockets: Array = pl.pockets if pl else []
	for i in range(POCKET_SLOTS):
		var s: Dictionary = _slots[i]
		var nm: Label = s["name"]
		var sub: Label = s["sub"]
		if i < pockets.size():
			var entry: Dictionary = pockets[i]
			var id: String = entry["id"]
			nm.text = SHORT_NAMES.get(id, id.to_upper().substr(0, 8))
			nm.add_theme_color_override("font_color", UI.INK)
			var def := ItemsDB.get_def(id)
			if def.get("fluid", "") != "":
				sub.text = "%.1f L" % float(entry.get("fluid", 0.0))
			elif int(entry.get("charges", 0)) > 0:
				sub.text = "×%d" % int(entry["charges"])
			else:
				sub.text = ""
		else:
			nm.text = "—"
			nm.add_theme_color_override("font_color", UI.INK_DIM)
			sub.text = ""


func _update_dash(delta: float) -> void:
	var car := Game.current_car as Car
	_dash.visible = car != null
	if car == null:
		_stall_t = 0.0
		return
	_stall_t = maxf(_stall_t - delta, 0.0)
	var sim: EngineSim = car.sim

	# Speed
	var sp := int(round(car.speed_kmh()))
	if sp != _last_speed:
		_last_speed = sp
		_speed.text = str(sp)

	# RPM + gear
	_set_hfill(_rpm_bar, sim.rpm / RPM_MAX)
	var rfill: ColorRect = _rpm_bar["fill"]
	rfill.color = UI.RED if sim.rpm > RPM_REDLINE else UI.AMBER
	var gtxt := ("GEAR %d" % sim.gear) if sim.running else "GEAR –"
	if _gear.text != gtxt:
		_gear.text = gtxt

	# Fuel
	var tank := car.get_part("fuel_tank")
	var fuel := car.fuel_amount()
	var cap: float = tank.fluid_cap() if tank else 40.0
	_set_hfill(_fuel_bar, fuel / maxf(cap, 0.1))
	var ftxt := ("%.1f L" % fuel) if tank else "NO TANK"
	if _fuel_val.text != ftxt:
		_fuel_val.text = ftxt
	if tank == null or fuel < 4.0:
		_fuel_val.add_theme_color_override("font_color",
				UI.RED if fmod(_t, 0.8) < 0.4 else UI.INK_DIM)
		var ffill: ColorRect = _fuel_bar["fill"]
		ffill.color = UI.RED
	else:
		_fuel_val.add_theme_color_override("font_color", UI.INK)
		var ffill2: ColorRect = _fuel_bar["fill"]
		ffill2.color = UI.GREEN

	# Temp
	var heat: float = sim.heat
	_set_hfill(_temp_bar, (heat - TEMP_LO) / (TEMP_HI - TEMP_LO))
	var tfill: ColorRect = _temp_bar["fill"]
	tfill.color = UI.RED if heat > TEMP_RED else Color(0.95, 0.62, 0.22)
	var ttxt := "%d°C" % int(heat)
	if _temp_val.text != ttxt:
		_temp_val.text = ttxt
	_temp_val.add_theme_color_override("font_color",
			UI.RED if heat > TEMP_RED else UI.INK)

	# Battery + lights
	var batt := car.get_part("battery")
	var btxt := ("BATT %d%%" % int(batt.fluid)) if batt else "NO BATT"
	if _batt.text != btxt:
		_batt.text = btxt
	_batt.add_theme_color_override("font_color",
			UI.RED if (batt == null or batt.fluid < 15.0) else UI.INK_DIM)
	var ltxt := "LIGHTS ON" if car.lights_on else "lights off"
	if _lights.text != ltxt:
		_lights.text = ltxt
	_lights.add_theme_color_override("font_color",
			UI.AMBER if car.lights_on else UI.INK_DIM)

	# Engine state line
	var line := ""
	var col := UI.INK_DIM
	_engine_line.modulate.a = 1.0
	if sim.running:
		if heat > TEMP_RED:
			line = "!! OVERHEATING !!"
			col = UI.RED
			_engine_line.modulate.a = 0.5 + 0.5 * (0.5 + 0.5 * sin(_t * 9.0))
		else:
			line = "engine running"
			col = UI.GREEN
	elif _stall_t > 0.0:
		line = "× " + _stall_reason
		col = UI.RED
	elif sim.rpm > 100.0:
		line = "cranking" + ".".repeat(1 + int(_t * 4.0) % 3)
		col = UI.AMBER
	else:
		var blocker := _crank_blocker(car)
		if blocker != "":
			line = blocker
			col = UI.RED
		else:
			line = "hold C to start"
			col = UI.AMBER
			_engine_line.modulate.a = 0.65 + 0.35 * sin(_t * 3.0)
	if _engine_line.text != line:
		_engine_line.text = line
	_engine_line.add_theme_color_override("font_color", col)


## Mirrors the crank preconditions the sim checks but never broadcasts.
func _crank_blocker(car: Car) -> String:
	var batt := car.get_part("battery")
	if batt == null:
		return "no battery"
	if batt.fluid <= 3.0:
		return "battery dead"
	var eng := car.get_part("engine")
	if eng == null:
		return "no engine"
	if eng.condition <= 0.0:
		return "engine seized"
	return ""


# ------------------------------------------------------------------ signals

func _on_toast(text: String) -> void:
	if _toast_box == null:
		return
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UI.panel(UI.BG, UI.EDGE, 2, 3, 8))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := UI.label(text, 16, UI.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	_toast_box.add_child(p)
	_toasts.append({"node": p, "t": 0.0})
	# Over capacity: push the oldest live ones straight into fade-out.
	var extra := _toasts.size() - TOAST_MAX
	for i in range(extra):
		var e: Dictionary = _toasts[i]
		if float(e["t"]) < TOAST_LIFE:
			e["t"] = TOAST_LIFE


func _update_toasts(delta: float) -> void:
	for i in range(_toasts.size() - 1, -1, -1):
		var e: Dictionary = _toasts[i]
		e["t"] = float(e["t"]) + delta
		var node: Control = e["node"]
		if float(e["t"]) >= TOAST_LIFE + TOAST_FADE:
			node.queue_free()
			_toasts.remove_at(i)
		elif float(e["t"]) >= TOAST_LIFE:
			node.modulate.a = 1.0 - (float(e["t"]) - TOAST_LIFE) / TOAST_FADE


func _on_stalled(car: Node, reason: String) -> void:
	if car != Game.current_car or reason == "engine off":
		return
	_stall_reason = reason
	_stall_t = STALL_SHOW
