class_name City
extends Node3D
## مدينة تنمو على 4 مستويات: 8 ثم 12 ثم 18 ثم 24 مبنى.

const HALL_OFFSET := Vector3(12.5, 0, 11.5)
const LandmarkKit := preload("res://scripts/world/landmarks.gd")
# توزيع الأنواع: الأقرب للمركز محلات ومسجد، ثم بيوت ومدرسة
const MIX := [3, 0, 5, 1, 4, 6, 2, 0, 1, 7, 2, 0, 5, 1, 3, 2]

var city_id := ""
var city_name := ""
var architecture_style := "central_stone"
var tint := Color.WHITE
var _growth: Node3D
var _mats: Dictionary = {}
var _grid: AStarGrid2D
var _pending: Array = [] # مبانٍ تنتظر البناء
var _build_timer := 0.0
var _welcomed := false

const CELL := 2.0

func _ready() -> void:
	_build_hall()
	var marker := Node3D.new()
	marker.position = HALL_OFFSET + Vector3(0, 0, -3)
	marker.add_to_group("city_hall")
	marker.set_meta("city", self)
	add_child(marker)
	# بوابة المدينة على الطريق المؤدي إلى المركز
	var dir := -position.normalized()
	# البوابة على أحد شارعَي المدينة لا بشكل مائل
	dir = Vector3(signf(dir.x), 0, 0) if absf(dir.x) > absf(dir.z) else Vector3(0, 0, signf(dir.z))
	var side := Vector3(-dir.z, 0, dir.x).abs()
	var at := dir * 116.0
	for s in [-1.0, 1.0]:
		_box(self, at + side * (8.0 * s) + Vector3(0, 4, 0), Vector3(2, 8, 2), tint, true)
	_box(self, at + Vector3(0, 8.6, 0), side * 16.0 + Vector3(2, 1.4, 2), tint.darkened(0.35), false)
	var sign_label := Label3D.new()
	var yinfo := YemenWorld.get_city_by_id(city_id)
	sign_label.text = city_name + ("\n" + str(yinfo.get("region", "")) if not yinfo.is_empty() else "")
	sign_label.position = at + Vector3(0, 10.4, 0)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.font_size = 128
	sign_label.pixel_size = 0.014
	add_child(sign_label)
	rebuild()
	if GameState.is_multiplayer:
		_spawn_multiplayer_city_loot()
	var market := Market.new()
	market.position = Vector3(11.0, 0.0, -10.0)
	add_child(market)
	var park := Park.new()
	park.position = Vector3(-13.0, 0.0, -13.0)
	add_child(park)

# دار البلدية: قاعة مفتوحة بمدخل عريض ذي أعمدة
func _build_hall() -> void:
	var batch := StaticBatch.new(self)
	var at := Transform3D(Basis.IDENTITY, HALL_OFFSET + Vector3(0, 0, 2))
	var trim := tint.darkened(0.4)
	var stone := Color(0.92, 0.90, 0.84)
	batch.box(at, Vector3(0, 0.03, 0), Vector3(9, 0.04, 6), Color(0.60, 0.52, 0.45), false)
	batch.box(at, Vector3(0, 2, 2.85), Vector3(9, 4, 0.3), tint)
	for s in [-1.0, 1.0]:
		batch.box(at, Vector3(4.35 * s, 2, 0), Vector3(0.3, 4, 5.4), tint)
		batch.box(at, Vector3(3.15 * s, 2, -2.85), Vector3(2.7, 4, 0.3), tint)
	batch.box(at, Vector3(0, 3.5, -2.85), Vector3(3.6, 1.0, 0.3), tint)
	batch.box(at, Vector3(0, 4.3, 0), Vector3(10, 0.6, 6.6), trim)
	for x in [-3.5, -2.0, 2.0, 3.5]:
		batch.box(at, Vector3(x, 2, -3.5), Vector3(0.4, 4, 0.4), stone)
	batch.box(at, Vector3(0, 0.55, 1.8), Vector3(3.2, 1.1, 0.8), Color(0.45, 0.29, 0.16))
	for s in [-1.0, 1.0]:
		batch.box(at, Vector3(3.6 * s, 0.3, 0.2), Vector3(0.7, 0.6, 2.6), Color(0.45, 0.29, 0.16))
	batch.commit(0.0)

func rebuild() -> void:
	if _growth:
		_growth.queue_free()
	_growth = Node3D.new()
	add_child(_growth)
	var lv := Progress.city_level(city_id)
	var slots := _slots()
	var counts := [24, 34, 48, 64]
	_pending.clear()
	for i in range(counts[lv]):
		_pending.append([i, slots[i], lv])
	if lv >= 1:
		for x in [-9.0, 9.0]:
			for z in [-68.0, -48.0, -24.0, 24.0, 48.0, 68.0]:
				_box(_growth, Vector3(x, 2.5, z), Vector3(0.25, 5, 0.25), Color(0.2, 0.2, 0.22), true)
				_box(_growth, Vector3(x, 5.1, z), Vector3(0.9, 0.3, 0.9), Color(1.0, 0.88, 0.5), false, true)
	if lv >= 2:
		_box(_growth, Vector3(-13, 0.4, 13), Vector3(7, 0.8, 7), Color(0.75, 0.73, 0.68), true)
		_box(_growth, Vector3(-13, 0.85, 13), Vector3(6, 0.1, 6), Color(0.25, 0.6, 0.9), false)
		_box(_growth, Vector3(-13, 2.0, 13), Vector3(0.6, 2.4, 0.6), Color(0.85, 0.83, 0.78), false)
		for p in []:
			_model("res://assets/models/props/palm_tree.glb", p, 6.5)
	if lv >= 3:
		_model("res://assets/models/apoc/water_tower.glb", Vector3(-86, 0, -14), 16.0)
		var batch := StaticBatch.new(_growth)
		batch.CHUNK_OVERRIDE = 1.0
		LandmarkKit.tower(batch, Transform3D.IDENTITY, Vector3(86, 0, 14), 6.0, 14.0, tint)
		batch.commit(420.0)
	_build_grid(counts[lv], lv)
	var label := Label3D.new()
	label.text = "%s — المستوى %d" % [city_name, lv]
	label.position = HALL_OFFSET + Vector3(0, 7, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 96
	label.pixel_size = 0.012
	_growth.add_child(label)

# توزيع البناء على الإطارات يمنع تجمّد بداية المعركة
func _process(delta: float) -> void:
	if not _welcomed:
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_to(global_position) < 95.0:
			_welcomed = true
			var yinfo := YemenWorld.get_city_by_id(city_id)
			if not yinfo.is_empty():
				GameState.show_toast(str(yinfo.get("greeting", city_name)) + " — " + str(yinfo.get("custom", "")))
	if _pending.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(global_position) > 270.0:
		return
	_build_timer -= delta
	if _build_timer > 0.0:
		return
	var next: Array = _pending.pop_front()
	CrashTrace.mark("بناء %s: مبنى %d (متبقٍ %d)" % [city_name, int(next[0]) + 1, _pending.size()])
	_building(next[0], next[1], next[2])
	if _pending.is_empty():
		CrashTrace.mark("اكتمل بناء %s" % city_name)
	# على الهواتف القديمة نباعد إنشاء المباني لأن كل مبنى يضيف شبكة ورسومات وتصادمات.
	_build_timer = 0.3 if PerfOptimizer.is_low_end() else (0.08 if GameState.is_multiplayer else 0.025)


func _spawn_multiplayer_city_loot() -> void:
	# الغنائم لا تعتمد على قرب كاميرا المضيف من المدينة؛ يجب أن تكون كائنات الالتقاط موجودة
	# على المضيف والعملاء حتى يستطيع أي لاعب التقاطها من أي مدينة.
	var lv := Progress.city_level(city_id)
	var counts := [24, 34, 48, 64]
	var slots := _slots()
	var city_slot := int({"north": 0, "east": 1, "west": 2}.get(city_id, 3))
	for i in range(counts[lv]):
		if i % 3 != 0:
			continue
		var kind: String = str(["cash", "ammo", "medkit", "armor"][int(i / 3.0) % 4])
		var building_kind := int(MIX[i % MIX.size()])
		var floors := 2
		if building_kind == EnterableBuilding.Kind.MOSQUE:
			floors = 1
		elif building_kind <= EnterableBuilding.Kind.HOUSE_C and (i % 2 == 1 or (lv >= 2 and i % 3 == 0)):
			floors = 3
		var slot: Vector2 = slots[i]
		var side_x := 2.0 if slot.y < 0.0 else -2.0
		var loot := PickupItem.new()
		loot.kind = kind
		loot.respawn_delay = 60.0
		loot.net_id = 200000 + city_slot * 100 + i
		loot.set_meta("net_id", loot.net_id)
		loot.position = Vector3(slot.x + side_x, 0.02 + (floors - 1) * EnterableBuilding.FLOOR_H + 0.6, slot.y)
		add_child(loot)

# مواقع كل المباني حتى قبل إنشائها (للخريطة)
func footprints() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var slots := _slots()
	var counts := [24, 34, 48, 64]
	for i in range(int(counts[Progress.city_level(city_id)])):
		var slot: Vector2 = slots[i]
		out.append(global_position + Vector3(slot.x, 0.0, slot.y))
	return out

# 36 قطعة أرض مرتبة من الأقرب إلى المركز
func _slots() -> Array:
	var out := []
	for x in [-96.0, -72.0, -48.0, -24.0, 24.0, 48.0, 72.0, 96.0]:
		for z in [-96.0, -72.0, -48.0, -24.0, 24.0, 48.0, 72.0, 96.0]:
			out.append(Vector2(x, z))
	out.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
	return out

func _building(i: int, s: Vector2, lv: int) -> void:
	var b := EnterableBuilding.new()
	b.kind = MIX[i % MIX.size()]
	b.floors = 2
	if b.kind == EnterableBuilding.Kind.MOSQUE:
		b.floors = 1
	elif b.kind <= EnterableBuilding.Kind.HOUSE_C and (i % 2 == 1 or (lv >= 2 and i % 3 == 0)):
		b.floors = 3
	b.style = i
	b.architecture_style = architecture_style
	b.wall_color = tint.lerp(Color(0.9, 0.86, 0.78), float(i % 4) * 0.25)
	b.position = Vector3(s.x, 0.02, s.y)
	# الباب يواجه الطريق الأوسط
	b.rotation.y = 0.0 if s.y < 0 else PI
	_growth.add_child(b)
	if i % 3 == 0 and not GameState.is_multiplayer:
		var loot := PickupItem.new()
		loot.kind = ["cash", "ammo", "medkit", "armor"][int(i / 3.0) % 4]
		loot.respawn_delay = 60.0
		loot.position = b.transform * Vector3(2.0, (b.floors - 1) * EnterableBuilding.FLOOR_H + 0.6, 0)
		_growth.add_child(loot)

# شبكة ملاحة للطابق الأرضي: المباني عوائق
func _build_grid(count: int, lv: int) -> void:
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(-56, -56, 113, 113)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var slots := _slots()
	for i in range(count):
		_block_area(slots[i], Vector2(7.6, 7.6))
	_block_area(Vector2(11.0, -12.3), Vector2(1.0, 4.2))
	_block_area(Vector2(-13.0, -13.0), Vector2(1.0, 1.0))
	_block_area(Vector2(HALL_OFFSET.x, HALL_OFFSET.z + 2), Vector2(5.0, 3.6))
	if lv >= 2:
		_block_area(Vector2(-13, 13), Vector2(4.0, 4.0))

func _block_area(center: Vector2, half: Vector2) -> void:
	for x in range(ceili((center.x - half.x) / CELL), floori((center.x + half.x) / CELL) + 1):
		for y in range(ceili((center.y - half.y) / CELL), floori((center.y + half.y) / CELL) + 1):
			_grid.set_point_solid(Vector2i(x, y), true)

func _cell(local: Vector3) -> Vector2i:
	var id := Vector2i(roundi(local.x / CELL), roundi(local.z / CELL)).clamp(Vector2i(-42, -42), Vector2i(42, 42))
	if not _grid.is_point_solid(id):
		return id
	for r in range(1, 7):
		for off in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
			var n: Vector2i = id + off
			if _grid.is_in_boundsv(n) and not _grid.is_point_solid(n):
				return n
	return id

func _building_at(p: Vector3) -> EnterableBuilding:
	for n in get_tree().get_nodes_in_group("enterable"):
		var b := n as EnterableBuilding
		if b and not b.is_queued_for_deletion() and is_ancestor_of(b):
			var l := b.to_local(p)
			if absf(l.x) < 7.0 and absf(l.z) < 7.0:
				return b
	return null

# مسار بإحداثيات عالمية، مع المرور بالباب والدرج عند الحاجة
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := _building_at(from)
	var b := _building_at(to)
	var start := from
	var goal := to
	if a != null and a == b:
		if absf(from.y - to.y) > 1.5:
			var p := a.patrol_path()
			if to.y > from.y:
				out.append_array([p[2], p[3]])
			else:
				out.append_array([p[3], p[2]])
		out.append(to)
		return out
	if a != null:
		var p := a.patrol_path()
		if from.y > 1.5:
			out.append_array([p[3], p[2]])
		out.append_array([p[1], p[0]])
		start = p[0]
	if b != null:
		goal = b.patrol_path()[0]
	for v in _grid.get_point_path(_cell(to_local(start)), _cell(to_local(goal))):
		out.append(to_global(Vector3(v.x, 0, v.y)))
	if b != null:
		var p := b.patrol_path()
		out.append_array([p[0], p[1]])
		if to.y > 2.0:
			out.append_array([p[2], p[3]])
	out.append(to)
	return out

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid: bool, glow: bool = false) -> void:
	var key := color.to_html() + str(glow)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = glow
		m.emission = color
		_mats[key] = m
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _mats[key]
	mesh.position = pos
	mesh.visibility_range_end = 420.0
	parent.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.position = pos
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		parent.add_child(body)

func _model(path: String, pos: Vector3, height: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.position = pos
	ModelUtils.fit_to_height(inst, height, true)
	_growth.add_child(inst)
