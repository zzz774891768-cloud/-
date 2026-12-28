class_name MapScreen
extends CanvasLayer
## خريطة كاملة: اضغط على الرادار لفتحها، المس لتحديد وجهة، اسحب للتحريك، قرّب بإصبعين.

const WORLD := 400.0
const TAP_SLOP := 16.0

var player: PlayerController
var has_waypoint := false
var waypoint := Vector3.ZERO

var _root: Control
var _canvas: Control
var _open_button: Button
var _beacon: MeshInstance3D
var _center := Vector2.ZERO
var _zoom := 1.0
var _touches: Dictionary = {}
var _press_pos := Vector2.ZERO
var _moved := false
var _paused_by_me := false

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("map_screen")

	# زر شفاف فوق الرادار
	_open_button = Button.new()
	_open_button.position = Vector2(10, 10)
	_open_button.size = Vector2(106, 106)
	_open_button.flat = true
	_open_button.focus_mode = Control.FOCUS_NONE
	_open_button.pressed.connect(open)
	add_child(_open_button)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)

	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.draw.connect(_draw_map)
	_root.add_child(_canvas)

	var side := VBoxContainer.new()
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.offset_left = -230.0
	side.offset_right = -14.0
	side.offset_top = 14.0
	side.add_theme_constant_override("separation", 10)
	_root.add_child(side)
	_button(side, "إغلاق الخريطة", UITheme.CRIMSON, close)
	_button(side, "تكبير +", UITheme.SLATE, func(): _set_zoom(_zoom * 1.4))
	_button(side, "تصغير −", UITheme.SLATE, func(): _set_zoom(_zoom / 1.4))
	_button(side, "موقعي", UITheme.SLATE, func():
		_center = _flat(player.global_position)
		_canvas.queue_redraw())
	_button(side, "مسح الوجهة", UITheme.SLATE, clear_waypoint)
	for hall in get_tree().get_nodes_in_group("city_hall"):
		var target := hall as Node3D
		var city := hall.get_meta("city") as City
		_button(side, "إلى " + city.city_name, UITheme.BLUE, func():
			set_waypoint(target.global_position)
			_center = _flat(target.global_position)
			_canvas.queue_redraw())

func _button(parent: Node, text: String, color: Color, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(216, 62)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	UITheme.style_button(b, color, Color(1, 1, 1, 0.3), 14, 2)
	b.pressed.connect(action)
	parent.add_child(b)

func is_open() -> bool:
	return _root.visible

func open() -> void:
	if is_open() or get_tree().paused or player.is_dead:
		return
	var hud := _hud()
	if hud:
		hud.call("release_touches")
	_root.visible = true
	_open_button.visible = false
	add_to_group("map_open")
	_touches.clear()
	_center = _flat(player.global_position)
	_zoom = _fit_zoom() * 1.6
	_canvas.queue_redraw()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not GameState.is_multiplayer:
		get_tree().paused = true
		_paused_by_me = true

func close() -> void:
	if not is_open():
		return
	_root.visible = false
	remove_from_group("map_open")
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false

func set_waypoint(pos: Vector3) -> void:
	waypoint = Vector3(clampf(pos.x, -WORLD + 5.0, WORLD - 5.0), 0.0, clampf(pos.z, -WORLD + 5.0, WORLD - 5.0))
	has_waypoint = true
	if _beacon == null:
		_beacon = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.7
		cyl.bottom_radius = 0.7
		cyl.height = 90.0
		_beacon.mesh = cyl
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.9, 1.0, 0.4)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beacon.material_override = m
		_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(_beacon)
	_beacon.global_position = waypoint + Vector3(0, 45.0, 0)
	_beacon.visible = true

func clear_waypoint() -> void:
	has_waypoint = false
	if _beacon:
		_beacon.visible = false
	_canvas.queue_redraw()

func _process(_delta: float) -> void:
	var other_pause := get_tree().paused and not is_open()
	_open_button.visible = not is_open() and not other_pause
	if has_waypoint and not get_tree().paused and _flat(player.global_position).distance_to(_flat(waypoint)) < 8.0:
		clear_waypoint()
		GameState.show_toast("وصلت إلى وجهتك")

func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_O or event.physical_keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	# مؤجل حتى لا تفتح الواجهة قائمة الإيقاف في نفس ضغطة الرجوع
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_open():
		close.call_deferred()

func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_moved = false
			else:
				_moved = true
		elif _touches.has(event.index):
			_touches.erase(event.index)
			if _touches.is_empty() and not _moved:
				_tap(event.position)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var old: Vector2 = _touches[event.index]
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var keys := _touches.keys()
			var other: Vector2 = _touches[keys[0] if keys[0] != event.index else keys[1]]
			var before := old.distance_to(other)
			if before > 10.0:
				_set_zoom(_zoom * event.position.distance_to(other) / before)
		else:
			_pan(event.position, event.relative)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		# الفأرة على الحاسوب
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					_press_pos = event.position
					_moved = false
				elif not _moved:
					_tap(event.position)
			elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_set_zoom(_zoom * 1.2)
			elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_set_zoom(_zoom / 1.2)
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pan(event.position, event.relative)

func _pan(pos: Vector2, relative: Vector2) -> void:
	if pos.distance_to(_press_pos) > TAP_SLOP:
		_moved = true
	if _moved:
		_center = (_center - relative / _zoom).clamp(Vector2(-WORLD, -WORLD), Vector2(WORLD, WORLD))
		_canvas.queue_redraw()

func _tap(pos: Vector2) -> void:
	var w := _center + (pos - _canvas.size * 0.5) / _zoom
	set_waypoint(Vector3(w.x, 0, w.y))
	_canvas.queue_redraw()

func _fit_zoom() -> float:
	return minf(_canvas.size.x, _canvas.size.y) / (WORLD * 2.0 + 20.0)

func _set_zoom(value: float) -> void:
	_zoom = clampf(value, _fit_zoom(), _fit_zoom() * 9.0)
	_canvas.queue_redraw()

func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _to_screen(w: Vector2) -> Vector2:
	return _canvas.size * 0.5 + (w - _center) * _zoom

func _world_rect(center: Vector2, size: Vector2, color: Color) -> void:
	_canvas.draw_rect(Rect2(_to_screen(center - size * 0.5), size * _zoom), color)

func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := _canvas.get_theme_default_font()
	var pos := at - Vector2(150, 0)
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 300, size, 6, Color.BLACK)
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 300, size, color)

func _draw_map() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.05, 0.07, 0.11, 0.97))
	_world_rect(Vector2.ZERO, Vector2(WORLD, WORLD) * 2.0, Color(0.55, 0.47, 0.33))
	_world_rect(Vector2.ZERO, Vector2(280, 280), Color(0.63, 0.55, 0.40))
	for r in RoadBuilder.ROADS:
		var mid: float = (r[2] + r[3]) * 0.5
		var length: float = r[3] - r[2]
		var north_south: bool = r[0] == 0
		var c: Vector2 = Vector2(r[1], mid) if north_south else Vector2(mid, r[1])
		var s: Vector2 = Vector2(r[4], length) if north_south else Vector2(length, r[4])
		_world_rect(c, s, Color(0.2, 0.21, 0.24))
	for hall_node in get_tree().get_nodes_in_group("city_hall"):
		var owner_city := hall_node.get_meta("city") as City
		for at in owner_city.footprints():
			_world_rect(_flat(at), Vector2(14, 14), Color(0.86, 0.80, 0.68))
	_text(_to_screen(Vector2(0, -30)), "وسط البلدة", 18, Color.WHITE)
	for hall in get_tree().get_nodes_in_group("city_hall"):
		var p := _to_screen(_flat((hall as Node3D).global_position))
		_canvas.draw_circle(p, 9.0, Color(0.3, 0.8, 1.0))
		_text(p + Vector2(0, -18), (hall.get_meta("city") as City).city_name, 20, Color(0.6, 0.92, 1.0))

	var me := _to_screen(_flat(player.global_position))
	if has_waypoint:
		var target := _to_screen(_flat(waypoint))
		_canvas.draw_dashed_line(me, target, Color(0.2, 0.95, 1.0), 3.0, 12.0)
		_canvas.draw_circle(target, 11.0, Color(0.95, 0.25, 0.2))
		_canvas.draw_arc(target, 17.0, 0.0, TAU, 32, Color.WHITE, 2.5)
		_text(target + Vector2(0, 40), "%d م" % int(_flat(player.global_position).distance_to(_flat(waypoint))), 18, Color.WHITE)
	var forward := -player.global_transform.basis.z
	var dir := Vector2(forward.x, forward.z).normalized()
	var side := Vector2(-dir.y, dir.x)
	_canvas.draw_colored_polygon(PackedVector2Array([me + dir * 18.0, me - dir * 10.0 + side * 11.0, me - dir * 10.0 - side * 11.0]), Color(0.3, 1.0, 0.4))
	_text(Vector2(_canvas.size.x * 0.5, _canvas.size.y - 18.0), "المس لتحديد وجهة • اسحب للتحريك • قرّب بإصبعين", 17, Color.WHITE)

func _hud() -> Node:
	for n in get_parent().get_children():
		if n.has_method("release_touches"):
			return n
	return null
