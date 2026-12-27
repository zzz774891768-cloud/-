class_name Districts
extends Node3D
## أحياء جديدة في المساحات الفارغة: البلدة القديمة والسوق، الحي التجاري، الحي السكني، محطة الوقود.

const DIR := "res://assets/models/districts/"

var _scenes: Dictionary = {}

func _ready() -> void:
	_build_old_town()
	_build_commercial(190.0)
	_build_residential(-190.0)
	_build_gas_station(Vector3(175, 0, 24))

# يضع مجسماً بحيث يكون مركزه عند pos وأسفله على الأرض
# solid: "box" صندوق تصادم، "mesh" تصادم بشكل المجسم، "" بدون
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
	if solid == "box":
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

func _footprint(model: String, scale_by: float) -> Vector3:
	var inst := (_scenes[model] as PackedScene).instantiate() as Node3D
	var box := ModelUtils.compute_local_aabb(inst)
	inst.free()
	return box.size * scale_by

# صف مبانٍ على جانب شارع شمالي-جنوبي، واجهاتها نحو الشارع، دون تداخل
func _row(street_x: float, side: float, z_from: float, z_to: float, list: Array, setback: float, gap: float, solid: String = "box") -> void:
	var z := z_from
	var i := 0
	while i < 40:
		var item: Array = list[i % list.size()]
		var model: String = item[0]
		var s := _scale_for(model, float(item[1]))
		if not _scenes.has(model):
			return
		var size := _footprint(model, s)
		# الدكان واجهته على الجانب لا على الأمام
		var turn := 0.0
		if model == "corner_shop":
			turn = -90.0
			size = Vector3(size.z, size.y, size.x)
		if z + size.x > z_to:
			return
		var x := street_x + side * (setback + size.z * 0.5)
		var kind := "mesh" if model == "villa" else solid
		_place(model, Vector3(x, 0, z + size.x * 0.5), -90.0 * side + turn, s, kind, 320.0)
		z += size.x + gap
		i += 1

func _build_old_town() -> void:
	# بوابة البلدة فوق الطريق الرئيسي
	_place("alley_arch_simple", Vector3(0, 0, 152), 0.0, 4.6, "mesh", 320.0)
	for side in [-1.0, 1.0]:
		_place("watchtower_small", Vector3(side * 15.0, 0, 152), 0.0, 1.6, "box", 320.0)
	# صفان من البيوت العربية على جانبي الطريق
	var houses := [["house_cube_1f", 5.6], ["house_dome", 7.6], ["house_cube_1f", 5.0]]
	_row(0.0, -1.0, 162.0, 182.0, houses, 13.0, 2.5)
	_row(0.0, -1.0, 238.0, 292.0, houses, 13.0, 2.5)
	_row(0.0, 1.0, 162.0, 292.0, [["house_dome", 7.0], ["house_cube_1f", 5.4], ["house_cube_1f", 6.2]], 13.0, 3.0)
	_row(30.0, 1.0, 170.0, 280.0, houses, 4.0, 6.0)
	# ساحة السوق غرب الطريق
	var mid := Vector3(-30, 0, 210)
	_place("fountain_tiled", mid, 0.0, 2.6)
	for i in range(5):
		var z := 192.0 + i * 9.0
		_place("stall_striped", Vector3(-15, 0, z), 90.0, 1.3, "box", 110.0)
		_place("stall_striped", Vector3(-48, 0, z), -90.0, 1.3, "box", 110.0)
		_place("jars_storage_set" if i % 2 == 0 else "crate_wood", Vector3(-15, 0, z + 3.2), 90.0, 1.1, "box", 70.0)
		_place("rug_red", Vector3(-19, 0.03, z), 90.0, 1.2, "", 60.0)
		_place("jar_large", Vector3(-46.5, 0, z + 3.0), 0.0, 1.1, "", 60.0)
	_place("village_market", Vector3(-30, 0, 190), 0.0, 6.0, "mesh", 140.0)
	_place("village_market", Vector3(-30, 0, 231), 180.0, 6.0, "mesh", 140.0)
	for p in [Vector3(-22, 0, 202), Vector3(-38, 0, 202), Vector3(-22, 0, 218), Vector3(-38, 0, 218)]:
		_place("planter_stone", p, 0.0, 1.2, "box", 80.0)
	# نخيل على الرصيف وغسيل وخزانات ماء
	for i in range(9):
		var z := 160.0 + i * 16.0
		for side in [-1.0, 1.0]:
			_place("palm_date", Vector3(side * 10.2, 0, z), float(i * 47), 0.85, "", 180.0)
	for p in [Vector3(26, 0, 178), Vector3(26, 0, 224), Vector3(-30, 0, 250)]:
		_place("clothesline_roof", p, 90.0, 1.2, "", 80.0)
		_place("water_tank_roof", p + Vector3(0, 0, 8), 0.0, 1.2, "box", 90.0)
		_place("palm_young", p + Vector3(0, 0, -7), 0.0, 1.4, "", 90.0)
	# سور قديم في طرف البلدة
	for i in range(-5, 6):
		if absi(i) > 1:
			_place("rampart_low_straight", Vector3(i * 6.0, 0, 298), 180.0, 1.5, "box", 250.0)

func _build_commercial(x: float) -> void:
	_row(x, -1.0, -274.0, -100.0, [["office_a", 16.0], ["tower_a", 38.0], ["shop_a", 7.0], ["office_b", 15.0], ["slim_a", 24.0], ["corner_shop", 7.0], ["tower_c", 30.0]], 10.0, 4.0)
	_row(x, 1.0, -274.0, -100.0, [["tower_b", 32.0], ["office_c", 18.0], ["shop_b", 9.0], ["tower_tall", 55.0], ["office_d", 13.0], ["block_a", 12.0], ["tower_d", 36.0]], 10.0, 4.0)
	for i in range(6):
		var z := -262.0 + i * 30.0
		_place("parked_car" if i % 2 == 0 else "parked_suv", Vector3(x - 7.4, 0, z), 0.0, _car_scale(i), "box", 100.0)

func _build_residential(x: float) -> void:
	_row(x, 1.0, -274.0, -100.0, [["villa", 8.0], ["town_house", 11.0], ["villa", 8.0], ["apartments", 20.0], ["corner_shop", 6.5]], 10.0, 5.0)
	_row(x, -1.0, -274.0, -100.0, [["old_hotel", 14.0], ["villa", 8.0], ["hospital", 15.0], ["town_house", 11.0], ["shop_a", 7.0]], 10.0, 5.0)
	for i in range(8):
		var z := -268.0 + i * 22.0
		_place("palm_date", Vector3(x - 7.6, 0, z), float(i * 61), 0.8, "", 180.0)
		_place("palm_date", Vector3(x + 7.6, 0, z + 11.0), float(i * 33), 0.8, "", 180.0)

func _car_scale(i: int) -> float:
	return _scale_for("parked_car" if i % 2 == 0 else "parked_suv", 1.5 if i % 2 == 0 else 1.75)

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
	for x in [-5.0, 0.0, 5.0]:
		_place("fuel_pump_old", at + Vector3(x, 0, 0), 0.0, 1.0, "box", 90.0)
		_place("traffic_cone", at + Vector3(x + 1.6, 0, -4.6), 0.0, 1.0, "", 60.0)
	var s := _scale_for("shop_a", 6.0)
	_place("shop_a", at + Vector3(0, 0, 14), 180.0, s, "box", 250.0)
	for x in [-6.0, -4.2]:
		_place("drinks_cooler", at + Vector3(x, 0, 9.0), 180.0, 1.0, "box", 70.0)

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
