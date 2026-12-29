class_name TrafficCar
extends AnimatableBody3D
## سيارة يقودها أحد الأهالي على مسار مغلق، وتتوقف إن اعترضها أحد.

const COLORS := [
	Color(0.90, 0.90, 0.87), # أبيض لؤلؤي
	Color(0.74, 0.68, 0.56), # بيج صحراوي
	Color(0.68, 0.71, 0.74), # فضي معدني
	Color(0.20, 0.29, 0.40), # أزرق داكن
	Color(0.22, 0.24, 0.26), # رمادي فحمي
	Color(0.24, 0.32, 0.24), # زيتي داكن
	Color(0.46, 0.14, 0.14), # عنابي
]
var _brake_lights: MeshInstance3D = null

var route: PackedVector3Array = PackedVector3Array()
var target_index: int = 1
var color_index: int = 0
var cruise: float = 8.0
var _speed: float = 0.0
var _check: float = 0.0
var _blocked: bool = false
var _blocked_time: float = 0.0
var _mesh: MeshInstance3D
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
	var mesh := MeshInstance3D.new()
	mesh.mesh = MeshKit.build("traffic_car_%d" % color_index, _fill)
	mesh.visibility_range_end = 220.0
	add_child(mesh)
	_mesh = mesh
	# أضواء فرامل خلفية مستقلة تتوهج عند التوقف أو التهدئة
	_brake_lights = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.52, 0.13, 0.06)
	_brake_lights.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.08, 0.06)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.10, 0.08)
	mat.emission_energy_multiplier = 2.6
	_brake_lights.material_override = mat
	_brake_lights.position = Vector3(0, 0.86, -2.13)
	_brake_lights.visible = false
	mesh.add_child(_brake_lights)
	_dust = VehicleDust.trail()
	add_child(_dust)
	position = route[0]

# مقدمة السيارة باتجاه +Z — تصميم واقعي بزجاج ومرايا وشبك أمامي وصدامات وجنوط
func _fill(b: StaticBatch) -> void:
	var paint: Color = COLORS[color_index % COLORS.size()]
	var trim := paint.darkened(0.22)
	var glass := Color(0.14, 0.22, 0.28)
	var tire := Color(0.08, 0.08, 0.09)
	var rim := Color(0.76, 0.78, 0.80)
	var bumper := Color(0.16, 0.17, 0.19)
	var plate := Color(0.94, 0.94, 0.90)
	var at := Transform3D.IDENTITY
	# الهيكل السفلي والصدامات
	b.box(at, Vector3(0, 0.70, 0), Vector3(1.88, 0.56, 4.22), paint, false)
	b.box(at, Vector3(0, 0.44, 0), Vector3(1.84, 0.14, 4.18), trim, false)
	b.box(at, Vector3(0, 0.48, 2.13), Vector3(1.86, 0.24, 0.14), bumper, false)
	b.box(at, Vector3(0, 0.48, -2.13), Vector3(1.86, 0.24, 0.14), bumper, false)
	# غطاء المحرك والمقصورة والسقف
	b.box(at, Vector3(0, 1.00, 1.24), Vector3(1.74, 0.10, 1.48), paint, false)
	b.box(at, Vector3(0, 1.66, -0.32), Vector3(1.66, 0.12, 2.04), paint, false)
	b.box(at, Vector3(0, 1.74, -0.32), Vector3(1.38, 0.05, 1.56), bumper, false) # حامل سقف
	# زجاج أمامي وخلفي وجانبي داكن عاكس
	b.box(at, Vector3(0, 1.32, 0.68), Vector3(1.56, 0.62, 0.08), glass, false)
	b.box(at, Vector3(0, 1.32, -1.32), Vector3(1.56, 0.58, 0.08), glass, false)
	for sx in [-0.82, 0.82]:
		b.box(at, Vector3(float(sx), 1.32, -0.32), Vector3(0.06, 0.54, 1.78), glass, false)
		b.box(at, Vector3(float(sx) * 1.18, 1.12, 0.56), Vector3(0.18, 0.12, 0.14), trim, false) # مرايا جانبية
	for x in [-0.78, 0.78]:
		for z in [-1.32, 0.68]:
			b.box(at, Vector3(float(x), 1.32, float(z)), Vector3(0.10, 0.68, 0.10), paint, false)
	# الشبك الأمامي واللوحات
	b.box(at, Vector3(0, 0.76, 2.13), Vector3(0.92, 0.24, 0.05), bumper, false)
	b.box(at, Vector3(0, 0.50, 2.21), Vector3(0.46, 0.14, 0.03), plate, false)
	b.box(at, Vector3(0, 0.56, -2.21), Vector3(0.46, 0.14, 0.03), plate, false)
	# السائق داخل المقصورة
	b.box(at, Vector3(0.38, 1.16, -0.10), Vector3(0.42, 0.36, 0.28), Color(0.88, 0.86, 0.80), false)
	b.sphere(at, Vector3(0.38, 1.48, -0.10), 0.15, 0.32, Color(0.72, 0.52, 0.38))
	# عجلات مستديرة نسبياً مع جنوط فضية
	for x in [-0.94, 0.94]:
		for z in [-1.32, 1.32]:
			b.sphere(at, Vector3(float(x), 0.37, float(z)), 0.36, 0.36, tire)
			b.box(at, Vector3(float(x) * 1.07, 0.37, float(z)), Vector3(0.08, 0.36, 0.36), rim, false)
	# أضواء أمامية دافئة وأضواء خلفية حمراء
	for x in [-0.64, 0.64]:
		b.box(at, Vector3(float(x), 0.82, 2.13), Vector3(0.34, 0.16, 0.05), Color(1.0, 0.96, 0.78), false)
		b.box(at, Vector3(float(x), 0.84, -2.13), Vector3(0.36, 0.16, 0.05), Color(0.68, 0.08, 0.08), false)

func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(global_position) > 240.0:
		return
	var goal: Vector3 = route[target_index]
	var to: Vector3 = goal - global_position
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
	if RoadBuilder.surface_offset(ahead.x, ahead.z) > 0.0 or RoadBuilder.surface_offset(global_position.x, global_position.z) > 0.0:
		wanted = minf(wanted, 3.5)
	var fwd: Vector3 = global_transform.basis.z
	var f: Vector3 = global_position + fwd * 1.35
	var r: Vector3 = global_position - fwd * 1.35
	var hf: float = RoadBuilder.surface_offset(f.x, f.z)
	var hr: float = RoadBuilder.surface_offset(r.x, r.z)
	_mesh.position.y = (hf + hr) * 0.75
	_mesh.rotation.x = -atan((hf - hr) * 1.6 / 2.7)
	_dust.emitting = _speed > 6.0
	_dust.color.a = 0.18
	if _brake_lights != null:
		_brake_lights.visible = _blocked or wanted < _speed - 1.2
	_speed = move_toward(_speed, wanted, (18.0 if _blocked else 4.0) * delta)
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
