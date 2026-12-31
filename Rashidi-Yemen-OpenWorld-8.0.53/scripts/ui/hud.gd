extends CanvasLayer

const ConstructionSiteScript = preload("res://scripts/world/construction_site.gd")

var player: PlayerController = null

# Top HUD
var _lbl_blue: Label
var _lbl_red: Label
var _score_labels: Dictionary = {}
var _lbl_timer: Label
var _lbl_fps: Label
var _lbl_streak: Label
var _streak_timer: float = 0.0
var _lbl_killfeed: Label
var _feed_entries: Array = []

# Bottom slim combat stats bar (hidden when driving)
var _stats_box: PanelContainer
var _hp_bar: ProgressBar
var _armor_bar: ProgressBar
var _energy_bar: ProgressBar
var _lbl_hp: Label
var _lbl_armor: Label
var _lbl_ammo_top: Label
var _weapon_btn: HudIconButton
var _weapon_wheel: Control
var _wheel_weapon_btns: Array[HudIconButton] = []
var _current_weapon_idx: int = 4

# Vehicle dashboard (slim, pinned flush to bottom)
var _veh_dash: PanelContainer
var _lbl_speed: Label
var _veh_hp_bar: ProgressBar
var _veh_fuel_bar: ProgressBar
var _veh_cam_btn: HudIconButton
var _veh_steer_toggle_btn: HudIconButton
var _veh_reverse_btn: HudIconButton
var _steer_wheel: SteeringWheelControl
var _steer_arrows_group: Control
var _settings_steer_btn: Button

# Bag & survival
var _bag_panel: PanelContainer
var _hydration_bar: ProgressBar
var _hunger_bar: ProgressBar
var _lbl_survival: Label
var _bag_btn_labels: Dictionary = {}
var _lbl_bleed: Label
var _is_bleeding: bool = false

# Crosshair / hit marker / reload / scope / vignette
var _crosshair: Control
var _hit_marker: Control
var _reload_bar: ProgressBar
var _sniper_scope: Control
var _dmg_vignette: ColorRect

# Control groups & context icon buttons
var _foot_group: Control
var _veh_group: Control
var _passenger_group: Control
var _passenger_hidden_controls: Array[Control] = []
var _btn_request_drive: TapButton
var _swap_pending: bool = false
var _swap_pending_timer: float = 0.0
var _was_in_vehicle_seat: int = -1
var _btn_enter: HudIconButton
var _btn_door: HudIconButton
var _btn_talk: HudIconButton
var _btn_bomb: HudIconButton
var _btn_bandage: HudIconButton
var _btn_grenade: HudIconButton
var _btn_pause: HudIconButton
var _btn_shop_open: HudIconButton
var _pause_panel: PanelContainer
var _pause_backdrop: ColorRect
var _pause_stats_lbl: Label
var _is_leaving_to_menu: bool = false
var _end_panel: PanelContainer
var _end_label: Label
var _minimap: Control

# Touch tracking (Joystick)
var _joy_base: JoystickVisual
var _joy_knob: Panel
var _joy_touch_id: int = -1
var _joy_center: Vector2 = Vector2.ZERO
const JOY_RADIUS := 75.0
const JOY_DEADZONE := 0.12
var _was_in_vehicle := false
const BUTTON_SCALE := 1.18
var _joy_size: float = 220.0
var _knob_size: float = 84.0
var _knob_home: Vector2 = Vector2(68.0, 68.0)

var _current_hp: int = 100
var _current_energy: int = 100
var _fatigue_pulse: float = 0.0
var _look_touch_id: int = -1
var _steer_left_held: bool = false
var _steer_right_held: bool = false
var _gas_held: bool = false
var _brake_held: bool = false
var _last_look_pos: Vector2 = Vector2.ZERO
var _hit_timer: float = 0.0
var _dmg_timer: float = 0.0
var _fps_accum: float = 0.0
var _minimap_timer: float = 0.0

# Economy / Shop
var _money_label: Label = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _shop_panel: PanelContainer = null
var _shop_weapons_box: VBoxContainer = null
var _shop_build_box: VBoxContainer = null
var _shop_tab_weapons: Button = null
var _shop_tab_build: Button = null
var _shop_money_label: Label = null
var _shop_paused: bool = false

# ==============================================================================
# Strict fixed-rect placement helper: ALWAYS sets all 4 offsets so Godot 4
# never stretches anchored controls to the edge of the screen.
# ==============================================================================
func _place_fixed(ctrl: Control, ax: float, ay: float, ox: float, oy: float, w: float, h: float) -> void:
	var is_button: bool = ctrl is HudIconButton
	var is_stick: bool = ctrl is JoystickVisual
	if is_button or is_stick:
		if not ctrl.has_meta("layout_key"):
			var kind: String = "stick" if is_stick else str(ctrl.get("icon_kind"))
			ctrl.set_meta("layout_key", "%s_%d_%d_%d_%d" % [kind, int(ax * 10.0), int(ay * 10.0), int(ox), int(oy)])
			ctrl.set_meta("layout_args", [ax, ay, ox, oy, w, h])
	# أزرار أسفل الشاشة أكبر بنسبة 18% مع بقاء ترتيبها
	if ay == 1.0 and ctrl is HudIconButton:
		ox *= BUTTON_SCALE
		oy *= BUTTON_SCALE
		w *= BUTTON_SCALE
		h *= BUTTON_SCALE
	ctrl.anchor_left = ax
	ctrl.anchor_right = ax
	ctrl.anchor_top = ay
	ctrl.anchor_bottom = ay
	ctrl.offset_left = ox
	ctrl.offset_top = oy
	ctrl.offset_right = ox + w
	ctrl.offset_bottom = oy + h
	ctrl.custom_minimum_size = Vector2(w, h)
	if is_button or is_stick:
		_apply_user_layout(ctrl, ox, oy, w, h, is_stick)

# تعديلات المستخدم: الحجم حول مركز الزر ثم الإزاحة
func _apply_user_layout(ctrl: Control, ox: float, oy: float, w: float, h: float, is_stick: bool) -> void:
	var key: String = ctrl.get_meta("layout_key")
	var factor: float = ControlSettings.button_scale(key)
	var shift: Vector2 = ControlSettings.button_offset(key)
	var left: float = ox - (w * factor - w) * 0.5 + shift.x
	var top: float = oy - (h * factor - h) * 0.5 + shift.y
	# العصا تُكبَّر بالمقياس حتى تبقى الكرة في مكانها داخلها
	var width: float = w if is_stick else w * factor
	var height: float = h if is_stick else h * factor
	if is_stick:
		ctrl.scale = Vector2(factor, factor)
	ctrl.offset_left = left
	ctrl.offset_top = top
	ctrl.offset_right = left + width
	ctrl.offset_bottom = top + height
	ctrl.custom_minimum_size = Vector2(width, height)

func reapply_layout(ctrl: Control) -> void:
	var args: Array = ctrl.get_meta("layout_args")
	_place_fixed(ctrl, args[0], args[1], args[2], args[3], args[4], args[5])

func _open_layout_editor() -> void:
	if _pause_panel:
		_pause_panel.visible = false
	if _pause_backdrop:
		_pause_backdrop.visible = false
	release_touches()
	var editor := HudLayoutEditor.new()
	editor.hud = self
	editor.closed.connect(func():
		if is_instance_valid(_pause_panel):
			_pause_panel.visible = true
		if is_instance_valid(_pause_backdrop):
			_pause_backdrop.visible = true
		get_tree().paused = true
	)
	add_child(editor)

func _make_icon_btn(kind: String, size_px: float, accent: Color = Color(1.0, 1.0, 1.0, 0.94), bg: Color = Color(0.05, 0.07, 0.11, 0.42), ring: Color = Color(1.0, 1.0, 1.0, 0.62)) -> HudIconButton:
	var b := HudIconButton.new()
	b.icon_kind = kind
	b.icon_color = accent
	b.bg_color = bg
	b.ring_color = ring
	b.custom_minimum_size = Vector2(size_px, size_px)
	b.size = Vector2(size_px, size_px)
	b.focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("disabled", empty)
	b.add_theme_stylebox_override("focus", empty)
	return b

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Loader.transition_failed.is_connected(_on_loader_transition_failed):
		Loader.transition_failed.connect(_on_loader_transition_failed)
	_build_ui()
	GameState.scores_changed.connect(_on_scores_changed)
	GameState.team_scores_changed.connect(_on_team_scores_changed)
	GameState.match_time_changed.connect(_on_time_changed)
	GameState.match_ended.connect(_on_match_ended)
	if not NetworkManager.swap_answered.is_connected(_on_swap_answered_hud):
		NetworkManager.swap_answered.connect(_on_swap_answered_hud)
	GameState.kill_feed_added.connect(_on_killfeed)
	GameState.settings_changed.connect(_apply_settings_live)
	GameState.money_changed.connect(_on_money_changed)
	GameState.toast_requested.connect(_on_toast_requested)
	GameState.weapon_unlocked.connect(_on_weapon_unlocked)
	_on_money_changed(GameState.money, 0, "")
	_on_scores_changed(GameState.blue_score, GameState.red_score)
	_on_time_changed(GameState.time_left)
	_apply_settings_live()

func bind_player(p: PlayerController) -> void:
	player = p
	player.stats_changed.connect(_on_stats_changed)
	player.hit_confirmed.connect(_on_hit_confirmed)
	player.damaged.connect(_on_player_damaged)
	player.reload_progress.connect(_on_reload_progress)
	player.sniper_scope_changed.connect(_on_sniper_scope_changed)
	player.streak_achieved.connect(_on_streak_achieved)
	player.context_changed.connect(_on_context_changed)
	player.civilian_nearby.connect(func(on: bool): if _btn_talk: _btn_talk.visible = on)
	player.vehicle_hud_updated.connect(_on_vehicle_hud_updated)
	player.inventory_changed.connect(_on_inventory_changed)
	player.survival_changed.connect(_on_survival_changed)
	player.supplies_changed.connect(_on_supplies_changed)
	player.vehicle_fuel_updated.connect(_on_vehicle_fuel_updated)
	player.shop_proximity_changed.connect(_on_shop_proximity_changed)
	_on_survival_changed(int(roundf(player.hydration)), int(roundf(player.hunger)))
	_on_supplies_changed(player.water_bottles, player.rations)

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# واجهة اللعب يجب أن تبقى قابلة للتفاعل أثناء إيقاف شجرة اللعبة.
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(root)

	# --- SNIPER SCOPE OVERLAY ---
	_sniper_scope = _build_sniper_scope()
	_sniper_scope.visible = false
	root.add_child(_sniper_scope)

	# --- DAMAGE VIGNETTE ---
	_dmg_vignette = ColorRect.new()
	_dmg_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dmg_vignette.color = Color(0.95, 0.12, 0.10, 0.0)
	_dmg_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dmg_vignette)

	# --- TOP-CENTER SLIM SCOREBOARD ---
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.28; top_bar.anchor_right = 0.72
	top_bar.anchor_top = 0.0; top_bar.anchor_bottom = 0.0
	top_bar.offset_top = 8; top_bar.offset_bottom = 38
	top_bar.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.11, 0.62), Color(1, 1, 1, 0.22), 14, 1, 10, 2))
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.visible = GameState.game_mode != GameState.GameMode.FREE_ROAM
	root.add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	top_bar.add_child(hbox)
	_score_labels.clear()
	var active_t := GameState.get_active_teams()
	_lbl_timer = UITheme.make_label("05:00", 14, UITheme.GOLD)
	var half := active_t.size() / 2
	for ti in range(active_t.size()):
		if ti == half:
			hbox.add_child(_lbl_timer)
		var tname: String = str(active_t[ti])
		var lbl := UITheme.make_label("0", 15, GameState.get_team_color(tname))
		_score_labels[tname] = lbl
		hbox.add_child(lbl)
		if tname == "blue": _lbl_blue = lbl
		elif tname == "red": _lbl_red = lbl
	if _lbl_blue == null: _lbl_blue = UITheme.make_label("", 1, UITheme.TEXT_MUTED)
	if _lbl_red == null: _lbl_red = UITheme.make_label("", 1, UITheme.TEXT_MUTED)

	# Kill streak subtle toast (upper center, never blocking crosshair)
	_lbl_streak = UITheme.make_label("", 19, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_streak.anchor_left = 0.26; _lbl_streak.anchor_right = 0.74
	_lbl_streak.anchor_top = 0.11; _lbl_streak.anchor_bottom = 0.16
	_lbl_streak.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06))
	_lbl_streak.add_theme_constant_override("outline_size", 4)
	_lbl_streak.visible = false
	_lbl_streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lbl_streak)

	# Toast notification (small, above top-mid)
	_toast_label = UITheme.make_label("", 14, Color(1.0, 0.92, 0.38), HORIZONTAL_ALIGNMENT_CENTER)
	_toast_label.anchor_left = 0.28; _toast_label.anchor_right = 0.72
	_toast_label.anchor_top = 0.075; _toast_label.anchor_bottom = 0.115
	_toast_label.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08))
	_toast_label.add_theme_constant_override("outline_size", 4)
	_toast_label.visible = false
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast_label)

	# Bleed alert (tiny dot/label below scoreboard)
	_lbl_bleed = UITheme.make_label("⚠ نزيف", 13, Color(1.0, 0.28, 0.24), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_bleed.anchor_left = 0.42; _lbl_bleed.anchor_right = 0.58
	_lbl_bleed.offset_top = 42; _lbl_bleed.offset_bottom = 60
	_lbl_bleed.visible = false
	_lbl_bleed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lbl_bleed)

	# FPS counter (tiny, next to radar)
	_lbl_fps = UITheme.make_label("60", 12, Color(0.45, 0.95, 0.55))
	_place_fixed(_lbl_fps, 0.0, 0.0, 126.0, 102.0, 56.0, 20.0)
	_lbl_fps.visible = GameState.show_fps
	_lbl_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lbl_fps)

	# --- TOP-LEFT: COMPACT RADAR + MONEY + SHOP ICON ---
	_minimap = MinimapRadar.new()
	_place_fixed(_minimap, 0.0, 0.0, 10.0, 10.0, 106.0, 106.0)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_minimap)

	var money_panel := PanelContainer.new()
	_place_fixed(money_panel, 0.0, 0.0, 124.0, 12.0, 88.0, 30.0)
	money_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.05, 0.08, 0.07, 0.72), Color(0.98, 0.82, 0.24, 0.70), 8, 1, 4, 2))
	money_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(money_panel)
	_money_label = UITheme.make_label("$250", 14, Color(0.98, 0.88, 0.30), HORIZONTAL_ALIGNMENT_CENTER)
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	money_panel.add_child(_money_label)

	_btn_shop_open = _make_icon_btn("shop", 50.0, Color(1.0, 0.88, 0.32), Color(0.06, 0.08, 0.12, 0.55), Color(1.0, 0.85, 0.28, 0.80))
	_place_fixed(_btn_shop_open, 0.0, 0.0, 124.0, 48.0, 50.0, 50.0)
	_btn_shop_open.pressed.connect(_on_shop_toggle)
	root.add_child(_btn_shop_open)

	# --- TOP-RIGHT: MENU ICON (≡) + WEAPON SELECTOR ICON + AMMO ---
	_btn_pause = _make_icon_btn("menu", 74.0, Color(1, 1, 1, 0.95), Color(0.05, 0.07, 0.11, 0.52), Color(1, 1, 1, 0.65))
	_place_fixed(_btn_pause, 1.0, 0.0, -84.0, 10.0, 74.0, 74.0)
	_btn_pause.pressed.connect(_on_pause_pressed)
	root.add_child(_btn_pause)

	_weapon_btn = _make_icon_btn("w_pistol", 88.0, Color(1, 1, 1, 0.96), Color(0.05, 0.07, 0.11, 0.55), Color(0.98, 0.82, 0.28, 0.82))
	_place_fixed(_weapon_btn, 1.0, 0.0, -182.0, 10.0, 88.0, 88.0)
	_weapon_btn.pressed.connect(_on_weapon_wheel_toggle)
	root.add_child(_weapon_btn)

	_lbl_ammo_top = UITheme.make_label("12/90", 13, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_place_fixed(_lbl_ammo_top, 1.0, 0.0, -176.0, 99.0, 76.0, 20.0)
	_lbl_ammo_top.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05))
	_lbl_ammo_top.add_theme_constant_override("outline_size", 3)
	_lbl_ammo_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lbl_ammo_top)

	# Quiet compact killfeed below top-right weapon icon
	_lbl_killfeed = UITheme.make_label("", 11, Color(1.0, 0.96, 0.84), HORIZONTAL_ALIGNMENT_RIGHT)
	_lbl_killfeed.anchor_left = 0.72; _lbl_killfeed.anchor_right = 0.98
	_lbl_killfeed.offset_top = 114; _lbl_killfeed.offset_bottom = 178
	_lbl_killfeed.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05))
	_lbl_killfeed.add_theme_constant_override("outline_size", 3)
	_lbl_killfeed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lbl_killfeed)

	# --- CENTER CROSSHAIR & HIT MARKER ---
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5; _crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5; _crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	for rect_def in [
		[Vector2(-11, -1.0), Vector2(6, 2.0)],
		[Vector2(5, -1.0), Vector2(6, 2.0)],
		[Vector2(-1.0, -11), Vector2(2.0, 6)],
		[Vector2(-1.0, 5), Vector2(2.0, 6)]
	]:
		var cr := ColorRect.new()
		cr.position = rect_def[0]
		cr.size = rect_def[1]
		cr.color = Color(1, 1, 1, 0.92)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(cr)

	_hit_marker = Control.new()
	_hit_marker.visible = false
	_hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(_hit_marker)
	for rot_deg in [45.0, -45.0]:
		var hm := ColorRect.new()
		hm.size = Vector2(16, 2.4)
		hm.position = Vector2(-8, -1.2)
		hm.pivot_offset = Vector2(8, 1.2)
		hm.rotation_degrees = rot_deg
		hm.color = Color(1.0, 0.25, 0.2, 0.95)
		hm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hit_marker.add_child(hm)

	_reload_bar = UITheme.make_bar(Color(0.06, 0.08, 0.12, 0.78), UITheme.GOLD, 5.0)
	_reload_bar.anchor_left = 0.44; _reload_bar.anchor_right = 0.56
	_reload_bar.anchor_top = 0.545; _reload_bar.anchor_bottom = 0.545
	_reload_bar.offset_bottom = 5
	_reload_bar.min_value = 0.0; _reload_bar.max_value = 100.0
	_reload_bar.visible = false
	_reload_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_reload_bar)

	# --- BOTTOM-CENTER SLIM STATUS BARS (ON-FOOT ONLY; HIDDEN IN VEHICLE) ---
	_stats_box = PanelContainer.new()
	_stats_box.anchor_left = 0.34; _stats_box.anchor_right = 0.66
	_stats_box.anchor_top = 1.0; _stats_box.anchor_bottom = 1.0
	_stats_box.offset_top = -34; _stats_box.offset_bottom = -8
	_stats_box.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.04, 0.06, 0.10, 0.52), Color(1, 1, 1, 0.18), 10, 1, 10, 4))
	_stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stats_box)

	var bars_row := HBoxContainer.new()
	bars_row.add_theme_constant_override("separation", 10)
	bars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stats_box.add_child(bars_row)

	_lbl_hp = UITheme.make_label("100", 11, Color(0.45, 0.96, 0.55))
	bars_row.add_child(_lbl_hp)
	_hp_bar = UITheme.make_bar(Color(0.06, 0.08, 0.11, 0.8), Color(0.28, 0.88, 0.42), 7.0)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.min_value = 0; _hp_bar.max_value = 100; _hp_bar.value = 100
	bars_row.add_child(_hp_bar)

	_lbl_armor = UITheme.make_label("50", 11, Color(0.45, 0.82, 1.0))
	bars_row.add_child(_lbl_armor)
	_armor_bar = UITheme.make_bar(Color(0.06, 0.08, 0.11, 0.8), UITheme.BLUE, 7.0)
	_armor_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armor_bar.min_value = 0; _armor_bar.max_value = 100; _armor_bar.value = 50
	bars_row.add_child(_armor_bar)

	_energy_bar = UITheme.make_bar(Color(0.06, 0.08, 0.11, 0.8), Color(0.96, 0.78, 0.22), 5.0)
	_energy_bar.custom_minimum_size = Vector2(46, 5)
	_energy_bar.min_value = 0; _energy_bar.max_value = 100; _energy_bar.value = 100
	bars_row.add_child(_energy_bar)

	# --- ON-FOOT CLEAN ICON CONTROLS (SFG2 STYLE) ---
	_foot_group = Control.new()
	_foot_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_foot_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_foot_group)

	# Dynamic hollow Joystick (bottom-left, comfortable medium size)
	_joy_base = JoystickVisual.new()
	_place_fixed(_joy_base, 0.0, 1.0, 22.0, -242.0, _joy_size, _joy_size)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_group.add_child(_joy_base)
	_passenger_hidden_controls.append(_joy_base)

	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(_knob_size, _knob_size)
	_joy_knob.position = _knob_home
	var jk := StyleBoxFlat.new()
	jk.bg_color = Color(1.0, 1.0, 1.0, 0.28)
	jk.border_color = Color(1.0, 1.0, 1.0, 0.85)
	jk.set_border_width_all(2)
	jk.set_corner_radius_all(int(_knob_size * 0.5))
	_joy_knob.add_theme_stylebox_override("panel", jk)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)

	# Clean medium secondary icons near joystick edge (never overlapping!)
	var btn_sprint := _make_icon_btn("sprint", 86.0, Color(0.75, 1.0, 0.88))
	_place_fixed(btn_sprint, 0.0, 1.0, 258.0, -138.0, 86.0, 86.0)
	btn_sprint.pressed.connect(_on_sprint_pressed)
	_foot_group.add_child(btn_sprint)
	_passenger_hidden_controls.append(btn_sprint)

	var btn_bag := _make_icon_btn("bag", 78.0, Color(0.88, 0.80, 1.0))
	_place_fixed(btn_bag, 0.0, 1.0, 22.0, -340.0, 78.0, 78.0)
	btn_bag.pressed.connect(_on_bag_toggle)
	_foot_group.add_child(btn_bag)
	_passenger_hidden_controls.append(btn_bag)

	_btn_bandage = _make_icon_btn("bandage", 78.0, Color(0.45, 1.0, 0.65))
	_btn_bandage.badge_text = "2"
	_place_fixed(_btn_bandage, 0.0, 1.0, 114.0, -340.0, 78.0, 78.0)
	_btn_bandage.pressed.connect(_on_bandage_pressed)
	_foot_group.add_child(_btn_bandage)
	_passenger_hidden_controls.append(_btn_bandage)

	# Right thumb arc (comfortable medium size, strictly non-overlapping!)
	var btn_fire := _make_icon_btn("fire", 168.0, Color(1.0, 1.0, 1.0), Color(0.78, 0.16, 0.16, 0.58), Color(1.0, 0.88, 0.82, 0.92))
	_place_fixed(btn_fire, 1.0, 1.0, -186.0, -190.0, 168.0, 168.0)
	btn_fire.multi_press.connect(_on_fire_down)
	btn_fire.multi_release.connect(_on_fire_up)
	btn_fire.look_drag.connect(_on_button_look)
	_foot_group.add_child(btn_fire)

	# زر إطلاق ثانٍ لليد اليسرى
	var btn_fire_left := _make_icon_btn("fire", 92.0, Color(1.0, 1.0, 1.0), Color(0.78, 0.16, 0.16, 0.45), Color(1.0, 0.88, 0.82, 0.8))
	_place_fixed(btn_fire_left, 0.0, 1.0, 226.0, -300.0, 92.0, 92.0)
	btn_fire_left.multi_press.connect(_on_fire_down)
	btn_fire_left.multi_release.connect(_on_fire_up)
	btn_fire_left.look_drag.connect(_on_button_look)
	_foot_group.add_child(btn_fire_left)

	var btn_ads := _make_icon_btn("ads", 104.0, Color(0.72, 0.90, 1.0))
	_place_fixed(btn_ads, 1.0, 1.0, -304.0, -138.0, 104.0, 104.0)
	btn_ads.pressed.connect(_on_ads_pressed)
	btn_ads.look_drag.connect(_on_button_look)
	_foot_group.add_child(btn_ads)

	var btn_reload := _make_icon_btn("reload", 94.0, Color(1.0, 0.95, 0.75))
	_place_fixed(btn_reload, 1.0, 1.0, -296.0, -264.0, 94.0, 94.0)
	btn_reload.pressed.connect(_on_reload_pressed)
	_foot_group.add_child(btn_reload)

	var btn_jump := _make_icon_btn("jump", 102.0, Color(1.0, 1.0, 1.0))
	_place_fixed(btn_jump, 1.0, 1.0, -130.0, -306.0, 102.0, 102.0)
	btn_jump.pressed.connect(_on_jump_pressed)
	_foot_group.add_child(btn_jump)
	_passenger_hidden_controls.append(btn_jump)

	var btn_crouch := _make_icon_btn("crouch", 90.0, Color(0.88, 0.92, 1.0))
	_place_fixed(btn_crouch, 1.0, 1.0, -408.0, -108.0, 90.0, 90.0)
	btn_crouch.pressed.connect(_on_crouch_pressed)
	_foot_group.add_child(btn_crouch)
	_passenger_hidden_controls.append(btn_crouch)

	_btn_grenade = _make_icon_btn("grenade", 90.0, Color(1.0, 0.76, 0.36))
	_btn_grenade.badge_text = "3"
	_place_fixed(_btn_grenade, 1.0, 1.0, -404.0, -238.0, 90.0, 90.0)
	_btn_grenade.pressed.connect(_on_grenade_pressed)
	_foot_group.add_child(_btn_grenade)

	# --- CONTEXT ICON BUTTONS (car door / open door / bomb) ---
	_btn_enter = _make_icon_btn("car_enter", 72.0, Color(1.0, 0.92, 0.42), Color(0.06, 0.16, 0.10, 0.72), Color(0.42, 0.98, 0.56, 0.95))
	_place_fixed(_btn_enter, 1.0, 1.0, -108.0, -404.0, 80.0, 80.0)
	_btn_enter.visible = false
	_btn_enter.pressed.connect(_on_vehicle_interact)
	root.add_child(_btn_enter)

	_btn_door = _make_icon_btn("door", 64.0, Color(1.0, 0.85, 0.45), Color(0.14, 0.10, 0.05, 0.68), Color(1.0, 0.72, 0.28, 0.92))
	_place_fixed(_btn_door, 1.0, 1.0, -104.0, -400.0, 74.0, 74.0)
	_btn_door.visible = false
	_btn_door.pressed.connect(_on_door_interact)
	root.add_child(_btn_door)

	_btn_talk = _make_icon_btn("talk", 64.0, Color(0.75, 0.95, 1.0), Color(0.06, 0.12, 0.16, 0.68), Color(0.45, 0.82, 1.0, 0.92))
	_place_fixed(_btn_talk, 1.0, 1.0, -104.0, -400.0, 74.0, 74.0)
	_btn_talk.visible = false
	_btn_talk.pressed.connect(func(): if player: player.talk_to_civilian())
	root.add_child(_btn_talk)

	_btn_bomb = _make_icon_btn("bomb", 66.0, Color(1.0, 0.45, 0.40), Color(0.20, 0.06, 0.06, 0.75), Color(1.0, 0.35, 0.30, 0.95))
	_place_fixed(_btn_bomb, 1.0, 1.0, -104.0, -400.0, 74.0, 74.0)
	_btn_bomb.visible = false
	_btn_bomb.pressed.connect(_on_bomb_interact)
	root.add_child(_btn_bomb)

	# --- VEHICLE DASHBOARD (ultra slim, bottom-center) ---
	_veh_dash = PanelContainer.new()
	_veh_dash.anchor_left = 0.36; _veh_dash.anchor_right = 0.64
	_veh_dash.anchor_top = 1.0; _veh_dash.anchor_bottom = 1.0
	_veh_dash.offset_top = -54; _veh_dash.offset_bottom = -8
	_veh_dash.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.04, 0.07, 0.11, 0.62), Color(0.42, 0.86, 1.0, 0.42), 12, 1, 12, 4))
	_veh_dash.visible = false
	_veh_dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_veh_dash)
	var vdv := VBoxContainer.new()
	vdv.add_theme_constant_override("separation", 3)
	_veh_dash.add_child(vdv)
	_lbl_speed = UITheme.make_label("0 km/h", 14, Color(0.62, 0.96, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	vdv.add_child(_lbl_speed)
	var vbars := HBoxContainer.new()
	vbars.add_theme_constant_override("separation", 8)
	vdv.add_child(vbars)
	_veh_hp_bar = UITheme.make_bar(Color(0.06, 0.10, 0.14, 0.85), UITheme.EMERALD, 6.0)
	_veh_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_veh_hp_bar.min_value = 0; _veh_hp_bar.max_value = 100; _veh_hp_bar.value = 100
	vbars.add_child(_veh_hp_bar)
	_veh_fuel_bar = UITheme.make_bar(Color(0.06, 0.10, 0.14, 0.85), Color(0.96, 0.78, 0.22), 6.0)
	_veh_fuel_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_veh_fuel_bar.min_value = 0; _veh_fuel_bar.max_value = 100; _veh_fuel_bar.value = 100
	vbars.add_child(_veh_fuel_bar)
	_veh_fuel_bar.visible = false # البنزين ملغى

	# --- VEHICLE CONTROLS (CLEAN ICON-ONLY + STEERING WHEEL OPTION) ---
	_veh_group = Control.new()
	_veh_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veh_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veh_group.visible = false
	root.add_child(_veh_group)

	# Left: Arrow steering buttons
	_steer_arrows_group = Control.new()
	_steer_arrows_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_steer_arrows_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veh_group.add_child(_steer_arrows_group)

	var v_left := _make_icon_btn("steer_left", 136.0, Color(1, 1, 1, 0.95), Color(0.06, 0.08, 0.12, 0.56))
	_place_fixed(v_left, 0.0, 1.0, 22.0, -162.0, 136.0, 136.0)
	v_left.multi_press.connect(_on_steer_left_down)
	v_left.multi_release.connect(_on_steer_left_up)
	_steer_arrows_group.add_child(v_left)

	var v_right := _make_icon_btn("steer_right", 136.0, Color(1, 1, 1, 0.95), Color(0.06, 0.08, 0.12, 0.56))
	_place_fixed(v_right, 0.0, 1.0, 174.0, -162.0, 136.0, 136.0)
	v_right.multi_press.connect(_on_steer_right_down)
	v_right.multi_release.connect(_on_steer_right_up)
	_steer_arrows_group.add_child(v_right)

	# Left: Interactive draggable Steering Wheel
	_steer_wheel = SteeringWheelControl.new()
	_place_fixed(_steer_wheel, 0.0, 1.0, 20.0, -264.0, 240.0, 240.0)
	_steer_wheel.steer_changed.connect(_on_wheel_steer_changed)
	_veh_group.add_child(_steer_wheel)

	# Top-right vehicle icons: Exit Door + Camera Lens toggle + Live Steering Mode toggle (Wheel <-> Arrows)
	var v_exit := _make_icon_btn("car_exit", 74.0, Color(1.0, 0.72, 0.36), Color(0.16, 0.08, 0.04, 0.65), Color(1.0, 0.62, 0.22, 0.90))
	_place_fixed(v_exit, 1.0, 0.0, -84.0, 122.0, 74.0, 74.0)
	v_exit.pressed.connect(_on_vehicle_interact)
	_veh_group.add_child(v_exit)

	_veh_cam_btn = _make_icon_btn("camera", 74.0, Color(0.66, 0.92, 1.0), Color(0.05, 0.10, 0.16, 0.62), Color(0.45, 0.85, 1.0, 0.85))
	_place_fixed(_veh_cam_btn, 1.0, 0.0, -170.0, 122.0, 74.0, 74.0)
	_veh_cam_btn.pressed.connect(_on_vehicle_cam_toggle)
	_veh_group.add_child(_veh_cam_btn)

	_veh_steer_toggle_btn = _make_icon_btn("steer_toggle", 74.0, Color(1.0, 0.92, 0.45), Color(0.06, 0.10, 0.16, 0.62), Color(0.98, 0.82, 0.28, 0.85))
	_place_fixed(_veh_steer_toggle_btn, 1.0, 0.0, -256.0, 122.0, 74.0, 74.0)
	_veh_steer_toggle_btn.pressed.connect(_on_toggle_steering_mode)
	_veh_group.add_child(_veh_steer_toggle_btn)

	# Bottom-right driving pedals & utility icons (comfortable medium size, strictly spaced!)
	var v_gas := _make_icon_btn("gas", 162.0, Color(0.46, 1.0, 0.64), Color(0.06, 0.18, 0.10, 0.62), Color(0.35, 0.95, 0.56, 0.88))
	_place_fixed(v_gas, 1.0, 1.0, -182.0, -238.0, 162.0, 162.0)
	v_gas.multi_press.connect(_on_gas_down)
	v_gas.multi_release.connect(_on_gas_up)
	_veh_group.add_child(v_gas)

	var v_brk := _make_icon_btn("brake", 132.0, Color(1.0, 0.45, 0.42), Color(0.20, 0.06, 0.06, 0.62), Color(1.0, 0.36, 0.34, 0.88))
	_place_fixed(v_brk, 1.0, 1.0, -328.0, -152.0, 132.0, 132.0)
	v_brk.multi_press.connect(_on_brake_down)
	v_brk.multi_release.connect(_on_brake_up)
	_veh_group.add_child(v_brk)

	_veh_reverse_btn = _make_icon_btn("reverse", 76.0, Color(0.86, 0.72, 1.0))
	_place_fixed(_veh_reverse_btn, 1.0, 1.0, -112.0, -76.0, 76.0, 76.0)
	_veh_reverse_btn.pressed.connect(_on_reverse_toggle_pressed)
	_veh_group.add_child(_veh_reverse_btn)

	var v_turbo := _make_icon_btn("nitro", 80.0, Color(0.40, 0.86, 1.0))
	_place_fixed(v_turbo, 1.0, 1.0, -276.0, -250.0, 80.0, 80.0)
	var turbo_lbl := UITheme.make_label("3×", 20, Color(1.0, 0.94, 0.45))
	turbo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turbo_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	turbo_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	turbo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v_turbo.add_child(turbo_lbl)
	v_turbo.multi_press.connect(_on_turbo_down)
	v_turbo.multi_release.connect(_on_turbo_up)
	_veh_group.add_child(v_turbo)
	var v_speed_toggle := Button.new()
	v_speed_toggle.text = "سرعة 3×"
	v_speed_toggle.toggle_mode = true
	v_speed_toggle.add_theme_font_size_override("font_size", 15)
	UITheme.style_button(v_speed_toggle, Color(0.12, 0.46, 0.72), Color(0.45, 0.86, 1.0, 0.85), 12, 2)
	_place_fixed(v_speed_toggle, 1.0, 1.0, -182.0, -304.0, 130.0, 52.0)
	v_speed_toggle.toggled.connect(func(on: bool):
		if on:
			_on_turbo_down()
		else:
			_on_turbo_up()
	)
	_veh_group.add_child(v_speed_toggle)

	var v_seat := _make_icon_btn("seat", 72.0, Color(0.85, 0.92, 1.0))
	_place_fixed(v_seat, 1.0, 1.0, -412.0, -104.0, 72.0, 72.0)
	v_seat.pressed.connect(_on_seat_switch)
	_veh_group.add_child(v_seat)

	var v_horn := _make_icon_btn("horn", 72.0, Color(1.0, 0.92, 0.50))
	_place_fixed(v_horn, 1.0, 1.0, -386.0, -246.0, 72.0, 72.0)
	v_horn.pressed.connect(_on_horn_pressed)
	_veh_group.add_child(v_horn)

	var v_repair := _make_icon_btn("repair", 56.0, Color(0.45, 1.0, 0.72))
	_place_fixed(v_repair, 1.0, 1.0, -84.0, -312.0, 62.0, 62.0)
	v_repair.pressed.connect(_on_repair_pressed)
	_veh_group.add_child(v_repair)

	# الراكب لا يرى المقود أو دواسات القيادة. يحصل على زر طلب القيادة
	# وزر نزول واضح، بينما تبقى أزرار إطلاق النار والتصويب ظاهرة.
	_passenger_group = Control.new()
	_passenger_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_passenger_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_passenger_group.visible = false
	root.add_child(_passenger_group)
	_btn_request_drive = TapButton.new()
	_btn_request_drive.text = "طلب القيادة"
	_btn_request_drive.custom_minimum_size = Vector2(190, 64)
	_btn_request_drive.add_theme_font_size_override("font_size", 18)
	# إبعاد الزر 14px عن زر النزول وتحت عدّاد الذخيرة لمنع أي تداخل على 16:9 و20:9
	_place_fixed(_btn_request_drive, 1.0, 0.0, -288.0, 126.0, 190.0, 64.0)
	UITheme.style_button(_btn_request_drive, UITheme.BLUE, UITheme.GOLD, 12, 1)
	_btn_request_drive.pressed.connect(_on_request_drive_pressed)
	_passenger_group.add_child(_btn_request_drive)
	var passenger_exit := _make_icon_btn("car_exit", 74.0, Color(1.0, 0.72, 0.36), Color(0.16, 0.08, 0.04, 0.65), Color(1.0, 0.62, 0.22, 0.90))
	_place_fixed(passenger_exit, 1.0, 0.0, -84.0, 122.0, 74.0, 74.0)
	passenger_exit.pressed.connect(_on_vehicle_interact)
	_passenger_group.add_child(passenger_exit)

	# --- RADIAL WEAPON WHEEL OVERLAY (opened from top-right weapon icon) ---
	_build_weapon_wheel(root)

	# --- TACTICAL BACKPACK PANEL ---
	_bag_panel = PanelContainer.new()
	_bag_panel.anchor_left = 0.03; _bag_panel.anchor_right = 0.30
	_bag_panel.anchor_top = 0.20; _bag_panel.anchor_bottom = 0.88
	_bag_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, UITheme.GOLD, 14, 2, 12, 10))
	_bag_panel.visible = false
	root.add_child(_bag_panel)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	_bag_panel.add_child(bv)
	bv.add_child(UITheme.make_label("الحقيبة التكتيكية", 15, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_lbl_survival = UITheme.make_label("الماء 100%  •  الطعام 100%", 11, UITheme.TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
	bv.add_child(_lbl_survival)
	_hydration_bar = ProgressBar.new()
	_hydration_bar.custom_minimum_size = Vector2(0, 10)
	_hydration_bar.max_value = 100
	_hydration_bar.show_percentage = false
	bv.add_child(_hydration_bar)
	_hunger_bar = ProgressBar.new()
	_hunger_bar.custom_minimum_size = Vector2(0, 10)
	_hunger_bar.max_value = 100
	_hunger_bar.show_percentage = false
	bv.add_child(_hunger_bar)
	var survival_ui_enabled := GameState.game_mode == GameState.GameMode.ZOMBIE
	_lbl_survival.visible = survival_ui_enabled
	_hydration_bar.visible = survival_ui_enabled
	_hunger_bar.visible = survival_ui_enabled
	for item_def in [
		["medkit", "حقيبة إسعاف (+65)", UITheme.EMERALD],
		["bandage", "ضمادة (توقف النزيف)", Color(0.18, 0.68, 0.46)],
		["drink", "مشروب طاقة (+60)", UITheme.GOLD_DARK],
		["water", "زجاجة ماء (+55)", UITheme.BLUE],
		["ration", "وجبة ميدانية (+50)", Color(0.66, 0.42, 0.22)],
		["grenade", "قنبلة يدوية", UITheme.CRIMSON],
		["smoke", "قنبلة دخان", UITheme.SLATE],
		["repair", "إصلاح ووقود مركبة", UITheme.BLUE],
	]:
		var b_item := Button.new()
		b_item.text = item_def[1]
		b_item.custom_minimum_size = Vector2(0, 34)
		b_item.add_theme_font_size_override("font_size", 12)
		UITheme.style_button(b_item, item_def[2])
		var ikey: String = str(item_def[0])
		if ikey in ["water", "ration"]:
			b_item.visible = survival_ui_enabled
		b_item.pressed.connect(func(): _use_bag_item(ikey))
		_bag_btn_labels[ikey] = b_item
		bv.add_child(b_item)
	var b_close := Button.new()
	b_close.text = "إغلاق"
	b_close.custom_minimum_size = Vector2(0, 30)
	UITheme.style_button(b_close, UITheme.CRIMSON)
	b_close.pressed.connect(func(): _bag_panel.visible = false)
	bv.add_child(b_close)

	# --- PAUSE + IN-MATCH SETTINGS PANEL ---
	# طبقة تعتيم مستقلة تمنع لمس أزرار القتال خلف قائمة الإيقاف.
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.color = Color(0.01, 0.02, 0.04, 0.76)
	_pause_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_backdrop.visible = false
	_pause_backdrop.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_backdrop.z_index = 18
	root.add_child(_pause_backdrop)

	_pause_panel = PanelContainer.new()
	_pause_panel.anchor_left = 0.09; _pause_panel.anchor_right = 0.91
	_pause_panel.anchor_top = 0.045; _pause_panel.anchor_bottom = 0.955
	_pause_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.72), 18, 2, 18, 14))
	_pause_panel.visible = false
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_panel.z_index = 19
	root.add_child(_pause_panel)

	var pause_scroll := ScrollContainer.new()
	pause_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pause_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pause_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	pause_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	pause_scroll.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_panel.add_child(pause_scroll)
	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 9)
	pv.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_scroll.add_child(pv)
	pv.add_child(UITheme.make_label("الإيقاف المؤقت والإعدادات", 22, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_pause_stats_lbl = UITheme.make_label("", 13, Color(0.65, 0.92, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	pv.add_child(_pause_stats_lbl)

	# Vehicle Steering Mode Toggle right inside Settings!
	_settings_steer_btn = TapButton.new()
	_settings_steer_btn.custom_minimum_size = Vector2(0, 42)
	UITheme.style_button(_settings_steer_btn, UITheme.BLUE)
	_settings_steer_btn.pressed.connect(_on_toggle_steering_mode)
	pv.add_child(_settings_steer_btn)
	_update_steer_setting_label()

	var sens_lbl := UITheme.make_label("الحساسية: %d%%" % int(roundf((GameState.look_sensitivity / 0.010) * 100.0)), 14)
	pv.add_child(sens_lbl)
	var sens_sl := HSlider.new()
	sens_sl.min_value = 0.0018; sens_sl.max_value = 0.010; sens_sl.step = 0.0004; sens_sl.value = GameState.look_sensitivity
	sens_sl.value_changed.connect(func(v: float):
		GameState.look_sensitivity = v
		sens_lbl.text = "الحساسية: %d%%" % int(roundf((v / 0.010) * 100.0))
		GameState.save_settings()
	)
	pv.add_child(sens_sl)

	var fov_lbl := UITheme.make_label("مجال الرؤية: %.0f°" % GameState.fov, 13)
	pv.add_child(fov_lbl)
	var fov_sl := HSlider.new()
	fov_sl.min_value = 64.0; fov_sl.max_value = 90.0; fov_sl.step = 1.0; fov_sl.value = GameState.fov
	fov_sl.value_changed.connect(func(v: float):
		GameState.fov = v
		fov_lbl.text = "مجال الرؤية: %.0f°" % v
		GameState.save_settings()
	)
	pv.add_child(fov_sl)

	var vol_lbl := UITheme.make_label("مستوى الصوت: %.0f dB" % GameState.master_volume_db, 13)
	pv.add_child(vol_lbl)
	var vol_sl := HSlider.new()
	vol_sl.min_value = -24.0; vol_sl.max_value = 0.0; vol_sl.step = 1.0; vol_sl.value = GameState.master_volume_db
	vol_sl.value_changed.connect(func(v: float):
		GameState.master_volume_db = v
		vol_lbl.text = "مستوى الصوت: %.0f dB" % v
		GameState.save_settings()
	)
	pv.add_child(vol_sl)

	var cb_sfx := CheckButton.new(); cb_sfx.text = "الصوت"; cb_sfx.button_pressed = GameState.sfx_enabled
	cb_sfx.toggled.connect(_on_toggle_sfx)
	pv.add_child(cb_sfx)

	var cb_vib := CheckButton.new(); cb_vib.text = "الاهتزاز"; cb_vib.button_pressed = GameState.vibration_enabled
	cb_vib.toggled.connect(_on_toggle_vib)
	pv.add_child(cb_vib)

	var cb_autofire := CheckButton.new(); cb_autofire.text = "إطلاق تلقائي على العدو"; cb_autofire.button_pressed = GameState.auto_fire
	cb_autofire.toggled.connect(_on_toggle_autofire)
	pv.add_child(cb_autofire)

	var cb_aim := CheckButton.new(); cb_aim.text = "مساعدة التصويب الذكية"; cb_aim.button_pressed = GameState.aim_assist
	cb_aim.toggled.connect(_on_toggle_aim)
	pv.add_child(cb_aim)

	var cb_reload := CheckButton.new(); cb_reload.text = "إعادة التلقيم تلقائياً"; cb_reload.button_pressed = GameState.auto_reload
	cb_reload.toggled.connect(_on_toggle_auto_reload)
	pv.add_child(cb_reload)

	var cb_fps := CheckButton.new(); cb_fps.text = "إظهار عدّاد FPS"; cb_fps.button_pressed = GameState.show_fps
	cb_fps.toggled.connect(_on_toggle_fps)
	pv.add_child(cb_fps)

	var btn_layout := TapButton.new()
	btn_layout.text = "تخصيص الأزرار والحساسية"
	btn_layout.custom_minimum_size = Vector2(0, 50)
	UITheme.style_button(btn_layout, UITheme.ORANGE)
	btn_layout.pressed.connect(_open_layout_editor)
	pv.add_child(btn_layout)

	var btn_res := TapButton.new(); btn_res.text = "متابعة اللعب"; btn_res.custom_minimum_size = Vector2(0, 50)
	UITheme.style_button(btn_res, UITheme.EMERALD)
	btn_res.pressed.connect(_on_resume_pressed)
	pv.add_child(btn_res)

	var btn_restart := TapButton.new(); btn_restart.text = "إعادة الجولة"; btn_restart.custom_minimum_size = Vector2(0, 48)
	UITheme.style_button(btn_restart, UITheme.BLUE)
	btn_restart.pressed.connect(_on_play_again)
	pv.add_child(btn_restart)

	var btn_quit := TapButton.new(); btn_quit.text = "العودة للقائمة الرئيسية"; btn_quit.custom_minimum_size = Vector2(0, 48)
	UITheme.style_button(btn_quit, UITheme.CRIMSON)
	btn_quit.pressed.connect(_on_quit_to_menu)
	pv.add_child(btn_quit)

	# --- END MATCH PANEL ---
	_end_panel = PanelContainer.new()
	_end_panel.anchor_left = 0.28; _end_panel.anchor_right = 0.72
	_end_panel.anchor_top = 0.25; _end_panel.anchor_bottom = 0.75
	_end_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, UITheme.GOLD, 18, 2, 22, 18))
	_end_panel.visible = false
	root.add_child(_end_panel)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 18)
	_end_panel.add_child(ev)
	_end_label = UITheme.make_label("انتهت الجولة", 26, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	ev.add_child(_end_label)
	var btn_again := TapButton.new(); btn_again.text = "جولة جديدة"; btn_again.custom_minimum_size = Vector2(0, 46)
	UITheme.style_button(btn_again, UITheme.EMERALD)
	btn_again.pressed.connect(_on_play_again)
	ev.add_child(btn_again)
	var btn_menu := TapButton.new(); btn_menu.text = "القائمة الرئيسية"; btn_menu.custom_minimum_size = Vector2(0, 44)
	UITheme.style_button(btn_menu, UITheme.SLATE)
	btn_menu.pressed.connect(_on_quit_to_menu)
	ev.add_child(btn_menu)

	_build_shop_panel(root)

func _build_weapon_wheel(root: Control) -> void:
	_weapon_wheel = Control.new()
	_weapon_wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weapon_wheel.visible = false
	root.add_child(_weapon_wheel)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.04, 0.07, 0.50)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	dimmer.gui_input.connect(_on_weapon_wheel_dim_input)
	_weapon_wheel.add_child(dimmer)

	var ring := WeaponWheelRing.new()
	_place_fixed(ring, 0.5, 0.5, -138.0, -138.0, 276.0, 276.0)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_wheel.add_child(ring)

	var btn_center_close := _make_icon_btn("close", 52.0, Color(1, 1, 1, 0.92), Color(0.14, 0.08, 0.08, 0.80), Color(1, 1, 1, 0.55))
	_place_fixed(btn_center_close, 0.5, 0.5, -26.0, -26.0, 52.0, 52.0)
	btn_center_close.pressed.connect(func(): _weapon_wheel.visible = false)
	_weapon_wheel.add_child(btn_center_close)

	_wheel_weapon_btns.clear()
	var total: int = WeaponData.WEAPONS.size()
	var radius := 98.0
	for i in range(total):
		var angle := -PI * 0.5 + (TAU * float(i) / float(maxi(1, total)))
		var cx := cos(angle) * radius
		var cy := sin(angle) * radius
		var wid: String = str(WeaponData.WEAPONS[i].get("id", "pistol"))
		var b := _make_icon_btn("w_" + wid, 66.0, Color(1, 1, 1, 0.96), Color(0.06, 0.09, 0.14, 0.82), Color(1, 1, 1, 0.65))
		_place_fixed(b, 0.5, 0.5, cx - 33.0, cy - 33.0, 66.0, 66.0)
		b.pressed.connect(_on_wheel_weapon_picked.bind(i))
		_wheel_weapon_btns.append(b)
		_weapon_wheel.add_child(b)

func _on_weapon_wheel_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_weapon_wheel.visible = false
	elif event is InputEventScreenTouch and event.pressed:
		_weapon_wheel.visible = false

func _on_weapon_wheel_toggle() -> void:
	if _weapon_wheel == null:
		return
	var show_w := not _weapon_wheel.visible
	_weapon_wheel.visible = show_w
	if show_w:
		_refresh_weapon_wheel()

func _refresh_weapon_wheel() -> void:
	for i in range(_wheel_weapon_btns.size()):
		var b: HudIconButton = _wheel_weapon_btns[i]
		var owned: bool = GameState.has_weapon(i)
		var is_cur: bool = (i == _current_weapon_idx)
		if is_cur:
			b.bg_color = Color(0.76, 0.56, 0.12, 0.86)
			b.ring_color = Color(1.0, 0.92, 0.36, 1.0)
			b.icon_color = Color(1.0, 1.0, 1.0, 1.0)
			b.badge_text = ""
		elif owned:
			b.bg_color = Color(0.08, 0.12, 0.18, 0.82)
			b.ring_color = Color(0.85, 0.92, 1.0, 0.72)
			b.icon_color = Color(1.0, 1.0, 1.0, 0.95)
			b.badge_text = ""
		else:
			var price: int = int(WeaponData.WEAPONS[i].get("price", 0))
			b.bg_color = Color(0.05, 0.06, 0.09, 0.58)
			b.ring_color = Color(1.0, 0.72, 0.25, 0.45)
			b.icon_color = Color(0.65, 0.68, 0.75, 0.60)
			b.badge_text = "$%d" % price
		b.queue_redraw()

func _on_wheel_weapon_picked(w_idx: int) -> void:
	if GameState.has_weapon(w_idx):
		if player:
			player.equip_weapon(w_idx)
		_weapon_wheel.visible = false
	else:
		_weapon_wheel.visible = false
		_on_shop_toggle()

func _build_shop_panel(root: Control) -> void:
	_shop_panel = PanelContainer.new()
	_shop_panel.anchor_left = 0.14
	_shop_panel.anchor_right = 0.86
	_shop_panel.anchor_top = 0.11
	_shop_panel.anchor_bottom = 0.89
	_shop_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, UITheme.GOLD, 16, 2, 16, 12))
	_shop_panel.visible = false
	root.add_child(_shop_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_shop_panel.add_child(outer)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer.add_child(header)

	var title := UITheme.make_label("متجر الأسلحة وعمال البناء", 20, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_shop_money_label = UITheme.make_label("رصيدك: $250", 17, Color(0.45, 1.0, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	_shop_money_label.custom_minimum_size = Vector2(140, 0)
	header.add_child(_shop_money_label)

	var btn_close := TapButton.new()
	btn_close.text = "إغلاق"
	btn_close.custom_minimum_size = Vector2(96, 40)
	UITheme.style_button(btn_close, UITheme.CRIMSON)
	btn_close.pressed.connect(_on_shop_close)
	header.add_child(btn_close)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	outer.add_child(tabs)

	_shop_tab_weapons = TapButton.new()
	_shop_tab_weapons.text = "الأسلحة والعتاد"
	_shop_tab_weapons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_tab_weapons.custom_minimum_size = Vector2(0, 42)
	UITheme.style_button(_shop_tab_weapons, UITheme.BLUE)
	_shop_tab_weapons.pressed.connect(_on_shop_tab_weapons)
	tabs.add_child(_shop_tab_weapons)

	_shop_tab_build = TapButton.new()
	_shop_tab_build.text = "عمال البناء (بناء بيت)"
	_shop_tab_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_tab_build.custom_minimum_size = Vector2(0, 42)
	UITheme.style_button(_shop_tab_build, UITheme.SLATE)
	_shop_tab_build.pressed.connect(_on_shop_tab_build)
	tabs.add_child(_shop_tab_build)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)

	var content_holder := VBoxContainer.new()
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_holder.add_theme_constant_override("separation", 8)
	scroll.add_child(content_holder)

	_shop_weapons_box = VBoxContainer.new()
	_shop_weapons_box.add_theme_constant_override("separation", 8)
	content_holder.add_child(_shop_weapons_box)

	_shop_build_box = VBoxContainer.new()
	_shop_build_box.add_theme_constant_override("separation", 10)
	_shop_build_box.visible = false
	content_holder.add_child(_shop_build_box)

	_refresh_shop_items()

func _build_sniper_scope() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [
		[0.0, 0.28, 0.0, 1.0],
		[0.72, 1.0, 0.0, 1.0],
		[0.28, 0.72, 0.0, 0.14],
		[0.28, 0.72, 0.86, 1.0],
	]:
		var cr := ColorRect.new()
		cr.anchor_left = spec[0]; cr.anchor_right = spec[1]
		cr.anchor_top = spec[2]; cr.anchor_bottom = spec[3]
		cr.color = Color(0.01, 0.01, 0.02, 0.94)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(cr)
	var hline := ColorRect.new()
	hline.anchor_left = 0.28; hline.anchor_right = 0.72
	hline.anchor_top = 0.5; hline.anchor_bottom = 0.5
	hline.offset_top = -1; hline.offset_bottom = 1
	hline.color = Color(0.05, 0.05, 0.05, 0.95)
	hline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(hline)
	var vline := ColorRect.new()
	vline.anchor_left = 0.5; vline.anchor_right = 0.5
	vline.anchor_top = 0.14; vline.anchor_bottom = 0.86
	vline.offset_left = -1; vline.offset_right = 1
	vline.color = Color(0.05, 0.05, 0.05, 0.95)
	vline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(vline)
	return c

func _update_steer_setting_label() -> void:
	if _settings_steer_btn:
		_settings_steer_btn.text = "تحكم القيادة: سكان دائري" if GameState.vehicle_steering_mode == 1 else "تحكم القيادة: أزرار ◀ ▶"

func _apply_settings_live() -> void:
	if _foot_group:
		_foot_group.modulate.a = GameState.button_opacity
	if _veh_group:
		_veh_group.modulate.a = GameState.button_opacity
	if _lbl_fps:
		_lbl_fps.visible = GameState.show_fps
	var use_wheel: bool = (GameState.vehicle_steering_mode == 1)
	if _steer_wheel:
		_steer_wheel.visible = use_wheel
		_steer_wheel.mouse_filter = Control.MOUSE_FILTER_STOP if use_wheel else Control.MOUSE_FILTER_IGNORE
	if _steer_arrows_group:
		_steer_arrows_group.visible = not use_wheel
	if _veh_steer_toggle_btn:
		_veh_steer_toggle_btn.badge_text = "O" if use_wheel else "◀▶"
		_veh_steer_toggle_btn.queue_redraw()
	_update_steer_setting_label()

# --- CALLBACKS ---
func _on_toggle_steering_mode() -> void:
	GameState.vehicle_steering_mode = 1 if GameState.vehicle_steering_mode == 0 else 0
	GameState.save_settings()
	_apply_settings_live()

func _on_wheel_steer_changed(val: float) -> void:
	if player:
		player.vehicle_steer = val

func _on_vehicle_cam_toggle() -> void:
	if player:
		player.toggle_vehicle_camera()
		if _veh_cam_btn:
			_veh_cam_btn.badge_text = "IN" if GameState.vehicle_camera_mode == 1 else "OUT"
			_veh_cam_btn.queue_redraw()

func _on_pause_pressed() -> void:
	if _is_leaving_to_menu or Loader.is_busy():
		return
	if _end_panel and _end_panel.visible:
		return
	if _pause_panel and _pause_panel.visible:
		_on_resume_pressed()
		return
	# أغلق أي نافذة أخرى أولاً كي لا تبقى طبقة شفافة فوق قائمة الإيقاف.
	if _shop_panel and _shop_panel.visible:
		_on_shop_close()
	if _bag_panel and _bag_panel.visible:
		_bag_panel.visible = false
	if _weapon_wheel and _weapon_wheel.visible:
		_weapon_wheel.visible = false
	release_touches()
	_pause_panel.visible = true
	_pause_backdrop.visible = true
	get_tree().paused = true
	if _pause_stats_lbl:
		_pause_stats_lbl.text = "القتلى: %d  |  الوفيات: %d  |  إصابات الرأس: %d" % [GameState.match_kills, GameState.match_deaths, GameState.match_headshots]

func _on_toggle_sfx(on: bool) -> void:
	GameState.sfx_enabled = on
	GameState.save_settings()

func _on_toggle_vib(on: bool) -> void:
	GameState.vibration_enabled = on
	GameState.save_settings()

func _on_toggle_autofire(on: bool) -> void:
	GameState.auto_fire = on
	GameState.save_settings()

func _on_toggle_aim(on: bool) -> void:
	GameState.aim_assist = on
	GameState.save_settings()

func _on_toggle_auto_reload(on: bool) -> void:
	GameState.auto_reload = on
	GameState.save_settings()

func _on_toggle_fps(on: bool) -> void:
	GameState.show_fps = on
	if _lbl_fps != null:
		_lbl_fps.visible = on
	GameState.save_settings()

func _on_resume_pressed() -> void:
	if _pause_panel:
		_pause_panel.visible = false
	if _pause_backdrop:
		_pause_backdrop.visible = false
	get_tree().paused = false
	release_touches()

func _on_play_again() -> void:
	if _is_leaving_to_menu or Loader.is_busy():
		return
	GameState.save_settings()
	release_touches()
	if _pause_panel:
		_pause_panel.visible = false
	if _pause_backdrop:
		_pause_backdrop.visible = false
	if _end_panel:
		_end_panel.visible = false
	get_tree().paused = false
	var err: Error = get_tree().reload_current_scene()
	if err != OK:
		push_error("تعذر إعادة تحميل الجولة: %s" % error_string(err))
		GameState.toast_requested.emit("تعذرت إعادة الجولة، حاول العودة للقائمة الرئيسية", Color(1.0, 0.45, 0.35))

func _on_loader_transition_failed(path: String, error_code: int) -> void:
	if path == "res://scenes/main_menu.tscn":
		_is_leaving_to_menu = false
		GameState.toast_requested.emit("تعذر فتح القائمة الرئيسية. حاول مرة أخرى.", Color(1.0, 0.45, 0.35))

func _on_quit_to_menu() -> void:
	if _is_leaving_to_menu or Loader.is_busy():
		return
	_is_leaving_to_menu = true
	CrashTrace.mark("العودة من المباراة إلى القائمة الرئيسية")
	GameState.save_settings()
	GameState.match_active = false
	release_touches()
	for panel in [_pause_panel, _pause_backdrop, _end_panel, _shop_panel, _bag_panel, _weapon_wheel]:
		if panel:
			panel.visible = false
	get_tree().paused = false
	# افصل الغرفة قبل تبديل المشهد حتى لا تبقى جلسة LAN معلقة في القائمة.
	NetworkManager.leave_room()
	Loader.go("res://scenes/main_menu.tscn")

func _on_fire_down() -> void:
	if player: player.set_firing(true)

func _on_fire_up() -> void:
	if player: player.set_firing(false)

func _on_ads_pressed() -> void:
	if player: player.toggle_ads()

func _on_reload_pressed() -> void:
	if player: player.start_reload()

func _on_jump_pressed() -> void:
	if player: player.jump()

func _on_grenade_pressed() -> void:
	if player: player.throw_grenade()

func _on_sprint_pressed() -> void:
	if player: player.toggle_sprint()

func _on_crouch_pressed() -> void:
	if player: player.toggle_crouch()

func _on_bandage_pressed() -> void:
	if player: player.use_bandage()

func _on_vehicle_interact() -> void:
	if player: player.interact_vehicle()

func _on_door_interact() -> void:
	if player: player.interact_door()

func _on_bomb_interact() -> void:
	if player: player.interact_bomb()

func _sync_vehicle_inputs() -> void:
	if player == null:
		return
	if _steer_left_held and not _steer_right_held:
		player.vehicle_steer = -1.0
	elif _steer_right_held and not _steer_left_held:
		player.vehicle_steer = 1.0
	else:
		player.vehicle_steer = 0.0
	if _gas_held and not _brake_held:
		player.vehicle_throttle = 1.0
	elif _brake_held and not _gas_held:
		player.vehicle_throttle = -0.9
	else:
		player.vehicle_throttle = 0.0

func _on_steer_left_down() -> void:
	_steer_left_held = true
	_sync_vehicle_inputs()

func _on_steer_left_up() -> void:
	_steer_left_held = false
	_sync_vehicle_inputs()

func _on_steer_right_down() -> void:
	_steer_right_held = true
	_sync_vehicle_inputs()

func _on_steer_right_up() -> void:
	_steer_right_held = false
	_sync_vehicle_inputs()

func _on_gas_down() -> void:
	_gas_held = true
	_sync_vehicle_inputs()

func _on_gas_up() -> void:
	_gas_held = false
	_sync_vehicle_inputs()

func _on_brake_down() -> void:
	_brake_held = true
	_sync_vehicle_inputs()

func _on_brake_up() -> void:
	_brake_held = false
	_sync_vehicle_inputs()

func _on_seat_switch() -> void:
	if player: player.switch_vehicle_seat()

func _on_reverse_toggle_pressed() -> void:
	if player:
		player.toggle_vehicle_reverse()
		if _veh_reverse_btn:
			_veh_reverse_btn.ring_color = Color(0.98, 0.82, 0.25, 0.95) if player.vehicle_reverse_mode else Color(1, 1, 1, 0.62)
			_veh_reverse_btn.queue_redraw()

func _on_horn_pressed() -> void:
	if player: player.honk_vehicle()

func _on_turbo_down() -> void:
	if player: player.set_vehicle_turbo(true)

func _on_turbo_up() -> void:
	if player: player.set_vehicle_turbo(false)

func _on_repair_pressed() -> void:
	if player: player.use_repair_kit()

# تُستدعى قبل فتح الخريطة أو الإيقاف حتى لا تبقى العصا أو الإطلاق عالقة
func release_touches() -> void:
	_release_joystick()
	_look_touch_id = -1
	for n in find_children("*", "Button", true, false):
		if n is HudIconButton:
			n.force_release()
	if _steer_wheel:
		_steer_wheel.release()
	if player:
		player.vehicle_throttle = 0.0
		player.vehicle_steer = 0.0
		player.set_firing(false)

func _release_joystick() -> void:
	_joy_touch_id = -1
	if _joy_knob:
		_joy_knob.position = _knob_home
	if _joy_base:
		_place_fixed(_joy_base, 0.0, 1.0, 22.0, -242.0, _joy_size, _joy_size)
	if player:
		player.move_input = Vector2.ZERO

func _on_button_look(relative: Vector2) -> void:
	if player and not get_tree().paused:
		player.look_delta(relative.x, relative.y)

func _unhandled_input(event: InputEvent) -> void:
	# رفع الإصبع يُعالج دائماً، حتى لو فُتحت قائمة أثناء اللمس
	if event is InputEventScreenTouch and not event.pressed:
		if event.index == _joy_touch_id:
			_release_joystick()
		elif event.index == _look_touch_id:
			_look_touch_id = -1
		return
	if get_tree().get_first_node_in_group("map_open") != null:
		return
	if player == null or _pause_panel.visible or _end_panel.visible or (_weapon_wheel and _weapon_wheel.visible):
		return
	var vp := get_viewport().get_visible_rect().size
	if _shop_panel and _shop_panel.visible:
		return
	var half_w := vp.x * 0.45
	if event is InputEventScreenTouch:
		if event.position.x < half_w and _joy_touch_id == -1 and _foot_group.visible:
			_joy_touch_id = event.index
			var half_j := _joy_base.size * _joy_base.scale * 0.5
			var shown := Vector2(
				clampf(event.position.x, half_j.x + 8.0, vp.x * 0.40),
				clampf(event.position.y, half_j.y + 90.0, vp.y - half_j.y - 8.0)
			)
			# القياس من موضع اللمس نفسه حتى لا تقفز الحركة قرب الحواف
			_joy_center = event.position
			_joy_base.global_position = shown - half_j
			_joy_knob.position = _knob_home
		elif event.position.x >= half_w and _look_touch_id == -1:
			_look_touch_id = event.index
			_last_look_pos = event.position
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_id:
			var d: Vector2 = (event as InputEventScreenDrag).position - _joy_center
			d = d.limit_length(JOY_RADIUS)
			_joy_knob.position = _knob_home + d / _joy_base.scale.x
			# منطقة ميتة صغيرة ثم استجابة متدرجة
			var amount := clampf((d.length() / JOY_RADIUS - JOY_DEADZONE) / (1.0 - JOY_DEADZONE), 0.0, 1.0)
			player.move_input = d.normalized() * amount
		elif event.index == _look_touch_id:
			var delta: Vector2 = (event as InputEventScreenDrag).position - _last_look_pos
			_last_look_pos = event.position
			player.look_delta(clampf(delta.x, -220.0, 220.0), clampf(delta.y, -220.0, 220.0))

func _process(delta: float) -> void:
	if _swap_pending:
		_swap_pending_timer -= delta
		if _swap_pending_timer <= 0.0:
			_on_swap_answered_hud(NetworkManager.get_my_peer_id(), false)
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label:
			_toast_label.visible = false
	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0 and _hit_marker:
			_hit_marker.visible = false
	if _dmg_timer > 0.0:
		_dmg_timer -= delta
		_dmg_vignette.color = Color(0.95, 0.12, 0.10, clampf(_dmg_timer * 1.4, 0.0, 0.36))
	elif _current_hp <= 30 or _current_energy <= 25:
		_fatigue_pulse += delta * (4.5 if _current_hp <= 30 else 2.8)
		var pulse_a := (sin(_fatigue_pulse) * 0.5 + 0.5) * (0.18 if _current_hp <= 30 else 0.10)
		var pulse_col := Color(0.92, 0.12, 0.10, pulse_a) if _current_hp <= 30 else Color(0.95, 0.62, 0.12, pulse_a)
		_dmg_vignette.color = pulse_col
	elif _dmg_vignette.color.a > 0.0:
		_dmg_vignette.color.a = 0.0

	if _streak_timer > 0.0:
		_streak_timer -= delta
		if _streak_timer <= 0.0 and _lbl_streak:
			_lbl_streak.visible = false

	if GameState.show_fps:
		_fps_accum += delta
		if _fps_accum >= 0.4:
			_fps_accum = 0.0
			_lbl_fps.text = "%d" % Engine.get_frames_per_second()

	if _feed_entries.size() > 0:
		var dirty := false
		for i in range(_feed_entries.size() - 1, -1, -1):
			_feed_entries[i]["timer"] -= delta
			if _feed_entries[i]["timer"] <= 0.0:
				_feed_entries.remove_at(i)
				dirty = true
		if dirty:
			_render_killfeed()

	_minimap_timer -= delta
	if _minimap_timer <= 0.0:
		_minimap_timer = 0.2
		if _minimap and _minimap.has_method("queue_redraw"):
			_minimap.queue_redraw()

func _on_scores_changed(_b: int, _r: int) -> void:
	_on_team_scores_changed(GameState.team_scores)

func _on_team_scores_changed(scores: Dictionary) -> void:
	for t in _score_labels.keys():
		var lbl: Label = _score_labels[t]
		lbl.text = "%d" % int(scores.get(t, 0))

func _on_time_changed(sec: int) -> void:
	_lbl_timer.text = "%02d:%02d" % [sec / 60, sec % 60]

func _on_stats_changed(hp: int, armor: int, energy: int, ammo: int, res: int, _wname: String, grenades: int, bandages: int, reloading: bool, widx: int) -> void:
	_current_hp = hp
	_current_energy = energy
	_current_weapon_idx = widx
	_lbl_hp.text = "%d" % hp
	if player:
		_hp_bar.max_value = player.max_hp
		_armor_bar.max_value = maxi(100, player.base_armor)
	_hp_bar.value = hp
	UITheme.set_bar_color(_hp_bar, UITheme.CRIMSON if hp <= 30 else (UITheme.GOLD if hp <= 60 else UITheme.EMERALD))
	_lbl_armor.text = "%d" % armor
	_armor_bar.value = armor
	_energy_bar.value = clampi(energy, 0, 100)
	UITheme.set_bar_color(_energy_bar, UITheme.CRIMSON if energy < 25 else (UITheme.ORANGE if energy < 50 else Color(0.96, 0.78, 0.22)))
	if _btn_bandage:
		_btn_bandage.badge_text = "%d" % bandages
		_btn_bandage.disabled = bandages <= 0
		_btn_bandage.queue_redraw()
	if _btn_grenade:
		_btn_grenade.badge_text = "%d" % grenades
		_btn_grenade.disabled = grenades <= 0
		_btn_grenade.queue_redraw()
	if _weapon_btn:
		var wid: String = str(WeaponData.WEAPONS[clampi(widx, 0, WeaponData.WEAPONS.size() - 1)].get("id", "pistol"))
		_weapon_btn.icon_kind = "w_" + wid
		_weapon_btn.queue_redraw()
	if reloading:
		_lbl_ammo_top.text = "..."
		_lbl_ammo_top.add_theme_color_override("font_color", UITheme.ORANGE)
	else:
		_lbl_ammo_top.text = "%d/%d" % [ammo, res]
		_lbl_ammo_top.add_theme_color_override("font_color", UITheme.CRIMSON if ammo <= 3 else UITheme.GOLD)

func _on_reload_progress(ratio: float, active: bool) -> void:
	_reload_bar.visible = active
	_reload_bar.value = ratio * 100.0

func _on_sniper_scope_changed(active: bool) -> void:
	_sniper_scope.visible = active
	_crosshair.visible = not active

func _on_streak_achieved(label_txt: String) -> void:
	_lbl_streak.text = label_txt
	_lbl_streak.visible = true
	_streak_timer = 1.8

func _on_hit_confirmed(killed: bool, headshot: bool) -> void:
	_hit_marker.visible = true
	var col := Color(0.25, 0.96, 1.0) if headshot else (UITheme.GOLD if killed else UITheme.CRIMSON)
	if headshot and killed:
		col = UITheme.GOLD
	_hit_marker.scale = Vector2(1.30, 1.30) if headshot else Vector2.ONE
	for ch in _hit_marker.get_children():
		if ch is ColorRect:
			ch.color = col
	_hit_timer = 0.22 if (killed or headshot) else 0.11

func _on_player_damaged(_amount: int) -> void:
	_dmg_timer = 0.26

func _on_context_changed(_prompt: String, can_v: bool, can_d: bool, can_b: bool, in_v: bool, seat: int) -> void:
	var seat_changed := in_v and seat != _was_in_vehicle_seat
	if in_v != _was_in_vehicle or seat_changed:
		_was_in_vehicle = in_v
		_was_in_vehicle_seat = seat if in_v else -1
		release_touches()
		_steer_left_held = false
		_steer_right_held = false
		_gas_held = false
		_brake_held = false
		if player != null:
			player.vehicle_steer = 0.0
			player.vehicle_throttle = 0.0
	var is_driver := in_v and seat == 0
	var is_passenger := in_v and seat > 0
	_btn_bomb.visible = can_b and not in_v
	_btn_enter.visible = can_v and not can_b and not in_v
	_btn_door.visible = can_d and not can_v and not can_b and not in_v
	# السائق يقود فقط. الراكب يستعيد أزرار القتال دون الحركة أو أدوات القيادة.
	_foot_group.visible = not is_driver
	for control in _passenger_hidden_controls:
		if is_instance_valid(control):
			control.visible = not is_passenger
	_stats_box.visible = not in_v
	_veh_group.visible = is_driver
	_passenger_group.visible = is_passenger
	_veh_dash.visible = in_v
	if _btn_request_drive:
		if not is_passenger:
			_swap_pending = false
			_swap_pending_timer = 0.0
			_btn_request_drive.text = "طلب القيادة"
			_btn_request_drive.disabled = true
		else:
			var driver_empty := player != null and player.current_vehicle != null and player.current_vehicle.seats.size() > 0 and (player.current_vehicle.seats[0] == null or not is_instance_valid(player.current_vehicle.seats[0]))
			if _swap_pending:
				_btn_request_drive.text = "بانتظار الموافقة…"
				_btn_request_drive.disabled = true
			else:
				_btn_request_drive.text = "انتقل للقيادة" if driver_empty else "طلب القيادة"
				_btn_request_drive.disabled = false
	if _weapon_btn:
		_weapon_btn.visible = not is_driver
	if _lbl_ammo_top:
		_lbl_ammo_top.visible = not is_driver
	if is_driver and _veh_cam_btn:
		_veh_cam_btn.badge_text = "IN" if GameState.vehicle_camera_mode == 1 else "OUT"
		_veh_cam_btn.queue_redraw()
	if is_driver and _veh_reverse_btn and player:
		_veh_reverse_btn.ring_color = Color(0.98, 0.82, 0.25, 0.95) if player.vehicle_reverse_mode else Color(1, 1, 1, 0.62)
		_veh_reverse_btn.queue_redraw()

func _on_request_drive_pressed() -> void:
	if _swap_pending or player == null or player.current_vehicle == null:
		return
	# إن كان مقعد السائق فارغاً، نطلب أخذه مباشرة عبر المضيف.
	if player.current_vehicle.seats.size() > 0 and (player.current_vehicle.seats[0] == null or not is_instance_valid(player.current_vehicle.seats[0])):
		player.switch_vehicle_seat()
		return
	var vehicle_net := get_tree().get_first_node_in_group("vehicle_net") as VehicleNet
	if vehicle_net != null and vehicle_net.request_swap():
		_swap_pending = true
		_swap_pending_timer = 8.0
		if _btn_request_drive:
			_btn_request_drive.text = "بانتظار الموافقة…"
			_btn_request_drive.disabled = true
	else:
		GameState.show_toast("لا يوجد سائق متصل يمكنه قبول طلب القيادة")

func _on_swap_answered_hud(_peer: int, _accepted: bool) -> void:
	_swap_pending = false
	_swap_pending_timer = 0.0
	if _btn_request_drive:
		_btn_request_drive.text = "طلب القيادة"
		_btn_request_drive.disabled = not (player != null and player.current_vehicle != null and player.current_seat > 0)

func _on_vehicle_hud_updated(vis: bool, speed_kmh: int, vhp: int, vmax: int) -> void:
	_veh_dash.visible = vis
	if vis:
		var pct := float(vhp) / float(maxi(1, vmax)) * 100.0
		_lbl_speed.text = "%d km/h" % speed_kmh
		_veh_hp_bar.value = clampf(pct, 0.0, 100.0)
		UITheme.set_bar_color(_veh_hp_bar, UITheme.CRIMSON if pct <= 35.0 else (UITheme.GOLD if pct <= 65.0 else UITheme.EMERALD))

func _on_vehicle_fuel_updated(fuel_pct: int, turbo: bool) -> void:
	if _veh_fuel_bar:
		_veh_fuel_bar.value = clampi(fuel_pct, 0, 100)
		UITheme.set_bar_color(_veh_fuel_bar, UITheme.CRIMSON if fuel_pct <= 20 else (Color(0.28, 0.72, 1.0) if turbo else Color(0.96, 0.78, 0.22)))

func _on_killfeed(txt: String) -> void:
	_feed_entries.push_front({"text": txt, "timer": 4.5})
	if _feed_entries.size() > 3:
		_feed_entries.pop_back()
	_render_killfeed()

func _render_killfeed() -> void:
	var lines: PackedStringArray = []
	for e in _feed_entries:
		lines.append(str(e["text"]))
	_lbl_killfeed.text = "\n".join(lines)

func _on_match_ended(winner: String) -> void:
	release_touches()
	for panel in [_pause_panel, _pause_backdrop, _shop_panel, _bag_panel, _weapon_wheel]:
		if panel:
			panel.visible = false
	_end_panel.visible = true
	# إيقاف القتال بعد نهاية الجولة (في اللعب الفردي)
	if not GameState.is_multiplayer:
		get_tree().paused = true
	if GameState.game_mode == GameState.GameMode.ZOMBIE:
		_end_label.text = "نجوت من الزومبي!\nالموجة: %d | القتلى: %d" % [GameState.zombie_wave, GameState.zombies_killed]
	elif GameState.game_mode == GameState.GameMode.BOMB:
		_end_label.text = ("تم إبطال القنبلة" if GameState.bomb_state == "defused" else ("انفجرت القنبلة" if GameState.bomb_state == "exploded" else "انتهى الوقت")) + " — فوز %s!" % GameState.get_team_name(winner) + "\nإصابات الرأس: %d" % GameState.match_headshots
	else:
		var lines: PackedStringArray = ["فوز فرقة %s!" % GameState.get_team_name(winner)]
		var st := GameState.get_sorted_standings()
		for i in range(st.size()):
			var row: Dictionary = st[i]
			lines.append("%d. %s — %d نقطة" % [i + 1, str(row["name"]), int(row["score"])])
		lines.append("قتلاك: %d  |  رأس: %d" % [GameState.match_kills, GameState.match_headshots])
		_end_label.text = "\n".join(lines)

func _on_bag_toggle() -> void:
	if _bag_panel:
		_bag_panel.visible = not _bag_panel.visible

func _use_bag_item(ikey: String) -> void:
	if player == null:
		return
	match ikey:
		"medkit": player.use_medkit()
		"bandage": player.use_bandage()
		"drink": player.use_energy_drink()
		"water": player.use_water_bottle()
		"ration": player.use_ration()
		"grenade": player.throw_grenade()
		"smoke": player.throw_smoke_grenade()
		"repair": player.use_repair_kit()

func _on_survival_changed(water_value: int, food_value: int) -> void:
	if _hydration_bar:
		_hydration_bar.value = clampi(water_value, 0, 100)
		UITheme.set_bar_color(_hydration_bar, UITheme.CRIMSON if water_value < 20 else UITheme.BLUE)
	if _hunger_bar:
		_hunger_bar.value = clampi(food_value, 0, 100)
		UITheme.set_bar_color(_hunger_bar, UITheme.CRIMSON if food_value < 20 else UITheme.GOLD)
	if _lbl_survival:
		_lbl_survival.text = "الترطيب: %d%%  •  التغذية: %d%%" % [water_value, food_value]

func _on_supplies_changed(water_count: int, ration_count: int) -> void:
	if _bag_btn_labels.has("water"):
		(_bag_btn_labels["water"] as Button).text = "زجاجة ماء (%d)" % water_count
	if _bag_btn_labels.has("ration"):
		(_bag_btn_labels["ration"] as Button).text = "وجبة ميدانية (%d)" % ration_count

func _on_inventory_changed(mk: int, bd: int, dr: int, rk: int, sm: int, gr: int, bleeding: bool) -> void:
	_is_bleeding = bleeding
	if _lbl_bleed:
		_lbl_bleed.visible = bleeding
	if _bag_btn_labels.has("medkit"):
		(_bag_btn_labels["medkit"] as Button).text = "حقيبة إسعاف (%d)" % mk
	if _bag_btn_labels.has("bandage"):
		(_bag_btn_labels["bandage"] as Button).text = "ضمادة (%d)" % bd
	if _bag_btn_labels.has("drink"):
		(_bag_btn_labels["drink"] as Button).text = "مشروب طاقة (%d)" % dr
	if _bag_btn_labels.has("smoke"):
		(_bag_btn_labels["smoke"] as Button).text = "قنبلة دخان (%d)" % sm
	if _bag_btn_labels.has("repair"):
		(_bag_btn_labels["repair"] as Button).text = "إصلاح مركبة (%d)" % rk
	if _bag_btn_labels.has("grenade"):
		(_bag_btn_labels["grenade"] as Button).text = "قنبلة يدوية (%d)" % gr

func _on_money_changed(new_money: int, delta: int, _reason: String) -> void:
	if _money_label:
		_money_label.text = "$%d" % new_money
		_money_label.modulate = Color(0.42, 1.0, 0.52) if delta > 0 else (Color(1.0, 0.52, 0.42) if delta < 0 else Color.WHITE)
	if _shop_money_label:
		_shop_money_label.text = "رصيدك: $%d" % new_money

func _on_toast_requested(message: String, color: Color) -> void:
	# أثناء التسوّق تظهر الرسالة داخل المتجر نفسه
	if _shop_panel and _shop_panel.visible and _shop_money_label:
		_shop_money_label.text = "رصيدك: $%d — %s" % [GameState.money, message]
	if _toast_label:
		_toast_label.text = message
		_toast_label.modulate = color
		_toast_label.visible = true
		_toast_timer = 2.2

func _on_weapon_unlocked(_w_idx: int) -> void:
	if _shop_panel and _shop_panel.visible:
		_refresh_shop_items()
	if _weapon_wheel and _weapon_wheel.visible:
		_refresh_weapon_wheel()

func _on_shop_proximity_changed(near_shop: bool) -> void:
	if _btn_shop_open:
		_btn_shop_open.ring_color = Color(0.35, 1.0, 0.55, 1.0) if near_shop else Color(1.0, 0.85, 0.28, 0.80)
		_btn_shop_open.queue_redraw()

func _on_shop_toggle() -> void:
	if not _shop_panel:
		return
	if _shop_panel.visible:
		_on_shop_close()
		return
	release_touches()
	CrashTrace.mark("فتح المتجر")
	_shop_panel.visible = true
	_refresh_shop_items()
	# التسوّق بأمان: تتوقف اللعبة الفردية حتى تغلق المتجر
	if not GameState.is_multiplayer and not get_tree().paused:
		get_tree().paused = true
		_shop_paused = true

func _on_shop_close() -> void:
	if _shop_panel:
		_shop_panel.visible = false
	if _shop_paused:
		_shop_paused = false
		get_tree().paused = false

func _on_shop_tab_weapons() -> void:
	if _shop_weapons_box: _shop_weapons_box.visible = true
	if _shop_build_box: _shop_build_box.visible = false
	if _shop_tab_weapons: UITheme.style_button(_shop_tab_weapons, UITheme.BLUE)
	if _shop_tab_build: UITheme.style_button(_shop_tab_build, UITheme.SLATE)

func _on_shop_tab_build() -> void:
	if _shop_weapons_box: _shop_weapons_box.visible = false
	if _shop_build_box: _shop_build_box.visible = true
	if _shop_tab_weapons: UITheme.style_button(_shop_tab_weapons, UITheme.SLATE)
	if _shop_tab_build: UITheme.style_button(_shop_tab_build, UITheme.EMERALD)

func _refresh_shop_items() -> void:
	if _shop_money_label:
		_shop_money_label.text = "رصيدك: $%d" % GameState.money
	if _shop_weapons_box:
		for c in _shop_weapons_box.get_children():
			c.queue_free()
		for i in range(WeaponData.WEAPONS.size()):
			var w: Dictionary = WeaponData.WEAPONS[i]
			var owned: bool = GameState.has_weapon(i)
			var price: int = int(w.get("price", 0))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			_shop_weapons_box.add_child(row)
			var lbl: Label = UITheme.make_label("%s  (ضرر: %d | مخزن: %d)" % [str(w["name_ar"]), int(w["damage"]), int(w["mag_size"])], 15, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var btn := TapButton.new()
			btn.custom_minimum_size = Vector2(145, 42)
			if owned:
				btn.text = "تجهيز (مملوك)"
				UITheme.style_button(btn, UITheme.EMERALD)
			else:
				btn.text = "شراء $%d" % price
				UITheme.style_button(btn, Color(0.85, 0.58, 0.14))
			btn.pressed.connect(_on_buy_weapon_pressed.bind(i))
			row.add_child(btn)

		var sup_title := UITheme.make_label("الذخيرة والإسعافات:", 16, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		_shop_weapons_box.add_child(sup_title)
		var supplies := [
			{"key": "ammo", "name": "تعبئة ذخيرة السلاح الحالي", "price": 50},
			{"key": "medkit", "name": "حقيبة إسعاف (+50 دم)", "price": 80},
			{"key": "armor", "name": "درع واقي (+60 درع)", "price": 100},
			{"key": "grenade", "name": "قنبلتان يدويتان ×2", "price": 75},
			{"key": "repair", "name": "عدة إصلاح للمركبات", "price": 90}
		]
		for sp in supplies:
			var srow := HBoxContainer.new()
			srow.add_theme_constant_override("separation", 10)
			_shop_weapons_box.add_child(srow)
			var slbl: Label = UITheme.make_label(str(sp["name"]), 15, Color(0.92, 0.94, 0.98), HORIZONTAL_ALIGNMENT_RIGHT)
			slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			srow.add_child(slbl)
			var sbtn := TapButton.new()
			sbtn.custom_minimum_size = Vector2(145, 40)
			sbtn.text = "شراء $%d" % int(sp["price"])
			UITheme.style_button(sbtn, UITheme.BLUE)
			sbtn.pressed.connect(_on_buy_supply_pressed.bind(str(sp["key"])))
			srow.add_child(sbtn)

	if _shop_build_box:
		for c in _shop_build_box.get_children():
			c.queue_free()
		var info_lbl := UITheme.make_label("اختر نوع البيت ليبدأ العمال بالبناء أمامك فوراً على أقرب أرض جاهزة!", 14, Color(0.75, 0.92, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_shop_build_box.add_child(info_lbl)
		for t in ConstructionSiteScript.TIER_INFO:
			var brow := HBoxContainer.new()
			brow.add_theme_constant_override("separation", 10)
			_shop_build_box.add_child(brow)
			var bcol := VBoxContainer.new()
			bcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			brow.add_child(bcol)
			var bname: Label = UITheme.make_label(str(t["name_ar"]), 16, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
			bcol.add_child(bname)
			var bdesc: Label = UITheme.make_label(str(t["desc_ar"]), 13, Color(0.84, 0.88, 0.94), HORIZONTAL_ALIGNMENT_RIGHT)
			bcol.add_child(bdesc)
			var bbtn := TapButton.new()
			bbtn.custom_minimum_size = Vector2(155, 48)
			bbtn.text = "اطلب العمال $%d" % int(t["price"])
			UITheme.style_button(bbtn, UITheme.EMERALD)
			bbtn.pressed.connect(_on_order_build_pressed.bind(int(t["id"])))
			brow.add_child(bbtn)

func _on_buy_weapon_pressed(w_idx: int) -> void:
	if GameState.has_weapon(w_idx):
		if player:
			player.equip_weapon(w_idx)
		_on_shop_close()
		return
	if GameState.buy_weapon(w_idx):
		if player:
			player.on_weapon_purchased(w_idx)
		_refresh_shop_items()

func _on_buy_supply_pressed(item_key: String) -> void:
	if player and player.buy_shop_supply(item_key):
		_refresh_shop_items()

func _on_order_build_pressed(tier: int) -> void:
	var nodes := get_tree().get_nodes_in_group("construction_manager")
	if nodes.is_empty():
		GameState.show_toast("موقع البناء غير متاح حالياً", Color(1.0, 0.45, 0.35))
		return
	var cm: Node3D = nodes[0] as Node3D
	if cm and cm.has_method("request_build_by_player") and bool(cm.call("request_build_by_player", tier)):
		_on_shop_close()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _joy_base:
		release_touches()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and get_tree().get_first_node_in_group("map_open") == null:
		_handle_back_action()

func _handle_back_action() -> void:
	if _weapon_wheel and _weapon_wheel.visible:
		_weapon_wheel.visible = false
		return
	if _shop_panel and _shop_panel.visible:
		_on_shop_close()
		return
	if _bag_panel and _bag_panel.visible:
		_bag_panel.visible = false
		return
	if _pause_panel and _pause_panel.visible:
		_on_resume_pressed()
		return
	_on_pause_pressed()

# ==============================================================================
# CUSTOM VECTOR ICON & CONTROL CLASSES (SFG2 CLEAN MINIMAL STYLE)
# ==============================================================================

class HudIconButton extends Button:
	signal multi_press
	signal multi_release
	signal look_drag(relative: Vector2)
	var icon_kind: String = "fire"
	var icon_color: Color = Color(1, 1, 1, 0.94)
	var bg_color: Color = Color(0.05, 0.07, 0.11, 0.44)
	var ring_color: Color = Color(1, 1, 1, 0.62)
	var badge_text: String = ""
	var _touch_ids: Array[int] = []
	var _mouse_down := false

	# لا نعتمد على الفأرة المحاكاة من اللمس لأنها تتبع الإصبع الأول فقط،
	# فتتعطل الأزرار أثناء الإمساك بعصا الحركة. نعالج كل إصبع بأنفسنا.
	func _init() -> void:
		button_mask = 0

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and not _touch_ids.has(event.index):
				_touch_ids.append(event.index)
				if _touch_ids.size() == 1:
					_down()
			accept_event()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if event.pressed:
				_mouse_down = true
				_down()
			elif _mouse_down:
				_mouse_down = false
				_up()

	func _input(event: InputEvent) -> void:
		if event is InputEventScreenTouch and not event.pressed and _touch_ids.has(event.index):
			_touch_ids.erase(event.index)
			if _touch_ids.is_empty():
				_up()
		elif event is InputEventScreenDrag and _touch_ids.has(event.index):
			look_drag.emit(event.relative)

	func _down() -> void:
		if disabled:
			return
		multi_press.emit()
		pressed.emit()
		queue_redraw()

	func _up() -> void:
		multi_release.emit()
		queue_redraw()

	func force_release() -> void:
		if _touch_ids.is_empty() and not _mouse_down:
			return
		_touch_ids.clear()
		_mouse_down = false
		_up()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 2.0
		var down: bool = _mouse_down or not _touch_ids.is_empty()
		var fill: Color = bg_color.lightened(0.22) if down else bg_color
		if disabled:
			fill.a *= 0.45
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 36, ring_color if not down else Color(1.0, 0.92, 0.45, 0.95), 2.0, true)

		var col: Color = icon_color
		if disabled:
			col.a *= 0.45
		var s: float = r * 0.60
		match icon_kind:
			"fire":
				draw_arc(c, s * 0.72, 0.0, TAU, 24, col, 2.2, true)
				draw_line(c + Vector2(-s, 0), c + Vector2(-s * 0.42, 0), col, 2.2, true)
				draw_line(c + Vector2(s * 0.42, 0), c + Vector2(s, 0), col, 2.2, true)
				draw_line(c + Vector2(0, -s), c + Vector2(0, -s * 0.42), col, 2.2, true)
				draw_line(c + Vector2(0, s * 0.42), c + Vector2(0, s), col, 2.2, true)
				draw_circle(c, s * 0.22, col)
			"ads":
				draw_arc(c, s * 0.78, 0.0, TAU, 24, col, 2.0, true)
				draw_line(c + Vector2(-s * 0.95, 0), c + Vector2(s * 0.95, 0), col, 1.5, true)
				draw_line(c + Vector2(0, -s * 0.95), c + Vector2(0, s * 0.95), col, 1.5, true)
				draw_circle(c, 2.2, Color(1.0, 0.32, 0.28, 0.95))
			"reload":
				draw_arc(c, s * 0.68, 0.4, TAU - 0.55, 22, col, 2.4, true)
				var tip := c + Vector2(cos(TAU - 0.55), sin(TAU - 0.55)) * (s * 0.68)
				draw_line(tip, tip + Vector2(-6.0, -5.0), col, 2.2, true)
				draw_line(tip, tip + Vector2(-6.0, 4.0), col, 2.2, true)
			"jump":
				draw_line(c + Vector2(-s * 0.65, s * 0.25), c + Vector2(0, -s * 0.48), col, 2.8, true)
				draw_line(c + Vector2(s * 0.65, s * 0.25), c + Vector2(0, -s * 0.48), col, 2.8, true)
				draw_line(c + Vector2(-s * 0.45, s * 0.58), c + Vector2(s * 0.45, s * 0.58), col, 2.2, true)
			"crouch":
				draw_line(c + Vector2(-s * 0.60, -s * 0.15), c + Vector2(0, s * 0.48), col, 2.8, true)
				draw_line(c + Vector2(s * 0.60, -s * 0.15), c + Vector2(0, s * 0.48), col, 2.8, true)
				draw_circle(c + Vector2(0, -s * 0.52), s * 0.22, col)
			"sprint":
				draw_line(c + Vector2(-s * 0.55, -s * 0.48), c + Vector2(-s * 0.05, 0), col, 2.4, true)
				draw_line(c + Vector2(-s * 0.55, s * 0.48), c + Vector2(-s * 0.05, 0), col, 2.4, true)
				draw_line(c + Vector2(s * 0.05, -s * 0.48), c + Vector2(s * 0.58, 0), col, 2.4, true)
				draw_line(c + Vector2(s * 0.05, s * 0.48), c + Vector2(s * 0.58, 0), col, 2.4, true)
			"grenade":
				draw_circle(c + Vector2(0, s * 0.15), s * 0.52, col)
				draw_rect(Rect2(c + Vector2(-s * 0.22, -s * 0.58), Vector2(s * 0.44, s * 0.34)), col)
				draw_arc(c + Vector2(s * 0.36, -s * 0.44), s * 0.20, 0.0, TAU, 14, col, 1.8, true)
			"bandage":
				var t := s * 0.28
				draw_rect(Rect2(c + Vector2(-t, -s * 0.72), Vector2(t * 2.0, s * 1.44)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.72, -t), Vector2(s * 1.44, t * 2.0)), col)
			"bag":
				draw_rect(Rect2(c + Vector2(-s * 0.55, -s * 0.35), Vector2(s * 1.1, s * 1.0)), col, false, 2.2)
				draw_arc(c + Vector2(0, -s * 0.35), s * 0.32, PI, TAU, 14, col, 2.2, true)
				draw_line(c + Vector2(-s * 0.55, s * 0.10), c + Vector2(s * 0.55, s * 0.10), col, 1.8, true)
			"shop":
				var pts := PackedVector2Array([
					c + Vector2(-s * 0.80, -s * 0.50),
					c + Vector2(-s * 0.52, -s * 0.50),
					c + Vector2(-s * 0.30, s * 0.30),
					c + Vector2(s * 0.62, s * 0.30),
					c + Vector2(s * 0.80, -s * 0.22),
					c + Vector2(-s * 0.42, -s * 0.22)
				])
				draw_polyline(pts, col, 2.2, true)
				draw_circle(c + Vector2(-s * 0.22, s * 0.60), s * 0.14, col)
				draw_circle(c + Vector2(s * 0.50, s * 0.60), s * 0.14, col)
			"menu":
				for yy in [-0.46, 0.0, 0.46]:
					draw_line(c + Vector2(-s * 0.62, s * yy), c + Vector2(s * 0.62, s * yy), col, 2.5, true)
			"close":
				draw_line(c + Vector2(-s * 0.5, -s * 0.5), c + Vector2(s * 0.5, s * 0.5), col, 2.6, true)
				draw_line(c + Vector2(-s * 0.5, s * 0.5), c + Vector2(s * 0.5, -s * 0.5), col, 2.6, true)
			"car_enter", "car_exit":
				# Crisp car door outline with entry/exit arrow
				var door_pts := PackedVector2Array([
					c + Vector2(-s * 0.62, -s * 0.05),
					c + Vector2(-s * 0.18, -s * 0.60),
					c + Vector2(s * 0.58, -s * 0.60),
					c + Vector2(s * 0.58, s * 0.58),
					c + Vector2(-s * 0.62, s * 0.58),
					c + Vector2(-s * 0.62, -s * 0.05),
				])
				draw_polyline(door_pts, col, 2.4, true)
				draw_line(c + Vector2(-s * 0.56, -s * 0.02), c + Vector2(s * 0.56, -s * 0.02), col, 1.8, true)
				if icon_kind == "car_enter":
					draw_line(c + Vector2(-s * 0.25, s * 0.28), c + Vector2(s * 0.30, s * 0.28), col, 2.4, true)
					draw_line(c + Vector2(s * 0.12, s * 0.12), c + Vector2(s * 0.32, s * 0.28), col, 2.2, true)
					draw_line(c + Vector2(s * 0.12, s * 0.44), c + Vector2(s * 0.32, s * 0.28), col, 2.2, true)
				else:
					draw_line(c + Vector2(s * 0.30, s * 0.28), c + Vector2(-s * 0.25, s * 0.28), col, 2.4, true)
					draw_line(c + Vector2(-s * 0.08, s * 0.12), c + Vector2(-s * 0.28, s * 0.28), col, 2.2, true)
					draw_line(c + Vector2(-s * 0.08, s * 0.44), c + Vector2(-s * 0.28, s * 0.28), col, 2.2, true)
			"door":
				draw_rect(Rect2(c + Vector2(-s * 0.46, -s * 0.68), Vector2(s * 0.92, s * 1.36)), col, false, 2.3)
				draw_circle(c + Vector2(s * 0.22, 0), s * 0.11, col)
			"talk":
				draw_rect(Rect2(c + Vector2(-s * 0.62, -s * 0.52), Vector2(s * 1.24, s * 0.86)), col, false, 2.3)
				draw_line(c + Vector2(-s * 0.28, s * 0.34), c + Vector2(-s * 0.46, s * 0.68), col, 2.3, true)
				draw_line(c + Vector2(-s * 0.46, s * 0.68), c + Vector2(s * 0.04, s * 0.34), col, 2.3, true)
				for k in [-0.3, 0.0, 0.3]:
					draw_circle(c + Vector2(s * k, -s * 0.09), s * 0.08, col)
			"bomb":
				draw_circle(c + Vector2(0, s * 0.16), s * 0.52, col)
				draw_line(c + Vector2(0, -s * 0.36), c + Vector2(s * 0.32, -s * 0.68), col, 2.2, true)
				draw_circle(c + Vector2(s * 0.38, -s * 0.72), s * 0.13, Color(1.0, 0.85, 0.22))
			"steer_left":
				var tri_l := PackedVector2Array([
					c + Vector2(-s * 0.52, 0),
					c + Vector2(s * 0.42, -s * 0.58),
					c + Vector2(s * 0.42, s * 0.58)
				])
				draw_colored_polygon(tri_l, col)
			"steer_right":
				var tri_r := PackedVector2Array([
					c + Vector2(s * 0.52, 0),
					c + Vector2(-s * 0.42, -s * 0.58),
					c + Vector2(-s * 0.42, s * 0.58)
				])
				draw_colored_polygon(tri_r, col)
			"gas":
				draw_rect(Rect2(c + Vector2(-s * 0.42, -s * 0.66), Vector2(s * 0.84, s * 1.32)), col, false, 2.4)
				draw_line(c + Vector2(-s * 0.22, -s * 0.24), c + Vector2(s * 0.22, -s * 0.24), col, 2.0, true)
				draw_line(c + Vector2(-s * 0.22, 0.0), c + Vector2(s * 0.22, 0.0), col, 2.0, true)
				draw_line(c + Vector2(-s * 0.22, s * 0.24), c + Vector2(s * 0.22, s * 0.24), col, 2.0, true)
			"brake":
				draw_rect(Rect2(c + Vector2(-s * 0.68, -s * 0.42), Vector2(s * 1.36, s * 0.84)), col, false, 2.4)
				draw_line(c + Vector2(-s * 0.44, 0.0), c + Vector2(s * 0.44, 0.0), col, 2.8, true)
			"reverse":
				var font: Font = ThemeDB.fallback_font
				draw_string(font, c + Vector2(-7.0, 7.0), "R", HORIZONTAL_ALIGNMENT_CENTER, -1, 20, col)
			"nitro":
				var bolt := PackedVector2Array([
					c + Vector2(s * 0.14, -s * 0.72),
					c + Vector2(-s * 0.42, s * 0.06),
					c + Vector2(s * 0.04, s * 0.06),
					c + Vector2(-s * 0.16, s * 0.72),
					c + Vector2(s * 0.44, -s * 0.06),
					c + Vector2(-s * 0.02, -s * 0.06),
				])
				draw_colored_polygon(bolt, col)
			"horn":
				var spk := PackedVector2Array([
					c + Vector2(-s * 0.58, -s * 0.24),
					c + Vector2(-s * 0.24, -s * 0.24),
					c + Vector2(s * 0.16, -s * 0.58),
					c + Vector2(s * 0.16, s * 0.58),
					c + Vector2(-s * 0.24, s * 0.24),
					c + Vector2(-s * 0.58, s * 0.24),
				])
				draw_colored_polygon(spk, col)
				draw_arc(c + Vector2(s * 0.22, 0), s * 0.34, -0.75, 0.75, 10, col, 2.0, true)
			"repair":
				draw_line(c + Vector2(-s * 0.52, s * 0.52), c + Vector2(s * 0.32, -s * 0.32), col, 3.0, true)
				draw_arc(c + Vector2(s * 0.42, -s * 0.42), s * 0.26, 0.6, TAU - 0.6, 12, col, 2.2, true)
			"seat":
				draw_line(c + Vector2(-s * 0.52, -s * 0.22), c + Vector2(s * 0.52, -s * 0.22), col, 2.2, true)
				draw_line(c + Vector2(s * 0.28, -s * 0.44), c + Vector2(s * 0.52, -s * 0.22), col, 2.0, true)
				draw_line(c + Vector2(s * 0.52, s * 0.22), c + Vector2(-s * 0.52, s * 0.22), col, 2.2, true)
				draw_line(c + Vector2(-s * 0.28, s * 0.44), c + Vector2(-s * 0.52, s * 0.22), col, 2.0, true)
			"camera":
				draw_rect(Rect2(c + Vector2(-s * 0.68, -s * 0.48), Vector2(s * 1.36, s * 0.82)), col, false, 2.2)
				draw_circle(c + Vector2(0, -s * 0.06), s * 0.25, col)
				draw_rect(Rect2(c + Vector2(-s * 0.26, -s * 0.68), Vector2(s * 0.52, s * 0.20)), col)
			"steer_toggle":
				draw_arc(c + Vector2(0, -s * 0.08), s * 0.58, 0.0, TAU, 22, col, 2.4, true)
				draw_line(c + Vector2(-s * 0.54, -s * 0.08), c + Vector2(s * 0.54, -s * 0.08), col, 2.0, true)
				draw_line(c + Vector2(0, -s * 0.08), c + Vector2(0, s * 0.48), col, 2.0, true)
				draw_circle(c + Vector2(0, -s * 0.08), s * 0.14, col)
			"w_pistol":
				draw_rect(Rect2(c + Vector2(-s * 0.58, -s * 0.30), Vector2(s * 1.18, s * 0.34)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.46, s * 0.02), Vector2(s * 0.32, s * 0.52)), col)
			"w_smg":
				draw_rect(Rect2(c + Vector2(-s * 0.72, -s * 0.24), Vector2(s * 1.44, s * 0.30)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.14, s * 0.06), Vector2(s * 0.20, s * 0.48)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.52, s * 0.06), Vector2(s * 0.22, s * 0.38)), col)
			"w_shotgun":
				draw_rect(Rect2(c + Vector2(-s * 0.82, -s * 0.18), Vector2(s * 1.64, s * 0.26)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.22, s * 0.08), Vector2(s * 0.50, s * 0.16)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.82, 0.04), Vector2(s * 0.34, s * 0.32)), col)
			"w_rifle":
				draw_rect(Rect2(c + Vector2(-s * 0.86, -s * 0.20), Vector2(s * 1.72, s * 0.26)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.10, s * 0.06), Vector2(s * 0.22, s * 0.46)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.48, s * 0.06), Vector2(s * 0.20, s * 0.34)), col)
			"w_sniper":
				draw_rect(Rect2(c + Vector2(-s * 0.90, -s * 0.12), Vector2(s * 1.80, s * 0.18)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.30, -s * 0.38), Vector2(s * 0.62, s * 0.20)), col)
				draw_rect(Rect2(c + Vector2(-s * 0.88, 0.04), Vector2(s * 0.32, s * 0.28)), col)

		if badge_text != "":
			var font: Font = ThemeDB.fallback_font
			if icon_kind == "camera" or icon_kind == "steer_toggle":
				# Clean pill centered at the bottom edge so it never covers the icon lens
				draw_rect(Rect2(Vector2(c.x - 15.0, size.y - 16.0), Vector2(30.0, 14.0)), Color(0.06, 0.09, 0.14, 0.92), true)
				draw_string(font, Vector2(c.x - 15.0, size.y - 5.5), badge_text, HORIZONTAL_ALIGNMENT_CENTER, 30.0, 10, Color(1.0, 0.92, 0.40))
			else:
				var bpos := Vector2(size.x - 15.0, size.y - 6.0)
				draw_circle(bpos + Vector2(-1.0, -5.0), 11.0, Color(0.08, 0.10, 0.15, 0.92))
				draw_string(font, Vector2(size.x - 28.0, size.y - 7.0), badge_text, HORIZONTAL_ALIGNMENT_CENTER, 24.0, 10, Color(1.0, 0.92, 0.40))

class JoystickVisual extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 3.0
		draw_circle(c, r, Color(0.04, 0.06, 0.10, 0.28))
		draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.68), 2.0, true)
		var d := r * 0.72
		var ac := Color(1.0, 1.0, 1.0, 0.78)
		# Up, Down, Left, Right crisp triangles
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d - 5), c + Vector2(-6, -d + 5), c + Vector2(6, -d + 5)]), ac)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, d + 5), c + Vector2(-6, d - 5), c + Vector2(6, d - 5)]), ac)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-d - 5, 0), c + Vector2(-d + 5, -6), c + Vector2(-d + 5, 6)]), ac)
		draw_colored_polygon(PackedVector2Array([c + Vector2(d + 5, 0), c + Vector2(d - 5, -6), c + Vector2(d - 5, 6)]), ac)

class WeaponWheelRing extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 6.0
		draw_circle(c, r, Color(0.04, 0.06, 0.10, 0.42))
		draw_arc(c, r, 0.0, TAU, 48, Color(0.98, 0.82, 0.28, 0.55), 2.2, true)
		draw_arc(c, r * 0.40, 0.0, TAU, 32, Color(1, 1, 1, 0.22), 1.4, true)

class SteeringWheelControl extends Control:
	signal steer_changed(value: float)
	var _angle: float = 0.0
	var _touch_id: int = -1
	var _drag_prev_angle: float = 0.0
	const MAX_ANGLE := 1.45 # ~83 deg each side

	func _gui_input(event: InputEvent) -> void:
		var c := size * 0.5
		if event is InputEventScreenTouch:
			if event.pressed and _touch_id == -1:
				_touch_id = event.index
				_drag_prev_angle = (event.position - c).angle()
			elif not event.pressed and event.index == _touch_id:
				_touch_id = -1
		elif event is InputEventScreenDrag and event.index == _touch_id:
			var cur: float = (event.position - c).angle()
			var diff: float = wrapf(cur - _drag_prev_angle, -PI, PI)
			_drag_prev_angle = cur
			_angle = clampf(_angle + diff, -MAX_ANGLE, MAX_ANGLE)
			steer_changed.emit(clampf(_angle / MAX_ANGLE, -1.0, 1.0))
			queue_redraw()
		elif event is InputEventMouseButton:
			if event.pressed and _touch_id == -1:
				_touch_id = 999
				_drag_prev_angle = (event.position - c).angle()
			elif not event.pressed and _touch_id == 999:
				_touch_id = -1
		elif event is InputEventMouseMotion and _touch_id == 999:
			var cur: float = (event.position - c).angle()
			var diff: float = wrapf(cur - _drag_prev_angle, -PI, PI)
			_drag_prev_angle = cur
			_angle = clampf(_angle + diff, -MAX_ANGLE, MAX_ANGLE)
			steer_changed.emit(clampf(_angle / MAX_ANGLE, -1.0, 1.0))
			queue_redraw()

	func release() -> void:
		_touch_id = -1

	func _input(event: InputEvent) -> void:
		if event is InputEventScreenTouch and not event.pressed and event.index == _touch_id:
			_touch_id = -1

	func _process(delta: float) -> void:
		if _touch_id == -1 and absf(_angle) > 0.005:
			_angle = lerpf(_angle, 0.0, minf(1.0, delta * 9.0))
			if absf(_angle) <= 0.01:
				_angle = 0.0
			steer_changed.emit(clampf(_angle / MAX_ANGLE, -1.0, 1.0))
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 8.0
		draw_circle(c, r, Color(0.05, 0.07, 0.11, 0.34))
		draw_arc(c, r, 0.0, TAU, 40, Color(0.92, 0.95, 1.0, 0.85), 9.0, true)
		draw_arc(c, r, 0.0, TAU, 40, Color(0.18, 0.22, 0.28, 0.75), 3.0, true)
		# Top alignment notch
		var notch_ang: float = _angle - PI * 0.5
		var n_pos: Vector2 = c + Vector2(cos(notch_ang), sin(notch_ang)) * r
		draw_circle(n_pos, 5.5, Color(0.98, 0.80, 0.22, 0.95))
		# 3 spokes rotated by _angle
		for base_a in [0.0, PI, PI * 0.5]:
			var a: float = _angle + float(base_a)
			draw_line(c, c + Vector2(cos(a), sin(a)) * (r - 4.0), Color(0.88, 0.92, 0.98, 0.80), 6.0, true)
		draw_circle(c, r * 0.28, Color(0.10, 0.14, 0.20, 0.90))
		draw_arc(c, r * 0.28, 0.0, TAU, 24, Color(0.98, 0.80, 0.22, 0.82), 2.2, true)

class MinimapRadar extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.10, 0.70), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.55), false, 1.6)
		var center := size * 0.5
		var pad := 5.0
		var scale := minf((size.x * 0.5 - pad) / 400.0, (size.y * 0.5 - pad) / 400.0)
		draw_line(Vector2(center.x, 4), Vector2(center.x, size.y - 4), Color(0.35, 0.35, 0.38, 0.55), 3.0)
		draw_line(Vector2(4, center.y), Vector2(size.x - 4, center.y), Color(0.35, 0.35, 0.38, 0.55), 3.0)
		for lane in [-290.0, 290.0]:
			var rx: float = center.x + float(lane) * scale
			var rz: float = center.y + float(lane) * scale
			draw_line(Vector2(rx, pad), Vector2(rx, size.y - pad), Color(0.32, 0.35, 0.39, 0.35), 1.0)
			draw_line(Vector2(pad, rz), Vector2(size.x - pad, rz), Color(0.32, 0.35, 0.39, 0.35), 1.0)
		if get_tree() == null:
			return
		var map := get_tree().get_first_node_in_group("map_screen") as MapScreen
		if map and map.has_waypoint:
			var wp := center + Vector2(map.waypoint.x, map.waypoint.z) * scale
			draw_circle(wp, 4.0, Color(1.0, 0.25, 0.2))
		for hall in get_tree().get_nodes_in_group("city_hall"):
			var hp2: Vector2 = center + Vector2((hall as Node3D).global_position.x, (hall as Node3D).global_position.z) * scale
			draw_circle(hp2, 4.5, Color(0.4, 0.85, 1.0))
		for sh in get_tree().get_nodes_in_group("shop_hub"):
			if sh is Node3D:
				var sp: Vector2 = center + Vector2((sh as Node3D).global_position.x, (sh as Node3D).global_position.z) * scale
				sp = Vector2(clampf(sp.x, pad, size.x - pad), clampf(sp.y, pad, size.y - pad))
				draw_rect(Rect2(sp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(1.0, 0.85, 0.15))
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v is Node3D and not v.is_destroyed:
				var p: Vector2 = center + Vector2((v as Node3D).global_position.x, (v as Node3D).global_position.z) * scale
				p = Vector2(clampf(p.x, pad, size.x - pad), clampf(p.y, pad, size.y - pad))
				draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.98, 0.85, 0.28))
		for c in get_tree().get_nodes_in_group("combatants"):
			if c is Node3D and ("is_dead" in c and not c.is_dead):
				var p: Vector2 = center + Vector2((c as Node3D).global_position.x, (c as Node3D).global_position.z) * scale
				p = Vector2(clampf(p.x, pad, size.x - pad), clampf(p.y, pad, size.y - pad))
				if c.is_in_group("players"):
					var fwd: Vector3 = -(c as Node3D).global_transform.basis.z
					var f2 := Vector2(fwd.x, fwd.z).normalized() * 8.0
					draw_line(p, p + f2, Color(0.3, 1.0, 0.45), 2.0)
					draw_circle(p, 3.2, Color(0.3, 1.0, 0.45))
				else:
					var col := GameState.get_team_color(str(c.team))
					draw_circle(p, 2.3, col)
