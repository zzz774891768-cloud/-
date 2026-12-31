extends Node
## يُبقي آلاف التفاصيل خفيفة: لا يعمل ويظهر إلا الأقرب للاعب.

var player: Node3D
var _timer := 0.0

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or player == null:
		return
	_timer = 0.5
	var low := PerfOptimizer.is_low_end()
	_limit("geo_car", 14 if low else 36, 220.0)
	_limit("geo_person", 18 if low else 48, 120.0)

func _limit(group: String, max_active: int, radius: float) -> void:
	var near: Array = []
	for node in get_tree().get_nodes_in_group(group):
		var distance: float = node.global_position.distance_squared_to(player.global_position)
		if distance < radius * radius:
			near.append([distance, node])
		else:
			_set_active(node, false)
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in range(near.size()):
		_set_active(near[i][1], i < max_active)

func _set_active(node: Node3D, active: bool) -> void:
	node.visible = active
	node.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
