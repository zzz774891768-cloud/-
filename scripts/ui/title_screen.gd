class_name TitleScreen
extends Control
## القائمة الرئيسية: شريط معلومات، تنقّل جانبي، صفحة محتوى، والشخصية مع زر البدء.

var MODES: Array = [
	[GameState.GameMode.TDM, "فرقتك ضد الفرق الأخرى حتى هدف القتل."],
	[GameState.GameMode.DOMINATION, "سيطر على المناطق واجمع 100 نقطة."],
	[GameState.GameMode.BOMB, "ازرع القنبلة أو أبطلها."],
	[GameState.GameMode.ZOMBIE, "اصمد أمام موجات الزومبي."],
	[GameState.GameMode.FREE_ROAM, "استكشف وطوّر المدن وشاهد معارك الحراس."],
]

var menu: Control
var _page: VBoxContainer
var _model: Node3D
var _current: Callable
var _nav: Dictionary = {}
var _chips: HBoxContainer
var _summary: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.build_theme()
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	var bg := Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.set_script(load("res://scripts/ui/menu_backdrop.gd"))
	add_child(bg)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.06, 0.6)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(_build_header())

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)

	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 210
	nav.add_theme_constant_override("separation", 10)
	row.add_child(nav)
	_nav_button(nav, "العب", _page_play)
	_nav_button(nav, "المهام", _page_missions)
	_nav_button(nav, "الشخصيات", _page_characters)
	_nav_button(nav, "التقدّم", _page_stats)
	_nav_button(nav, "المزيد", _page_more)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.GLASS, Color(1, 1, 1, 0.12), 18, 1, 20, 16))
	row.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 12)
	scroll.add_child(_page)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300
	side.add_theme_constant_override("separation", 8)
	row.add_child(side)
	var preview := _build_preview()
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(preview)
	_summary = UITheme.make_label("", 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	side.add_child(_summary)
	var start := _button(side, "ابدأ المعركة", UITheme.EMERALD, func(): menu.call("_start_singleplayer"))
	start.custom_minimum_size.y = 76
	start.add_theme_font_size_override("font_size", 28)

	visibility_changed.connect(func():
		if visible:
			_show(_current))
	_show(_page_play)
	if CrashTrace.last_crash != "":
		var warning := AcceptDialog.new()
		warning.dialog_text = "توقفت اللعبة فجأة في المرة السابقة.\nآخر حدث: %s\nأرسل هذه الرسالة للمطوّر." % CrashTrace.last_crash
		add_child(warning)
		warning.popup_centered.call_deferred()
		CrashTrace.last_crash = ""
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.4)

func _build_header() -> Control:
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.35), 16, 1, 20, 8))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	header.add_child(h)
	var title := UITheme.make_label("الفرقة الحديدية", 32, UITheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 10)
	h.add_child(_chips)
	return header

# يحدّث الشريط العلوي وملخص الجولة وتمييز الصفحة الحالية
func _refresh_info() -> void:
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	for info in [[GameState.player_name, UITheme.TEXT_MAIN], [GameState.get_rank_name(), Color(0.45, 0.92, 0.58)], ["$%d" % GameState.money, UITheme.GOLD]]:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE_ALT, Color(1, 1, 1, 0.12), 10, 1, 14, 6))
		chip.add_child(UITheme.make_label(str(info[0]), 16, info[1], HORIZONTAL_ALIGNMENT_CENTER))
		_chips.add_child(chip)
	_summary.text = "%s • %s" % [GameState.get_mode_name(GameState.game_mode), GameState.get_time_name(GameState.time_of_day)]
	for builder in _nav:
		var on: bool = builder == _current
		UITheme.style_button(_nav[builder], UITheme.GOLD_DARK if on else UITheme.SLATE, UITheme.GOLD if on else Color(1, 1, 1, 0.14), 14, 2 if on else 1)

func _nav_button(parent: Node, text: String, builder: Callable) -> void:
	var b := _button(parent, text, UITheme.SLATE, _show.bind(builder))
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 22)
	_nav[builder] = b

func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	_page.add_child(g)
	return g

func _show(builder: Callable) -> void:
	_current = builder
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	builder.call()
	_refresh_info()

func _title(text: String) -> void:
	_page.add_child(UITheme.make_label(text, 24, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))

func _note(text: String) -> void:
	var l := UITheme.make_label(text, 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(l)

# زر يدوّر قيمة إعداد ويعيد رسم الصفحة
func _option(parent: Node, text: String, key: String, count: int) -> void:
	var b := _button(parent, text, UITheme.SLATE, func():
		GameState.set(key, (int(GameState.get(key)) + 1) % count)
		GameState.save_settings()
		_show(_current))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _page_play() -> void:
	_title("اختر الطور")
	var quality_names: Array = ["منخفضة (للأجهزة القديمة)", "متوسطة", "عالية"]
	_button(_page, "الرسوميات: " + str(quality_names[clampi(GameState.graphics_quality, 0, 2)]), UITheme.SLATE, func():
		GameState.graphics_quality = (GameState.graphics_quality + 1) % 3
		GameState.save_settings()
		_show(_current))
	if Loader.last_load_ms > 0:
		_note("زمن آخر تحميل للخريطة: %.1f ثانية" % (Loader.last_load_ms / 1000.0))
	var modes := _grid()
	var about := ""
	for m in MODES:
		var chosen: bool = GameState.game_mode == m[0]
		if chosen:
			about = m[1]
		var b := _button(modes, GameState.get_mode_name(m[0]), UITheme.ORANGE if chosen else UITheme.SLATE, func():
			GameState.game_mode = m[0]
			_show(_current))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 58
	_note(about)
	_title("إعدادات الجولة")
	var options := _grid()
	_option(options, "الصعوبة: " + ["سهل", "متوسط", "صعب"][clampi(GameState.difficulty, 0, 2)], "difficulty", 3)
	_option(options, "الوقت: " + GameState.get_time_name(GameState.time_of_day), "time_of_day", 3)
	_option(options, "الطقس: " + GameState.get_weather_name(GameState.weather), "weather", 4)
	_option(options, "الخريطة: " + GameState.get_map_name(GameState.selected_map), "selected_map", 2)
	var streets := "الشوارع: فيها ناس" if GameState.civilians_enabled else "الشوارع: فاضية (أنت والأعداء فقط)"
	_button(_page, streets, UITheme.SLATE if GameState.civilians_enabled else UITheme.ORANGE, func():
		GameState.civilians_enabled = not GameState.civilians_enabled
		GameState.save_settings()
		_show(_current))
	_button(_page, "إعدادات متقدمة", UITheme.SLATE, _open_tab.bind(0))

func _page_more() -> void:
	_title("المزيد")
	var g := _grid()
	for item in [["الأسلحة", UITheme.SLATE, _open_tab.bind(1)], ["اللعب الجماعي", UITheme.BLUE, _open_tab.bind(2)],
			["الإعدادات", UITheme.SLATE, _open_tab.bind(3)], ["ساحة الاختبار", UITheme.SLATE, func(): Loader.go("res://scenes/test_lab.tscn")],
			["خروج", UITheme.CRIMSON, func(): get_tree().quit()]]:
		var b := _button(g, item[0], item[1], item[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 72

func _page_missions() -> void:
	_title("المهام")
	var index := Progress.mission_index()
	for i in range(Missions.LIST.size()):
		var m: Dictionary = Missions.LIST[i]
		var state := "✓" if i < index else ("%d / %d" % [Progress.mission_count(), m["goal"]] if i == index else "مقفلة")
		_note("%d. %s — $%d  [%s]" % [i + 1, m["text"], m["reward"], state])
	if index >= Missions.LIST.size():
		_note(str(Missions.current()["text"]))
	_note("كل مهمة منجزة تمنحك +50$ في بداية كل جولة.")

func _page_characters() -> void:
	_title("الشخصيات")
	for i in range(CharacterData.CHARACTERS.size()):
		var c: Dictionary = CharacterData.CHARACTERS[i]
		var chosen: bool = i == CharacterData.selected()
		_button(_page, str(c["name"]) + ("  ✓" if chosen else ""), UITheme.ORANGE if chosen else UITheme.SLATE, func():
			CharacterData.select(i)
			_show(_current))
		_bar("الصحة", float(c["hp"]) / 140.0)
		_bar("الدرع", float(c["armor"]) / 100.0)
		_bar("السرعة", float(c["speed"]) / 7.0)

func _bar(text: String, ratio: float) -> void:
	var h := HBoxContainer.new()
	var l := UITheme.make_label(text, 14, UITheme.TEXT_MUTED)
	l.custom_minimum_size.x = 70
	h.add_child(l)
	var p := ProgressBar.new()
	p.max_value = 1.0
	p.step = 0.01
	p.value = ratio
	p.show_percentage = false
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.y = 12
	h.add_child(p)
	_page.add_child(h)

func _page_stats() -> void:
	_title("التقدّم")
	_note("الإقصاءات: %d   الوفيات: %d   K/D: %s" % [GameState.total_kills, GameState.total_deaths, GameState.get_kd_ratio()])
	_note("الانتصارات: %d   إصابات الرأس: %d" % [GameState.total_wins, GameState.total_headshots])
	for city in [["north", "مدينة الشمال"], ["east", "المدينة الصناعية"], ["west", "مدينة الواحة"]]:
		_bar(city[1], Progress.city_level(city[0]) / 3.0)
	for key in Progress.UPGRADES:
		_bar(str(Progress.UPGRADES[key]["name"]), float(Progress.level(key)) / Progress.UPGRADE_MAX)
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "مسح تطوير المدن واللاعب والمهام؟"
	confirm.ok_button_text = "امسح"
	confirm.cancel_button_text = "إلغاء"
	confirm.confirmed.connect(func():
		Progress.reset()
		_show(_current))
	_page.add_child(confirm)
	_button(_page, "تصفير التطوير", UITheme.CRIMSON, func(): confirm.popup_centered())

func _build_preview() -> Control:
	var box := SubViewportContainer.new()
	box.custom_minimum_size.x = 280
	box.stretch = true
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	box.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.0, 3.4)
	cam.fov = 40.0
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.6
	vp.add_child(sun)
	_model = Node3D.new()
	vp.add_child(_model)
	var path := "res://assets/models/characters/soldier.glb"
	if ResourceLoader.exists(path):
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		ModelUtils.fit_to_height(inst, 1.8, true)
		_model.add_child(inst)
		for n in inst.find_children("*", "AnimationPlayer", true, false):
			var ap := n as AnimationPlayer
			for a in ap.get_animation_list():
				if a.to_lower().contains("idle"):
					ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
					ap.play(a)
					break
	return box

func _process(delta: float) -> void:
	if visible and _model:
		_model.rotate_y(delta * 0.5)

func _open_tab(index: int) -> void:
	menu.call("_select_tab", index)
	visible = false

func _button(parent: Node, text: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 19)
	UITheme.style_button(b, color, Color(1, 1, 1, 0.22), 12, 1)
	b.pressed.connect(func(): AudioManager.play("ui_click"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# الرجوع يعيد إلى صفحة اللعب
		visible = true
		if _page != null:
			_show(_page_play)
