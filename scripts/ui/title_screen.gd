class_name TitleScreen
extends Control
## واجهة رئيسية جديدة: بطاقات واضحة، خيارات قابلة للتمرير، وأزرار متوسطة مناسبة للمس.

var MODES: Array = [
	[GameState.GameMode.TDM, "فرقتك ضد الفرق الأخرى حتى الوصول إلى هدف القتل."],
	[GameState.GameMode.DOMINATION, "سيطر على المناطق واجمع نقاط السيطرة."],
	[GameState.GameMode.BOMB, "ازرع القنبلة أو اعثر عليها وأبطلها."],
	[GameState.GameMode.ZOMBIE, "اصمد أمام موجات الزومبي المتصاعدة."],
	[GameState.GameMode.FREE_ROAM, "تجوّل بحرية واستكشف المدن والمنازل والمركبات."],
]

var menu: Control
var _page: VBoxContainer
var _model: Node3D
var _current: Callable
var _nav: Dictionary = {}
var _chips: HFlowContainer
var _summary: Label
var _outer_scroll: ScrollContainer
var _pending_entry_action: Callable = Callable()
var _preview_instance: Node3D = null
var _preview_box: SubViewportContainer = null
var _preview_viewport: SubViewport = null
var _preview_anim_player: AnimationPlayer = null
var _preview_anim_action: String = "idle"
var _preview_yaw: float = 0.35
var _preview_dragging: bool = false
var _preview_drag_finger: int = -1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.build_theme()
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	_build_background()

	_outer_scroll = ScrollContainer.new()
	_outer_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_outer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_outer_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_outer_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_outer_scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 18)
	_outer_scroll.add_child(margin)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)

	content.add_child(_build_header())
	content.add_child(_build_hero())
	content.add_child(_build_navigation())

	var page_panel := PanelContainer.new()
	page_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.GLASS, Color(0.96, 0.75, 0.22, 0.25), 18, 1, 16, 14))
	content.add_child(page_panel)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 12)
	page_panel.add_child(_page)

	var footer := UITheme.make_label("لعبة الراشدي  •  اختر طورك وجهّز عتادك ثم انطلق", 12, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(footer)

	visibility_changed.connect(func():
		if visible and _current.is_valid():
			_show(_current)
	)
	_show(_page_play)
	_prepare_touch_scroll(self)
	if CrashTrace.last_crash != "":
		var warning := AcceptDialog.new()
		warning.dialog_text = "توقفت اللعبة فجأة في المرة السابقة.\nآخر حدث: %s\nأرسل هذه الرسالة للمطوّر." % CrashTrace.last_crash
		add_child(warning)
		warning.popup_centered.call_deferred()
		CrashTrace.last_crash = ""
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.35)

func _build_background() -> void:
	var bg := Control.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_script(load("res://scripts/ui/menu_backdrop.gd"))
	add_child(bg)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.045, 0.76)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var top_line := ColorRect.new()
	top_line.anchor_right = 1.0
	top_line.offset_bottom = 4.0
	top_line.color = UITheme.GOLD
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_line)

func _build_header() -> Control:
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.42), 18, 1, 18, 12))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	header.add_child(body)
	var heading := HFlowContainer.new()
	heading.add_theme_constant_override("h_separation", 12)
	heading.add_theme_constant_override("v_separation", 8)
	body.add_child(heading)
	var title_box := VBoxContainer.new()
	title_box.custom_minimum_size.x = 220
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_child(UITheme.make_label("لعبة الراشدي", 30, UITheme.GOLD))
	title_box.add_child(UITheme.make_label("الفرقة الحديدية  •  ساحة قتال وعالم مفتوح", 14, UITheme.TEXT_MUTED))
	heading.add_child(title_box)
	var rank := UITheme.make_label(GameState.get_rank_name(), 16, Color(0.48, 0.94, 0.64), HORIZONTAL_ALIGNMENT_CENTER)
	var rank_box := PanelContainer.new()
	rank_box.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.10, 0.22, 0.16, 0.94), Color(0.35, 0.85, 0.48, 0.55), 12, 1, 12, 7))
	rank_box.add_child(rank)
	heading.add_child(rank_box)

	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 8)
	_chips.add_theme_constant_override("v_separation", 6)
	body.add_child(_chips)
	return header

func _build_hero() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(0.96, 0.75, 0.22, 0.55), 18, 2, 18, 14))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 14)
	row.add_theme_constant_override("v_separation", 12)
	card.add_child(row)

	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 245
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 8)
	row.add_child(info)
	info.add_child(UITheme.make_label("استعد للمعركة", 25, UITheme.GOLD))
	_summary = UITheme.make_label("", 15, UITheme.TEXT_MUTED)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_summary)
	var description := UITheme.make_label("اختر نمط اللعب من الأسفل، واضبط الخريطة والوقت والطقس قبل الانطلاق.", 14, UITheme.TEXT_MAIN)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(description)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	info.add_child(actions)
	var start := _button(actions, "ابدأ المعركة", UITheme.EMERALD, func():
		_request_entry_action(func():
			if menu != null:
				menu.call("_start_singleplayer")
		)
	)
	start.custom_minimum_size = Vector2(200, 74)
	start.add_theme_font_size_override("font_size", 21)
	var online := _button(actions, "العب مع صديق", UITheme.BLUE, func():
		_request_entry_action(_open_tab.bind(2))
	)
	online.custom_minimum_size = Vector2(200, 74)
	online.add_theme_font_size_override("font_size", 19)

	var preview := _build_preview()
	preview.custom_minimum_size = Vector2(128, 124)
	row.add_child(preview)
	return card

func _build_navigation() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(1, 1, 1, 0.12), 16, 1, 10, 9))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	panel.add_child(flow)
	_nav_button(flow, "العب", _page_play)
	_nav_button(flow, "المهام", _page_missions)
	_nav_button(flow, "الشخصيات", _page_characters)
	_nav_button(flow, "التقدّم", _page_stats)
	_nav_button(flow, "المزيد والخيارات", _page_more)
	return panel

func _refresh_info() -> void:
	if _chips == null:
		return
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	for info in [["اللاعب: " + GameState.player_name, UITheme.TEXT_MAIN], ["الرتبة: " + GameState.get_rank_name(), Color(0.48, 0.94, 0.64)], ["الرصيد: $%d" % GameState.money, UITheme.GOLD]]:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(1, 1, 1, 0.12), 10, 1, 12, 6))
		chip.add_child(UITheme.make_label(str(info[0]), 14, info[1], HORIZONTAL_ALIGNMENT_CENTER))
		_chips.add_child(chip)
	_summary.text = "الشخصية: %s   •   الطور: %s   •   الخريطة: %s   •   الوقت: %s" % [CharacterData.current_name(), GameState.get_mode_name(GameState.game_mode), GameState.get_map_name(GameState.selected_map), GameState.get_time_name(GameState.time_of_day)]
	for builder in _nav:
		var active: bool = builder == _current
		UITheme.style_button(_nav[builder], UITheme.GOLD_DARK if active else UITheme.SLATE, UITheme.GOLD if active else Color(1, 1, 1, 0.16), 12, 2 if active else 1)
	_update_preview_rendering()

func _nav_button(parent: Node, text: String, builder: Callable) -> void:
	var button := _button(parent, text, UITheme.SLATE, _show.bind(builder))
	button.custom_minimum_size = Vector2(174, 74)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 19)
	_nav[builder] = button

func _grid(columns: int = 2) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	_page.add_child(grid)
	return grid

func _show(builder: Callable) -> void:
	_current = builder
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	builder.call()
	# الصفحات تُنشأ ديناميكياً بعد _ready؛ أعد تطبيق إعدادات تمرير اللمس
	# حتى لا تحجب الحاويات الداخلية سحب ScrollContainer.
	_prepare_touch_scroll(_page)
	_refresh_info()
	if _outer_scroll != null:
		_outer_scroll.scroll_vertical = 0

func _title(text: String) -> void:
	_page.add_child(UITheme.make_label(text, 22, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))

func _note(text: String) -> void:
	var label := UITheme.make_label(text, 14, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(label)

func _option(parent: Node, text: String, key: String, count: int) -> void:
	var button := _button(parent, text, UITheme.SLATE, func():
		GameState.set(key, (int(GameState.get(key)) + 1) % count)
		GameState.save_settings()
		_show(_current)
	)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 72

func _page_play() -> void:
	_title("اختر طور اللعب")
	var quality_names: Array[String] = ["منخفضة للأجهزة القديمة", "متوسطة", "عالية"]
	var quality_button := _button(_page, "جودة الرسوم: " + quality_names[clampi(GameState.graphics_quality, 0, 2)], UITheme.SLATE, func():
		GameState.graphics_quality = (GameState.graphics_quality + 1) % 3
		GameState.save_settings()
		_show(_current)
	)
	quality_button.custom_minimum_size.y = 72
	if Loader.last_load_ms > 0:
		_note("زمن آخر تحميل للخريطة: %.1f ثانية" % (Loader.last_load_ms / 1000.0))

	var modes := _grid(2)
	var about := ""
	for mode in MODES:
		var mode_id: int = int(mode[0])
		var selected: bool = GameState.game_mode == mode_id
		if selected:
			about = str(mode[1])
		var button := _button(modes, GameState.get_mode_name(mode_id) + ("  ✓" if selected else ""), UITheme.EMERALD if selected else UITheme.SLATE, func():
			GameState.game_mode = mode_id
			_show(_current)
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 74
	_note(about)

	_title("إعدادات الجولة")
	var options := _grid(2)
	_option(options, "الصعوبة: " + ["سهل", "متوسط", "صعب"][clampi(GameState.difficulty, 0, 2)], "difficulty", 3)
	_option(options, "الوقت: " + GameState.get_time_name(GameState.time_of_day), "time_of_day", 3)
	_option(options, "الطقس: " + GameState.get_weather_name(GameState.weather), "weather", 4)
	_option(options, "الخريطة: " + GameState.get_map_name(GameState.selected_map), "selected_map", 2)
	var streets := "حركة المدنيين: مفعّلة" if GameState.civilians_enabled else "حركة المدنيين: متوقفة"
	_button(_page, streets, UITheme.SLATE if GameState.civilians_enabled else UITheme.ORANGE, func():
		GameState.civilians_enabled = not GameState.civilians_enabled
		GameState.save_settings()
		_show(_current)
	)

func _page_more() -> void:
	_title("القائمة والخيارات")
	_note("إعدادات اللعبة والاتصال والأدوات الإضافية.")
	var grid := _grid(2)
	for item in [
		["اللعب الجماعي مع صديق", UITheme.BLUE, _open_tab.bind(2)],
		["الأسلحة والعتاد", UITheme.SLATE, _open_tab.bind(1)],
		["إعدادات التحكم والصوت", UITheme.SLATE, _open_tab.bind(3)],
		["ساحة الاختبار", UITheme.SLATE, func(): Loader.go("res://scenes/test_lab.tscn")],
		["خروج من اللعبة", UITheme.CRIMSON, func(): get_tree().quit()],
	]:
		var button := _button(grid, str(item[0]), item[1], item[2])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 72

func _page_missions() -> void:
	_title("المهام")
	var index: int = Progress.mission_index()
	for i in range(Missions.LIST.size()):
		var mission: Dictionary = Missions.LIST[i]
		var state := "✓ مكتملة" if i < index else ("%d / %d" % [Progress.mission_count(), mission["goal"]] if i == index else "مقفلة")
		_note("%d. %s — $%d  [%s]" % [i + 1, mission["text"], mission["reward"], state])
	if index >= Missions.LIST.size():
		_note(str(Missions.current()["text"]))
	_note("كل مهمة منجزة تمنحك مكافأة مالية عند بداية الجولة.")

func _page_characters() -> void:
	_title("اختر مقاتلك (عرض 3D)")
	_note("اسحب يميناً أو يساراً لتدوير الشخصية، وجرّب الحركات، ثم اضغط تأكيد للمتابعة.")
	var current_idx := CharacterData.selected()
	var current_char: Dictionary = CharacterData.info(current_idx)

	# منصة العرض 3D الكبيرة (تعيد استخدام SubViewport الواحد لتخفيف الذاكرة على الأجهزة الضعيفة)
	var stage_panel := PanelContainer.new()
	stage_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.06, 0.08, 0.12, 0.92), UITheme.GOLD, 16, 2, 10, 10))
	_page.add_child(stage_panel)
	var stage_v := VBoxContainer.new()
	stage_v.add_theme_constant_override("separation", 8)
	stage_panel.add_child(stage_v)

	var stage_holder := Control.new()
	stage_holder.custom_minimum_size = Vector2(0, 260)
	stage_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	stage_holder.gui_input.connect(_on_preview_drag_input)
	stage_v.add_child(stage_holder)
	_ensure_preview_viewport()
	if _preview_box.get_parent() != null:
		_preview_box.get_parent().remove_child(_preview_box)
	_preview_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_box.custom_minimum_size = Vector2(0, 260)
	_preview_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_holder.add_child(_preview_box)
	_refresh_preview_character()
	_update_preview_rendering()

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 12)
	stage_v.add_child(name_row)
	name_row.add_child(UITheme.make_label("%s  —  %s" % [str(current_char["name"]), str(current_char.get("role", ""))], 22, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))

	# أزرار معاينة الحركات
	var anim_row := HBoxContainer.new()
	anim_row.alignment = BoxContainer.ALIGNMENT_CENTER
	anim_row.add_theme_constant_override("separation", 8)
	stage_v.add_child(anim_row)
	for anim_item in [["وقوف", "idle"], ["مشي", "walk"], ["جري", "run"], ["إطلاق", "shoot"]]:
		var action_key := str(anim_item[1])
		var ab := TapButton.new()
		ab.text = str(anim_item[0])
		ab.custom_minimum_size = Vector2(96, 52)
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.add_theme_font_size_override("font_size", 16)
		var is_active := (_preview_anim_action == action_key)
		UITheme.style_button(ab, UITheme.GOLD_DARK if is_active else UITheme.SLATE, UITheme.GOLD if is_active else Color(1, 1, 1, 0.2), 10, 2 if is_active else 1)
		ab.pressed.connect(func():
			_preview_anim_action = action_key
			_play_preview_animation(action_key)
			_show(_page_characters)
		)
		anim_row.add_child(ab)

	# أشرطة الخصائص للشخصية المختارة
	_bar("الصحة", float(current_char["hp"]) / 135.0)
	_bar("الدرع", float(current_char["armor"]) / 95.0)
	_bar("السرعة", float(current_char["speed"]) / 7.0)

	var confirmation_text := "تأكيد %s والمتابعة" % CharacterData.current_name()
	var confirm_button := _button(_page, confirmation_text, UITheme.EMERALD, _confirm_character_and_continue)
	confirm_button.custom_minimum_size.y = 70
	confirm_button.add_theme_font_size_override("font_size", 20)

	# بطاقات مصوّرة بالألوان للتنقل بين كل الشخصيات
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_page.add_child(grid)
	for i in range(CharacterData.CHARACTERS.size()):
		var ch: Dictionary = CharacterData.CHARACTERS[i]
		var selected: bool = (i == current_idx)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UITheme.make_panel_style(
			Color(0.10, 0.22, 0.16, 0.96) if selected else UITheme.SURFACE_ALT,
			UITheme.EMERALD if selected else Color(1, 1, 1, 0.16), 12, 2 if selected else 1, 8, 8
		))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 8)
		cv.add_child(header)
		var swatch := ColorRect.new()
		swatch.color = ch.get("uniform", Color.GRAY)
		swatch.custom_minimum_size = Vector2(22, 22)
		header.add_child(swatch)
		var title_lbl := UITheme.make_label(str(ch["name"]) + (" ✓" if selected else ""), 17, UITheme.GOLD if selected else UITheme.TEXT_MAIN)
		header.add_child(title_lbl)
		cv.add_child(UITheme.make_label(str(ch.get("role", "")), 13, UITheme.TEXT_MUTED))
		var choose_btn := TapButton.new()
		choose_btn.text = "مختارة" if selected else "اختر"
		choose_btn.custom_minimum_size.y = 48
		UITheme.style_button(choose_btn, UITheme.EMERALD if selected else UITheme.SLATE, UITheme.GOLD if selected else Color(1, 1, 1, 0.18), 10, 1)
		var pick_idx := i
		choose_btn.pressed.connect(func():
			CharacterData.select(pick_idx)
			_refresh_preview_character()
			_show(_page_characters)
		)
		cv.add_child(choose_btn)
		grid.add_child(card)

func _bar(text: String, ratio: float) -> void:
	var row := HBoxContainer.new()
	var label := UITheme.make_label(text, 14, UITheme.TEXT_MUTED)
	label.custom_minimum_size.x = 72
	row.add_child(label)
	var progress := ProgressBar.new()
	progress.max_value = 1.0
	progress.step = 0.01
	progress.value = clampf(ratio, 0.0, 1.0)
	progress.show_percentage = false
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.custom_minimum_size.y = 12
	row.add_child(progress)
	_page.add_child(row)

func _page_stats() -> void:
	_title("التقدّم والإحصائيات")
	_note("الإقصاءات: %d   •   الوفيات: %d   •   K/D: %s" % [GameState.total_kills, GameState.total_deaths, GameState.get_kd_ratio()])
	_note("الانتصارات: %d   •   إصابات الرأس: %d" % [GameState.total_wins, GameState.total_headshots])
	for city in [["north", "مدينة الشمال"], ["east", "المدينة الصناعية"], ["west", "مدينة الواحة"]]:
		_bar(str(city[1]), Progress.city_level(str(city[0])) / 3.0)
	for key in Progress.UPGRADES:
		_bar(str(Progress.UPGRADES[key]["name"]), float(Progress.level(str(key))) / Progress.UPGRADE_MAX)
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "مسح تطوير المدن واللاعب والمهام؟"
	confirm.ok_button_text = "امسح"
	confirm.cancel_button_text = "إلغاء"
	confirm.confirmed.connect(func():
		Progress.reset()
		_show(_current)
	)
	_page.add_child(confirm)
	_button(_page, "تصفير التطوير", UITheme.CRIMSON, func(): confirm.popup_centered())

func _ensure_preview_viewport() -> void:
	if _preview_box != null and is_instance_valid(_preview_box):
		return
	_preview_box = SubViewportContainer.new()
	_preview_box.custom_minimum_size = Vector2(150, 138)
	_preview_box.stretch = true
	_preview_viewport = SubViewport.new()
	_preview_viewport.size = Vector2i(360, 300)
	_preview_viewport.own_world_3d = true
	_preview_viewport.transparent_bg = true
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_box.add_child(_preview_viewport)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.05, 3.1)
	camera.fov = 38.0
	_preview_viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 35, 0)
	sun.light_energy = 1.7
	_preview_viewport.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.65
	_preview_viewport.add_child(fill)
	# قاعدة العرض الدائرية
	var base_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 0.96
	cyl.height = 0.14
	cyl.radial_segments = 20
	base_mesh.mesh = cyl
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.14, 0.17, 0.22)
	base_mat.metallic = 0.55
	base_mat.roughness = 0.45
	base_mesh.material_override = base_mat
	base_mesh.position = Vector3(0, -0.07, 0)
	_preview_viewport.add_child(base_mesh)
	_model = Node3D.new()
	_model.rotation.y = _preview_yaw
	_preview_viewport.add_child(_model)

func _build_preview() -> Control:
	_ensure_preview_viewport()
	if _preview_box.get_parent() != null:
		_preview_box.get_parent().remove_child(_preview_box)
	_preview_box.custom_minimum_size = Vector2(128, 124)
	_refresh_preview_character()
	_update_preview_rendering()
	return _preview_box

func _update_preview_rendering() -> void:
	if _preview_viewport == null or not is_instance_valid(_preview_viewport):
		return
	var should_render := visible and (_current == _page_characters or _current == _page_play)
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if should_render else SubViewport.UPDATE_DISABLED

func _on_preview_drag_input(event: InputEvent) -> void:
	if _model == null or not is_instance_valid(_model):
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_preview_drag_finger = touch.index
		elif touch.index == _preview_drag_finger:
			_preview_drag_finger = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _preview_drag_finger:
			_preview_yaw += drag.relative.x * 0.014
			_model.rotation.y = _preview_yaw
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_preview_dragging = mb.pressed
	elif event is InputEventMouseMotion and _preview_dragging:
		var mm := event as InputEventMouseMotion
		_preview_yaw += mm.relative.x * 0.012
		_model.rotation.y = _preview_yaw

func _play_preview_animation(action: String) -> void:
	if _preview_anim_player == null or not is_instance_valid(_preview_anim_player):
		return
	var clip := CharacterData.find_clip(_preview_anim_player, action)
	if clip.is_empty():
		clip = CharacterData.find_clip(_preview_anim_player, "idle")
	if not clip.is_empty():
		_preview_anim_player.play(clip)

func _refresh_preview_character() -> void:
	_ensure_preview_viewport()
	if _model == null or not is_instance_valid(_model):
		return
	for child in _model.get_children():
		_model.remove_child(child)
		child.queue_free()
	_preview_instance = null
	_preview_anim_player = null
	var char_idx := CharacterData.selected()
	var path := CharacterData.model_path(char_idx)
	if not ResourceLoader.exists(path):
		return
	var packed := ModelUtils.load_scene(path)
	if packed == null:
		return
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return
	ModelUtils.fit_to_height(instance, 1.8, true)
	_model.add_child(instance)
	_model.rotation.y = _preview_yaw
	_preview_instance = instance
	CharacterData.apply_appearance(instance, char_idx)
	CharacterData.attach_weapon_to_model(instance, char_idx, GameState.selected_weapon_idx)
	for node in instance.find_children("*", "AnimationPlayer", true, false):
		_preview_anim_player = node as AnimationPlayer
		CharacterData.configure_animations(_preview_anim_player)
		_play_preview_animation(_preview_anim_action)
		break

func _request_entry_action(action: Callable) -> void:
	if CharacterData.is_confirmed():
		action.call()
		return
	request_character_confirmation(action)

func request_character_confirmation(action: Callable = Callable()) -> void:
	_pending_entry_action = action
	visible = true
	_show(_page_characters)

func _confirm_character_and_continue() -> void:
	CharacterData.confirm_selection()
	var next_action := _pending_entry_action
	_pending_entry_action = Callable()
	if next_action.is_valid():
		next_action.call()
	else:
		_show(_page_play)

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

func _process(delta: float) -> void:
	if visible and _model != null:
		_model.rotate_y(delta * 0.5)

func _open_tab(index: int) -> void:
	if menu == null:
		return
	menu.call("_select_tab", index)
	# قد يوقف _select_tab فتح صفحة الشبكة لحين تأكيد الشخصية؛ لا تخفِ
	# شاشة الاختيار في هذه الحالة حتى يستطيع اللاعب إكمال التأكيد.
	if int(menu.get("_active_tab")) == index:
		visible = false

func _button(parent: Node, text: String, color: Color, action: Callable) -> Button:
	var button := TapButton.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 74)
	button.add_theme_font_size_override("font_size", 19)
	UITheme.style_button(button, color, Color(1, 1, 1, 0.22), 12, 1)
	button.pressed.connect(func(): AudioManager.play("ui_click"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_update_preview_rendering()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		visible = true
		if _page != null:
			_show(_page_play)
