class_name Districts
extends Node3D
## أحياء جديدة في المساحات الفارغة: البلدة القديمة والسوق، الحي التجاري، الحي السكني، محطة الوقود.

const DIR := "res://assets/models/districts/"
const LandmarkKit := preload("res://scripts/world/landmarks.gd")

var _scenes: Dictionary = {}
var _batch: StaticBatch
var _detail: StaticBatch # أثاث وديكور يظهر من قريب
var build_complete := false
signal build_completed

func _ready() -> void:
	_batch = StaticBatch.new(self)
	# تفاصيل الديكور ليست ضرورية للتصادم أو مسار اللعب على الأجهزة الضعيفة.
	if not PerfOptimizer.is_low_end() and not GameState.is_multiplayer:
		_detail = StaticBatch.new(self)
	await get_tree().process_frame
	await _build_old_town()
	await _build_commercial(190.0)
	await _build_residential(-190.0)
	# 8 محطات بنزين مبنية بالكود على خطوط سفر اليمن الكبرى
	for gs in YemenWorld.GAS_STATIONS:
		await _build_gas_station(gs["pos"])
	# 8 قرى يمنية مبنية بالكود على خطوط السفر
	for v in YemenWorld.VILLAGES:
		await _build_village(v)
	_batch.commit(0.0)
	if _detail != null:
		_detail.commit(110.0, false)
	build_complete = true
	build_completed.emit()

func _place(model: String, pos: Vector3, yaw: float, scale_by: float, solid: String = "box", far: float = 200.0) -> Vector3:
	var path := DIR + model + ".glb"
	if not _scenes.has(model):
		if not ResourceLoader.exists(path):
			return Vector3.ZERO
		_scenes[model] = load(path)
	var inst := (_scenes[model] as PackedScene).instantiate() as Node3D
	var box := ModelUtils.compute_local_aabb(inst)
	var size := box.size * scale_by
	var center := box.get_center() * scale_by
	inst.scale = inst.scale * scale_by
	inst.position = inst.position * scale_by - Vector3(center.x, box.position.y * scale_by, center.z)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw
	add_child(holder)
	holder.add_child(inst)
	ModelUtils.set_view_range(inst, far)
	if solid == "box" or (solid == "mesh" and (PerfOptimizer.is_low_end() or GameState.is_multiplayer)):
		# على الهاتف الضعيف نستبدل تصادم المجسم المعقد بصندوق تقريبي خفيف.
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position.y = size.y * 0.5
		body.add_child(col)
		holder.add_child(body)
	elif solid == "mesh":
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).create_trimesh_collision()
	return size

# حجم المجسم عند ارتفاع مطلوب
func _scale_for(model: String, height: float) -> float:
	var path := DIR + model + ".glb"
	if not _scenes.has(model):
		if not ResourceLoader.exists(path):
			return 1.0
		_scenes[model] = load(path)
	var inst := (_scenes[model] as PackedScene).instantiate() as Node3D
	var box := ModelUtils.compute_local_aabb(inst)
	inst.free()
	return height / maxf(0.001, box.size.y)

# صف مبانٍ على جانب شارع شمالي-جنوبي، واجهاتها وأبوابها نحو الشارع، دون تداخل
func _row(street_x: float, side: float, z_from: float, z_to: float, list: Array, setback: float, gap: float) -> void:
	var z := z_from
	var i := 0
	while i < 40:
		var kind: String = list[i % list.size()]
		var size := TownBuilding.footprint(kind)
		if z + size.x > z_to:
			return
		var x := street_x + side * (setback + size.z * 0.5)
		_building(kind, Vector3(x, 0, z + size.x * 0.5), -90.0 * side)
		z += size.x + gap
		i += 1
		# إنشاء مبنى واحد في الإطار، بدلاً من بناء صف الحي بالكامل دفعة واحدة.
		await get_tree().process_frame

func _building(kind: String, pos: Vector3, yaw: float, architecture_style: String = "central_stone") -> void:
	TownBuilding.build(_batch, self, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), pos), kind, _detail, architecture_style)

func _build_old_town() -> void:
	# بوابة البلدة فوق الطريق الرئيسي
	# بوابة مبنية بالكود: الفتحة 13م فوق طريق عرضه 12م.
	LandmarkKit.gate(_batch, Transform3D(Basis.IDENTITY, Vector3(0, 0, 152)), 13.0, 2.8, 10.0, LandmarkKit.STONE)
	# برجا مراقبة بوابة البلدة القديمة مبنيان بالكود بدلاً من GLB
	for side in [-1.0, 1.0]:
		var tw_xf := Transform3D(Basis.IDENTITY, Vector3(side * 15.0, 0, 152))
		_batch.box(tw_xf, Vector3(0, 4.0, 0), Vector3(3.6, 8.0, 3.6), Color(0.80, 0.71, 0.56), true)
		_batch.box(tw_xf, Vector3(0, 8.4, 0), Vector3(4.1, 0.8, 4.1), Color(0.68, 0.59, 0.46), false)
		_batch.box(tw_xf, Vector3(0, 6.6, 1.85), Vector3(1.1, 0.9, 0.14), Color(0.18, 0.16, 0.14), false)
		await get_tree().process_frame
	# صفان من البيوت العربية على جانبي الطريق
	var houses := ["house_cube_1f", "house_dome", "house_cube_1f"]
	# تباعد أوسع بين المباني لسهولة حركة السيارات والمشاة ورؤية أوضح
	await _row(0.0, -1.0, 162.0, 182.0, houses, 14.5, 5.5)
	await _row(0.0, -1.0, 238.0, 292.0, houses, 14.5, 5.5)
	await _row(0.0, 1.0, 162.0, 292.0, ["house_dome", "house_cube_1f", "house_cube_1f"], 14.5, 6.0)
	await _row(32.0, 1.0, 170.0, 280.0, houses, 5.0, 7.5)
	# ساحة السوق غرب الطريق
	var mid := Vector3(-30, 0, 210)
	_place("fountain_tiled", mid, 0.0, 2.6)
	await get_tree().process_frame
	for i in range(5):
		var z := 192.0 + i * 9.0
		_place("stall_striped", Vector3(-15, 0, z), 90.0, 1.3, "box", 110.0)
		_place("stall_striped", Vector3(-48, 0, z), -90.0, 1.3, "box", 110.0)
		_place("jars_storage_set" if i % 2 == 0 else "crate_wood", Vector3(-15, 0, z + 3.2), 90.0, 1.1, "box", 70.0)
		_place("rug_red", Vector3(-19, 0.03, z), 90.0, 1.2, "", 60.0)
		_place("jar_large", Vector3(-46.5, 0, z + 3.0), 0.0, 1.1, "", 60.0)
		await get_tree().process_frame
	LandmarkKit.market(_batch, Transform3D(Basis.IDENTITY, Vector3(-30, 0, 190)), 0)
	await get_tree().process_frame
	LandmarkKit.market(_batch, Transform3D(Basis(Vector3.UP, PI), Vector3(-30, 0, 231)), 1)
	# صناديق فيزيائية تُدفع (الفردي والأجهزة القوية فقط لأنها غير متزامنة في LAN)
	if not GameState.is_multiplayer and not PerfOptimizer.is_low_end():
		for spot in [Vector3(-23.5, 0.5, 188), Vector3(-23.5, 0.5, 189.2), Vector3(-36.5, 0.5, 233)]:
			var crate := PhysicsCrate.new()
			crate.position = spot
			add_child(crate)
	for p in [Vector3(-22, 0, 202), Vector3(-38, 0, 202), Vector3(-22, 0, 218), Vector3(-38, 0, 218)]:
		_place("planter_stone", p, 0.0, 1.2, "box", 80.0)
		await get_tree().process_frame
	# نخيل على الرصيف وغسيل وخزانات ماء
	for i in range(9):
		var z := 160.0 + i * 16.0
		for side in [-1.0, 1.0]:
			_place("palm_date", Vector3(side * 10.2, 0, z), float(i * 47), 0.85, "", 180.0)
		await get_tree().process_frame
	for p in [Vector3(26, 0, 178), Vector3(26, 0, 224), Vector3(-30, 0, 250)]:
		_place("clothesline_roof", p, 90.0, 1.2, "", 80.0)
		_place("water_tank_roof", p + Vector3(0, 0, 8), 0.0, 1.2, "box", 90.0)
		_place("palm_young", p + Vector3(0, 0, -7), 0.0, 1.4, "", 90.0)
		await get_tree().process_frame
	# سور قديم في طرف البلدة
	for i in range(-5, 6):
		if absi(i) > 1:
			_place("rampart_low_straight", Vector3(i * 6.0, 0, 298), 180.0, 1.5, "box", 250.0)
			await get_tree().process_frame

# حارة صنعانية على جانبي الشارع (حلّت محل الأبراج المكتبية الحديثة)
func _build_commercial(x: float) -> void:
	for side in [-1.0, 1.0]:
		var z := -274.0
		var n := 0 if side < 0.0 else 3
		while true:
			var width := [7.0, 8.5, 6.5, 9.0][n % 4] as float
			if z + width > -100.0:
				break
			var face := Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(x + side * 12.0, 0, z + width * 0.5))
			SanaaHouse.build(_batch, _detail, face, width, 8.0, 3 + (n * 7) % 3, n)
			# زقاق بعد كل ثلاثة بيوت
			z += width + (3.5 if n % 3 == 2 else 0.4)
			n += 1
			await get_tree().process_frame

func _build_residential(x: float) -> void:
	await _row(x, 1.0, -274.0, -100.0, ["villa", "town_house", "villa", "apartments", "corner_shop"], 10.0, 5.0)
	await _row(x, -1.0, -274.0, -100.0, ["old_hotel", "villa", "hospital", "town_house", "shop_a"], 10.0, 5.0)
	for i in range(8):
		var z := -268.0 + i * 22.0
		_place("palm_date", Vector3(x - 7.6, 0, z), float(i * 61), 0.8, "", 180.0)
		_place("palm_date", Vector3(x + 7.6, 0, z + 11.0), float(i * 33), 0.8, "", 180.0)
		await get_tree().process_frame

func _car_scale(i: int) -> float:
	return _scale_for("parked_car" if i % 2 == 0 else "parked_suv", 1.5 if i % 2 == 0 else 1.75)

func _village_cluster_center(at: Vector3) -> Vector3:
	# نبحث عن أقرب مقطع طريق ثم نضع الكتلة العمرانية في الجهة المقابلة.
	# هذا يحافظ على ممر الطريق ولا يضع صف البيوت فوق وصلة القرية.
	var nearest := Vector3(at.x, at.y, at.z)
	var best_distance := INF
	var nearest_axis := 0
	for road in RoadBuilder.ROADS:
		var candidate: Vector3
		if int(road[0]) == 0:
			candidate = Vector3(float(road[1]), at.y, clampf(at.z, float(road[2]), float(road[3])))
		else:
			candidate = Vector3(clampf(at.x, float(road[2]), float(road[3])), at.y, float(road[1]))
		var distance := Vector2(candidate.x - at.x, candidate.z - at.z).length()
		if distance < best_distance:
			best_distance = distance
			nearest = candidate
			nearest_axis = int(road[0])
	var away := Vector3(at.x - nearest.x, 0.0, at.z - nearest.z)
	if away.length_squared() < 0.25:
		away = Vector3(1.0, 0.0, 0.0) if nearest_axis == 0 else Vector3(0.0, 0.0, 1.0)
	else:
		away = away.normalized()
	return at + away * 50.0

func _build_village(v: Dictionary) -> void:
	var at: Vector3 = v["pos"]
	var center := _village_cluster_center(at)
	var regional_style := str(v.get("architecture", "central_stone"))
	# خمس منازل متفاوتة، دكان، ومسجد قابل للدخول = سبعة مبانٍ في القرية الصغيرة.
	var layout := [
		["house_dome", Vector3(-17, 0, -17), 0.0],
		["house_cube_1f", Vector3(17, 0, -17), 0.0],
		["house_cube_1f", Vector3(-17, 0, 17), 180.0],
		["house_dome", Vector3(17, 0, 17), 180.0],
		["house_cube_1f", Vector3(0, 0, 35), 180.0],
		["shop_a", Vector3(0, 0, -35), 0.0]
	]
	for item in layout:
		_building(str(item[0]), center + item[1], float(item[2]), regional_style)
		await get_tree().process_frame
	var mosque := EnterableBuilding.new()
	mosque.kind = EnterableBuilding.Kind.MOSQUE
	mosque.floors = 1
	mosque.architecture_style = regional_style
	mosque.wall_color = Color(0.88, 0.83, 0.70) if regional_style in ["mountain_stone", "hadhrami_tower"] else Color(0.91, 0.88, 0.78)
	mosque.position = center + Vector3(0, 0.02, 0)
	add_child(mosque)
	# خزان ماء أرضي صغير للقرية، بعيد عن الطريق وخارج ممر المشاة.
	var tank_xf := Transform3D(Basis.IDENTITY, center + Vector3(-31, 0, 0))
	_batch.box(tank_xf, Vector3(0, 1.1, 0), Vector3(2.2, 2.2, 2.2), Color(0.55, 0.62, 0.63), false)
	_batch.box(tank_xf, Vector3(0, 2.25, 0), Vector3(2.35, 0.12, 2.35), Color(0.35, 0.40, 0.42), false)
	var lbl := Label3D.new()
	lbl.text = str(v["name"]) + "\n" + str(v.get("region", ""))
	lbl.position = center + Vector3(0, 10.5, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 76
	lbl.pixel_size = 0.011
	lbl.modulate = Color(0.82, 0.98, 0.84)
	add_child(lbl)

func _build_gas_station(at: Vector3) -> void:
	# مظلة المضخات
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.72, 0.16, 0.12)
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.82, 0.82, 0.80)
	_block(at + Vector3(0, 4.9, 0), Vector3(18, 0.6, 10), roof_mat, false)
	for x in [-8.0, 8.0]:
		for z in [-4.0, 4.0]:
			_block(at + Vector3(x, 2.3, z), Vector3(0.35, 4.6, 0.35), post_mat, true)
		await get_tree().process_frame
	# مضخات بنزين وجزيرة خرسانية ولوحة أسعار مبنية بالكود ضمن StaticBatch
	var xf_gs := Transform3D(Basis.IDENTITY, at)
	_batch.box(xf_gs, Vector3(0, 0.12, 0), Vector3(14.0, 0.24, 2.2), Color(0.45, 0.44, 0.42), true)
	for px in [-5.0, 0.0, 5.0]:
		_batch.box(xf_gs, Vector3(px, 1.05, 0), Vector3(0.75, 1.65, 0.55), Color(0.84, 0.84, 0.82), true)
		_batch.box(xf_gs, Vector3(px, 1.55, 0.30), Vector3(0.55, 0.34, 0.08), Color(0.14, 0.24, 0.30), false)
		_batch.box(xf_gs, Vector3(px, 0.45, 0.30), Vector3(0.58, 0.42, 0.08), Color(0.76, 0.16, 0.12), false)
		_batch.box(xf_gs, Vector3(px + 1.6, 0.28, -4.6), Vector3(0.28, 0.56, 0.28), Color(0.95, 0.42, 0.08), false)
	_batch.box(xf_gs, Vector3(8.5, 3.2, -5.0), Vector3(0.32, 6.4, 0.32), Color(0.26, 0.28, 0.32), true)
	_batch.box(xf_gs, Vector3(8.5, 5.8, -5.0), Vector3(2.2, 1.8, 0.30), Color(0.76, 0.16, 0.12), false)
	await get_tree().process_frame
	# المحل خلف المضخات بعيداً عن الطريق
	var back := -1.0 if (at.z < 0.0 and at.z > -100.0) or at.z == 654.0 or at.z == 1254.0 else 1.0
	_building("shop_a", at + Vector3(0, 0, 14.0 * back), 180.0 if back > 0.0 else 0.0)
	await get_tree().process_frame
	for x in [-6.0, -4.2]:
		_place("drinks_cooler", at + Vector3(x, 0, 8.6 * back), 180.0 if back > 0.0 else 0.0, 1.0, "box", 70.0)
		await get_tree().process_frame

func _block(pos: Vector3, size: Vector3, mat: Material, solid: bool) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = 200.0
	add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
