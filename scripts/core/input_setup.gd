extends Node
## يسجّل أزرار اللوحة ويد التحكم. نستخدم physical_keycode حتى تعمل الأزرار مع لوحة المفاتيح العربية.

func _ready() -> void:
	_add("is_forward", [KEY_W, KEY_UP], [], [JOY_AXIS_LEFT_Y, -1.0])
	_add("is_back", [KEY_S, KEY_DOWN], [], [JOY_AXIS_LEFT_Y, 1.0])
	_add("is_left", [KEY_A, KEY_LEFT], [], [JOY_AXIS_LEFT_X, -1.0])
	_add("is_right", [KEY_D, KEY_RIGHT], [], [JOY_AXIS_LEFT_X, 1.0])
	_add("is_jump", [KEY_SPACE], [JOY_BUTTON_A])
	_add("is_crouch", [KEY_C, KEY_CTRL], [JOY_BUTTON_B])
	_add("is_sprint", [KEY_SHIFT], [JOY_BUTTON_LEFT_STICK])
	_add("is_reload", [KEY_R], [JOY_BUTTON_X])
	_add("is_interact", [KEY_E, KEY_F], [JOY_BUTTON_Y])
	_add("is_next_weapon", [], [JOY_BUTTON_RIGHT_SHOULDER])
	_add("is_grenade", [KEY_G], [JOY_BUTTON_LEFT_SHOULDER])
	_add("is_smoke", [KEY_B], [])
	_add("is_bandage", [KEY_H], [JOY_BUTTON_DPAD_UP])
	_add("is_medkit", [KEY_J], [JOY_BUTTON_DPAD_DOWN])
	_add("is_water", [KEY_K], [])
	_add("is_ration", [KEY_N], [])
	_add("is_lean_left", [KEY_Q], [JOY_BUTTON_DPAD_LEFT])
	_add("is_lean_right", [KEY_V], [JOY_BUTTON_DPAD_RIGHT])
	_add("is_seat", [KEY_TAB], [])
	_add("is_horn", [KEY_T], [JOY_BUTTON_RIGHT_STICK])
	_add("is_reverse", [KEY_X], [])
	_add("is_develop", [KEY_U], [])
	_add("is_map", [KEY_O], [])
	_add("is_shop", [KEY_M], [JOY_BUTTON_BACK])
	_add("is_pause", [KEY_P], [JOY_BUTTON_START])
	_add("is_fire_pad", [], [], [JOY_AXIS_TRIGGER_RIGHT, 1.0])
	_add("is_aim_pad", [], [], [JOY_AXIS_TRIGGER_LEFT, 1.0])
	for i in range(5):
		_add("is_weapon_%d" % (i + 1), [KEY_1 + i], [])

func _add(action: String, keys: Array, buttons: Array, axis: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.device = -1
		j.button_index = b
		InputMap.action_add_event(action, j)
	if axis.size() == 2:
		var m := InputEventJoypadMotion.new()
		m.device = -1
		m.axis = axis[0]
		m.axis_value = axis[1]
		InputMap.action_add_event(action, m)
