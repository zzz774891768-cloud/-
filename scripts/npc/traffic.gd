class_name Traffic
extends Node3D
## يوزّع سيارات المرور على مقاطع الطرق المحلية، مع نماذج مركبات فعلية من أصول اللعبة.

const VEHICLE_MODELS := [
	"res://assets/models/vehicles/pickup_truck.glb",
	"res://assets/models/vehicles/suv.glb",
	"res://assets/models/districts/parked_car.glb"
]

func _ready() -> void:
	_spawn_road_traffic()

func _spawn_road_traffic() -> void:
	var weak := PerfOptimizer.is_low_end()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameState.multiplayer_world_seed) + 44031
	var candidates: Array[Dictionary] = []
	for road in RoadBuilder.ROADS:
		if road.size() < 5:
			continue
		var axis := int(road[0])
		var across := float(road[1])
		var start := float(road[2])
		var finish := float(road[3])
		var width := float(road[4])
		if finish - start < 95.0 or width < 7.0:
			continue
		# الأولوية للشوارع المحلية ومداخل المدن داخل مجال القطاع الحالي.
		if absf(across) > 1900.0:
			continue
		candidates.append({
			"axis": axis,
			"across": across,
			"start": start,
			"finish": finish,
			"width": width
		})
	if candidates.is_empty():
		_fallback_traffic(2 if weak else 4)
		return
	var count := 3 if weak else 9
	for i in range(count):
		var road: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
		var axis := int(road["axis"])
		var across := float(road["across"])
		var from := float(road["start"])
		var to := float(road["finish"])
		var length := to - from
		var segment_length := minf(length - 18.0, rng.randf_range(85.0, 180.0))
		if segment_length < 35.0:
			continue
		var low := from + 9.0
		var high := to - segment_length - 9.0
		if high <= low:
			continue
		var segment_start := rng.randf_range(low, high)
		var segment_end := segment_start + segment_length
		var lane := minf(float(road["width"]) * 0.23, 1.35)
		var direction := 1.0 if rng.randf() >= 0.5 else -1.0
		var p_a := _road_point(axis, across + lane, segment_start)
		var p_b := _road_point(axis, across + lane, segment_end)
		if direction < 0.0:
			var swap := p_a
			p_a = p_b
			p_b = swap
		var car := TrafficCar.new()
		car.add_to_group("traffic")
		car.color_index = i % TrafficCar.COLORS.size()
		car.vehicle_model = VEHICLE_MODELS[i % VEHICLE_MODELS.size()]
		car.cruise = rng.randf_range(6.5, 10.5)
		car.route = PackedVector3Array([p_a, p_b])
		add_child(car)

func _road_point(axis: int, across: float, along: float) -> Vector3:
	if axis == 0:
		return Vector3(across, 0.02, along)
	return Vector3(along, 0.02, across)

func _fallback_traffic(count: int) -> void:
	# لا تختفي الحركة المرورية إذا تغيرت بيانات الطرق في إصدار لاحق.
	for i in range(count):
		var car := TrafficCar.new()
		car.add_to_group("traffic")
		car.color_index = i % TrafficCar.COLORS.size()
		car.route = PackedVector3Array([
			Vector3(-65.0 + i * 24.0, 0.02, -75.0),
			Vector3(-65.0 + i * 24.0, 0.02, 75.0)
		])
		add_child(car)
