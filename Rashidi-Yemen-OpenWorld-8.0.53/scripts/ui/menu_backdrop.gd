extends Control

var _time: float = 0.0
var _dust: Array[Vector3] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(34):
		_dust.append(Vector3(randf(), randf(), randf_range(0.35, 1.2)))
	set_process(true)

func _process(delta: float) -> void:
	_time += delta
	for i in range(_dust.size()):
		var p: Vector3 = _dust[i]
		p.x += delta * (0.009 + p.z * 0.006)
		p.y -= delta * (0.002 + p.z * 0.002)
		if p.x > 1.08:
			p.x = -0.08
			p.y = randf_range(0.15, 0.95)
		if p.y < -0.08:
			p.y = 1.08
		_dust[i] = p
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0 or h < 2.0:
		return
	# Sky gradient in horizontal bands to keep the background inexpensive on mobile.
	for i in range(24):
		var t := float(i) / 23.0
		var c := Color(0.035, 0.075, 0.13).lerp(Color(0.60, 0.34, 0.18), t * 0.82)
		draw_rect(Rect2(0, h * t, w, h / 24.0 + 1.0), c)
	# Distant mountain silhouettes.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, h * 0.59), Vector2(w * 0.12, h * 0.38), Vector2(w * 0.24, h * 0.55),
		Vector2(w * 0.39, h * 0.32), Vector2(w * 0.56, h * 0.57), Vector2(w * 0.73, h * 0.36),
		Vector2(w * 0.88, h * 0.56), Vector2(w, h * 0.43), Vector2(w, h), Vector2(0, h)
	]), Color(0.095, 0.105, 0.12, 1.0))
	# Sun glow and hazy horizon.
	draw_circle(Vector2(w * 0.78, h * 0.39), minf(w, h) * 0.105, Color(1.0, 0.67, 0.34, 0.10))
	draw_circle(Vector2(w * 0.78, h * 0.39), minf(w, h) * 0.058, Color(1.0, 0.75, 0.43, 0.24))
	# Wide open desert floor and overlapping dunes.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, h * 0.68), Vector2(w * 0.20, h * 0.61), Vector2(w * 0.42, h * 0.69),
		Vector2(w * 0.63, h * 0.60), Vector2(w, h * 0.67), Vector2(w, h), Vector2(0, h)
	]), Color(0.30, 0.22, 0.16, 1.0))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, h * 0.79), Vector2(w * 0.24, h * 0.72), Vector2(w * 0.46, h * 0.81),
		Vector2(w * 0.72, h * 0.72), Vector2(w, h * 0.77), Vector2(w, h), Vector2(0, h)
	]), Color(0.19, 0.16, 0.14, 1.0))
	# A small fortified outpost on the horizon gives the menu a recognizable setting.
	var bx := w * 0.12
	var by := h * 0.56
	draw_rect(Rect2(bx, by, w * 0.15, h * 0.12), Color(0.11, 0.13, 0.14, 1.0))
	draw_rect(Rect2(bx + w * 0.015, by - h * 0.045, w * 0.032, h * 0.06), Color(0.13, 0.15, 0.16, 1.0))
	draw_rect(Rect2(bx + w * 0.105, by - h * 0.035, w * 0.026, h * 0.05), Color(0.13, 0.15, 0.16, 1.0))
	for i in range(5):
		draw_rect(Rect2(bx + w * (0.018 + i * 0.026), by + h * 0.035, w * 0.010, h * 0.025), Color(0.88, 0.58, 0.27, 0.22))
	# Distant access road receding into the outpost.
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.47, h), Vector2(w * 0.56, h), Vector2(w * 0.53, h * 0.72), Vector2(w * 0.50, h * 0.72)
	]), Color(0.12, 0.12, 0.12, 0.82))
	draw_line(Vector2(w * 0.515, h), Vector2(w * 0.515, h * 0.73), Color(0.78, 0.66, 0.48, 0.32), 2.0)
	# Fine tactical grid on the foreground.
	for i in range(1, 12):
		var x := w * float(i) / 12.0
		draw_line(Vector2(x, h * 0.82), Vector2(w * 0.5 + (x - w * 0.5) * 1.55, h), Color(0.88, 0.69, 0.43, 0.045), 1.0)
	for i in range(5):
		var y := h * (0.83 + float(i) * 0.04)
		draw_line(Vector2(0, y), Vector2(w, y), Color(0.88, 0.69, 0.43, 0.035), 1.0)
	# Floating dust motes.
	for p in _dust:
		draw_circle(Vector2(p.x * w, p.y * h), p.z, Color(1.0, 0.78, 0.49, 0.10 + p.z * 0.10))
	# Low-contrast vignette strips frame the interface.
	draw_rect(Rect2(0, 0, w, h * 0.12), Color(0.015, 0.025, 0.04, 0.16))
	draw_rect(Rect2(0, h * 0.91, w, h * 0.09), Color(0.015, 0.025, 0.04, 0.30))
