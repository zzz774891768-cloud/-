class_name TapButton
extends Button
## زر يستجيب لأي إصبع (لا للإصبع الأول فقط) ويسمح بسحب القائمة.

var _finger: int = -1
var _start: Vector2 = Vector2.ZERO

func _init() -> void:
	button_mask = 0
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_NONE

func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _finger == -1:
			_finger = touch.index
			_start = touch.position
		elif not touch.pressed and touch.index == _finger:
			_finger = -1
			if Rect2(Vector2.ZERO, size).has_point(touch.position) and touch.position.distance_to(_start) < 28.0:
				pressed.emit()
	elif event is InputEventScreenDrag:
		var motion := event as InputEventScreenDrag
		if motion.index == _finger and motion.position.distance_to(_start) >= 28.0:
			_finger = -1
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var click := event as InputEventMouseButton
		if click.button_index == MOUSE_BUTTON_LEFT and not click.pressed:
			pressed.emit()
