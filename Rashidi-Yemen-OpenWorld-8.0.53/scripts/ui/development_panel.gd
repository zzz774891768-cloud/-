class_name DevelopmentPanel
extends CanvasLayer
## لوحة التطوير والسفر. تُفتح بزر «التطوير» أو المفتاح U.

var player: PlayerController
var _panel: PanelContainer
var _list: VBoxContainer
var _open_btn: Button
var _income := 0.0

func _ready() -> void:
	layer = 12
	add_to_group("development_panel")
	_open_btn = _button(self, "التطوير", toggle)
	_open_btn.position = Vector2(10, 122)
	UITheme.style_button(_open_btn, UITheme.BLUE, Color(1, 1, 1, 0.25), 12, 1)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.22
	_panel.anchor_right = 0.78
	_panel.anchor_top = 0.14
	_panel.anchor_bottom = 0.9
	_panel.visible = false
	_panel.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_panel.theme = UITheme.build_theme()
	add_child(_panel)
	var scroll := ScrollContainer.new()
	_panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

func is_open() -> bool:
	return _panel.visible

func toggle() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		player.set_firing(false)
		_refresh()

func _near_city() -> City:
	for h in get_tree().get_nodes_in_group("city_hall"):
		if player.global_position.distance_to((h as Node3D).global_position) < 8.0:
			return h.get_meta("city") as City
	return null

func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	_text("الرصيد: $%d" % GameState.money)
	var city := _near_city()
	if GameState.is_multiplayer:
		_text("التطوير معطّل في اللعب الجماعي")
	elif city == null:
		_text("اقترب من دار البلدية في إحدى المدن للتطوير")
	else:
		var lv := Progress.city_level(city.city_id)
		if lv < Progress.CITY_COSTS.size():
			_button(_list, "طوّر %s إلى المستوى %d — $%d" % [city.city_name, lv + 1, Progress.CITY_COSTS[lv]], func():
				if Progress.buy_city(city.city_id):
					city.rebuild()
				_refresh())
		else:
			_text("%s في أعلى مستوى" % city.city_name)
		for key in Progress.UPGRADES:
			var n := Progress.level(key)
			var title := "%s  [%d/%d]" % [Progress.UPGRADES[key]["name"], n, Progress.UPGRADE_MAX]
			if n >= Progress.UPGRADE_MAX:
				_text(title)
			else:
				_button(_list, "%s — $%d" % [title, Progress.upgrade_cost(key)], func():
					if Progress.buy_upgrade(key):
						player.apply_upgrades()
					_refresh())
	if GameState.game_mode == GameState.GameMode.FREE_ROAM:
		for h in get_tree().get_nodes_in_group("city_hall"):
			var target := h as Node3D
			_button(_list, "سافر إلى " + (h.get_meta("city") as City).city_name, func():
				if player.current_vehicle == null:
					player.global_position = target.global_position + Vector3(0, 0.3, 0)
					player.velocity = Vector3.ZERO
					toggle())
	_button(_list, "إغلاق", toggle)

func _process(delta: float) -> void:
	# الزر يظهر قرب دار البلدية فقط (أو في التجوّل الحر) لتبقى الشاشة نظيفة
	_open_btn.visible = not get_tree().paused and (GameState.game_mode == GameState.GameMode.FREE_ROAM or _near_city() != null)
	if get_tree().paused or GameState.is_multiplayer or not GameState.match_active:
		return
	_income += delta
	if _income < 30.0:
		return
	_income = 0.0
	var total := 50 if GameState.game_mode == GameState.GameMode.FREE_ROAM else 0
	for h in get_tree().get_nodes_in_group("city_hall"):
		total += 25 * Progress.city_level((h.get_meta("city") as City).city_id)
	GameState.add_money(total, "دخل المدن")

func _text(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(l)

func _button(parent: Node, t: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(150, 42)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b
