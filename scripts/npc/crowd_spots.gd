class_name CrowdSpots
extends Node
## ناس داخل المطاعم والمقاهي والدكاكين والسوق. يُنشأ أقربهم فقط ويُحذف عند الابتعاد (للأداء).

const NEAR := 42.0
const FAR := 55.0

var player: PlayerController
var _people: Dictionary = {} # رقم العلامة -> Civilian
var _timer: float = 0.0

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.4
	var limit: int = 3 if PerfOptimizer.is_low_end() else 10
	var from: Vector3 = player.global_position
	for id in _people.keys():
		var person = _people[id]
		if not is_instance_valid(person) or person.global_position.distance_to(from) > FAR:
			if is_instance_valid(person):
				person.queue_free()
			_people.erase(id)
	if _people.size() >= limit:
		return
	# شخص واحد في كل دورة حتى لا يتقطع اللعب
	var best: Node3D = null
	var best_distance: float = NEAR
	for node in get_tree().get_nodes_in_group("person_spot"):
		var spot := node as Node3D
		if _people.has(spot.get_instance_id()):
			continue
		var distance: float = spot.global_position.distance_to(from)
		if distance < best_distance:
			best_distance = distance
			best = spot
	if best != null:
		var created := Civilian.new()
		created.type = str(best.get_meta("type", "casual"))
		add_child(created)
		created.global_position = best.global_position
		created.global_rotation.y = best.global_rotation.y
		_people[best.get_instance_id()] = created
