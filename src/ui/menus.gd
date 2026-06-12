extends CanvasLayer
## Title splash, ESC pause menu and death screen. Runs while the tree is
## paused (PROCESS_MODE_ALWAYS). The splash never pauses the sim; the pause
## menu and death screen do. Restart reloads the current scene (Game state
## re-inits in main._ready).

const UI := preload("res://src/ui/ui_theme.gd")

const SPLASH_META := "ui_splash_seen"
const CONTROLS_TEXT := """W A S D ....... move / drive
SHIFT ......... sprint
SPACE ......... jump / handbrake
E ............. interact (hold to unbolt)
G ............. drop what you hold
C ............. hold: crank engine · tap: stop
F / H / R ..... headlights / horn / radio
Z ............. sleep (night or exhausted)
1 - 6 ......... pockets
LMB / RMB ..... use item / inspect
ESC ........... pause"""

var _boottest := false
var _splash: Control = null
var _blink: Label = null
var _splash_mouse_set := false

var _pause_root: Control = null
var _resume_btn: Button = null
var _pause_info: Label = null

var _death_root: Control = null
var _death_cause: Label = null
var _death_dist: Label = null
var _death_best: Label = null
var _death_record: Label = null
var _restart_btn: Button = null
var _pending_cause := ""

var _t := 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	_boottest = ("--boottest" in args) or ("--smoke" in args)

	_build_splash()
	_build_pause()
	_build_death()

	Bus.player_died.connect(_on_player_died)

	if _boottest or Game.has_meta(SPLASH_META):
		_splash.visible = false


func _process(delta: float) -> void:
	_t += delta
	if _splash.visible:
		# main.gd captures the mouse on boot; free it for "click to begin".
		if not _splash_mouse_set:
			_splash_mouse_set = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_blink.modulate.a = 0.55 + 0.45 * sin(_t * 4.0)


func _input(event: InputEvent) -> void:
	if _splash.visible:
		var clicked: bool = event is InputEventMouseButton and event.is_pressed()
		var keyed: bool = event is InputEventKey and event.is_pressed() \
				and ((event as InputEventKey).keycode == KEY_ENTER \
					or (event as InputEventKey).keycode == KEY_SPACE)
		if clicked or keyed:
			_dismiss_splash()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if _death_root.visible:
			return
		if Game.state == Game.State.PLAYING:
			_open_pause()
			get_viewport().set_input_as_handled()
		elif Game.state == Game.State.PAUSED:
			_resume()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ splash

func _build_splash() -> void:
	_splash = Control.new()
	_splash.name = "Splash"
	_splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_splash)

	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.02, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splash.add_child(shade)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.42
	box.anchor_bottom = 0.42
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_splash.add_child(box)

	var title := UI.label("THE LONG ROAD", 72, UI.AMBER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var rule := ColorRect.new()
	rule.color = Color(UI.EDGE_BRIGHT.r, UI.EDGE_BRIGHT.g, UI.EDGE_BRIGHT.b, 0.6)
	rule.custom_minimum_size = Vector2(460, 3)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)

	var sub := UI.label("an endless drive through nowhere in particular", 18, UI.INK_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var keys := UI.label(
			"WASD drive · E interact · C crank · F lights · G drop · Z sleep · 1-6 pockets · ESC pause",
			16, UI.INK)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(keys)

	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 18)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pad)

	_blink = UI.label("—  CLICK TO BEGIN  —", 22, UI.AMBER)
	_blink.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_blink)


func _dismiss_splash() -> void:
	_splash.visible = false
	Game.set_meta(SPLASH_META, true)
	if not _boottest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ pause

func _build_pause() -> void:
	_pause_root = Control.new()
	_pause_root.name = "PauseMenu"
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.visible = false
	add_child(_pause_root)

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.add_child(shade)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel(UI.BG_SOLID, UI.EDGE_BRIGHT, 3, 5, 26))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause_root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	var title := UI.label("PAUSED", 44, UI.AMBER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	_pause_info = UI.label("", 14, UI.INK_DIM)
	_pause_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_pause_info)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 26)
	v.add_child(cols)

	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 10)
	bcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cols.add_child(bcol)
	_resume_btn = UI.button("RESUME")
	_resume_btn.pressed.connect(_resume)
	bcol.add_child(_resume_btn)
	var restart := UI.button("RESTART RUN")
	restart.pressed.connect(_restart)
	bcol.add_child(restart)
	var quit := UI.button("QUIT")
	quit.pressed.connect(_quit)
	bcol.add_child(quit)

	var ref := PanelContainer.new()
	ref.add_theme_stylebox_override("panel", UI.panel(Color(0.05, 0.04, 0.03, 0.9), UI.EDGE, 2, 3, 14))
	cols.add_child(ref)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	ref.add_child(rv)
	rv.add_child(UI.label("· CONTROLS ·", 14, UI.INK_DIM))
	var ctl := UI.label(CONTROLS_TEXT, 15, UI.INK, false)
	ctl.add_theme_font_override("font", UI.mono())
	rv.add_child(ctl)


func _open_pause() -> void:
	get_tree().paused = true
	Game.state = Game.State.PAUSED
	_pause_info.text = "day %d  ·  %s m  ·  seed %d" % [
			Game.day, UI.group_int(int(Game.distance)), Game.world_seed]
	_pause_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume_btn.grab_focus()


func _resume() -> void:
	_pause_root.visible = false
	get_tree().paused = false
	Game.state = Game.State.PLAYING
	if not _boottest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ death

func _build_death() -> void:
	_death_root = Control.new()
	_death_root.name = "DeathScreen"
	_death_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_root.visible = false
	add_child(_death_root)

	var shade := ColorRect.new()
	shade.color = Color(0.12, 0.01, 0.01, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_death_root.add_child(shade)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
			UI.panel(UI.BG_SOLID, Color(0.7, 0.18, 0.12, 0.95), 3, 5, 28))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_death_root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var title := UI.label("YOU DIED", 64, UI.RED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	_death_cause = UI.label("", 20, UI.INK)
	_death_cause.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_cause)

	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 10)
	v.add_child(pad)

	_death_dist = UI.label("", 26, UI.AMBER)
	_death_dist.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_dist)

	_death_best = UI.label("", 17, UI.INK_DIM)
	_death_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_best)

	_death_record = UI.label("NEW BEST RUN", 18, UI.GREEN)
	_death_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_record)

	var flavor := UI.label("the road continues without you.", 14, UI.INK_DIM)
	flavor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(flavor)

	var pad2 := Control.new()
	pad2.custom_minimum_size = Vector2(0, 8)
	v.add_child(pad2)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 14)
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(brow)
	_restart_btn = UI.button("DRIVE AGAIN")
	_restart_btn.pressed.connect(_restart)
	brow.add_child(_restart_btn)
	var quit := UI.button("QUIT")
	quit.pressed.connect(_quit)
	brow.add_child(quit)


func _on_player_died(cause: String) -> void:
	if _death_root.visible:
		return
	_pending_cause = cause
	_pause_root.visible = false
	# Let the wreck settle for a beat before the overlay.
	var timer := get_tree().create_timer(1.2)
	timer.timeout.connect(_show_death)


func _show_death() -> void:
	if _death_root.visible or Game.state != Game.State.DEAD:
		return
	_death_cause.text = "— %s —" % _pending_cause
	_death_dist.text = "distance   %s m" % UI.group_int(int(Game.distance))
	_death_best.text = "best   %s m" % UI.group_int(int(Game.best_distance))
	_death_record.visible = Game.distance > 1.0 and Game.distance >= Game.best_distance - 0.5
	_death_root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_restart_btn.grab_focus()


# ------------------------------------------------------------------ flow

func _restart() -> void:
	get_tree().paused = false
	Game.state = Game.State.MENU
	Game.set_meta(SPLASH_META, true)
	get_tree().call_deferred("reload_current_scene")


func _quit() -> void:
	get_tree().quit()
