class_name TitleScreen
extends Control
## القائمة الرئيسية: تنقّل جانبي، صفحة محتوى، ومعاينة ثلاثية الأبعاد للشخصية.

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
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	margin.add_child(row)

	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 250
	nav.add_theme_constant_override("separation", 8)
	row.add_child(nav)
	nav.add_child(UITheme.make_label("الفرقة الحديدية", 34, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	nav.add_child(UITheme.make_label("%s • %s" % [GameState.player_name, GameState.get_rank_name()], 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_button(nav, "العب", UITheme.EMERALD, _show.bind(_page_play))
	_button(nav, "المهام", UITheme.SLATE, _show.bind(_page_missions))
	_button(nav, "الشخصيات", UITheme.SLATE, _show.bind(_page_characters))
	_button(nav, "التقدّم والإحصائيات", UITheme.SLATE, _show.bind(_page_stats))
	_button(nav, "الأسلحة", UITheme.SLATE, _open_tab.bind(1))
	_button(nav, "اللعب الجماعي", UITheme.BLUE, _open_tab.bind(2))
	_button(nav, "الإعدادات", UITheme.SLATE, _open_tab.bind(3))
	_button(nav, "ساحة الاختبار", UITheme.SLATE, func(): Loader.go("res://scenes/test_lab.tscn"))
	_button(nav, "خروج", UITheme.CRIMSON, func(): get_tree().quit())

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(panel)
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 10)
	scroll.add_child(_page)

	row.add_child(_build_preview())
	_show(_page_play)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.4)

func _show(builder: Callable) -> void:
	_current = builder
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	builder.call()

func _title(text: String) -> void:
	_page.add_child(UITheme.make_label(text, 24, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))

func _note(text: String) -> void:
	var l := UITheme.make_label(text, 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(l)

# زر يدوّر قيمة إعداد ويعيد رسم الصفحة
func _option(text: String, key: String, count: int) -> void:
	_button(_page, text, UITheme.SLATE, func():
		GameState.set(key, (int(GameState.get(key)) + 1) % count)
		GameState.save_settings()
		_show(_current))

func _page_play() -> void:
	_title("اختر الطور")
	for m in MODES:
		var chosen: bool = GameState.game_mode == m[0]
		_button(_page, GameState.get_mode_name(m[0]), UITheme.ORANGE if chosen else UITheme.SLATE, func():
			GameState.game_mode = m[0]
			_show(_current))
		if chosen:
			_note(m[1])
	_option("الصعوبة: " + ["سهل", "متوسط", "صعب"][clampi(GameState.difficulty, 0, 2)], "difficulty", 3)
	_option("الوقت: " + GameState.get_time_name(GameState.time_of_day), "time_of_day", 3)
	_option("الطقس: " + GameState.get_weather_name(GameState.weather), "weather", 4)
	_option("الخريطة: " + GameState.get_map_name(GameState.selected_map), "selected_map", 2)
	_button(_page, "ابدأ الآن", UITheme.EMERALD, func(): menu.call("_start_singleplayer"))
	_button(_page, "إعدادات المعركة المتقدمة", UITheme.SLATE, _open_tab.bind(0))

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
	box.custom_minimum_size.x = 260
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
		visible = true
