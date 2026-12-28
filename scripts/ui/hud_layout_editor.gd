class_name HudLayoutEditor
extends Control
## اسحب أي زر لتحريكه، ثم كبّره أو صغّره. اللعبة متوقفة أثناء التعديل.

signal closed

var hud: Node
var _selected: Control = null
var _drag_index: int = -1
var _info: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("map_open") # تتجاهل الواجهة اللمس وزر الرجوع أثناء التعديل
	theme = UITheme.build_theme()

	var panel := PanelContainer.new()
	panel.anchor_left = 0.24
	panel.anchor_right = 0.76
	panel.offset_top = 8.0
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_info = UITheme.make_label("اسحب الأزرار لتحريكها", 17, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	column.add_child(_info)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	_button(row, "تكبير +", UITheme.SLATE, _resize.bind(0.1))
	_button(row, "تصغير −", UITheme.SLATE, _resize.bind(-0.1))
	_button(row, "تحديد الكل", UITheme.SLATE, _select_all)
	_button(row, "الافتراضي", UITheme.CRIMSON, _reset)
	_button(row, "حفظ", UITheme.EMERALD, close)

	_slider(column, "حساسية أفقية", "sens_x", 0.3, 2.5)
	_slider(column, "حساسية عمودية", "sens_y", 0.3, 2.5)
	_slider(column, "حساسية التصويب", "sens_ads", 0.15, 1.2)
	_slider(column, "نعومة النظر", "smooth", 0.0, 1.0)

func _button(parent: Node, text: String, color: Color, action: Callable) -> void:
	var button := TapButton.new()
	button.text = text
	button.custom_minimum_size = Vector2(104, 46)
	button.focus_mode = Control.FOCUS_NONE
	UITheme.style_button(button, color)
	button.pressed.connect(action)
	parent.add_child(button)

func _slider(parent: Node, text: String, key: String, low: float, high: float) -> void:
	var row := HBoxContainer.new()
	var label := UITheme.make_label(text, 14)
	label.custom_minimum_size.x = 130.0
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = ControlSettings.value(key)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 30.0
	slider.value_changed.connect(func(amount: float): ControlSettings.set_value(key, amount))
	row.add_child(slider)
	parent.add_child(row)

# الأزرار القابلة للتعديل والظاهرة الآن (في المركبة تظهر أزرارها)
func _items() -> Array[Control]:
	var out: Array[Control] = []
	for node in hud.find_children("*", "Control", true, false):
		var control := node as Control
		if control != null and control.has_meta("layout_key") and control.is_visible_in_tree():
			out.append(control)
	return out

func _rect_of(control: Control) -> Rect2:
	return Rect2(control.global_position, control.size * control.scale)

func _resize(step: float) -> void:
	var targets: Array[Control] = []
	if _selected != null:
		targets.append(_selected)
	else:
		targets = _items()
	for control in targets:
		var key: String = control.get_meta("layout_key")
		ControlSettings.set_button_scale(key, ControlSettings.button_scale(key) + step)
		hud.call("reapply_layout", control)
	queue_redraw()

func _select_all() -> void:
	_selected = null
	_info.text = "التكبير والتصغير يشملان كل الأزرار"
	queue_redraw()

func _reset() -> void:
	ControlSettings.reset()
	for control in _items():
		hud.call("reapply_layout", control)
	queue_redraw()

func _press(at: Vector2, index: int) -> void:
	_selected = null
	for control in _items():
		if _rect_of(control).has_point(at):
			_selected = control
	_drag_index = index
	_info.text = "زر محدد: اسحبه أو غيّر حجمه" if _selected != null else "اسحب الأزرار لتحريكها"
	queue_redraw()

func _drag(relative: Vector2) -> void:
	if _selected == null:
		return
	var rect: Rect2 = _rect_of(_selected)
	var moved: Vector2 = (rect.position + relative).clamp(Vector2.ZERO, size - rect.size)
	var key: String = _selected.get_meta("layout_key")
	ControlSettings.set_button_offset(key, ControlSettings.button_offset(key) + moved - rect.position)
	hud.call("reapply_layout", _selected)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _drag_index == -1:
			_press(touch.position, touch.index)
		elif not touch.pressed and touch.index == _drag_index:
			_drag_index = -1
	elif event is InputEventScreenDrag:
		var motion := event as InputEventScreenDrag
		if motion.index == _drag_index:
			_drag(motion.relative)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var click := event as InputEventMouseButton
		if click.button_index == MOUSE_BUTTON_LEFT:
			if click.pressed:
				_press(click.position, 0)
			else:
				_drag_index = -1
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var move := event as InputEventMouseMotion
		if _drag_index == 0:
			_drag(move.relative)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.25))
	for control in _items():
		var color: Color = UITheme.GOLD if control == _selected else Color(1.0, 1.0, 1.0, 0.55)
		draw_rect(_rect_of(control), color, false, 3.0)

func close() -> void:
	ControlSettings.save()
	remove_from_group("map_open")
	closed.emit()
	queue_free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		close.call_deferred()
