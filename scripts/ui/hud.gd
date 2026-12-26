extends CanvasLayer

var player: PlayerController = null

# Top HUD labels
var _lbl_blue: Label
var _lbl_red: Label
var _lbl_timer: Label
var _lbl_hp: Label
var _lbl_armor: Label
var _lbl_ammo: Label
var _lbl_weapon: Label
var _lbl_context: Label
var _lbl_killfeed: Label
var _crosshair: Control
var _hit_marker: ColorRect

# Control groups
var _foot_group: Control
var _veh_group: Control
var _btn_enter: Button
var _btn_door: Button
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
var _look_touch_id: int = -1
var _last_look_pos: Vector2 = Vector2.ZERO
var _hit_timer: float = 0.0

func _ready() -> void:
	layer = 5
	_build_ui()
	GameState.scores_changed.connect(_on_scores_changed)
	GameState.match_time_changed.connect(_on_time_changed)
	GameState.match_ended.connect(_on_match_ended)
	GameState.kill_feed_added.connect(_on_killfeed)
	_on_scores_changed(GameState.blue_score, GameState.red_score)
	_on_time_changed(GameState.time_left)

func bind_player(p: PlayerController) -> void:
	player = p
	player.stats_changed.connect(_on_stats_changed)
	player.hit_confirmed.connect(_on_hit_confirmed)
	player.context_changed.connect(_on_context_changed)

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP SCOREBOARD ---
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.30
	top_bar.anchor_right = 0.70
	top_bar.offset_top = 12
	top_bar.offset_bottom = 60
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.78)
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	top_bar.add_theme_stylebox_override("panel", sb)
	root.add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 24)
	top_bar.add_child(hbox)

	_lbl_blue = _mk_label("النخبة: 0", 20, Color(0.35, 0.72, 1.0))
	_lbl_timer = _mk_label("05:00", 22, Color(0.98, 0.85, 0.35))
	_lbl_red = _mk_label("الاقتحام: 0", 20, Color(1.0, 0.42, 0.35))
	hbox.add_child(_lbl_blue)
	hbox.add_child(_lbl_timer)
	hbox.add_child(_lbl_red)

	# Pause button (top-right)
	_btn_pause = _mk_btn("إيقاف", Color(0.14, 0.18, 0.25, 0.85))
	_btn_pause.anchor_left = 1.0
	_btn_pause.anchor_right = 1.0
	_btn_pause.offset_left = -104
	_btn_pause.offset_right = -14
	_btn_pause.offset_top = 14
	_btn_pause.offset_bottom = 58
	_btn_pause.pressed.connect(func(): _pause_panel.visible = not _pause_panel.visible)
	root.add_child(_btn_pause)

	# Killfeed
	_lbl_killfeed = _mk_label("", 16, Color(1.0, 0.96, 0.82))
	_lbl_killfeed.anchor_left = 0.68
	_lbl_killfeed.anchor_right = 0.98
	_lbl_killfeed.offset_top = 66
	_lbl_killfeed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_lbl_killfeed)

	# Simple tactical radar (top-left)
	_minimap = MinimapRadar.new()
	_minimap.position = Vector2(14, 14)
	_minimap.size = Vector2(124, 124)
	root.add_child(_minimap)

	# Center Crosshair & Hit Marker
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	for rect_def in [
		[Vector2(-11, -1.5), Vector2(7, 3)],
		[Vector2(4, -1.5), Vector2(7, 3)],
		[Vector2(-1.5, -11), Vector2(3, 7)],
		[Vector2(-1.5, 4), Vector2(3, 7)]
	]:
		var cr := ColorRect.new()
		cr.position = rect_def[0]
		cr.size = rect_def[1]
		cr.color = Color(1, 1, 1, 0.9)
		_crosshair.add_child(cr)

	_hit_marker = ColorRect.new()
	_hit_marker.position = Vector2(-5, -5)
	_hit_marker.size = Vector2(10, 10)
	_hit_marker.color = Color(1.0, 0.25, 0.2, 0.95)
	_hit_marker.visible = false
	_crosshair.add_child(_hit_marker)

	# --- CONTEXT PROMPT ---
	_lbl_context = _mk_label("", 18, Color(1.0, 0.9, 0.45))
	_lbl_context.anchor_left = 0.30
	_lbl_context.anchor_right = 0.70
	_lbl_context.anchor_top = 0.72
	_lbl_context.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_lbl_context)

	# --- BOTTOM STATS ---
	var stats_box := PanelContainer.new()
	stats_box.anchor_left = 0.32
	stats_box.anchor_right = 0.68
	stats_box.anchor_top = 1.0
	stats_box.anchor_bottom = 1.0
	stats_box.offset_top = -64
	stats_box.offset_bottom = -10
	stats_box.add_theme_stylebox_override("panel", sb)
	root.add_child(stats_box)

	var sh := HBoxContainer.new()
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	sh.add_theme_constant_override("separation", 18)
	stats_box.add_child(sh)
	_lbl_hp = _mk_label("الصحة: 100", 18, Color(0.45, 0.96, 0.55))
	_lbl_armor = _mk_label("الدرع: 50", 18, Color(0.45, 0.78, 1.0))
	_lbl_ammo = _mk_label("30 / 150", 20, Color(1.0, 0.88, 0.42))
	_lbl_weapon = _mk_label("بندقية", 16, Color(0.9, 0.9, 0.92))
	sh.add_child(_lbl_hp)
	sh.add_child(_lbl_armor)
	sh.add_child(_lbl_ammo)
	sh.add_child(_lbl_weapon)

	# --- ON-FOOT CONTROLS ---
	_foot_group = Control.new()
	_foot_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_foot_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_foot_group)

	# Left virtual joystick visual
	_joy_base = Panel.new()
	_joy_base.size = Vector2(146, 146)
	_joy_base.anchor_top = 1.0
	_joy_base.anchor_bottom = 1.0
	_joy_base.offset_left = 40
	_joy_base.offset_top = -190
	var jb := StyleBoxFlat.new()
	jb.bg_color = Color(1, 1, 1, 0.14)
	jb.border_color = Color(1, 1, 1, 0.35)
	jb.set_border_width_all(3)
	jb.set_corner_radius_all(73)
	_joy_base.add_theme_stylebox_override("panel", jb)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_group.add_child(_joy_base)

	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(62, 62)
	_joy_knob.position = Vector2(42, 42)
	var jk := StyleBoxFlat.new()
	jk.bg_color = Color(0.96, 0.82, 0.35, 0.72)
	jk.set_corner_radius_all(31)
	_joy_knob.add_theme_stylebox_override("panel", jk)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)

	# Right action buttons
	var btn_fire := _mk_btn("إطلاق", Color(0.82, 0.22, 0.2, 0.9))
	btn_fire.anchor_left = 1.0; btn_fire.anchor_right = 1.0
	btn_fire.anchor_top = 1.0; btn_fire.anchor_bottom = 1.0
	btn_fire.offset_left = -138; btn_fire.offset_right = -24
	btn_fire.offset_top = -168; btn_fire.offset_bottom = -64
	btn_fire.button_down.connect(func(): if player: player.is_firing = true)
	btn_fire.button_up.connect(func(): if player: player.is_firing = false)
	_foot_group.add_child(btn_fire)

	var btn_ads := _mk_btn("تصويب", Color(0.18, 0.42, 0.75, 0.86))
	btn_ads.anchor_left = 1.0; btn_ads.anchor_right = 1.0
	btn_ads.anchor_top = 1.0; btn_ads.anchor_bottom = 1.0
	btn_ads.offset_left = -240; btn_ads.offset_right = -150
	btn_ads.offset_top = -150; btn_ads.offset_bottom = -92
	btn_ads.pressed.connect(func(): if player: player.toggle_ads())
	_foot_group.add_child(btn_ads)

	var btn_reload := _mk_btn("تعشيق", Color(0.22, 0.26, 0.34, 0.86))
	btn_reload.anchor_left = 1.0; btn_reload.anchor_right = 1.0
	btn_reload.anchor_top = 1.0; btn_reload.anchor_bottom = 1.0
	btn_reload.offset_left = -240; btn_reload.offset_right = -150
	btn_reload.offset_top = -84; btn_reload.offset_bottom = -28
	btn_reload.pressed.connect(func(): if player: player.start_reload())
	_foot_group.add_child(btn_reload)

	var btn_jump := _mk_btn("قفز", Color(0.22, 0.26, 0.34, 0.86))
	btn_jump.anchor_left = 1.0; btn_jump.anchor_right = 1.0
	btn_jump.anchor_top = 1.0; btn_jump.anchor_bottom = 1.0
	btn_jump.offset_left = -138; btn_jump.offset_right = -24
	btn_jump.offset_top = -232; btn_jump.offset_bottom = -178
	btn_jump.pressed.connect(func(): if player: player.jump())
	_foot_group.add_child(btn_jump)

	var btn_switch := _mk_btn("سلاح", Color(0.68, 0.52, 0.16, 0.88))
	btn_switch.anchor_left = 1.0; btn_switch.anchor_right = 1.0
	btn_switch.anchor_top = 1.0; btn_switch.anchor_bottom = 1.0
	btn_switch.offset_left = -240; btn_switch.offset_right = -150
	btn_switch.offset_top = -216; btn_switch.offset_bottom = -160
	btn_switch.pressed.connect(func(): if player: player.next_weapon())
	_foot_group.add_child(btn_switch)

	var btn_crouch := _mk_btn("انحناء", Color(0.22, 0.26, 0.34, 0.86))
	btn_crouch.anchor_top = 1.0; btn_crouch.anchor_bottom = 1.0
	btn_crouch.offset_left = 200; btn_crouch.offset_right = 292
	btn_crouch.offset_top = -124; btn_crouch.offset_bottom = -68
	btn_crouch.pressed.connect(func(): if player: player.toggle_crouch())
	_foot_group.add_child(btn_crouch)

	# Contextual enter vehicle / open door buttons
	_btn_enter = _mk_btn("ركوب", Color(0.16, 0.62, 0.35, 0.94))
	_btn_enter.anchor_left = 0.5; _btn_enter.anchor_right = 0.5
	_btn_enter.anchor_top = 0.78; _btn_enter.anchor_bottom = 0.78
	_btn_enter.offset_left = -75; _btn_enter.offset_right = 75
	_btn_enter.offset_top = -26; _btn_enter.offset_bottom = 26
	_btn_enter.visible = false
	_btn_enter.pressed.connect(func(): if player: player.interact_vehicle())
	root.add_child(_btn_enter)

	_btn_door = _mk_btn("باب", Color(0.65, 0.45, 0.16, 0.94))
	_btn_door.anchor_left = 0.5; _btn_door.anchor_right = 0.5
	_btn_door.anchor_top = 0.78; _btn_door.anchor_bottom = 0.78
	_btn_door.offset_left = -75; _btn_door.offset_right = 75
	_btn_door.offset_top = -26; _btn_door.offset_bottom = 26
	_btn_door.visible = false
	_btn_door.pressed.connect(func(): if player: player.interact_door())
	root.add_child(_btn_door)

	# --- VEHICLE CONTROLS ---
	_veh_group = Control.new()
	_veh_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veh_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veh_group.visible = false
	root.add_child(_veh_group)

	var v_left := _mk_btn("◀", Color(0.16, 0.2, 0.28, 0.88))
	v_left.anchor_top = 1.0; v_left.anchor_bottom = 1.0
	v_left.offset_left = 30; v_left.offset_right = 120
	v_left.offset_top = -140; v_left.offset_bottom = -50
	v_left.button_down.connect(func(): if player: player.vehicle_steer = -1.0)
	v_left.button_up.connect(func(): if player: player.vehicle_steer = 0.0)
	_veh_group.add_child(v_left)

	var v_right := _mk_btn("▶", Color(0.16, 0.2, 0.28, 0.88))
	v_right.anchor_top = 1.0; v_right.anchor_bottom = 1.0
	v_right.offset_left = 136; v_right.offset_right = 226
	v_right.offset_top = -140; v_right.offset_bottom = -50
	v_right.button_down.connect(func(): if player: player.vehicle_steer = 1.0)
	v_right.button_up.connect(func(): if player: player.vehicle_steer = 0.0)
	_veh_group.add_child(v_right)

	var v_gas := _mk_btn("بنزين ▲", Color(0.16, 0.65, 0.34, 0.9))
	v_gas.anchor_left = 1.0; v_gas.anchor_right = 1.0
	v_gas.anchor_top = 1.0; v_gas.anchor_bottom = 1.0
	v_gas.offset_left = -132; v_gas.offset_right = -24
	v_gas.offset_top = -196; v_gas.offset_bottom = -112
	v_gas.button_down.connect(func(): if player: player.vehicle_throttle = 1.0)
	v_gas.button_up.connect(func(): if player: player.vehicle_throttle = 0.0)
	_veh_group.add_child(v_gas)

	var v_brk := _mk_btn("فرامل ▼", Color(0.76, 0.24, 0.2, 0.9))
	v_brk.anchor_left = 1.0; v_brk.anchor_right = 1.0
	v_brk.anchor_top = 1.0; v_brk.anchor_bottom = 1.0
	v_brk.offset_left = -132; v_brk.offset_right = -24
	v_brk.offset_top = -102; v_brk.offset_bottom = -28
	v_brk.button_down.connect(func(): if player: player.vehicle_throttle = -0.8)
	v_brk.button_up.connect(func(): if player: player.vehicle_throttle = 0.0)
	_veh_group.add_child(v_brk)

	var v_exit := _mk_btn("خروج", Color(0.68, 0.45, 0.14, 0.92))
	v_exit.anchor_left = 1.0; v_exit.anchor_right = 1.0
	v_exit.anchor_top = 1.0; v_exit.anchor_bottom = 1.0
	v_exit.offset_left = -240; v_exit.offset_right = -146
	v_exit.offset_top = -102; v_exit.offset_bottom = -42
	v_exit.pressed.connect(func(): if player: player.interact_vehicle())
	_veh_group.add_child(v_exit)

	var v_seat := _mk_btn("مقعد", Color(0.22, 0.42, 0.72, 0.9))
	v_seat.anchor_left = 1.0; v_seat.anchor_right = 1.0
	v_seat.anchor_top = 1.0; v_seat.anchor_bottom = 1.0
	v_seat.offset_left = -240; v_seat.offset_right = -146
	v_seat.offset_top = -170; v_seat.offset_bottom = -112
	v_seat.pressed.connect(func(): if player: player.switch_vehicle_seat())
	_veh_group.add_child(v_seat)

	var v_horn := _mk_btn("بوق", Color(0.32, 0.34, 0.42, 0.88))
	v_horn.anchor_left = 0.5; v_horn.anchor_right = 0.5
	v_horn.anchor_top = 1.0; v_horn.anchor_bottom = 1.0
	v_horn.offset_left = -45; v_horn.offset_right = 45
	v_horn.offset_top = -126; v_horn.offset_bottom = -74
	v_horn.pressed.connect(func(): if player: player.honk_vehicle())
	_veh_group.add_child(v_horn)

	# --- PAUSE PANEL ---
	_pause_panel = PanelContainer.new()
	_pause_panel.anchor_left = 0.35; _pause_panel.anchor_right = 0.65
	_pause_panel.anchor_top = 0.25; _pause_panel.anchor_bottom = 0.75
	_pause_panel.add_theme_stylebox_override("panel", sb)
	_pause_panel.visible = false
	root.add_child(_pause_panel)
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 16)
	_pause_panel.add_child(pv)
	pv.add_child(_mk_label("إيقاف مؤقت", 26, Color(0.98, 0.84, 0.36)))
	var btn_res := _mk_btn("متابعة اللعب", Color(0.18, 0.62, 0.36))
	btn_res.pressed.connect(func(): _pause_panel.visible = false)
	pv.add_child(btn_res)
	var btn_quit := _mk_btn("العودة للقائمة الرئيسية", Color(0.75, 0.24, 0.22))
	btn_quit.pressed.connect(func():
		NetworkManager.leave_room()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	pv.add_child(btn_quit)

	# --- END MATCH PANEL ---
	_end_panel = PanelContainer.new()
	_end_panel.anchor_left = 0.30; _end_panel.anchor_right = 0.70
	_end_panel.anchor_top = 0.26; _end_panel.anchor_bottom = 0.74
	_end_panel.add_theme_stylebox_override("panel", sb)
	_end_panel.visible = false
	root.add_child(_end_panel)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 18)
	_end_panel.add_child(ev)
	_end_label = _mk_label("انتهت الجولة", 28, Color(1, 0.88, 0.35))
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_end_label)
	var btn_again := _mk_btn("جولة جديدة", Color(0.18, 0.62, 0.36))
	btn_again.pressed.connect(func(): get_tree().reload_current_scene())
	ev.add_child(btn_again)
	var btn_menu := _mk_btn("القائمة الرئيسية", Color(0.24, 0.30, 0.42))
	btn_menu.pressed.connect(func():
		NetworkManager.leave_room()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	ev.add_child(btn_menu)

func _mk_label(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l

func _mk_btn(txt: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", 18)
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(12)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("pressed", s)
	b.add_theme_stylebox_override("hover", s)
	return b

func _input(event: InputEvent) -> void:
	if player == null or _pause_panel.visible or _end_panel.visible:
		return
	var half_w := get_viewport().get_visible_rect().size.x * 0.45
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < half_w and _joy_touch_id == -1 and _foot_group.visible:
				_joy_touch_id = event.index
				_joy_center = _joy_base.global_position + _joy_base.size * 0.5
			elif event.position.x >= half_w and _look_touch_id == -1:
				_look_touch_id = event.index
				_last_look_pos = event.position
		else:
			if event.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_knob.position = Vector2(42, 42)
				player.move_input = Vector2.ZERO
			elif event.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_id:
			var d := event.position - _joy_center
			var max_r := 52.0
			if d.length() > max_r:
				d = d.normalized() * max_r
			_joy_knob.position = Vector2(42, 42) + d
			player.move_input = Vector2(d.x / max_r, d.y / max_r)
		elif event.index == _look_touch_id:
			var delta := event.position - _last_look_pos
			_last_look_pos = event.position
			player.look_delta(delta.x, delta.y)

func _process(delta: float) -> void:
	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0 and _hit_marker:
			_hit_marker.visible = false
	if _minimap and _minimap.has_method("queue_redraw"):
		_minimap.queue_redraw()

func _on_scores_changed(b: int, r: int) -> void:
	_lbl_blue.text = "النخبة: %d" % b
	_lbl_red.text = "الاقتحام: %d" % r

func _on_time_changed(sec: int) -> void:
	_lbl_timer.text = "%02d:%02d" % [sec / 60, sec % 60]

func _on_stats_changed(hp: int, armor: int, ammo: int, res: int, wname: String) -> void:
	_lbl_hp.text = "الصحة: %d" % hp
	_lbl_armor.text = "الدرع: %d" % armor
	_lbl_ammo.text = "%d / %d" % [ammo, res]
	_lbl_weapon.text = wname

func _on_hit_confirmed(killed: bool) -> void:
	_hit_marker.visible = true
	_hit_marker.color = Color(1.0, 0.85, 0.15) if killed else Color(1.0, 0.25, 0.2)
	_hit_timer = 0.18 if killed else 0.1

func _on_context_changed(prompt: String, can_v: bool, can_d: bool, in_v: bool, _seat: int) -> void:
	_lbl_context.text = prompt
	_btn_enter.visible = can_v
	_btn_door.visible = can_d and not can_v
	_foot_group.visible = not in_v
	_veh_group.visible = in_v

func _on_killfeed(txt: String) -> void:
	_lbl_killfeed.text = txt

func _on_match_ended(winner: String) -> void:
	_end_panel.visible = true
	_end_label.text = "فوز فريق النخبة!" if winner == "blue" else "فوز فرقة الاقتحام!"

class MinimapRadar extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.08, 0.12, 0.72), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.92, 0.76, 0.28, 0.8), false, 2.0)
		var center := size * 0.5
		var scale := 0.65
		draw_line(Vector2(center.x, 4), Vector2(center.x, size.y - 4), Color(0.35, 0.35, 0.38, 0.6), 6.0)
		draw_line(Vector2(4, center.y), Vector2(size.x - 4, center.y), Color(0.35, 0.35, 0.38, 0.6), 6.0)
		if get_tree() == null:
			return
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v is Node3D:
				var p := center + Vector2(v.global_position.x, v.global_position.z) * scale
				draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0.98, 0.85, 0.28))
		for c in get_tree().get_nodes_in_group("combatants"):
			if c is Node3D and ("is_dead" in c and not c.is_dead):
				var p := center + Vector2(c.global_position.x, c.global_position.z) * scale
				var col := Color(0.3, 1.0, 0.45) if c.is_in_group("players") else (Color(0.25, 0.65, 1.0) if c.team == "blue" else Color(1.0, 0.28, 0.24))
				draw_circle(p, 3.5 if c.is_in_group("players") else 2.5, col)
