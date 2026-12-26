extends CanvasLayer

const ConstructionSiteScript = preload("res://scripts/world/construction_site.gd")

var player: PlayerController = null

# Top HUD
var _lbl_blue: Label
var _lbl_red: Label
var _score_labels: Dictionary = {}
var _lbl_stealth: Label
var _lbl_timer: Label
var _lbl_compass: Label
var _lbl_objective: Label
var _lbl_fps: Label
var _lbl_streak: Label
var _streak_timer: float = 0.0

# Bottom stats & bars
var _hp_bar: ProgressBar
var _armor_bar: ProgressBar
var _energy_bar: ProgressBar
var _lbl_hp: Label
var _lbl_armor: Label
var _lbl_energy: Label
var _btn_bandage: Button
var _pause_stats_lbl: Label
var _lbl_ammo: Label
var _lbl_weapon: Label
var _lbl_grenades: Label
var _lbl_context: Label
var _lbl_killfeed: Label
var _weapon_slot_btns: Array[Button] = []

# Vehicle dashboard
var _veh_dash: PanelContainer
var _vehicle_reverse_btn: Button
var _lbl_speed: Label
var _veh_hp_bar: ProgressBar
var _veh_fuel_bar: ProgressBar
var _lbl_fuel: Label
var _lbl_bleed: Label
var _lbl_weather: Label
var _bag_panel: PanelContainer
var _hydration_bar: ProgressBar
var _hunger_bar: ProgressBar
var _lbl_survival: Label
var _bag_btn_labels: Dictionary = {}
var _is_bleeding: bool = false

# Crosshair / hit marker / reload / scope / vignette
var _crosshair: Control
var _hit_marker: Control
var _reload_bar: ProgressBar
var _sniper_scope: Control
var _dmg_vignette: ColorRect

# Killfeed history
var _feed_entries: Array = []

# Control groups & panels
var _foot_group: Control
var _veh_group: Control
var _btn_enter: Button
var _btn_door: Button
var _btn_bomb: Button
var _btn_pause: Button
var _pause_panel: PanelContainer
var _end_panel: PanelContainer
var _end_label: Label
var _minimap: Control

# Touch tracking
var _joy_base: Panel
var _joy_knob: Panel
var _joy_touch_id: int = -1
var _joy_center: Vector2 = Vector2.ZERO
var _joy_home_pos: Vector2 = Vector2.ZERO
var _joy_home_captured: bool = false
var _current_hp: int = 100
var _current_energy: int = 100
var _fatigue_pulse: float = 0.0
var _look_touch_id: int = -1
var _last_look_pos: Vector2 = Vector2.ZERO
var _hit_timer: float = 0.0
var _dmg_timer: float = 0.0
var _fps_accum: float = 0.0
var _money_label: Label = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _btn_shop_open: Button = null
var _shop_panel: PanelContainer = null
var _shop_weapons_box: VBoxContainer = null
var _shop_build_box: VBoxContainer = null
var _shop_tab_weapons: Button = null
var _shop_tab_build: Button = null
var _shop_money_label: Label = null

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	GameState.scores_changed.connect(_on_scores_changed)
	GameState.team_scores_changed.connect(_on_team_scores_changed)
	GameState.match_time_changed.connect(_on_time_changed)
	GameState.match_ended.connect(_on_match_ended)
	GameState.kill_feed_added.connect(_on_killfeed)
	GameState.objective_changed.connect(_on_objective_changed)
	GameState.settings_changed.connect(_apply_control_opacity)
	GameState.money_changed.connect(_on_money_changed)
	GameState.toast_requested.connect(_on_toast_requested)
	GameState.weapon_unlocked.connect(_on_weapon_unlocked)
	_on_money_changed(GameState.money, 0, "")
	_on_scores_changed(GameState.blue_score, GameState.red_score)
	_on_time_changed(GameState.time_left)
	_apply_control_opacity()

func bind_player(p: PlayerController) -> void:
	player = p
	player.stats_changed.connect(_on_stats_changed)
	player.hit_confirmed.connect(_on_hit_confirmed)
	player.damaged.connect(_on_player_damaged)
	player.reload_progress.connect(_on_reload_progress)
	player.sniper_scope_changed.connect(_on_sniper_scope_changed)
	player.streak_achieved.connect(_on_streak_achieved)
	player.context_changed.connect(_on_context_changed)
	player.vehicle_hud_updated.connect(_on_vehicle_hud_updated)
	player.stealth_changed.connect(_on_stealth_changed)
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

	# --- TOP COMPASS BAR ---
	_lbl_compass = UITheme.make_label("ش • 000°", 13, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_compass.anchor_left = 0.42; _lbl_compass.anchor_right = 0.58
	_lbl_compass.offset_top = 4; _lbl_compass.offset_bottom = 22
	root.add_child(_lbl_compass)

	# --- TOP SCOREBOARD ---
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.20; top_bar.anchor_right = 0.80
	top_bar.offset_top = 22; top_bar.offset_bottom = 62
	top_bar.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.GLASS, Color(0.96, 0.75, 0.22, 0.35), 14, 1, 12, 4))
	root.add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	top_bar.add_child(hbox)
	_score_labels.clear()
	var active_t := GameState.get_active_teams()
	_lbl_timer = UITheme.make_label("05:00", 19, UITheme.GOLD)
	var half := active_t.size() / 2
	for ti in range(active_t.size()):
		if ti == half:
			hbox.add_child(_lbl_timer)
		var tname: String = str(active_t[ti])
		var lbl := UITheme.make_label("%s: 0" % GameState.get_team_name(tname), 16, GameState.get_team_color(tname))
		_score_labels[tname] = lbl
		hbox.add_child(lbl)
		if tname == "blue": _lbl_blue = lbl
		elif tname == "red": _lbl_red = lbl
	if _lbl_blue == null: _lbl_blue = UITheme.make_label("", 1, UITheme.TEXT_MUTED)
	if _lbl_red == null: _lbl_red = UITheme.make_label("", 1, UITheme.TEXT_MUTED)

	# Objective banner
	_lbl_objective = UITheme.make_label("", 14, Color(0.98, 0.90, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_objective.anchor_left = 0.22; _lbl_objective.anchor_right = 0.78
	_lbl_objective.offset_top = 64
	root.add_child(_lbl_objective)

	# Kill streak center announcement
	_lbl_streak = UITheme.make_label("", 28, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_streak.anchor_left = 0.28; _lbl_streak.anchor_right = 0.72
	_lbl_streak.anchor_top = 0.22; _lbl_streak.anchor_bottom = 0.28
	_lbl_streak.visible = false
	root.add_child(_lbl_streak)

	# FPS counter
	_lbl_fps = UITheme.make_label("60 FPS", 13, Color(0.45, 0.95, 0.55))
	_lbl_fps.position = Vector2(142, 16)
	_lbl_fps.visible = GameState.show_fps
	root.add_child(_lbl_fps)

	# Pause / Settings button (top-right)
	_btn_pause = Button.new()
	_btn_pause.text = "إعدادات / إيقاف"
	_btn_pause.anchor_left = 1.0; _btn_pause.anchor_right = 1.0
	_btn_pause.offset_left = -152; _btn_pause.offset_right = -12
	_btn_pause.offset_top = 14; _btn_pause.offset_bottom = 54
	_btn_pause.add_theme_font_size_override("font_size", 14)
	UITheme.style_button(_btn_pause, UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.4), 12, 1)
	_btn_pause.pressed.connect(_on_pause_pressed)
	root.add_child(_btn_pause)

	# Scrolling multi-line killfeed
	_lbl_killfeed = UITheme.make_label("", 14, Color(1.0, 0.96, 0.84), HORIZONTAL_ALIGNMENT_RIGHT)
	_lbl_killfeed.anchor_left = 0.66; _lbl_killfeed.anchor_right = 0.98
	_lbl_killfeed.offset_top = 62
	root.add_child(_lbl_killfeed)

	# Tactical radar (top-left)
	_minimap = MinimapRadar.new()
	_minimap.position = Vector2(14, 14)
	_minimap.size = Vector2(118, 118)
	root.add_child(_minimap)
	_lbl_stealth = UITheme.make_label("ظاهر", 13, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_stealth.position = Vector2(14, 136)
	_lbl_stealth.size = Vector2(118, 22)
	root.add_child(_lbl_stealth)
	_lbl_weather = UITheme.make_label("الطقس: %s" % GameState.get_weather_name(GameState.weather), 12, Color(0.75, 0.88, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_weather.position = Vector2(14, 158)
	_lbl_weather.size = Vector2(118, 20)
	root.add_child(_lbl_weather)
	_lbl_bleed = UITheme.make_label("⚠ نزيف! استخدم ضمادة", 16, Color(1.0, 0.25, 0.22), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_bleed.anchor_left = 0.35; _lbl_bleed.anchor_right = 0.65
	_lbl_bleed.offset_top = 84
	_lbl_bleed.visible = false
	root.add_child(_lbl_bleed)

	# Center Crosshair & X Hit Marker
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5; _crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5; _crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	for rect_def in [
		[Vector2(-12, -1.2), Vector2(7, 2.4)],
		[Vector2(5, -1.2), Vector2(7, 2.4)],
		[Vector2(-1.2, -12), Vector2(2.4, 7)],
		[Vector2(-1.2, 5), Vector2(2.4, 7)]
	]:
		var cr := ColorRect.new()
		cr.position = rect_def[0]
		cr.size = rect_def[1]
		cr.color = Color(1, 1, 1, 0.94)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(cr)

	_hit_marker = Control.new()
	_hit_marker.visible = false
	_hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(_hit_marker)
	for rot_deg in [45.0, -45.0]:
		var hm := ColorRect.new()
		hm.size = Vector2(18, 2.6)
		hm.position = Vector2(-9, -1.3)
		hm.pivot_offset = Vector2(9, 1.3)
		hm.rotation_degrees = rot_deg
		hm.color = Color(1.0, 0.25, 0.2, 0.95)
		hm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hit_marker.add_child(hm)

	# Reload progress bar below crosshair
	_reload_bar = UITheme.make_bar(Color(0.08, 0.10, 0.14, 0.85), UITheme.GOLD, 7.0)
	_reload_bar.anchor_left = 0.44; _reload_bar.anchor_right = 0.56
	_reload_bar.anchor_top = 0.55; _reload_bar.anchor_bottom = 0.55
	_reload_bar.offset_bottom = 7
	_reload_bar.min_value = 0.0; _reload_bar.max_value = 100.0
	_reload_bar.visible = false
	root.add_child(_reload_bar)

	# Context prompt
	_lbl_context = UITheme.make_label("", 17, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_context.anchor_left = 0.26; _lbl_context.anchor_right = 0.74
	_lbl_context.anchor_top = 0.68
	root.add_child(_lbl_context)

	# Vehicle Dashboard HUD
	_veh_dash = PanelContainer.new()
	_veh_dash.anchor_left = 0.36; _veh_dash.anchor_right = 0.64
	_veh_dash.anchor_top = 1.0; _veh_dash.anchor_bottom = 1.0
	_veh_dash.offset_top = -204; _veh_dash.offset_bottom = -124
	_veh_dash.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.GLASS, Color(0.35, 0.82, 1.0, 0.4), 12, 1, 14, 6))
	_veh_dash.visible = false
	root.add_child(_veh_dash)
	var vdv := VBoxContainer.new()
	vdv.add_theme_constant_override("separation", 4)
	_veh_dash.add_child(vdv)
	_lbl_speed = UITheme.make_label("0 كم/س", 18, Color(0.55, 0.94, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	vdv.add_child(_lbl_speed)
	_veh_hp_bar = UITheme.make_bar(Color(0.08, 0.12, 0.16, 0.9), UITheme.EMERALD, 8.0)
	_veh_hp_bar.min_value = 0; _veh_hp_bar.max_value = 100; _veh_hp_bar.value = 100
	vdv.add_child(_veh_hp_bar)
	_lbl_fuel = UITheme.make_label("الوقود: 100%", 11, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	vdv.add_child(_lbl_fuel)
	_veh_fuel_bar = UITheme.make_bar(Color(0.08, 0.12, 0.16, 0.9), Color(0.96, 0.78, 0.22), 6.0)
	_veh_fuel_bar.min_value = 0; _veh_fuel_bar.max_value = 100; _veh_fuel_bar.value = 100
	vdv.add_child(_veh_fuel_bar)

	# --- BOTTOM TACTICAL STATUS BAR ---
	var stats_box := PanelContainer.new()
	stats_box.anchor_left = 0.21; stats_box.anchor_right = 0.79
	stats_box.anchor_top = 1.0; stats_box.anchor_bottom = 1.0
	stats_box.offset_top = -66; stats_box.offset_bottom = -8
	stats_box.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.GLASS, Color(1, 1, 1, 0.18), 14, 1, 14, 6))
	root.add_child(stats_box)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	stats_box.add_child(sv)

	var bars_row := HBoxContainer.new()
	bars_row.add_theme_constant_override("separation", 12)
	sv.add_child(bars_row)

	var hp_col := VBoxContainer.new(); hp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_hp = UITheme.make_label("الصحة: 100", 13, Color(0.45, 0.96, 0.55))
	_hp_bar = UITheme.make_bar(Color(0.06, 0.08, 0.11, 0.9), Color(0.28, 0.88, 0.42), 8.0)
	_hp_bar.min_value = 0; _hp_bar.max_value = 100; _hp_bar.value = 100
	hp_col.add_child(_lbl_hp); hp_col.add_child(_hp_bar)
	bars_row.add_child(hp_col)

	var arm_col := VBoxContainer.new(); arm_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_armor = UITheme.make_label("الدرع: 50", 13, Color(0.45, 0.80, 1.0))
	_armor_bar = UITheme.make_bar(Color(0.06, 0.08, 0.11, 0.9), UITheme.BLUE, 8.0)
	_armor_bar.min_value = 0; _armor_bar.max_value = 100; _armor_bar.value = 50
	arm_col.add_child(_lbl_armor); arm_col.add_child(_armor_bar)
	bars_row.add_child(arm_col)

	var eng_col := VBoxContainer.new(); eng_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_energy = UITheme.make_label("الطاقة: 100", 13, Color(0.98, 0.84, 0.30))
	_energy_bar = UITheme.make_bar(Color(0.06, 0.08, 0.11, 0.9), Color(0.96, 0.78, 0.22), 8.0)
	_energy_bar.min_value = 0; _energy_bar.max_value = 100; _energy_bar.value = 100
	eng_col.add_child(_lbl_energy); eng_col.add_child(_energy_bar)
	bars_row.add_child(eng_col)

	var ammo_col := VBoxContainer.new(); ammo_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_ammo = UITheme.make_label("30 / 150", 17, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_weapon = UITheme.make_label("بندقية • قنابل: 3", 12, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_grenades = _lbl_weapon
	ammo_col.add_child(_lbl_ammo); ammo_col.add_child(_lbl_weapon)
	bars_row.add_child(ammo_col)

	# --- QUICK WEAPON SLOTS BAR (1–5) ---
	var slots_h := HBoxContainer.new()
	slots_h.anchor_left = 0.28; slots_h.anchor_right = 0.72
	slots_h.anchor_top = 1.0; slots_h.anchor_bottom = 1.0
	slots_h.offset_top = -104; slots_h.offset_bottom = -70
	slots_h.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_h.add_theme_constant_override("separation", 6)
	root.add_child(slots_h)
	_weapon_slot_btns.clear()
	for wi in range(WeaponData.WEAPONS.size()):
		var wb := Button.new()
		wb.text = str(WeaponData.WEAPONS[wi]["name_ar"]).split(" ")[0]
		wb.custom_minimum_size = Vector2(72, 32)
		wb.add_theme_font_size_override("font_size", 12)
		var widx := wi
		wb.pressed.connect(func():
			if player: player.equip_weapon(widx)
		)
		_weapon_slot_btns.append(wb)
		slots_h.add_child(wb)

	# --- ON-FOOT CIRCULAR TOUCH CONTROLS ---
	_foot_group = Control.new()
	_foot_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_foot_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_foot_group)

	# Dynamic Joystick base
	_joy_base = Panel.new()
	_joy_base.size = Vector2(146, 146)
	_joy_base.anchor_top = 1.0; _joy_base.anchor_bottom = 1.0
	_joy_base.offset_left = 34; _joy_base.offset_top = -182
	var jb := StyleBoxFlat.new()
	jb.bg_color = Color(0.08, 0.10, 0.14, 0.42)
	jb.border_color = Color(1, 1, 1, 0.48)
	jb.set_border_width_all(2)
	jb.set_corner_radius_all(73)
	_joy_base.add_theme_stylebox_override("panel", jb)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_group.add_child(_joy_base)

	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(60, 60)
	_joy_knob.position = Vector2(43, 43)
	var jk := StyleBoxFlat.new()
	jk.bg_color = Color(0.96, 0.78, 0.25, 0.85)
	jk.set_corner_radius_all(30)
	_joy_knob.add_theme_stylebox_override("panel", jk)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)

	var btn_crouch := UITheme.make_round_touch_button("انحناء", Color(0.16, 0.20, 0.28, 0.82), 62, 13)
	btn_crouch.anchor_top = 1.0; btn_crouch.anchor_bottom = 1.0
	btn_crouch.offset_left = 194; btn_crouch.offset_top = -96
	btn_crouch.pressed.connect(_on_crouch_pressed)
	_foot_group.add_child(btn_crouch)

	var btn_sprint := UITheme.make_round_touch_button("ركض", Color(0.14, 0.48, 0.38, 0.85), 62, 14)
	btn_sprint.anchor_top = 1.0; btn_sprint.anchor_bottom = 1.0
	btn_sprint.offset_left = 194; btn_sprint.offset_top = -170
	btn_sprint.pressed.connect(_on_sprint_pressed)
	_foot_group.add_child(btn_sprint)

	_btn_bandage = UITheme.make_round_touch_button("علاج (2)", Color(0.12, 0.62, 0.42, 0.90), 58, 12)
	_btn_bandage.anchor_top = 1.0; _btn_bandage.anchor_bottom = 1.0
	_btn_bandage.offset_left = 196; _btn_bandage.offset_top = -238
	_btn_bandage.pressed.connect(_on_bandage_pressed)
	_foot_group.add_child(_btn_bandage)

	var btn_bag := UITheme.make_round_touch_button("حقيبة", Color(0.42, 0.30, 0.68, 0.88), 54, 12)
	btn_bag.anchor_top = 1.0; btn_bag.anchor_bottom = 1.0
	btn_bag.offset_left = 34; btn_bag.offset_top = -246
	btn_bag.pressed.connect(_on_bag_toggle)
	_foot_group.add_child(btn_bag)

	# Right circular action buttons
	var btn_fire := UITheme.make_round_touch_button("إطلاق", Color(0.84, 0.20, 0.18, 0.90), 98, 20)
	btn_fire.anchor_left = 1.0; btn_fire.anchor_right = 1.0
	btn_fire.anchor_top = 1.0; btn_fire.anchor_bottom = 1.0
	btn_fire.offset_left = -124; btn_fire.offset_top = -168
	btn_fire.button_down.connect(_on_fire_down)
	btn_fire.button_up.connect(_on_fire_up)
	_foot_group.add_child(btn_fire)

	var btn_ads := UITheme.make_round_touch_button("تصويب", Color(0.16, 0.44, 0.82, 0.88), 66, 13)
	btn_ads.anchor_left = 1.0; btn_ads.anchor_right = 1.0
	btn_ads.anchor_top = 1.0; btn_ads.anchor_bottom = 1.0
	btn_ads.offset_left = -208; btn_ads.offset_top = -152
	btn_ads.pressed.connect(_on_ads_pressed)
	_foot_group.add_child(btn_ads)

	var btn_reload := UITheme.make_round_touch_button("تعشيق", Color(0.18, 0.22, 0.30, 0.86), 62, 12)
	btn_reload.anchor_left = 1.0; btn_reload.anchor_right = 1.0
	btn_reload.anchor_top = 1.0; btn_reload.anchor_bottom = 1.0
	btn_reload.offset_left = -204; btn_reload.offset_top = -78
	btn_reload.pressed.connect(_on_reload_pressed)
	_foot_group.add_child(btn_reload)

	var btn_jump := UITheme.make_round_touch_button("قفز", Color(0.18, 0.22, 0.30, 0.86), 64, 15)
	btn_jump.anchor_left = 1.0; btn_jump.anchor_right = 1.0
	btn_jump.anchor_top = 1.0; btn_jump.anchor_bottom = 1.0
	btn_jump.offset_left = -104; btn_jump.offset_top = -244
	btn_jump.pressed.connect(_on_jump_pressed)
	_foot_group.add_child(btn_jump)

	var btn_grenade := UITheme.make_round_touch_button("قنبلة", Color(0.84, 0.42, 0.14, 0.88), 60, 13)
	btn_grenade.anchor_left = 1.0; btn_grenade.anchor_right = 1.0
	btn_grenade.anchor_top = 1.0; btn_grenade.anchor_bottom = 1.0
	btn_grenade.offset_left = -196; btn_grenade.offset_top = -232
	btn_grenade.pressed.connect(_on_grenade_pressed)
	_foot_group.add_child(btn_grenade)

	var btn_switch := UITheme.make_round_touch_button("تبديل", Color(0.68, 0.50, 0.14, 0.88), 54, 12)
	btn_switch.anchor_left = 1.0; btn_switch.anchor_right = 1.0
	btn_switch.anchor_top = 1.0; btn_switch.anchor_bottom = 1.0
	btn_switch.offset_left = -270; btn_switch.offset_top = -190
	btn_switch.pressed.connect(_on_switch_pressed)
	_foot_group.add_child(btn_switch)

	var btn_lean_l := UITheme.make_round_touch_button("ميل ◁", Color(0.20, 0.28, 0.40, 0.84), 50, 11)
	btn_lean_l.anchor_left = 1.0; btn_lean_l.anchor_right = 1.0
	btn_lean_l.anchor_top = 1.0; btn_lean_l.anchor_bottom = 1.0
	btn_lean_l.offset_left = -278; btn_lean_l.offset_top = -126
	btn_lean_l.pressed.connect(_on_lean_left_pressed)
	_foot_group.add_child(btn_lean_l)

	var btn_lean_r := UITheme.make_round_touch_button("ميل ▷", Color(0.20, 0.28, 0.40, 0.84), 50, 11)
	btn_lean_r.anchor_left = 1.0; btn_lean_r.anchor_right = 1.0
	btn_lean_r.anchor_top = 1.0; btn_lean_r.anchor_bottom = 1.0
	btn_lean_r.offset_left = -278; btn_lean_r.offset_top = -68
	btn_lean_r.pressed.connect(_on_lean_right_pressed)
	_foot_group.add_child(btn_lean_r)

	# Context interaction buttons
	_btn_enter = _mk_context_btn("ركوب السيارة", UITheme.EMERALD, _on_vehicle_interact)
	root.add_child(_btn_enter)
	_btn_door = _mk_context_btn("فتح / إغلاق الباب", UITheme.ORANGE, _on_door_interact)
	root.add_child(_btn_door)
	_btn_bomb = _mk_context_btn("زرع / إبطال القنبلة", UITheme.CRIMSON, _on_bomb_interact)
	root.add_child(_btn_bomb)

	# --- VEHICLE CONTROLS ---
	_veh_group = Control.new()
	_veh_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veh_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veh_group.visible = false
	root.add_child(_veh_group)

	var v_left := UITheme.make_round_touch_button("◀", Color(0.14, 0.18, 0.26, 0.88), 80, 26)
	v_left.anchor_top = 1.0; v_left.anchor_bottom = 1.0
	v_left.offset_left = 30; v_left.offset_top = -132
	v_left.button_down.connect(_on_steer_left_down)
	v_left.button_up.connect(_on_steer_release)
	_veh_group.add_child(v_left)

	var v_right := UITheme.make_round_touch_button("▶", Color(0.14, 0.18, 0.26, 0.88), 80, 26)
	v_right.anchor_top = 1.0; v_right.anchor_bottom = 1.0
	v_right.offset_left = 128; v_right.offset_top = -132
	v_right.button_down.connect(_on_steer_right_down)
	v_right.button_up.connect(_on_steer_release)
	_veh_group.add_child(v_right)

	var v_gas := UITheme.make_round_touch_button("بنزين", UITheme.EMERALD, 88, 17)
	v_gas.anchor_left = 1.0; v_gas.anchor_right = 1.0
	v_gas.anchor_top = 1.0; v_gas.anchor_bottom = 1.0
	v_gas.offset_left = -114; v_gas.offset_top = -196
	v_gas.button_down.connect(_on_gas_down)
	v_gas.button_up.connect(_on_throttle_release)
	_veh_group.add_child(v_gas)

	var v_brk := UITheme.make_round_touch_button("فرامل", UITheme.CRIMSON, 76, 15)
	v_brk.anchor_left = 1.0; v_brk.anchor_right = 1.0
	v_brk.anchor_top = 1.0; v_brk.anchor_bottom = 1.0
	v_brk.offset_left = -108; v_brk.offset_top = -98
	v_brk.button_down.connect(_on_brake_down)
	v_brk.button_up.connect(_on_throttle_release)
	_veh_group.add_child(v_brk)

	var v_exit := UITheme.make_round_touch_button("خروج", UITheme.ORANGE, 66, 14)
	v_exit.anchor_left = 1.0; v_exit.anchor_right = 1.0
	v_exit.anchor_top = 1.0; v_exit.anchor_bottom = 1.0
	v_exit.offset_left = -198; v_exit.offset_top = -104
	v_exit.pressed.connect(_on_vehicle_interact)
	_veh_group.add_child(v_exit)

	var v_seat := UITheme.make_round_touch_button("مقعد", UITheme.BLUE, 66, 14)
	v_seat.anchor_left = 1.0; v_seat.anchor_right = 1.0
	v_seat.anchor_top = 1.0; v_seat.anchor_bottom = 1.0
	v_seat.offset_left = -198; v_seat.offset_top = -182
	v_seat.pressed.connect(_on_seat_switch)
	_veh_group.add_child(v_seat)

	_vehicle_reverse_btn = UITheme.make_round_touch_button("رجوع", Color(0.42, 0.30, 0.66, 0.90), 66, 13)
	_vehicle_reverse_btn.anchor_left = 1.0; _vehicle_reverse_btn.anchor_right = 1.0
	_vehicle_reverse_btn.anchor_top = 1.0; _vehicle_reverse_btn.anchor_bottom = 1.0
	_vehicle_reverse_btn.offset_left = -198; _vehicle_reverse_btn.offset_top = -42
	_vehicle_reverse_btn.pressed.connect(_on_reverse_toggle_pressed)
	_veh_group.add_child(_vehicle_reverse_btn)

	var v_horn := UITheme.make_round_touch_button("بوق", UITheme.SLATE, 56, 13)
	v_horn.anchor_left = 0.5; v_horn.anchor_right = 0.5
	v_horn.anchor_top = 1.0; v_horn.anchor_bottom = 1.0
	v_horn.offset_left = -28; v_horn.offset_top = -268
	v_horn.pressed.connect(_on_horn_pressed)
	_veh_group.add_child(v_horn)

	var v_turbo := UITheme.make_round_touch_button("نيترو", Color(0.16, 0.58, 0.96, 0.90), 66, 13)
	v_turbo.anchor_left = 1.0; v_turbo.anchor_right = 1.0
	v_turbo.anchor_top = 1.0; v_turbo.anchor_bottom = 1.0
	v_turbo.offset_left = -274; v_turbo.offset_top = -190
	v_turbo.button_down.connect(_on_turbo_down)
	v_turbo.button_up.connect(_on_turbo_up)
	_veh_group.add_child(v_turbo)

	var v_repair := UITheme.make_round_touch_button("إصلاح", Color(0.14, 0.64, 0.44, 0.90), 60, 12)
	v_repair.anchor_left = 1.0; v_repair.anchor_right = 1.0
	v_repair.anchor_top = 1.0; v_repair.anchor_bottom = 1.0
	v_repair.offset_left = -272; v_repair.offset_top = -112
	v_repair.pressed.connect(_on_repair_pressed)
	_veh_group.add_child(v_repair)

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
	bv.add_child(UITheme.make_label("الحقيبة التكتيكية والأدوات", 15, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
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
		["medkit", "حقيبة إسعاف (+65 صحة)", UITheme.EMERALD],
		["bandage", "ضمادة (توقف النزيف)", Color(0.18, 0.68, 0.46)],
		["drink", "مشروب طاقة (+60 طاقة)", UITheme.GOLD_DARK],
		["water", "زجاجة ماء (+55 ترطيب)", UITheme.BLUE],
		["ration", "وجبة ميدانية (+50 تغذية)", Color(0.66, 0.42, 0.22)],
		["grenade", "قنبلة يدوية (ضرر انفجاري)", UITheme.CRIMSON],
		["smoke", "قنبلة دخان (تغطية)", UITheme.SLATE],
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
	_pause_panel = PanelContainer.new()
	_pause_panel.anchor_left = 0.30; _pause_panel.anchor_right = 0.70
	_pause_panel.anchor_top = 0.14; _pause_panel.anchor_bottom = 0.86
	_pause_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.45), 18, 2, 22, 18))
	_pause_panel.visible = false
	root.add_child(_pause_panel)

	var pause_scroll := ScrollContainer.new()
	pause_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pause_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pause_panel.add_child(pause_scroll)
	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 10)
	pause_scroll.add_child(pv)
	pv.add_child(UITheme.make_label("الإيقاف المؤقت والإعدادات", 24, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_pause_stats_lbl = UITheme.make_label("إصابات الرأس: 0", 14, Color(0.65, 0.92, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	pv.add_child(_pause_stats_lbl)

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

	var btn_res := Button.new(); btn_res.text = "متابعة اللعب"; btn_res.custom_minimum_size = Vector2(0, 44)
	UITheme.style_button(btn_res, UITheme.EMERALD)
	btn_res.pressed.connect(_on_resume_pressed)
	pv.add_child(btn_res)

	var btn_restart := Button.new(); btn_restart.text = "إعادة الجولة"; btn_restart.custom_minimum_size = Vector2(0, 42)
	UITheme.style_button(btn_restart, UITheme.BLUE)
	btn_restart.pressed.connect(_on_play_again)
	pv.add_child(btn_restart)

	var btn_quit := Button.new(); btn_quit.text = "العودة للقائمة الرئيسية"; btn_quit.custom_minimum_size = Vector2(0, 42)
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
	var btn_again := Button.new(); btn_again.text = "جولة جديدة"; btn_again.custom_minimum_size = Vector2(0, 48)
	UITheme.style_button(btn_again, UITheme.EMERALD)
	btn_again.pressed.connect(_on_play_again)
	ev.add_child(btn_again)
	var btn_menu := Button.new(); btn_menu.text = "القائمة الرئيسية"; btn_menu.custom_minimum_size = Vector2(0, 44)
	UITheme.style_button(btn_menu, UITheme.SLATE)
	btn_menu.pressed.connect(_on_quit_to_menu)
	ev.add_child(btn_menu)

	# --- MONEY PILL (beside radar, zero overlap) ---
	var money_panel := PanelContainer.new()
	money_panel.position = Vector2(142, 14)
	money_panel.size = Vector2(130, 38)
	money_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.06, 0.10, 0.08, 0.90), Color(0.98, 0.82, 0.24), 10, 2, 8, 4))
	root.add_child(money_panel)
	_money_label = UITheme.make_label("$250", 17, Color(0.98, 0.88, 0.30), HORIZONTAL_ALIGNMENT_CENTER)
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	money_panel.add_child(_money_label)

	# --- SHOP BUTTON (under money pill; turns green when near Shop Hub) ---
	_btn_shop_open = Button.new()
	_btn_shop_open.text = "المتجر والعمال"
	_btn_shop_open.position = Vector2(142, 58)
	_btn_shop_open.size = Vector2(130, 40)
	_btn_shop_open.add_theme_font_size_override("font_size", 13)
	UITheme.style_button(_btn_shop_open, Color(0.86, 0.60, 0.14))
	_btn_shop_open.pressed.connect(_on_shop_toggle)
	root.add_child(_btn_shop_open)

	# --- TOAST NOTIFICATION ---
	_toast_label = UITheme.make_label("", 17, Color(1.0, 0.92, 0.38), HORIZONTAL_ALIGNMENT_CENTER)
	_toast_label.anchor_left = 0.26
	_toast_label.anchor_right = 0.74
	_toast_label.anchor_top = 0.145
	_toast_label.anchor_bottom = 0.205
	_toast_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.visible = false
	root.add_child(_toast_label)

	_build_shop_panel(root)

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

	var btn_close := Button.new()
	btn_close.text = "إغلاق"
	btn_close.custom_minimum_size = Vector2(96, 40)
	UITheme.style_button(btn_close, UITheme.CRIMSON)
	btn_close.pressed.connect(_on_shop_close)
	header.add_child(btn_close)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	outer.add_child(tabs)

	_shop_tab_weapons = Button.new()
	_shop_tab_weapons.text = "الأسلحة والعتاد"
	_shop_tab_weapons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_tab_weapons.custom_minimum_size = Vector2(0, 42)
	UITheme.style_button(_shop_tab_weapons, UITheme.BLUE)
	_shop_tab_weapons.pressed.connect(_on_shop_tab_weapons)
	tabs.add_child(_shop_tab_weapons)

	_shop_tab_build = Button.new()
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

func _mk_context_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.anchor_left = 0.5; b.anchor_right = 0.5
	b.anchor_top = 0.77; b.anchor_bottom = 0.77
	b.offset_left = -98; b.offset_right = 98
	b.offset_top = -24; b.offset_bottom = 24
	b.visible = false
	UITheme.style_button(b, col, Color(1, 1, 1, 0.45), 14, 2)
	b.pressed.connect(cb)
	return b

func _apply_control_opacity() -> void:
	if _foot_group:
		_foot_group.modulate.a = GameState.button_opacity
	if _veh_group:
		_veh_group.modulate.a = GameState.button_opacity
	if _lbl_fps:
		_lbl_fps.visible = GameState.show_fps

# --- CALLBACKS ---
func _on_pause_pressed() -> void:
	var will_pause := not _pause_panel.visible
	_pause_panel.visible = will_pause
	get_tree().paused = will_pause
	if _pause_stats_lbl and will_pause:
		_pause_stats_lbl.text = "القتلى: %d  |  الوفيات: %d  |  رأس: %d  |  تخفي: %d" % [GameState.match_kills, GameState.match_deaths, GameState.match_headshots, GameState.match_stealth_kills]
	if player and will_pause:
		player.set_firing(false)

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
	_pause_panel.visible = false
	get_tree().paused = false

func _on_play_again() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_quit_to_menu() -> void:
	get_tree().paused = false
	NetworkManager.leave_room()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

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

func _on_switch_pressed() -> void:
	if player: player.next_weapon()

func _on_grenade_pressed() -> void:
	if player: player.throw_grenade()

func _on_sprint_pressed() -> void:
	if player: player.toggle_sprint()

func _on_crouch_pressed() -> void:
	if player: player.toggle_crouch()

func _on_bandage_pressed() -> void:
	if player: player.use_bandage()

func _on_lean_left_pressed() -> void:
	if player: player.toggle_lean_left()

func _on_lean_right_pressed() -> void:
	if player: player.toggle_lean_right()

func _on_vehicle_interact() -> void:
	if player: player.interact_vehicle()

func _on_door_interact() -> void:
	if player: player.interact_door()

func _on_bomb_interact() -> void:
	if player: player.interact_bomb()

func _on_steer_left_down() -> void:
	if player: player.vehicle_steer = -1.0

func _on_steer_right_down() -> void:
	if player: player.vehicle_steer = 1.0

func _on_steer_release() -> void:
	if player: player.vehicle_steer = 0.0

func _on_gas_down() -> void:
	if player: player.vehicle_throttle = 1.0

func _on_brake_down() -> void:
	if player: player.vehicle_throttle = -0.8

func _on_throttle_release() -> void:
	if player: player.vehicle_throttle = 0.0

func _on_seat_switch() -> void:
	if player: player.switch_vehicle_seat()

func _on_reverse_toggle_pressed() -> void:
	if player:
		player.toggle_vehicle_reverse()
		if _vehicle_reverse_btn:
			_vehicle_reverse_btn.text = "رجوع ✓" if player.vehicle_reverse_mode else "رجوع"

func _on_horn_pressed() -> void:
	if player: player.honk_vehicle()

func _unhandled_input(event: InputEvent) -> void:
	if player == null or _pause_panel.visible or _end_panel.visible:
		return
	var half_w := get_viewport().get_visible_rect().size.x * 0.45
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < half_w and _joy_touch_id == -1 and _foot_group.visible:
				if not _joy_home_captured:
					_joy_home_pos = _joy_base.global_position
					_joy_home_captured = true
				_joy_touch_id = event.index
				var vp := get_viewport().get_visible_rect().size
				var half_j := _joy_base.size * 0.5
				var target_c := Vector2(
					clampf(event.position.x, half_j.x + 8.0, vp.x * 0.42),
					clampf(event.position.y, half_j.y + 80.0, vp.y - half_j.y - 8.0)
				)
				_joy_center = target_c
				_joy_base.global_position = target_c - half_j
				_joy_knob.position = Vector2(43, 43)
			elif event.position.x >= half_w and _look_touch_id == -1:
				_look_touch_id = event.index
				_last_look_pos = event.position
		else:
			if event.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_knob.position = Vector2(43, 43)
				if _joy_home_captured:
					_joy_base.global_position = _joy_home_pos
				player.move_input = Vector2.ZERO
			elif event.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_id:
			var d: Vector2 = (event as InputEventScreenDrag).position - _joy_center
			var max_r := 52.0
			if d.length() > max_r:
				d = d.normalized() * max_r
			_joy_knob.position = Vector2(43, 43) + d
			player.move_input = Vector2(d.x / max_r, d.y / max_r)
		elif event.index == _look_touch_id:
			var delta: Vector2 = (event as InputEventScreenDrag).position - _last_look_pos
			_last_look_pos = event.position
			player.look_delta(clampf(delta.x, -85.0, 85.0), clampf(delta.y, -85.0, 85.0))

func _process(delta: float) -> void:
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
		_dmg_vignette.color = Color(0.95, 0.12, 0.10, clampf(_dmg_timer * 1.4, 0.0, 0.38))
	elif _current_hp <= 30 or _current_energy <= 25:
		_fatigue_pulse += delta * (4.5 if _current_hp <= 30 else 2.8)
		var pulse_a := (sin(_fatigue_pulse) * 0.5 + 0.5) * (0.20 if _current_hp <= 30 else 0.12)
		var pulse_col := Color(0.92, 0.12, 0.10, pulse_a) if _current_hp <= 30 else Color(0.95, 0.62, 0.12, pulse_a)
		_dmg_vignette.color = pulse_col
	elif _dmg_vignette.color.a > 0.0:
		_dmg_vignette.color.a = 0.0

	if _streak_timer > 0.0:
		_streak_timer -= delta
		if _streak_timer <= 0.0 and _lbl_streak:
			_lbl_streak.visible = false

	if player and _lbl_compass:
		var deg := fmod(-player.rotation_degrees.y + 360.0, 360.0)
		var card := "ش"
		if deg >= 45.0 and deg < 135.0: card = "ق"
		elif deg >= 135.0 and deg < 225.0: card = "ج"
		elif deg >= 225.0 and deg < 315.0: card = "غ"
		_lbl_compass.text = "%s • %03d°" % [card, int(roundf(deg))]

	if GameState.show_fps:
		_fps_accum += delta
		if _fps_accum >= 0.4:
			_fps_accum = 0.0
			_lbl_fps.text = "%d FPS" % Engine.get_frames_per_second()

	if _feed_entries.size() > 0:
		var dirty := false
		for i in range(_feed_entries.size() - 1, -1, -1):
			_feed_entries[i]["timer"] -= delta
			if _feed_entries[i]["timer"] <= 0.0:
				_feed_entries.remove_at(i)
				dirty = true
		if dirty:
			_render_killfeed()

	if _minimap and _minimap.has_method("queue_redraw"):
		_minimap.queue_redraw()

func _on_scores_changed(_b: int, _r: int) -> void:
	_on_team_scores_changed(GameState.team_scores)

func _on_team_scores_changed(scores: Dictionary) -> void:
	for t in _score_labels.keys():
		var lbl: Label = _score_labels[t]
		lbl.text = "%s: %d" % [GameState.get_team_name(str(t)), int(scores.get(t, 0))]

func _on_stealth_changed(hidden: bool, label_txt: String) -> void:
	if _lbl_stealth:
		_lbl_stealth.text = label_txt
		_lbl_stealth.add_theme_color_override("font_color", UITheme.EMERALD if hidden else (UITheme.GOLD if label_txt.contains("حذر") else UITheme.TEXT_MUTED))

func _on_time_changed(sec: int) -> void:
	_lbl_timer.text = "%02d:%02d" % [sec / 60, sec % 60]

func _on_objective_changed(txt: String) -> void:
	_lbl_objective.text = txt

func _on_stats_changed(hp: int, armor: int, energy: int, ammo: int, res: int, wname: String, grenades: int, bandages: int, reloading: bool, widx: int) -> void:
	_current_hp = hp
	_current_energy = energy
	_lbl_hp.text = "الصحة: %d" % hp
	_hp_bar.value = clampi(hp, 0, 100)
	UITheme.set_bar_color(_hp_bar, UITheme.CRIMSON if hp <= 30 else (UITheme.GOLD if hp <= 60 else UITheme.EMERALD))
	_lbl_armor.text = "الدرع: %d" % armor
	_armor_bar.value = clampi(armor, 0, 100)
	_lbl_energy.text = "الطاقة: %d" % energy
	_energy_bar.value = clampi(energy, 0, 100)
	UITheme.set_bar_color(_energy_bar, UITheme.CRIMSON if energy < 25 else (UITheme.ORANGE if energy < 50 else Color(0.96, 0.78, 0.22)))
	if _btn_bandage:
		_btn_bandage.text = "علاج (%d)" % bandages
		_btn_bandage.disabled = bandages <= 0
	if reloading:
		_lbl_ammo.text = "جاري التعشيق..."
		_lbl_ammo.add_theme_color_override("font_color", UITheme.ORANGE)
	else:
		_lbl_ammo.text = "%d / %d" % [ammo, res]
		_lbl_ammo.add_theme_color_override("font_color", UITheme.CRIMSON if ammo <= 3 else UITheme.GOLD)
	_lbl_weapon.text = "%s  •  قنابل: %d  •  علاج: %d" % [wname, grenades, bandages]
	for i in range(_weapon_slot_btns.size()):
		UITheme.style_button(_weapon_slot_btns[i], UITheme.GOLD_DARK if i == widx else UITheme.GLASS, UITheme.GOLD if i == widx else Color(1, 1, 1, 0.16), 8, 2 if i == widx else 1)

func _on_reload_progress(ratio: float, active: bool) -> void:
	_reload_bar.visible = active
	_reload_bar.value = ratio * 100.0

func _on_sniper_scope_changed(active: bool) -> void:
	_sniper_scope.visible = active
	_crosshair.visible = not active

func _on_streak_achieved(label_txt: String) -> void:
	_lbl_streak.text = label_txt
	_lbl_streak.visible = true
	_streak_timer = 2.0

func _on_hit_confirmed(killed: bool, headshot: bool) -> void:
	_hit_marker.visible = true
	var col := Color(0.25, 0.96, 1.0) if headshot else (UITheme.GOLD if killed else UITheme.CRIMSON)
	if headshot and killed:
		col = UITheme.GOLD
	_hit_marker.scale = Vector2(1.35, 1.35) if headshot else Vector2.ONE
	for ch in _hit_marker.get_children():
		if ch is ColorRect:
			ch.color = col
	_hit_timer = 0.24 if (killed or headshot) else 0.11

func _on_player_damaged(_amount: int) -> void:
	_dmg_timer = 0.28

func _on_context_changed(prompt: String, can_v: bool, can_d: bool, can_b: bool, in_v: bool, _seat: int) -> void:
	_lbl_context.text = prompt
	_btn_bomb.visible = can_b
	_btn_enter.visible = can_v and not can_b
	_btn_door.visible = can_d and not can_v and not can_b
	_foot_group.visible = not in_v
	_veh_group.visible = in_v
	if _vehicle_reverse_btn:
		_vehicle_reverse_btn.text = "رجوع ✓" if (in_v and player != null and player.vehicle_reverse_mode) else "رجوع"

func _on_vehicle_hud_updated(vis: bool, speed_kmh: int, vhp: int, vmax: int) -> void:
	if _vehicle_reverse_btn:
		_vehicle_reverse_btn.text = "رجوع ✓" if (vis and player != null and player.vehicle_reverse_mode) else "رجوع"
		_vehicle_reverse_btn.disabled = not vis or player == null or player.current_seat != 0
	_veh_dash.visible = vis
	if vis:
		_lbl_speed.text = "%d كم/س  |  الهيكل %d%%" % [speed_kmh, int(roundf(float(vhp) / float(maxi(1, vmax)) * 100.0))]
		var pct := float(vhp) / float(maxi(1, vmax)) * 100.0
		_veh_hp_bar.value = clampf(pct, 0.0, 100.0)
		UITheme.set_bar_color(_veh_hp_bar, UITheme.CRIMSON if pct <= 35.0 else (UITheme.GOLD if pct <= 65.0 else UITheme.EMERALD))

func _on_killfeed(txt: String) -> void:
	_feed_entries.push_front({"text": txt, "timer": 5.5})
	if _feed_entries.size() > 4:
		_feed_entries.pop_back()
	_render_killfeed()

func _render_killfeed() -> void:
	var lines: PackedStringArray = []
	for e in _feed_entries:
		lines.append(str(e["text"]))
	_lbl_killfeed.text = "\n".join(lines)

func _on_match_ended(winner: String) -> void:
	_end_panel.visible = true
	if GameState.game_mode == GameState.GameMode.ZOMBIE:
		_end_label.text = "نجوت من الزومبي!\nالموجة: %d | القتلى: %d" % [GameState.zombie_wave, GameState.zombies_killed]
	elif GameState.game_mode == GameState.GameMode.BOMB:
		_end_label.text = ("تم إبطال القنبلة — فوز الفريق!" if GameState.bomb_state == "defused" else "انفجرت القنبلة — فوز الاقتحام!") + "\nإصابات الرأس: %d" % GameState.match_headshots
	else:
		var lines: PackedStringArray = ["فوز فرقة %s!" % GameState.get_team_name(winner)]
		var st := GameState.get_sorted_standings()
		for i in range(st.size()):
			var row: Dictionary = st[i]
			lines.append("%d. %s — %d نقطة" % [i + 1, str(row["name"]), int(row["score"])])
		lines.append("قتلاك: %d  |  رأس: %d  |  تخفي: %d" % [GameState.match_kills, GameState.match_headshots, GameState.match_stealth_kills])
		_end_label.text = "\n".join(lines)

class MinimapRadar extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.11, 0.78), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.96, 0.75, 0.22, 0.85), false, 2.0)
		var center := size * 0.5
		var pad := 6.0
		# Fit the full 290 x 290 world inside the radar instead of clipping the new districts.
		var scale := minf((size.x * 0.5 - pad) / 145.0, (size.y * 0.5 - pad) / 145.0)
		draw_line(Vector2(center.x, 4), Vector2(center.x, size.y - 4), Color(0.35, 0.35, 0.38, 0.65), 4.0)
		draw_line(Vector2(4, center.y), Vector2(size.x - 4, center.y), Color(0.35, 0.35, 0.38, 0.65), 4.0)
		for lane in [-75.0, 75.0]:
			var rx: float = center.x + float(lane) * scale
			var rz: float = center.y + float(lane) * scale
			draw_line(Vector2(rx, pad), Vector2(rx, size.y - pad), Color(0.32, 0.35, 0.39, 0.40), 1.4)
			draw_line(Vector2(pad, rz), Vector2(size.x - pad, rz), Color(0.32, 0.35, 0.39, 0.40), 1.4)
		var border_rect := Rect2(center - Vector2(145.0 * scale, 145.0 * scale), Vector2(290.0 * scale, 290.0 * scale))
		draw_rect(border_rect, Color(0.86, 0.72, 0.42, 0.55), false, 1.0)
		if get_tree() == null:
			return
		for sh in get_tree().get_nodes_in_group("shop_hub"):
			if sh is Node3D:
				var sp: Vector2 = center + Vector2((sh as Node3D).global_position.x, (sh as Node3D).global_position.z) * scale
				sp = Vector2(clampf(sp.x, pad, size.x - pad), clampf(sp.y, pad, size.y - pad))
				draw_rect(Rect2(sp - Vector2(4.5, 4.5), Vector2(9, 9)), Color(1.0, 0.85, 0.15))
		for bp in get_tree().get_nodes_in_group("build_plot"):
			if bp is Node3D:
				var bpos: Vector2 = center + Vector2((bp as Node3D).global_position.x, (bp as Node3D).global_position.z) * scale
				bpos = Vector2(clampf(bpos.x, pad, size.x - pad), clampf(bpos.y, pad, size.y - pad))
				draw_rect(Rect2(bpos - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.32, 0.88, 1.0))
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v is Node3D and not v.is_destroyed:
				var p: Vector2 = center + Vector2((v as Node3D).global_position.x, (v as Node3D).global_position.z) * scale
				p = Vector2(clampf(p.x, pad, size.x - pad), clampf(p.y, pad, size.y - pad))
				draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0.98, 0.85, 0.28))
		for c in get_tree().get_nodes_in_group("combatants"):
			if c is Node3D and ("is_dead" in c and not c.is_dead):
				var p: Vector2 = center + Vector2((c as Node3D).global_position.x, (c as Node3D).global_position.z) * scale
				p = Vector2(clampf(p.x, pad, size.x - pad), clampf(p.y, pad, size.y - pad))
				if c.is_in_group("players"):
					var fwd: Vector3 = -(c as Node3D).global_transform.basis.z
					var f2 := Vector2(fwd.x, fwd.z).normalized() * 10.0
					draw_line(p, p + f2, Color(0.3, 1.0, 0.45), 2.0)
					draw_circle(p, 3.8, Color(0.3, 1.0, 0.45))
				else:
					var col := GameState.get_team_color(str(c.team))
					draw_circle(p, 2.6, col)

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

func _on_turbo_down() -> void:
	if player: player.set_vehicle_turbo(true)

func _on_turbo_up() -> void:
	if player: player.set_vehicle_turbo(false)

func _on_repair_pressed() -> void:
	if player: player.use_repair_kit()

func _on_vehicle_fuel_updated(fuel_pct: int, turbo: bool) -> void:
	if _veh_fuel_bar:
		_veh_fuel_bar.value = clampi(fuel_pct, 0, 100)
		UITheme.set_bar_color(_veh_fuel_bar, UITheme.CRIMSON if fuel_pct <= 20 else (Color(0.28, 0.72, 1.0) if turbo else Color(0.96, 0.78, 0.22)))
	if _lbl_fuel:
		_lbl_fuel.text = ("⚡ نيترو! " if turbo else "") + "الوقود: %d%%" % fuel_pct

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
		if delta > 0:
			_money_label.modulate = Color(0.42, 1.0, 0.52)
		elif delta < 0:
			_money_label.modulate = Color(1.0, 0.52, 0.42)
		else:
			_money_label.modulate = Color.WHITE
	if _shop_money_label:
		_shop_money_label.text = "رصيدك: $%d" % new_money

func _on_toast_requested(message: String, color: Color) -> void:
	if _toast_label:
		_toast_label.text = message
		_toast_label.modulate = color
		_toast_label.visible = true
		_toast_timer = 2.6

func _on_weapon_unlocked(_w_idx: int) -> void:
	if _shop_panel and _shop_panel.visible:
		_refresh_shop_items()

func _on_shop_proximity_changed(near_shop: bool) -> void:
	if _btn_shop_open:
		_btn_shop_open.text = "★ ادخل المتجر" if near_shop else "المتجر والعمال"
		UITheme.style_button(_btn_shop_open, Color(0.20, 0.78, 0.36) if near_shop else Color(0.86, 0.60, 0.14))

func _on_shop_toggle() -> void:
	if not _shop_panel:
		return
	_shop_panel.visible = not _shop_panel.visible
	if _shop_panel.visible:
		_refresh_shop_items()

func _on_shop_close() -> void:
	if _shop_panel:
		_shop_panel.visible = false

func _on_shop_tab_weapons() -> void:
	if _shop_weapons_box:
		_shop_weapons_box.visible = true
	if _shop_build_box:
		_shop_build_box.visible = false
	if _shop_tab_weapons:
		UITheme.style_button(_shop_tab_weapons, UITheme.BLUE)
	if _shop_tab_build:
		UITheme.style_button(_shop_tab_build, UITheme.SLATE)

func _on_shop_tab_build() -> void:
	if _shop_weapons_box:
		_shop_weapons_box.visible = false
	if _shop_build_box:
		_shop_build_box.visible = true
	if _shop_tab_weapons:
		UITheme.style_button(_shop_tab_weapons, UITheme.SLATE)
	if _shop_tab_build:
		UITheme.style_button(_shop_tab_build, UITheme.EMERALD)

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
			var btn := Button.new()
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
			var sbtn := Button.new()
			sbtn.custom_minimum_size = Vector2(145, 40)
			sbtn.text = "شراء $%d" % int(sp["price"])
			UITheme.style_button(sbtn, UITheme.BLUE)
			sbtn.pressed.connect(_on_buy_supply_pressed.bind(str(sp["key"])))
			srow.add_child(sbtn)

	if _shop_build_box:
		for c in _shop_build_box.get_children():
			c.queue_free()
		var info_lbl := UITheme.make_label("اختر نوع البيت ليبدأ العمال بالبناء أمامك فوراً على أقرب أرض جاهزة (تقدر تدخل وتتحصن أنت وأصحابك!)", 14, Color(0.75, 0.92, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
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
			var bbtn := Button.new()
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
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_action()

func _handle_back_action() -> void:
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
