extends Control

var _tab_btns: Array[Button] = []
var _tab_pages: Array[Control] = []
var _active_tab: int = 0

var _status_lbl: Label
var _ip_input: LineEdit
var _name_input: LineEdit
var _rooms_box: VBoxContainer
var _lobby_box: VBoxContainer
var _btn_host_start: Button
var _lan_mode_select: OptionButton
var _rank_lbl: Label
var _stats_lbl: Label
var _mode_lbl: Label
var _map_lbl: Label
var _time_lbl: Label
var _weather_lbl: Label
var _team_count_lbl: Label
var _team_lbl: Label
var _diff_lbl: Label
var _dur_lbl: Label
var _target_lbl: Label
var _quality_lbl: Label
var _skin_lbl: Label
var _sens_lbl: Label
var _fov_lbl: Label
var _vol_lbl: Label
var _opac_lbl: Label
var _weapon_cards: Array[PanelContainer] = []
var _skin_btns: Array[Button] = []
var _settings_nav_buttons: Array[Button] = []
var _settings_pages: Array[Control] = []
var _active_settings_page: int = 0
var _settings_stats_label: Label
var _settings_pages_host: VBoxContainer
var _settings_scroll: ScrollContainer
var _title_screen: TitleScreen = null

func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	get_tree().paused = false
	_build_menu()
	_prepare_touch_scroll(self)
	NetworkManager.connection_status.connect(_on_net_status)
	NetworkManager.room_list_updated.connect(_on_rooms_updated)
	NetworkManager.lobby_updated.connect(_on_lobby_updated)
	NetworkManager.start_scanning()
	_select_tab(0)
	_refresh_all()
	if _status_lbl != null and not NetworkManager.get_last_status_message().is_empty():
		_status_lbl.text = NetworkManager.get_last_status_message()
		_status_lbl.add_theme_color_override("font_color", Color(0.48, 0.92, 0.62) if NetworkManager.last_status_ok else Color(1.0, 0.48, 0.42))
	_title_screen = TitleScreen.new()
	_title_screen.menu = self
	add_child(_title_screen)

func _prepare_touch_scroll(node: Node) -> void:
	for child in node.get_children():
		if child is ScrollContainer:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_STOP
		elif child is Button:
			var button := child as Button
			button.mouse_filter = Control.MOUSE_FILTER_PASS
			button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 72.0)
		elif child is LineEdit or child is TextEdit or child is SpinBox:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_STOP
		elif child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prepare_touch_scroll(child)

func _exit_tree() -> void:
	NetworkManager.stop_scanning()

func _build_menu() -> void:
	# Animated outdoor tactical backdrop (procedural, no external asset dependency).
	var backdrop := Control.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_script(load("res://scripts/ui/menu_backdrop.gd"))
	add_child(backdrop)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.025, 0.035, 0.055, 0.38)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var top_accent := ColorRect.new()
	top_accent.anchor_left = 0.0; top_accent.anchor_right = 1.0
	top_accent.offset_top = 0; top_accent.offset_bottom = 4
	top_accent.color = UITheme.GOLD
	add_child(top_accent)

	# كل صفحات القائمة الثانوية أصبحت داخل منطقة تمرير واحدة لتناسب الشاشات الصغيرة.
	var outer_scroll := ScrollContainer.new()
	outer_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(outer_scroll)
	var content_margin := MarginContainer.new()
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.add_theme_constant_override("margin_left", 16)
	content_margin.add_theme_constant_override("margin_right", 16)
	content_margin.add_theme_constant_override("margin_top", 12)
	content_margin.add_theme_constant_override("margin_bottom", 12)
	outer_scroll.add_child(content_margin)
	var root_v := VBoxContainer.new()
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_theme_constant_override("separation", 10)
	content_margin.add_child(root_v)

	# --- TOP HEADER BAR ---
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.35), 14, 1, 18, 10))
	root_v.add_child(header)
	var hh := HFlowContainer.new()
	hh.add_theme_constant_override("h_separation", 12)
	hh.add_theme_constant_override("v_separation", 8)
	header.add_child(hh)

	var title_v := VBoxContainer.new()
	title_v.custom_minimum_size.x = 230
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_child(UITheme.make_label("لعبة الراشدي — الفرقة الحديدية", 24, UITheme.GOLD))
	_stats_lbl = UITheme.make_label("", 13, UITheme.TEXT_MUTED)
	title_v.add_child(_stats_lbl)
	hh.add_child(title_v)

	_rank_lbl = UITheme.make_label("", 15, Color(0.45, 0.92, 0.58), HORIZONTAL_ALIGNMENT_CENTER)
	var rank_box := PanelContainer.new()
	rank_box.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.12, 0.22, 0.16, 0.9), Color(0.35, 0.85, 0.48, 0.45), 12, 1, 14, 6))
	rank_box.add_child(_rank_lbl)
	hh.add_child(rank_box)

	var btn_quick_play := Button.new()
	btn_quick_play.text = "ابدأ المعركة"
	btn_quick_play.custom_minimum_size = Vector2(176, 60)
	btn_quick_play.add_theme_font_size_override("font_size", 18)
	UITheme.style_button(btn_quick_play, UITheme.EMERALD, Color(0.45, 0.95, 0.62, 0.5), 12, 2)
	btn_quick_play.pressed.connect(_start_singleplayer)
	hh.add_child(btn_quick_play)

	var btn_home := Button.new()
	btn_home.text = "الرئيسية"
	btn_home.custom_minimum_size = Vector2(160, 60)
	btn_home.add_theme_font_size_override("font_size", 18)
	btn_home.pressed.connect(func():
		for n in get_children():
			if n is TitleScreen:
				n.visible = true)
	hh.add_child(btn_home)

	var btn_yemen_explore := Button.new()
	btn_yemen_explore.text = "استكشاف اليمن 3D"
	btn_yemen_explore.custom_minimum_size = Vector2(190, 60)
	btn_yemen_explore.add_theme_font_size_override("font_size", 17)
	UITheme.style_button(btn_yemen_explore, UITheme.BLUE, Color(0.45, 0.72, 0.98, 0.45), 12, 2)
	btn_yemen_explore.pressed.connect(func():
		AudioManager.play("ui_click")
		get_tree().change_scene_to_file("res://scenes/yemen_explorer.tscn")
	)
	hh.add_child(btn_yemen_explore)

	# --- NAVIGATION TABS ---
	var nav_h := HFlowContainer.new()
	nav_h.add_theme_constant_override("h_separation", 8)
	nav_h.add_theme_constant_override("v_separation", 8)
	root_v.add_child(nav_h)
	var tab_titles: Array[String] = ["المعركة", "العتاد والشخصية", "الشبكة (Wi-Fi)", "الإعدادات"]
	for i in range(tab_titles.size()):
		var tb := Button.new()
		tb.text = tab_titles[i]
		tb.custom_minimum_size = Vector2(176, 60)
		tb.add_theme_font_size_override("font_size", 18)
		var idx := i
		tb.pressed.connect(func():
			AudioManager.play("ui_click")
			_select_tab(idx)
		)
		_tab_btns.append(tb)
		nav_h.add_child(tb)

	# --- CONTENT STACK ---
	var content_panel := PanelContainer.new()
	content_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(1, 1, 1, 0.12), 16, 1, 18, 14))
	root_v.add_child(content_panel)

	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_panel.add_child(stack)

	var p_play := _build_tab_play()
	var p_loadout := _build_tab_loadout()
	var p_lan := _build_tab_lan()
	var p_settings := _build_tab_settings()
	var tab_min_height: float = 0.0
	for p in [p_play, p_loadout, p_lan, p_settings]:
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		stack.add_child(p)
		_tab_pages.append(p)
		tab_min_height = maxf(tab_min_height, p.get_combined_minimum_size().y)
	# Control لا يورّث دائماً ارتفاع أطفاله تلقائياً؛ ثبّت مساحة العرض
	# حتى تتمكن منطقة التمرير الخارجية من تمرير صفحات الهاتف الطويلة.
	stack.custom_minimum_size.y = maxf(460.0, tab_min_height + 20.0)

	# Subtle footer credit
	var credit := UITheme.make_label("تطوير عبدالرحمن الراشدي  |  الإصدار v8.0.34", 12, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	root_v.add_child(credit)

func _build_tab_play() -> Control:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 14)
	h.add_theme_constant_override("v_separation", 14)

	# Left column: Match config rows
	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size.x = 260
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 10)
	h.add_child(left_v)

	_mode_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_mode_lbl, "تغيير الطور", func():
		GameState.game_mode = (GameState.game_mode + 1) % 5
	))

	_map_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_map_lbl, "تغيير الخريطة", func():
		GameState.selected_map = (GameState.selected_map + 1) % 2
	))

	_time_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_time_lbl, "وقت اليوم", func():
		GameState.time_of_day = (GameState.time_of_day + 1) % 3
	))

	_weather_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_weather_lbl, "تغيير الطقس", func():
		GameState.weather = (GameState.weather + 1) % 4
	))

	_team_count_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_team_count_lbl, "عدد الفرق", func():
		GameState.team_count = 2 if GameState.team_count >= 4 else GameState.team_count + 1
		GameState.ensure_valid_player_team()
	))

	_team_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_team_lbl, "تبديل الفرقة", func():
		var active := GameState.get_active_teams()
		var cur := active.find(GameState.player_team)
		GameState.player_team = active[(cur + 1) % active.size()]
		if NetworkManager.in_lobby:
			NetworkManager.announce_lobby_info()
	))

	_diff_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_diff_lbl, "الصعوبة", func():
		GameState.difficulty = (GameState.difficulty + 1) % 3
	))

	_dur_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_dur_lbl, "مدة الجولة", func():
		match GameState.match_duration:
			180: GameState.match_duration = 300
			300: GameState.match_duration = 600
			_: GameState.match_duration = 180
	))

	_target_lbl = UITheme.make_label("", 17)
	left_v.add_child(_mk_cycle_row(_target_lbl, "هدف القتل", func():
		match GameState.target_score:
			20: GameState.target_score = 30
			30: GameState.target_score = 50
			_: GameState.target_score = 20
	))

	# Right column: Big tactical summary + Launch CTA
	var right_card := PanelContainer.new()
	right_card.custom_minimum_size.x = 260
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(0.96, 0.75, 0.22, 0.30), 16, 1, 20, 18))
	h.add_child(right_card)

	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 14)
	right_card.add_child(rv)

	rv.add_child(UITheme.make_label("جاهز للاقتحام؟", 26, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	rv.add_child(UITheme.make_label("• خريطة مفتوحة وثلاث مدن قابلة للتطوير\n• اضغط الرادار لفتح الخريطة وتحديد وجهتك\n• مبانٍ تُدخل ومهام وإمداد جوي", 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT))

	var btn_start := Button.new()
	btn_start.text = "ابدأ اللعب الآن (ضد البوتات)"
	btn_start.custom_minimum_size = Vector2(0, 60)
	btn_start.add_theme_font_size_override("font_size", 21)
	UITheme.style_button(btn_start, UITheme.EMERALD, Color(0.45, 0.95, 0.62, 0.55), 14, 2)
	btn_start.pressed.connect(_start_singleplayer)
	rv.add_child(btn_start)

	return h

func _build_tab_loadout() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)

	v.add_child(UITheme.make_label("اختر سلاح البداية:", 18, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grid)

	_weapon_cards.clear()
	for i in range(WeaponData.WEAPONS.size()):
		var w: Dictionary = WeaponData.WEAPONS[i]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(156, 0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		cv.add_child(UITheme.make_label(str(w["name_ar"]), 16, UITheme.TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER))
		cv.add_child(_mk_stat_bar("الضرر", float(w["damage"]) * float(w["pellets"]) / 100.0, UITheme.CRIMSON))
		cv.add_child(_mk_stat_bar("السرعة", clampf(1.0 - float(w["fire_rate"]) / 1.1, 0.1, 1.0), UITheme.GOLD))
		cv.add_child(_mk_stat_bar("المخزن", clampf(float(w["mag_size"]) / 36.0, 0.1, 1.0), UITheme.BLUE))
		cv.add_child(_mk_stat_bar("المدى", clampf(float(w["range"]) / 260.0, 0.1, 1.0), UITheme.EMERALD))

		var sel_btn := Button.new()
		sel_btn.text = "اختيار"
		sel_btn.custom_minimum_size = Vector2(0, 36)
		UITheme.style_button(sel_btn, UITheme.SLATE)
		var idx := i
		sel_btn.pressed.connect(func():
			AudioManager.play("ui_click")
			GameState.selected_weapon_idx = idx
			GameState.save_settings()
			_refresh_loadout()
		)
		cv.add_child(sel_btn)
		_weapon_cards.append(card)
		grid.add_child(card)

	# Operator skin selector
	_skin_lbl = UITheme.make_label("", 17, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	v.add_child(_skin_lbl)
	var sh := HFlowContainer.new()
	sh.add_theme_constant_override("h_separation", 12)
	sh.add_theme_constant_override("v_separation", 8)
	v.add_child(sh)
	_skin_btns.clear()
	var open_chars_btn := TapButton.new()
	open_chars_btn.text = "تغيير الشخصية (عرض 3D)"
	open_chars_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_chars_btn.custom_minimum_size = Vector2(0, 64)
	UITheme.style_button(open_chars_btn, UITheme.GOLD_DARK, UITheme.GOLD, 12, 2)
	open_chars_btn.pressed.connect(func():
		AudioManager.play("ui_click")
		if _title_screen != null:
			_title_screen.request_character_confirmation(Callable(self, "_refresh_loadout"))
		else:
			NetworkManager.report_status("افتح صفحة الشخصيات لاختيار مقاتلك.", false)
	)
	_skin_btns.append(open_chars_btn)
	sh.add_child(open_chars_btn)

	return v

func _build_tab_lan() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)

	v.add_child(UITheme.make_label("لعب جماعي أوفلاين عبر Wi-Fi أو نقطة الاتصال (Hotspot)", 21, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))

	# اختيار طور الغرفة الجماعية هنا مباشرة، وليس في صفحة اللعب الفردي فقط.
	var mode_panel := PanelContainer.new()
	mode_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(0.96, 0.75, 0.22, 0.28), 12, 1, 12, 8))
	var mode_row := VBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	mode_panel.add_child(mode_row)
	var mode_label := UITheme.make_label("اختر طور غرفة اللعب الجماعي:", 16, UITheme.GOLD)
	mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(mode_label)
	_lan_mode_select = OptionButton.new()
	_lan_mode_select.custom_minimum_size = Vector2(0, 60)
	_lan_mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for mode_id in range(5):
		_lan_mode_select.add_item(GameState.get_mode_name(mode_id), mode_id)
	_lan_mode_select.select(clampi(GameState.game_mode, 0, 4))
	_lan_mode_select.item_selected.connect(_on_lan_mode_selected)
	mode_row.add_child(_lan_mode_select)
	v.add_child(mode_panel)
	v.add_child(UITheme.make_label("المضيف يحدد الطور قبل إنشاء الغرفة، وتصل نفس الإعدادات إلى جميع اللاعبين عند البدء.", 13, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	var ips := NetworkManager.get_local_ips()
	var ip_str: String = "عنوان جهازك على الشبكة: " + (str(ips[0]) if ips.size() > 0 else "غير متصل بشبكة واي فاي")
	v.add_child(UITheme.make_label(ip_str, 16, Color(0.55, 0.85, 1.0), HORIZONTAL_ALIGNMENT_CENTER))

	var host_row := HFlowContainer.new()
	host_row.add_theme_constant_override("h_separation", 10)
	host_row.add_theme_constant_override("v_separation", 8)
	var btn_host := Button.new()
	btn_host.text = "إنشاء غرفة انتظار محلية (Host)"
	btn_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_host.custom_minimum_size = Vector2(0, 60)
	btn_host.add_theme_font_size_override("font_size", 17)
	UITheme.style_button(btn_host, UITheme.BLUE, Color(0.5, 0.82, 1.0, 0.5), 14, 2)
	btn_host.pressed.connect(func():
		AudioManager.play("ui_click")
		if _lan_mode_select != null:
			GameState.game_mode = clampi(_lan_mode_select.get_selected_id(), 0, 4)
		GameState.save_settings()
		if NetworkManager.host_room():
			_btn_host_start.disabled = false
			_refresh_lan_mode_controls()
	)
	host_row.add_child(btn_host)
	_btn_host_start = Button.new()
	_btn_host_start.text = "ابدأ المعركة للجميع"
	_btn_host_start.custom_minimum_size = Vector2(200, 60)
	_btn_host_start.add_theme_font_size_override("font_size", 19)
	_btn_host_start.disabled = true
	UITheme.style_button(_btn_host_start, UITheme.EMERALD)
	_btn_host_start.pressed.connect(func():
		AudioManager.play("ui_click")
		GameState.save_settings()
		NetworkManager.start_host_match()
	)
	host_row.add_child(_btn_host_start)
	v.add_child(host_row)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	_ip_input = LineEdit.new()
	_ip_input.placeholder_text = "أدخل عنوان المضيف مثلاً: 192.168.43.1"
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_input.custom_minimum_size = Vector2(0, 60)
	ip_row.add_child(_ip_input)
	var btn_join := Button.new()
	btn_join.text = "انضمام للغرفة"
	btn_join.custom_minimum_size = Vector2(168, 56)
	btn_join.add_theme_font_size_override("font_size", 18)
	UITheme.style_button(btn_join, UITheme.GOLD_DARK)
	btn_join.pressed.connect(func():
		AudioManager.play("ui_click")
		if _ip_input.text.strip_edges() != "":
			NetworkManager.join_room(_ip_input.text)
	)
	ip_row.add_child(btn_join)
	v.add_child(ip_row)

	_status_lbl = UITheme.make_label("جاري البحث تلقائياً عن الغرف القريبة على نفس الواي فاي...", 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status_lbl)
	var diagnostics_button := Button.new()
	diagnostics_button.text = "عرض سجل تشخيص الشبكة"
	diagnostics_button.custom_minimum_size = Vector2(0, 44)
	UITheme.style_button(diagnostics_button, UITheme.SLATE)
	diagnostics_button.pressed.connect(_show_network_diagnostics)
	v.add_child(diagnostics_button)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 4)
	v.add_child(_lobby_box)
	_rooms_box = VBoxContainer.new()
	_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_rooms_box)

	return v

func _build_tab_settings() -> Control:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)

	# تصنيفات الإعدادات في شريط يلتف تلقائياً ليناسب عرض الهاتف.
	var nav_panel := PanelContainer.new()
	nav_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(0.96, 0.75, 0.22, 0.22), 14, 1, 10, 10))
	outer.add_child(nav_panel)
	var nav := HFlowContainer.new()
	nav.add_theme_constant_override("h_separation", 7)
	nav.add_theme_constant_override("v_separation", 7)
	nav_panel.add_child(nav)
	nav.add_child(UITheme.make_label("أقسام الإعدادات", 17, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var category_names: Array[String] = ["الملف الشخصي", "الرسومات والشاشة", "الصوت", "التحكم", "أسلوب اللعب", "الإحصائيات"]
	_settings_nav_buttons.clear()
	for i in range(category_names.size()):
		var btn := Button.new()
		btn.text = category_names[i]
		btn.custom_minimum_size = Vector2(176, 60)
		btn.add_theme_font_size_override("font_size", 18)
		var page_idx := i
		btn.pressed.connect(func():
			AudioManager.play("ui_click")
			_show_settings_page(page_idx)
		)
		_settings_nav_buttons.append(btn)
		nav.add_child(btn)
	var save_btn := Button.new()
	save_btn.text = "حفظ الإعدادات"
	save_btn.custom_minimum_size = Vector2(176, 60)
	save_btn.add_theme_font_size_override("font_size", 18)
	UITheme.style_button(save_btn, UITheme.EMERALD)
	save_btn.pressed.connect(func():
		GameState.save_settings()
		AudioManager.play("ui_click")
	)
	nav.add_child(save_btn)

	var page_panel := PanelContainer.new()
	page_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(1, 1, 1, 0.12), 14, 1, 12, 10))
	outer.add_child(page_panel)
	_settings_scroll = ScrollContainer.new()
	_settings_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_panel.add_child(_settings_scroll)
	_settings_pages_host = VBoxContainer.new()
	_settings_pages_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_pages_host.add_theme_constant_override("separation", 12)
	_settings_scroll.add_child(_settings_pages_host)

	_settings_pages.clear()
	_settings_pages.append(_build_settings_profile_page())
	_settings_pages.append(_build_settings_graphics_page())
	_settings_pages.append(_build_settings_audio_page())
	_settings_pages.append(_build_settings_controls_page())
	_settings_pages.append(_build_settings_gameplay_page())
	_settings_pages.append(_build_settings_stats_page())
	for page in _settings_pages:
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.visible = false
		_settings_pages_host.add_child(page)
	_show_settings_page(0)
	return outer

func _settings_page(title_text: String, description: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.add_child(UITheme.make_label(title_text, 22, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	var description_label := UITheme.make_label(description, 13, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(description_label)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = Color(0.96, 0.75, 0.22, 0.24)
	page.add_child(line)
	return page

func _build_settings_profile_page() -> Control:
	var page := _settings_page("الملف الشخصي", "إعداد هوية اللاعب ومراجعة الرتبة والتقدم المحفوظ على هذا الجهاز.")
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	name_row.add_child(UITheme.make_label("اسم المقاتل", 16))
	_name_input = LineEdit.new()
	_name_input.text = GameState.player_name
	_name_input.placeholder_text = "اكتب اسم اللاعب"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_submitted.connect(func(nt: String):
		var clean := nt.strip_edges()
		if clean != "":
			GameState.player_name = clean.substr(0, 20)
			_name_input.text = GameState.player_name
			GameState.save_settings()
	)
	_name_input.focus_exited.connect(func():
		var clean := _name_input.text.strip_edges()
		if clean != "":
			GameState.player_name = clean.substr(0, 20)
			_name_input.text = GameState.player_name
			GameState.save_settings()
	)
	name_row.add_child(_name_input)
	page.add_child(name_row)
	var profile_card := PanelContainer.new()
	profile_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(0.45, 0.72, 1.0, 0.22), 12, 1, 12, 10))
	var profile_v := VBoxContainer.new()
	profile_v.add_child(UITheme.make_label("رتبتك الحالية: %s" % GameState.get_rank_name(), 18, UITheme.GOLD))
	profile_v.add_child(UITheme.make_label("إجمالي الإقصاءات: %d  •  الانتصارات: %d  •  إصابات الرأس: %d  •  نسبة K/D: %s" % [GameState.total_kills, GameState.total_wins, GameState.total_headshots, GameState.get_kd_ratio()], 14, UITheme.TEXT_MUTED))
	profile_card.add_child(profile_v)
	page.add_child(profile_card)
	return page

func _build_settings_graphics_page() -> Control:
	var page := _settings_page("الرسومات والشاشة", "تؤثر جودة الرسومات في الظلال والضباب والمؤثرات وعدد الجسيمات. تطبّق بعض التغييرات عند بدء الجولة التالية.")
	_quality_lbl = UITheme.make_label("", 16, UITheme.TEXT_MAIN)
	page.add_child(_mk_cycle_row(_quality_lbl, "تغيير جودة الرسومات", func():
		GameState.graphics_quality = (GameState.graphics_quality + 1) % 3
	))
	page.add_child(UITheme.make_label("سلس: للأجهزة الضعيفة • متوازن: موصى به • عالي: تفاصيل ومؤثرات أكثر", 13, UITheme.TEXT_MUTED))
	var preview_card := PanelContainer.new()
	preview_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(0.96, 0.75, 0.22, 0.18), 12, 1, 12, 10))
	preview_card.add_child(UITheme.make_label("نصيحة الأداء: استخدم وضع (سلس) عند انخفاض الإطارات أو ارتفاع حرارة الهاتف.", 14, UITheme.TEXT_MUTED))
	page.add_child(preview_card)
	return page

func _build_settings_audio_page() -> Control:
	var page := _settings_page("الصوت", "تحكم في مستوى صوت اللعبة والمؤثرات. يمكنك تجربة صوت واجهة قبل مغادرة هذه الصفحة.")
	_vol_lbl = UITheme.make_label("", 15)
	page.add_child(_mk_slider_row(_vol_lbl, -24.0, 0.0, 1.0, GameState.master_volume_db, func(val: float):
		GameState.master_volume_db = val
	))
	page.add_child(_mk_toggle_btn("تفعيل المؤثرات الصوتية", GameState.sfx_enabled, func(on: bool): GameState.sfx_enabled = on))
	var test_btn := Button.new()
	test_btn.text = "اختبار صوت الواجهة"
	test_btn.custom_minimum_size = Vector2(0, 60)
	UITheme.style_button(test_btn, UITheme.BLUE)
	test_btn.pressed.connect(func():
		AudioManager.play("ui_click")
	)
	page.add_child(test_btn)
	return page

func _build_settings_controls_page() -> Control:
	var page := _settings_page("التحكم", "اضبط حساسية النظر ومجال الرؤية ووضوح أزرار اللمس أثناء اللعب.")
	_sens_lbl = UITheme.make_label("", 15)
	page.add_child(_mk_slider_row(_sens_lbl, 0.0018, 0.010, 0.0004, GameState.look_sensitivity, func(val: float):
		GameState.look_sensitivity = val
	))
	_fov_lbl = UITheme.make_label("", 15)
	page.add_child(_mk_slider_row(_fov_lbl, 64.0, 90.0, 1.0, GameState.fov, func(val: float):
		GameState.fov = val
	))
	_opac_lbl = UITheme.make_label("", 15)
	page.add_child(_mk_slider_row(_opac_lbl, 0.45, 1.0, 0.05, GameState.button_opacity, func(val: float):
		GameState.button_opacity = val
	))
	return page

func _build_settings_gameplay_page() -> Control:
	var page := _settings_page("أسلوب اللعب", "خيارات المساعدة واللمس. عطّل المساعدة التي لا تحتاجها للحصول على تجربة أكثر تحدياً.")
	page.add_child(_mk_toggle_btn("الاهتزاز عند الإطلاق والإصابة", GameState.vibration_enabled, func(on: bool): GameState.vibration_enabled = on))
	page.add_child(_mk_toggle_btn("القيادة بالسكان الدائري (إيقاف = أزرار ◀ ▶)", GameState.vehicle_steering_mode == 1, func(on: bool): GameState.vehicle_steering_mode = 1 if on else 0; GameState.save_settings()))
	page.add_child(_mk_toggle_btn("الإطلاق التلقائي عند التصويب على العدو", GameState.auto_fire, func(on: bool): GameState.auto_fire = on))
	page.add_child(_mk_toggle_btn("مساعدة التصويب", GameState.aim_assist, func(on: bool): GameState.aim_assist = on))
	page.add_child(_mk_toggle_btn("إعادة التلقيم تلقائياً عند نفاد المخزن", GameState.auto_reload, func(on: bool): GameState.auto_reload = on))
	page.add_child(_mk_toggle_btn("إظهار عدّاد FPS داخل اللعب", GameState.show_fps, func(on: bool): GameState.show_fps = on))
	return page

func _build_settings_stats_page() -> Control:
	var page := _settings_page("الإحصائيات والبيانات", "إحصائياتك محفوظة محلياً على الجهاز. لا تحذفها إلا بعد التأكد.")
	_settings_stats_label = UITheme.make_label("", 16, UITheme.TEXT_MAIN)
	page.add_child(_settings_stats_label)
	var reset_stats := Button.new()
	reset_stats.text = "تصفير الإحصائيات المحفوظة"
	reset_stats.custom_minimum_size = Vector2(0, 60)
	UITheme.style_button(reset_stats, UITheme.CRIMSON)
	reset_stats.pressed.connect(func():
		var dialog := ConfirmationDialog.new()
		dialog.title = "تأكيد تصفير الإحصائيات"
		dialog.dialog_text = "سيتم حذف الإقصاءات والوفيات والانتصارات وإصابات الرأس المحفوظة. لا يمكن التراجع عن ذلك."
		add_child(dialog)
		dialog.confirmed.connect(func():
			GameState.reset_stats()
			_refresh_all()
			dialog.queue_free()
		)
		dialog.canceled.connect(dialog.queue_free)
		dialog.popup_centered(Vector2i(460, 190))
	)
	page.add_child(reset_stats)
	var defaults_btn := Button.new()
	defaults_btn.text = "استعادة الإعدادات الافتراضية"
	defaults_btn.custom_minimum_size = Vector2(0, 60)
	UITheme.style_button(defaults_btn, UITheme.SLATE)
	defaults_btn.pressed.connect(func():
		var dialog := ConfirmationDialog.new()
		dialog.title = "استعادة الإعدادات"
		dialog.dialog_text = "ستعود خيارات الرسومات والصوت والتحكم واللعب إلى القيم الافتراضية. ستبقى إحصائياتك محفوظة."
		add_child(dialog)
		dialog.confirmed.connect(func():
			_restore_default_settings()
			dialog.queue_free()
		)
		dialog.canceled.connect(dialog.queue_free)
		dialog.popup_centered(Vector2i(460, 190))
	)
	page.add_child(defaults_btn)
	return page

func _show_settings_page(index: int) -> void:
	_active_settings_page = clampi(index, 0, maxi(0, _settings_pages.size() - 1))
	for i in range(_settings_pages.size()):
		_settings_pages[i].visible = (i == _active_settings_page)
	for i in range(_settings_nav_buttons.size()):
		var active := i == _active_settings_page
		UITheme.style_button(_settings_nav_buttons[i], UITheme.GOLD_DARK if active else UITheme.SLATE, UITheme.GOLD if active else Color(1, 1, 1, 0.14), 10, 2 if active else 1)
	if _settings_scroll:
		_settings_scroll.scroll_vertical = 0

func _restore_default_settings() -> void:
	GameState.graphics_quality = 1
	GameState.look_sensitivity = 0.0045
	GameState.fov = 74.0
	GameState.master_volume_db = 0.0
	GameState.button_opacity = 0.88
	GameState.sfx_enabled = true
	GameState.vibration_enabled = true
	GameState.auto_reload = true
	GameState.auto_fire = true
	GameState.aim_assist = true
	GameState.show_fps = false
	GameState.save_settings()
	get_tree().reload_current_scene()

func _mk_cycle_row(lbl: Label, btn_txt: String, on_step: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := Button.new()
	b.text = btn_txt
	b.custom_minimum_size = Vector2(184, 58)
	b.add_theme_font_size_override("font_size", 18)
	UITheme.style_button(b, UITheme.SLATE)
	b.pressed.connect(func():
		AudioManager.play("ui_click")
		on_step.call()
		GameState.save_settings()
		_refresh_all()
	)
	h.add_child(lbl)
	h.add_child(b)
	return h

func _mk_slider_row(lbl: Label, mn: float, mx: float, st: float, val: float, on_change: Callable) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = mn; sl.max_value = mx; sl.step = st; sl.value = val
	sl.value_changed.connect(func(nv: float):
		on_change.call(nv)
		GameState.save_settings()
		_refresh_all()
	)
	v.add_child(sl)
	return v

func _mk_toggle_btn(title: String, initial: bool, on_toggle: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = title
	cb.button_pressed = initial
	cb.add_theme_font_size_override("font_size", 17)
	cb.toggled.connect(func(pressed: bool):
		AudioManager.play("ui_click")
		on_toggle.call(pressed)
		GameState.save_settings()
	)
	return cb

func _mk_stat_bar(label_txt: String, ratio: float, col: Color) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(UITheme.make_label(label_txt, 12, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	var pb := UITheme.make_bar(Color(0.05, 0.07, 0.10, 0.9), col, 8.0)
	pb.min_value = 0.0; pb.max_value = 100.0; pb.value = clampf(ratio * 100.0, 5.0, 100.0)
	v.add_child(pb)
	return v

func _select_tab(idx: int) -> void:
	if idx == 2 and not CharacterData.is_confirmed():
		if _title_screen != null:
			_title_screen.request_character_confirmation(Callable(self, "_select_tab").bind(idx))
		else:
			NetworkManager.report_status("اختر شخصيتك وأكدها أولاً من صفحة الشخصيات.", false)
		return
	_active_tab = idx
	for i in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == idx)
		var bg := UITheme.GOLD_DARK if i == idx else UITheme.SLATE
		var border := UITheme.GOLD if i == idx else Color(1, 1, 1, 0.15)
		UITheme.style_button(_tab_btns[i], bg, border, 12, 2 if i == idx else 1)

func _start_singleplayer() -> void:
	AudioManager.play("ui_click")
	if not CharacterData.is_confirmed():
		if _title_screen != null:
			_title_screen.request_character_confirmation(Callable(self, "_start_singleplayer"))
		else:
			NetworkManager.report_status("اختر شخصيتك وأكدها أولاً من صفحة الشخصيات.", false)
		return
	# لا تسمح لزر اللعب العام باستغلال فترة الاتصال وفتح مباراة منفصلة.
	if NetworkManager.is_connection_pending():
		NetworkManager.report_status("طلب الانضمام لم يكتمل بعد. انتظر نتيجة اتصال ENet والتحقق من إصدار اللعبة.", false)
		return
	if NetworkManager.is_match_session():
		NetworkManager.report_status("جلسة المباراة الجماعية بدأت بالفعل؛ انتظر اكتمال الانتقال إلى عالم المباراة.", false)
		return
	# إذا كان اللاعب داخل غرفة LAN، فزر البدء يخص المضيف فقط.
	if NetworkManager.in_lobby:
		if NetworkManager.is_hosting:
			GameState.save_settings()
			NetworkManager.start_host_match()
		else:
			NetworkManager.report_status("أنت داخل غرفة جماعية. انتظر المضيف ليبدأ المعركة للجميع.", false)
		return
	# بعد فشل اتصال سابق لا نبدأ مباراة فردية بصمت؛ يتطلب ذلك اختياراً صريحاً.
	if NetworkManager.offline_confirmation_required:
		var confirmation := ConfirmationDialog.new()
		confirmation.title = "انقطاع اتصال اللعب الجماعي"
		confirmation.dialog_text = "تعذر استمرار اتصال LAN. بدء المعركة الآن سيُنشئ مباراة فردية مستقلة ولن يكون صديقك داخلها. هل تريد المتابعة؟"
		confirmation.ok_button_text = "نعم، ابدأ فردياً"
		confirmation.cancel_button_text = "إلغاء والعودة للشبكة"
		confirmation.confirmed.connect(func():
			NetworkManager.clear_offline_confirmation()
			confirmation.queue_free()
			_launch_singleplayer()
		)
		confirmation.canceled.connect(confirmation.queue_free)
		add_child(confirmation)
		confirmation.popup_centered(Vector2i(560, 240))
		return
	_launch_singleplayer()

func _launch_singleplayer() -> void:
	NetworkManager.leave_room()
	GameState.is_multiplayer = false
	GameState.save_settings()
	Loader.go("res://scenes/game_world.tscn")

func _refresh_all() -> void:
	_rank_lbl.text = "الرتبة: %s" % GameState.get_rank_name()
	_stats_lbl.text = "اللاعب: %s  |  الإقصاءات: %d  |  إصابات الرأس: %d  |  الانتصارات: %d  |  K/D: %s" % [GameState.player_name, GameState.total_kills, GameState.total_headshots, GameState.total_wins, GameState.get_kd_ratio()]
	if _settings_stats_label:
		_settings_stats_label.text = "الإقصاءات: %d\nالوفيات: %d\nالانتصارات: %d\nإصابات الرأس: %d\nنسبة K/D: %s" % [GameState.total_kills, GameState.total_deaths, GameState.total_wins, GameState.total_headshots, GameState.get_kd_ratio()]
	_mode_lbl.text = "الطور: " + GameState.get_mode_name(GameState.game_mode)
	_map_lbl.text = "الخريطة: " + GameState.get_map_name(GameState.selected_map)
	_time_lbl.text = "الوقت: " + GameState.get_time_name(GameState.time_of_day)
	_weather_lbl.text = "الطقس: " + GameState.get_weather_name(GameState.weather)
	_team_count_lbl.text = "عدد الفرق النشطة: %d فرق" % GameState.team_count
	_team_lbl.text = "الفرقة: " + GameState.get_team_full_name(GameState.player_team)
	_diff_lbl.text = "صعوبة البوتات: " + GameState.get_difficulty_name(GameState.difficulty)
	_dur_lbl.text = "مدة الجولة: %d دقائق" % (GameState.match_duration / 60)
	_target_lbl.text = "هدف النقاط (TDM): %d قتلة" % GameState.target_score
	_quality_lbl.text = "جودة الرسوم: " + GameState.get_quality_name(GameState.graphics_quality)
	_sens_lbl.text = "حساسية التصويب: %d%%" % int(roundf((GameState.look_sensitivity / 0.010) * 100.0))
	_fov_lbl.text = "مجال الرؤية (FOV): %.0f°" % GameState.fov
	_vol_lbl.text = "مستوى الصوت: %.0f dB" % GameState.master_volume_db
	_opac_lbl.text = "شفافية أزرار اللمس: %d%%" % int(roundf(GameState.button_opacity * 100.0))
	_refresh_loadout()

func _refresh_loadout() -> void:
	for i in range(_weapon_cards.size()):
		var active := (i == GameState.selected_weapon_idx)
		_weapon_cards[i].add_theme_stylebox_override("panel", UITheme.make_panel_style(
			Color(0.16, 0.14, 0.08, 0.96) if active else UITheme.SURFACE_ALT,
			UITheme.GOLD if active else Color(1, 1, 1, 0.14), 14, 2 if active else 1, 10, 10
		))
	_skin_lbl.text = "شخصية المقاتل: " + CharacterData.current_name()

func _on_lan_mode_selected(mode_id: int) -> void:
	if NetworkManager.in_lobby:
		return
	GameState.game_mode = clampi(mode_id, 0, 4)
	GameState.save_settings()
	_refresh_all()

func _refresh_lan_mode_controls() -> void:
	var session_locked := NetworkManager.in_lobby or NetworkManager.is_connection_pending() or NetworkManager.is_hosting or NetworkManager.is_match_session()
	if _lan_mode_select != null:
		_lan_mode_select.disabled = session_locked
	if _btn_host_start != null:
		_btn_host_start.disabled = not NetworkManager.is_hosting or not NetworkManager.in_lobby or NetworkManager.has_pending_connections()

func _on_net_status(msg: String, ok: bool) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", Color(0.48, 0.92, 0.62) if ok else Color(1.0, 0.48, 0.42))
	_refresh_lan_mode_controls()

func _on_rooms_updated(rooms: Array) -> void:
	for ch in _rooms_box.get_children():
		ch.queue_free()
	for room_value in rooms:
		var room: Dictionary = room_value
		var ip := str(room.get("ip", ""))
		var compatible := bool(room.get("compatible", false))
		var version_label := str(room.get("version", "غير معروف"))
		var suffix := "متوافقة" if compatible else "نسخة غير متوافقة: %s" % version_label
		var room_state := str(room.get("state", "LOBBY"))
		var state_label := "مباراة جارية — انضمام متأخر" if room_state == "MATCH" else "غرفة انتظار"
		var label := "%s: %s (%s • %d فرق) — %s — %s" % [state_label, str(room.get("name", "مضيف")), GameState.get_mode_name(int(room.get("mode", 0))), int(room.get("team_count", 2)), ip, suffix]
		var btn := Button.new()
		btn.text = label
		btn.custom_minimum_size = Vector2(0, 60)
		btn.disabled = not compatible or NetworkManager.is_connection_pending() or NetworkManager.in_lobby or NetworkManager.is_hosting
		UITheme.style_button(btn, UITheme.EMERALD if compatible else UITheme.SLATE)
		btn.pressed.connect(func(): NetworkManager.join_room(ip))
		_rooms_box.add_child(btn)

func _show_network_diagnostics() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "سجل تشخيص شبكة LAN"
	dialog.ok_button_text = "إغلاق"
	dialog.size = Vector2i(760, 520)
	var log_view := TextEdit.new()
	log_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	log_view.offset_left = 14
	log_view.offset_top = 14
	log_view.offset_right = -14
	log_view.offset_bottom = -54
	log_view.editable = false
	log_view.selecting_enabled = true
	log_view.text = NetworkManager.get_diagnostics_text()
	if log_view.text.is_empty():
		log_view.text = "لا توجد أحداث شبكة مسجلة بعد."
	dialog.add_child(log_view)
	add_child(dialog)
	dialog.popup_centered(Vector2i(760, 520))

func _on_lobby_updated(players: Array) -> void:
	if _lobby_box == null:
		return
	for ch in _lobby_box.get_children():
		ch.queue_free()
	if players.size() == 0:
		return
	_lobby_box.add_child(UITheme.make_label("اللاعبون في غرفة الانتظار (%d):" % players.size(), 14, UITheme.GOLD))
	for p in players:
		var t := str(p.get("team", "blue"))
		_lobby_box.add_child(UITheme.make_label("• %s — %s" % [str(p.get("name", "لاعب")), GameState.get_team_name(t)], 13, GameState.get_team_color(t)))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _active_tab != 0:
			_select_tab(0)
