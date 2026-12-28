class_name TeamPicker
extends CanvasLayer
## نافذة اختيار الفريق قبل بدء الجولة الجماعية.

signal team_chosen(team: String)

var _selected_team: String = ""
var _team_buttons: Array[Button] = []

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var panel_width: float = clampf(viewport_size.x - 28.0, 240.0, 560.0)
	var panel_height: float = clampf(viewport_size.y - 28.0, 240.0, 560.0)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.045, 0.94)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 16)
	center.add_theme_constant_override("margin_right", 16)
	center.add_theme_constant_override("margin_top", 16)
	center.add_theme_constant_override("margin_bottom", 16)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(panel_width, minf(panel_height, 520.0))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.65), 20, 2, 22, 18))
	center.add_child(panel)

	var body_scroll := ScrollContainer.new()
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(body_scroll)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	body_scroll.add_child(column)

	column.add_child(UITheme.make_label("اختر فريقك", 30, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var note := UITheme.make_label("اختر الفرقة التي ستقاتل معها. سيُحدّث مكان ظهورك بعد الاختيار.", 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)

	_selected_team = GameState.player_team
	for team in GameState.get_active_teams():
		var button := TapButton.new()
		button.text = GameState.get_team_full_name(team)
		button.custom_minimum_size = Vector2(0, 54)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 18)
		var selected: bool = team == _selected_team
		UITheme.style_button(button, GameState.get_team_color(team).darkened(0.34), GameState.get_team_color(team), 13, 2 if selected else 1)
		button.pressed.connect(_select.bind(team))
		column.add_child(button)
		_team_buttons.append(button)

	var choose_button := TapButton.new()
	choose_button.text = "تأكيد الفريق وبدء الجولة"
	choose_button.custom_minimum_size = Vector2(0, 52)
	choose_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choose_button.add_theme_font_size_override("font_size", 18)
	UITheme.style_button(choose_button, UITheme.EMERALD, Color(0.45, 0.95, 0.62, 0.65), 13, 2)
	choose_button.pressed.connect(_confirm)
	column.add_child(choose_button)

func _select(team: String) -> void:
	_selected_team = team
	var active_teams := GameState.get_active_teams()
	for index in range(mini(_team_buttons.size(), active_teams.size())):
		var active_team: String = active_teams[index]
		var button: Button = _team_buttons[index]
		UITheme.style_button(button, GameState.get_team_color(active_team).darkened(0.34), GameState.get_team_color(active_team), 13, 2 if active_team == _selected_team else 1)

func _confirm() -> void:
	if not GameState.get_active_teams().has(_selected_team):
		_selected_team = GameState.get_active_teams()[0]
	team_chosen.emit(_selected_team)
	queue_free()
