class_name TrafficCar
extends AnimatableBody3D
## سيارة يقودها أحد الأهالي على مسار مغلق، وتتوقف إن اعترضها أحد.

const COLORS := [Color(0.85, 0.2, 0.18), Color(0.2, 0.42, 0.8), Color(0.92, 0.9, 0.86), Color(0.95, 0.75, 0.15), Color(0.2, 0.55, 0.35)]

var route: PackedVector3Array = PackedVector3Array()
var target_index: int = 1
var color_index: int = 0
var cruise: float = 8.0
var _speed: float = 0.0
var _check: float = 0.0
var _blocked: bool = false
var _blocked_time: float = 0.0
var _visual_root: Node3D
var vehicle_model: String = ""
var route_is_local: bool = false
var _dust: CPUParticles3D

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.5, 4.0)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.85
	add_child(collider)
	_visual_root = Node3D.new()
	add_child(_visual_root)
	var loaded_visual := false
	if not vehicle_model.is_empty() and ResourceLoader.exists(vehicle_model):
		var packed := ModelUtils.load_scene(vehicle_model)
		if packed != null:
			var instance := packed.instantiate() as Node3D
			if instance != null:
				var bounds := ModelUtils.fit_to_height(instance, 1.62, true)
				instance.position.x -= bounds.position.x + bounds.size.x * 0.5
				instance.position.z -= bounds.position.z + bounds.size.z * 0.5
				ModelUtils.set_view_range(instance, 220.0)
				_visual_root.add_child(instance)
				loaded_visual = true
	if not loaded_visual:
		var mesh := MeshInstance3D.new()
		mesh.mesh = MeshKit.build("traffic_car_%d" % color_index, _fill)
		mesh.visibility_range_end = 220.0
		_visual_root.add_child(mesh)
	_dust = VehicleDust.trail()
	add_child(_dust)
	if route.size() < 2:
		push_warning("سيارة المرور لم تستلم مساراً صالحاً؛ سيتم حذفها بأمان.")
		queue_free()
		return
	position = route[0]

# مقدمة السيارة باتجاه +Z
func _fill(b: StaticBatch) -> void:
	var paint: Color = COLORS[color_index % COLORS.size()]
	var glass := Color(0.45, 0.65, 0.8)
	var dark := Color(0.06, 0.06, 0.07)
	var at := Transform3D.IDENTITY
	b.box(at, Vector3(0, 0.72, 0), Vector3(1.85, 0.62, 4.0), paint, false)
	b.box(at, Vector3(0, 1.02, 0.55), Vector3(1.7, 0.06, 0.1), dark, false)
	b.box(at, Vector3(0, 1.78, -0.35), Vector3(1.7, 0.1, 2.0), paint, false)
	for x in [-0.8, 0.8]:
		for z in [-1.3, 0.6]:
			b.box(at, Vector3(float(x), 1.38, float(z)), Vector3(0.09, 0.75, 0.09), paint, false)
	b.box(at, Vector3(0, 1.2, -1.32), Vector3(1.6, 0.35, 0.05), glass, false)
	# السائق
	b.box(at, Vector3(0.4, 1.2, -0.1), Vector3(0.45, 0.4, 0.28), Color(0.9, 0.9, 0.85), false)
	b.sphere(at, Vector3(0.4, 1.55, -0.1), 0.16, 0.34, Color(0.72, 0.52, 0.38))
	for x in [-0.92, 0.92]:
		for z in [-1.35, 1.35]:
			b.box(at, Vector3(float(x), 0.36, float(z)), Vector3(0.22, 0.7, 0.7), dark, false)
	for x in [-0.6, 0.6]:
		b.box(at, Vector3(float(x), 0.8, 2.01), Vector3(0.35, 0.18, 0.04), Color(1.0, 0.95, 0.7), false)
		b.box(at, Vector3(float(x), 0.8, -2.01), Vector3(0.35, 0.18, 0.04), Color(0.9, 0.1, 0.1), false)

func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(global_position) > 240.0:
		return
	if route.size() < 2:
		return
	target_index = clampi(target_index, 0, route.size() - 1)
	var goal: Vector3 = route[target_index]
	var current_position: Vector3 = position if route_is_local else global_position
	var to: Vector3 = goal - current_position
	to.y = 0.0
	if to.length() < 0.8:
		target_index = (target_index + 1) % route.size()
		return
	var direction: Vector3 = to.normalized()
	_check -= delta
	if _check <= 0.0:
		_check = 0.2
		_blocked = _someone_ahead(direction)
		# مركبة متروكة في الطريق لا توقف السير للأبد (لا يشمل الأشخاص)
		_blocked_time = _blocked_time + 0.2 if _blocked else 0.0
	var wanted: float = 0.0 if _blocked else (cruise if to.length() > 7.0 else cruise * 0.45)
	# السائق يهدّئ قبل المطب، وسيارته تهتز فوقه
	var ahead: Vector3 = global_position + direction * 4.0
	if not route_is_local and (RoadBuilder.surface_offset(ahead.x, ahead.z) > 0.0 or RoadBuilder.surface_offset(global_position.x, global_position.z) > 0.0):
		wanted = minf(wanted, 3.5)
	if not route_is_local:
		var fwd: Vector3 = global_transform.basis.z
		var f: Vector3 = global_position + fwd * 1.35
		var r: Vector3 = global_position - fwd * 1.35
		var hf: float = RoadBuilder.surface_offset(f.x, f.z)
		var hr: float = RoadBuilder.surface_offset(r.x, r.z)
		if _visual_root != null:
			_visual_root.position.y = (hf + hr) * 0.75
			_visual_root.rotation.x = -atan((hf - hr) * 1.6 / 2.7)
	_dust.emitting = _speed > 6.0
	_dust.color.a = 0.18
	_speed = move_toward(_speed, wanted, (18.0 if _blocked else 4.0) * delta)
	if route_is_local:
		position += direction * minf(_speed * delta, to.length())
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 6.0))
	else:
		global_position += direction * minf(_speed * delta, to.length())
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 6.0))

func _someone_ahead(direction: Vector3) -> bool:
	for group in ["combatants", "vehicles", "civilians", "traffic"]:
		if group == "vehicles" and _blocked_time > 6.0:
			continue
		for node in get_tree().get_nodes_in_group(group):
			var other := node as Node3D
			if other == null or other == self:
				continue
			var offset: Vector3 = other.global_position - global_position
			if absf(offset.y) > 2.0:
				continue
			var ahead: float = offset.dot(direction)
			if ahead > 0.5 and ahead < 8.0 and (offset - direction * ahead).length() < 1.9:
				return true
	return false
