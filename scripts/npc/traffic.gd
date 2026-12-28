class_name Traffic
extends Node3D
## يوزّع سيارات الأهالي على حلقات وسط البلدة والمدن.

func _ready() -> void:
	var weak: bool = PerfOptimizer.is_low_end()
	_loop(Vector3.ZERO, 75.0, 2.0, 2 if weak else 4)
	for center in [Vector3(0, 0, -290), Vector3(290, 0, 0), Vector3(-290, 0, 0)]:
		_loop(center, 36.0, 1.5, 1 if weak else 2)

func _loop(center: Vector3, half: float, lane: float, count: int) -> void:
	var corners: Array[Vector3] = [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half)]
	var route := PackedVector3Array()
	for i in range(4):
		var before: Vector3 = (corners[i] - corners[(i + 3) % 4]).normalized()
		var after: Vector3 = (corners[(i + 1) % 4] - corners[i]).normalized()
		var shift: Vector3 = (before.cross(Vector3.UP) + after.cross(Vector3.UP)) * lane
		route.append(center + corners[i] + shift + Vector3(0, 0.02, 0))
	for n in range(count):
		var car := TrafficCar.new()
		car.add_to_group("traffic")
		car.color_index = randi() % TrafficCar.COLORS.size()
		car.cruise = randf_range(6.5, 9.0)
		var start: int = (n * 4) / maxi(1, count)
		var ordered := PackedVector3Array()
		for k in range(4):
			ordered.append(route[(start + k) % 4])
		car.route = ordered
		add_child(car)
