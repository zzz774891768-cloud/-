class_name TeamPicker
extends CanvasLayer
## اختيار الفريق بلمسة واحدة. لا تختفي النافذة إلا بعد اختيار فريق صالح.

signal team_chosen(team: String)

var _selected_team: String = ""
var _team_buttons: Dictionary = {}
var _committing: bool = false

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var panel_width: float = clampf(viewport_size.x - 28.0, 250.0, 560.0)
	var panel_height: float = clampf(viewport_size.y - 36.0, 300.0, 560.0)

	var root := Control.new()
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.045, 0.96)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(panel_width, panel_height)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.SURFACE, Color(0.96, 0.75, 0.22, 0.78), 20, 2, 18, 16))
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	column.add_child(UITheme.make_label("اختر فريقك", 30, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var note := UITheme.make_label("اضغط على الفريق الذي تريد الانضمام إليه. سيتم اعتماد اختيارك مباشرة.", 15, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)

	var team_scroll := ScrollContainer.new()
	team_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	team_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	team_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(team_scroll)

	var teams_column := VBoxContainer.new()
	teams_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	teams_column.add_theme_constant_override("separation", 10)
	team_scroll.add_child(teams_column)

	_selected_team = GameState.player_team
	var active_teams := GameState.get_active_teams()
	if active_teams.is_empty():
		active_teams = ["blue", "red"]
	for team in active_teams:
		var button := TapButton.new()
		button.text = GameState.get_team_full_name(team)
		button.custom_minimum_size = Vector2(0, 66)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 20)
		var selected: bool = team == _selected_team
		UITheme.style_button(button, GameState.get_team_color(team).darkened(0.34), GameState.get_team_color(team), 14, 2 if selected else 1)
		button.pressed.connect(_choose_team.bind(team))
		teams_column.add_child(button)
		_team_buttons[team] = button

	var footer := UITheme.make_label("لا تحتاج إلى زر تأكيد إضافي؛ اللمسة على اسم الفريق تكفي.", 13, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(footer)

func _choose_team(team: String) -> void:
	if _committing:
		return
	if not GameState.get_active_teams().has(team):
		return
	_committing = true
	_selected_team = team
	for team_key in _team_buttons:
		var button: Button = _team_buttons[team_key]
		button.disabled = true
		var is_selected: bool = str(team_key) == team
		button.text = ("✓ " if is_selected else "") + GameState.get_team_full_name(str(team_key))
		UITheme.style_button(button, GameState.get_team_color(str(team_key)).darkened(0.34), GameState.get_team_color(str(team_key)), 14, 2 if is_selected else 1)
	team_chosen.emit(_selected_team)
	queue_free()
