extends Control

var _status_lbl: Label
var _ip_input: LineEdit
var _rooms_box: VBoxContainer
var _mode_lbl: Label
var _team_lbl: Label
var _diff_lbl: Label
var _stats_lbl: Label

func _ready() -> void:
	_build_menu()
	NetworkManager.connection_status.connect(_on_net_status)
	NetworkManager.room_list_updated.connect(_on_rooms_updated)
	NetworkManager.start_scanning()
	_refresh_labels()

func _exit_tree() -> void:
	NetworkManager.stop_scanning()

func _build_menu() -> void:
	# Deep tactical obsidian gradient background
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.08, 0.12)
	add_child(bg)

	var accent := ColorRect.new()
	accent.anchor_left = 0.0; accent.anchor_right = 1.0
	accent.offset_top = 0; accent.offset_bottom = 6
	accent.color = Color(0.94, 0.74, 0.24)
	add_child(accent)

	var main_h := HBoxContainer.new()
	main_h.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_h.offset_left = 36; main_h.offset_right = -36
	main_h.offset_top = 28; main_h.offset_bottom = -28
	main_h.add_theme_constant_override("separation", 28)
	add_child(main_h)

	# --- LEFT PANEL: PLAY & SETTINGS ---
	var left_card := _mk_card()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_h.add_child(left_card)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 12)
	left_card.add_child(lv)

	var title := _mk_label("الفرقة الحديدية", 38, Color(0.98, 0.80, 0.28))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(title)
	var sub := _mk_label("قتال فرق • بيوت قابلة للدخول • سيارات • أوفلاين بالواي فاي", 16, Color(0.75, 0.80, 0.88))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(sub)

	_stats_lbl = _mk_label("", 15, Color(0.55, 0.85, 0.65))
	_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(_stats_lbl)

	# Primary play button
	var btn_play := _mk_btn("ابدأ اللعب الآن (ضد البوتات)", Color(0.16, 0.60, 0.34), 22)
	btn_play.custom_minimum_size = Vector2(0, 56)
	btn_play.pressed.connect(func():
		AudioManager.play("ui_click")
		GameState.is_multiplayer = false
		get_tree().change_scene_to_file("res://scenes/game_world.tscn")
	)
	lv.add_child(btn_play)

	# Mode / Team / Difficulty cycle rows
	_mode_lbl = _mk_label("", 18, Color(0.96, 0.96, 0.98))
	var btn_mode := _mk_btn("تغيير طور اللعب", Color(0.18, 0.24, 0.34), 17)
	btn_mode.pressed.connect(func():
		AudioManager.play("ui_click")
		GameState.game_mode = (GameState.game_mode + 1) % 5
		_refresh_labels()
	)
	var rm := _mk_row(_mode_lbl, btn_mode)
	lv.add_child(rm)

	_team_lbl = _mk_label("", 18, Color(0.96, 0.96, 0.98))
	var btn_team := _mk_btn("تبديل الفريق", Color(0.18, 0.24, 0.34), 17)
	btn_team.pressed.connect(func():
		AudioManager.play("ui_click")
		GameState.player_team = "red" if GameState.player_team == "blue" else "blue"
		GameState.save_settings()
		_refresh_labels()
	)
	lv.add_child(_mk_row(_team_lbl, btn_team))

	_diff_lbl = _mk_label("", 18, Color(0.96, 0.96, 0.98))
	var btn_diff := _mk_btn("مستوى الصعوبة", Color(0.18, 0.24, 0.34), 17)
	btn_diff.pressed.connect(func():
		AudioManager.play("ui_click")
		GameState.difficulty = (GameState.difficulty + 1) % 3
		_refresh_labels()
	)
	lv.add_child(_mk_row(_diff_lbl, btn_diff))

	# Starting weapon selector
	var wh := HBoxContainer.new()
	wh.alignment = BoxContainer.ALIGNMENT_CENTER
	wh.add_theme_constant_override("separation", 8)
	lv.add_child(wh)
	for i in range(WeaponData.WEAPONS.size()):
		var wn: String = str(WeaponData.WEAPONS[i]["name_ar"]).split(" ")[0]
		var wb := _mk_btn(wn, Color(0.24, 0.30, 0.42), 14)
		var idx := i
		wb.pressed.connect(func():
			AudioManager.play("ui_click")
			GameState.selected_weapon_idx = idx
		)
		wh.add_child(wb)

	var credit := _mk_label("تطوير عبدالرحمن الراشدي — 774891768", 13, Color(0.55, 0.60, 0.70))
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(credit)

	# --- RIGHT PANEL: OFFLINE WI-FI / HOTSPOT LAN ---
	var right_card := _mk_card()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_h.add_child(right_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 12)
	right_card.add_child(rv)

	var lan_t := _mk_label("لعب جماعي أوفلاين (Wi-Fi / Hotspot)", 22, Color(0.96, 0.80, 0.32))
	lan_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(lan_t)

	var ips := NetworkManager.get_local_ips()
	var ip_str := "عنوان جهازك: " + (ips[0] if ips.size() > 0 else "غير متصل بواي فاي")
	rv.add_child(_mk_label(ip_str, 15, Color(0.75, 0.84, 0.96)))

	var btn_host := _mk_btn("إنشاء غرفة محلية (Host) وبدء اللعب", Color(0.18, 0.45, 0.78), 18)
	btn_host.custom_minimum_size = Vector2(0, 48)
	btn_host.pressed.connect(func():
		AudioManager.play("ui_click")
		if NetworkManager.host_room():
			get_tree().change_scene_to_file("res://scenes/game_world.tscn")
	)
	rv.add_child(btn_host)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	_ip_input = LineEdit.new()
	_ip_input.placeholder_text = "مثال: 192.168.43.1"
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_input)
	var btn_join := _mk_btn("انضمام", Color(0.66, 0.48, 0.16), 17)
	btn_join.pressed.connect(func():
		AudioManager.play("ui_click")
		if _ip_input.text.strip_edges() != "":
			NetworkManager.join_room(_ip_input.text)
	)
	ip_row.add_child(btn_join)
	rv.add_child(ip_row)

	_status_lbl = _mk_label("جاري البحث عن غرف قريبة على نفس الشبكة...", 14, Color(0.78, 0.82, 0.88))
	rv.add_child(_status_lbl)

	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 8)
	rv.add_child(_rooms_box)

	var btn_sfx := _mk_btn("كتم / تشغيل الصوت", Color(0.22, 0.25, 0.32), 15)
	btn_sfx.pressed.connect(func():
		GameState.sfx_enabled = not GameState.sfx_enabled
		GameState.save_settings()
		_status_lbl.text = "الصوت: مفعّل" if GameState.sfx_enabled else "الصوت: مكتوم"
	)
	rv.add_child(btn_sfx)

func _mk_card() -> PanelContainer:
	var pc := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.13, 0.19, 0.94)
	s.border_color = Color(0.92, 0.72, 0.26, 0.28)
	s.set_border_width_all(2)
	s.set_corner_radius_all(18)
	s.content_margin_left = 20; s.content_margin_right = 20
	s.content_margin_top = 18; s.content_margin_bottom = 18
	pc.add_theme_stylebox_override("panel", s)
	return pc

func _mk_row(lbl: Label, btn: Button) -> HBoxContainer:
	var h := HBoxContainer.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(165, 42)
	h.add_child(lbl)
	h.add_child(btn)
	return h

func _mk_label(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l

func _mk_btn(txt: String, bg: Color, sz: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", sz)
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(12)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s)
	b.add_theme_stylebox_override("pressed", s)
	return b

func _refresh_labels() -> void:
	_mode_lbl.text = "الطور: " + GameState.get_mode_name(GameState.game_mode)
	_team_lbl.text = "الفريق: " + ("قوات النخبة (أزرق)" if GameState.player_team == "blue" else "فرقة الاقتحام (أحمر)")
	_diff_lbl.text = "البوتات: " + GameState.get_difficulty_name(GameState.difficulty)
	_stats_lbl.text = "الإصابات: %d | الانتصارات: %d | الخسائر: %d" % [GameState.total_kills, GameState.total_wins, GameState.total_deaths]

func _on_net_status(msg: String, _ok: bool) -> void:
	_status_lbl.text = msg

func _on_rooms_updated(rooms: Array) -> void:
	for ch in _rooms_box.get_children():
		ch.queue_free()
	for r in rooms:
		var ip := str(r["ip"])
		var label := "غرفة %s (%s)" % [str(r["name"]), GameState.get_mode_name(int(r["mode"]))]
		var btn := _mk_btn(label + " — " + ip, Color(0.16, 0.56, 0.36), 16)
		btn.pressed.connect(func(): NetworkManager.join_room(ip))
		_rooms_box.add_child(btn)
