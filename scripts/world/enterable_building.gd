class_name EnterableBuilding
extends Node3D
## مبنى يُدخل: باب ونوافذ مفتوحة وطوابق ومنحدرات درج إلى السطح.
## تُدمج الأشكال المتشابهة في مجسم واحد لكل لون حفاظاً على الأداء.

const FLOOR_H := 3.2
const HALF := 7.0

var floors := 2
var style := 0
var wall_color := Color(0.8, 0.7, 0.6)
var _tools: Dictionary = {}
var _body: StaticBody3D

# نقاط الدورية بالإحداثيات العالمية: الباب ثم أسفل الدرج ثم أعلاه
func patrol_path() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in [Vector3(0, 0, 9.0), Vector3(0, 0, 5.2), Vector3(-5.6, 0, 4.8), Vector3(-5.6, FLOOR_H, -4.2), Vector3(0, FLOOR_H, -3.0)]:
		out.append(global_transform * p)
	return out

func _ready() -> void:
	add_to_group("enterable")
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	add_child(_body)
	var trim := wall_color.darkened(0.4)
	var slab := Color(0.55, 0.52, 0.48)
	for f in range(floors):
		var y := f * FLOOR_H
		_facade(y, Vector3.BACK, f == 0)
		_facade(y, Vector3.FORWARD, false)
		_facade(y, Vector3.LEFT, false)
		_facade(y, Vector3.RIGHT, false)
		_flight(y)
		_floor_with_hole(y + FLOOR_H, slab)
		# حزام بارز بين الطوابق
		for s in [-1.0, 1.0]:
			_box(Vector3(0, y + FLOOR_H - 0.1, 7.12 * s), Vector3(14.6, 0.2, 0.25), trim, false)
			_box(Vector3(7.12 * s, y + FLOOR_H - 0.1, 0), Vector3(0.25, 0.2, 14.6), trim, false)
		_furnish(y, f)
	var roof := floors * FLOOR_H
	for s in [-1.0, 1.0]:
		_box(Vector3(0, roof + 0.5, 6.8 * s), Vector3(14, 1.0, 0.4), trim, true)
		_box(Vector3(6.8 * s, roof + 0.5, 0), Vector3(0.4, 1.0, 13.2), trim, true)
	# مظلة الباب
	_box(Vector3(0, 2.95, 7.7), Vector3(3.6, 0.15, 1.4), Color.from_hsv(style * 0.21, 0.55, 0.6), false)
	if style % 2 == 0:
		_box(Vector3(3.5, roof + 0.9, -3.5), Vector3(2.6, 1.8, 2.6), trim, true)
	_commit()

# واجهة واحدة: جدار سفلي وعتب علوي ودعامات، والفراغ بينها نوافذ
func _facade(y: float, side: Vector3, door: bool) -> void:
	var spans := [[-7.0, -1.3], [1.3, 7.0]] if door else [[-7.0, 7.0]]
	for sp in spans:
		var a: float = sp[0]
		var b: float = sp[1]
		var mid := (a + b) * 0.5
		var w := b - a
		_wall_part(side, mid, y + 0.5, w, 1.0, wall_color)
		_wall_part(side, mid, y + 2.8, w, 0.8, wall_color)
		var count := int(ceil(w / 3.5))
		for i in range(count + 1):
			var x := clampf(a + w * i / count, a + 0.4, b - 0.4)
			_wall_part(side, x, y + 1.7, 0.8, 1.4, wall_color.lightened(0.1))
	if door:
		_wall_part(side, 0.0, y + 2.95, 2.6, 0.5, wall_color)

func _wall_part(side: Vector3, along: float, y: float, w: float, h: float, color: Color) -> void:
	if absf(side.z) > 0.5:
		_box(Vector3(along, y, side.z * 6.8), Vector3(w, h, 0.4), color, true)
	else:
		_box(Vector3(side.x * 6.8, y, along), Vector3(0.4, h, w), color, true)

# درج: درجات للشكل ومنحدر خفي للتصادم (أسهل للاعب والروبوت)
func _flight(y: float) -> void:
	for i in range(11):
		var h := FLOOR_H / 11.0
		_box(Vector3(-5.6, y + h * (i + 0.5), 3.2 - i * 0.6), Vector3(2.0, h, 0.6), Color(0.45, 0.4, 0.36), false)
	var length := Vector2(6.6, FLOOR_H).length()
	var angle := atan2(FLOOR_H, 6.6)
	var cs := _collider(Vector3(-5.6, y + FLOOR_H * 0.5 - 0.1 / cos(angle), 0.2), Vector3(2.0, 0.2, length))
	cs.rotation.x = angle

func _floor_with_hole(y: float, color: Color) -> void:
	_box(Vector3(1.0, y - 0.1, 0), Vector3(11.2, 0.2, 13.2), color, true)
	_box(Vector3(-5.6, y - 0.1, -4.85), Vector3(2.0, 0.2, 3.5), color, true)
	_box(Vector3(-5.6, y - 0.1, 5.05), Vector3(2.0, 0.2, 3.1), color, true)

func _furnish(y: float, f: int) -> void:
	var sets := [["table_round", "chair"], ["couch", "shelf"], ["bed_single", "shelf"]]
	var pick: Array = sets[(f + style) % sets.size()]
	var spots := [Vector3(3.5, y, -3.5), Vector3(4.8, y, 3.2)]
	for i in range(2):
		var path := "res://assets/models/furniture/%s.glb" % pick[i]
		if ResourceLoader.exists(path):
			var inst := (load(path) as PackedScene).instantiate() as Node3D
			inst.position = spots[i]
			ModelUtils.fit_to_max_dim(inst, 2.0, false, true)
			add_child(inst)
			_collider(spots[i] + Vector3(0, 0.45, 0), Vector3(1.4, 0.9, 1.0))

func _collider(pos: Vector3, size: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	_body.add_child(cs)
	return cs

func _box(pos: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var key := color.to_html()
	if not _tools.has(key):
		var st := SurfaceTool.new()
		_tools[key] = [st, color]
	var bm := BoxMesh.new()
	bm.size = size
	(_tools[key][0] as SurfaceTool).append_from(bm, 0, Transform3D(Basis.IDENTITY, pos))
	if solid:
		_collider(pos, size)

func _commit() -> void:
	for key in _tools:
		var mi := MeshInstance3D.new()
		mi.mesh = (_tools[key][0] as SurfaceTool).commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = _tools[key][1]
		mi.material_override = m
		mi.visibility_range_end = 420.0
		add_child(mi)
	_tools.clear()
