class_name Fx
extends RefCounted
## مؤثرات الإطلاق بخامات ثابتة وعقد يُعاد استخدامها.
## إنشاء خامة جديدة مع كل طلقة يعيد تجهيز المظلِّل ويجمّد الأجهزة الضعيفة.

static var _materials: Dictionary = {}
static var _line: CylinderMesh = null
static var _ball: SphereMesh = null
static var _pool: Array = []

static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[color] = m
	return _materials[color]

static func _instance(parent: Node) -> MeshInstance3D:
	for i in range(_pool.size() - 1, -1, -1):
		if not is_instance_valid(_pool[i]):
			_pool.remove_at(i)
			continue
		var free_one: MeshInstance3D = _pool[i]
		if not free_one.visible and free_one.get_parent() == parent:
			free_one.visible = true
			return free_one
	var created := MeshInstance3D.new()
	created.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(created)
	if _pool.size() < 48:
		_pool.append(created)
	else:
		parent.get_tree().create_timer(0.5).timeout.connect(created.queue_free)
	return created

static func _show(node: MeshInstance3D, seconds: float) -> void:
	var stamp: int = int(node.get_meta("stamp", 0)) + 1
	node.set_meta("stamp", stamp)
	node.get_tree().create_timer(seconds).timeout.connect(func():
		if is_instance_valid(node) and int(node.get_meta("stamp", 0)) == stamp:
			node.visible = false)

static func tracer(tree: SceneTree, from: Vector3, to: Vector3) -> void:
	var parent: Node = tree.current_scene
	var length: float = from.distance_to(to)
	if parent == null or length < 0.8:
		return
	if _line == null:
		_line = CylinderMesh.new()
		_line.top_radius = 0.006
		_line.bottom_radius = 0.008
		_line.height = 1.0
		_line.radial_segments = 4
		_line.rings = 0
	var node := _instance(parent)
	node.mesh = _line
	node.material_override = material(Color(1.0, 0.82, 0.3))
	var direction: Vector3 = (to - from) / length
	var shown: float = minf(length, 30.0)
	var turn := Basis(Quaternion(Vector3.UP, direction))
	node.global_transform = Transform3D(turn * Basis.from_scale(Vector3(1.0, shown, 1.0)), from + direction * shown * 0.5)
	_show(node, 0.04)

static func puff(tree: SceneTree, at: Vector3, radius: float, color: Color, seconds: float) -> void:
	var parent: Node = tree.current_scene
	if parent == null:
		return
	if _ball == null:
		_ball = SphereMesh.new()
		_ball.radius = 1.0
		_ball.height = 2.0
		_ball.radial_segments = 8
		_ball.rings = 4
	var node := _instance(parent)
	node.mesh = _ball
	node.material_override = material(color)
	node.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * radius), at)
	_show(node, seconds)

# يجهّز المظلِّلات أثناء بداية المشهد بدلاً من أول طلقة
static func prewarm(tree: SceneTree, at: Vector3) -> void:
	tracer(tree, at, at + Vector3(1.5, 0.0, 0.0))
	puff(tree, at, 0.02, Color(1.0, 0.78, 0.25), 0.3)
	puff(tree, at, 0.02, Color(1.0, 0.55, 0.12, 0.75), 0.3)
