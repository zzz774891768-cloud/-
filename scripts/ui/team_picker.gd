class_name TeamPicker
extends CanvasLayer
## اختيار الفريق في بداية المعركة الجماعية.

signal team_chosen(team: String)

func _ready() -> void:
	layer = 16
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.06, 0.85)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	column.add_child(UITheme.make_label("اختر فريقك", 34, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	for team in GameState.get_active_teams():
		var button := TapButton.new()
		button.text = GameState.get_team_full_name(team)
		button.custom_minimum_size = Vector2(360, 66)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		UITheme.style_button(button, GameState.get_team_color(team).darkened(0.35))
		button.pressed.connect(_choose.bind(str(team)))
		column.add_child(button)

func _choose(team: String) -> void:
	team_chosen.emit(team)
	queue_free()
