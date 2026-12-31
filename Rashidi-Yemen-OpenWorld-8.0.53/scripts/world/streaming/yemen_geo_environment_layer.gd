class_name YemenGeoEnvironmentLayer
extends Node3D
## طبقة بيئية ثلاثية الأبعاد قابلة للاستكشاف للبحار والسواحل والجزر والبراكين والعقبات والأودية والقمم.
## تبني فقط المعالم القريبة من اللاعب وتزيل البعيد منها للحفاظ على الأداء على الهواتف الضعيفة.

const CATALOG := preload("res://scripts/world/streaming/yemen_geo_features_catalog.gd")

const REBUILD_MOVE_THRESHOLD_M := 250.0
const UPDATE_INTERVAL_LOW := 0.85
const UPDATE_INTERVAL_HIGH := 0.45

var _last_center_xy := Vector2(1e12, 1e12)
var _timer := 0.0
var _active_nodes: Dictionary = {} # feature_id -> Node3D
var _sea_mat: StandardMaterial3D
var _sand_mat: StandardMaterial3D
var _wadi_mat: StandardMaterial3D
var _basalt_mat: StandardMaterial3D
var _crater_mat: StandardMaterial3D
var _stone_mat: StandardMaterial3D
var _lava_mat: StandardMaterial3D
var _foam_mat: StandardMaterial3D
var _wave_time: float = 0.0
var _water_meshes: Array[MeshInstance3D] = []
var _lava_lights: Array[OmniLight3D] = []
var _water_zones: Array[Dictionary] = [] # {x, y, radius, surface_y}
var _active_counts: Dictionary = {
	"coastlines": 0,
	"marine": 0,
	"volcanoes": 0,
	"mountain_passes": 0,
	"wadis": 0,
	"peaks": 0,
}

func _ready() -> void:
	_init_materials()

func _init_materials() -> void:
	_sea_mat = StandardMaterial3D.new()
	_sea_mat.albedo_color = Color(0.05, 0.28, 0.42, 0.90)
	_sea_mat.roughness = 0.22
	_sea_mat.metallic = 0.10
	_sea_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sea_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_sand_mat = StandardMaterial3D.new()
	_sand_mat.albedo_color = Color(0.76, 0.67, 0.49)
	_sand_mat.roughness = 0.92
	_sand_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_wadi_mat = StandardMaterial3D.new()
	_wadi_mat.albedo_color = Color(0.55, 0.46, 0.34)
	_wadi_mat.roughness = 0.90
	_wadi_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_basalt_mat = StandardMaterial3D.new()
	_basalt_mat.albedo_color = Color(0.18, 0.16, 0.15)
	_basalt_mat.roughness = 0.94

	_crater_mat = StandardMaterial3D.new()
	_crater_mat.albedo_color = Color(0.42, 0.20, 0.12)
	_crater_mat.roughness = 0.88

	_stone_mat = StandardMaterial3D.new()
	_stone_mat.albedo_color = Color(0.52, 0.45, 0.36)
	_stone_mat.roughness = 0.95

	_lava_mat = StandardMaterial3D.new()
	_lava_mat.albedo_color = Color(1.0, 0.28, 0.05)
	_lava_mat.emission_enabled = true
	_lava_mat.emission = Color(1.0, 0.36, 0.06)
	_lava_mat.emission_energy_multiplier = 2.6
	_lava_mat.roughness = 0.45

	_foam_mat = StandardMaterial3D.new()
	_foam_mat.albedo_color = Color(0.88, 0.96, 1.0, 0.55)
	_foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foam_mat.roughness = 0.35

func _process(delta: float) -> void:
	_wave_time += delta
	var wave_offset: float = sin(_wave_time * 1.8) * 0.14
	for i in range(_water_meshes.size() - 1, -1, -1):
		var wm: MeshInstance3D = _water_meshes[i]
		if not is_instance_valid(wm):
			_water_meshes.remove_at(i)
			continue
		wm.position.y = wave_offset
	for j in range(_lava_lights.size() - 1, -1, -1):
		var lt: OmniLight3D = _lava_lights[j]
		if not is_instance_valid(lt):
			_lava_lights.remove_at(j)
			continue
		lt.light_energy = 2.6 + sin(_wave_time * 6.5 + float(j)) * 0.8

func get_water_surface_at(local_pos: Vector3) -> float:
	for z in _water_zones:
		var cx: float = float(z.get("lx", 0.0))
		var cz: float = float(z.get("lz", 0.0))
		var rad: float = float(z.get("radius", 0.0))
		var dx: float = local_pos.x - cx
		var dz: float = local_pos.z - cz
		if dx * dx + dz * dz <= rad * rad:
			return float(z.get("surface_y", 0.0)) + sin(_wave_time * 1.8) * 0.14
	return -9999.0

func get_active_counts() -> Dictionary:
	return _active_counts.duplicate()

func apply_origin_shift(shift: Vector3) -> void:
	for node_variant in _active_nodes.values():
		var node := node_variant as Node3D
		if is_instance_valid(node):
			node.position -= shift
	for z in _water_zones:
		z["lx"] = float(z.get("lx", 0.0)) - shift.x
		z["lz"] = float(z.get("lz", 0.0)) - shift.z

func update_for_world_xy(world_xy: Vector2, world_offset: Vector2, streamer: Node, delta: float, force: bool = false) -> void:
	_timer -= delta
	if not force and _timer > 0.0:
		return
	var low := PerfOptimizer.is_low_end()
	_timer = UPDATE_INTERVAL_LOW if low else UPDATE_INTERVAL_HIGH
	if not force and world_xy.distance_to(_last_center_xy) < REBUILD_MOVE_THRESHOLD_M:
		return
	_last_center_xy = world_xy
	var radius_m := 6500.0 if low else 12000.0
	var max_items := 28 if low else 64
	var found := CATALOG.get_features_near(world_xy, radius_m, not low)
	var keep: Dictionary = {}
	var built := 0

	built = _sync_polylines(found.get("coastlines", []), "coastline", world_offset, streamer, keep, built, max_items)
	built = _sync_polylines(found.get("wadis", []), "wadi", world_offset, streamer, keep, built, max_items)
	built = _sync_points(found.get("volcanoes", []), "volcano", world_offset, streamer, keep, built, max_items)
	built = _sync_points(found.get("mountain_passes", []), "mountain_pass", world_offset, streamer, keep, built, max_items)
	built = _sync_points(found.get("marine", []), "marine", world_offset, streamer, keep, built, max_items)
	if not low:
		built = _sync_points(found.get("peaks", []), "peak", world_offset, streamer, keep, built, max_items)

	var to_remove: Array[String] = []
	for fid_variant in _active_nodes.keys():
		var fid := str(fid_variant)
		if not keep.has(fid):
			to_remove.append(fid)
	for fid in to_remove:
		var old_node := _active_nodes[fid] as Node3D
		if is_instance_valid(old_node):
			old_node.queue_free()
		_active_nodes.erase(fid)

	_active_counts = {
		"coastlines": (found.get("coastlines", []) as Array).size(),
		"marine": (found.get("marine", []) as Array).size(),
		"volcanoes": (found.get("volcanoes", []) as Array).size(),
		"mountain_passes": (found.get("mountain_passes", []) as Array).size(),
		"wadis": (found.get("wadis", []) as Array).size(),
		"peaks": (found.get("peaks", []) as Array).size(),
	}

func _sync_points(items: Array, category: String, world_offset: Vector2, streamer: Node, keep: Dictionary, built: int, max_items: int) -> int:
	for item_variant in items:
		if built >= max_items:
			break
		var item: Dictionary = item_variant
		var fid := "%s_%s" % [category, str(item.get("id", ""))]
		keep[fid] = true
		if _active_nodes.has(fid):
			built += 1
			continue
		var world_xy := Vector2(float(item.get("x", 0.0)), float(item.get("y", 0.0)))
		var gy := _ground_height(streamer, world_xy)
		var local_pos := Vector3(world_xy.x - world_offset.x, gy, -(world_xy.y - world_offset.y))
		var node: Node3D
		match category:
			"volcano":
				node = _build_volcano_node(item)
			"mountain_pass":
				node = _build_pass_node(item)
			"marine":
				node = _build_marine_marker(item)
			_:
				node = _build_peak_marker(item)
		node.name = fid
		node.position = local_pos
		add_child(node)
		_active_nodes[fid] = node
		built += 1
	return built

func _sync_polylines(items: Array, category: String, world_offset: Vector2, streamer: Node, keep: Dictionary, built: int, max_items: int) -> int:
	for item_variant in items:
		if built >= max_items:
			break
		var item: Dictionary = item_variant
		var fid := "%s_%s" % [category, str(item.get("id", ""))]
		keep[fid] = true
		if _active_nodes.has(fid):
			built += 1
			continue
		var xy_pts: PackedVector2Array = item.get("xy_pts", PackedVector2Array())
		if xy_pts.size() < 2:
			continue
		var node := _build_ribbon_node(xy_pts, category, world_offset, streamer, str(item.get("name_ar", "")))
		node.name = fid
		add_child(node)
		_active_nodes[fid] = node
		built += 1
	return built

func _ground_height(streamer: Node, world_xy: Vector2) -> float:
	if streamer != null and streamer.has_method("get_ground_height"):
		return float(streamer.call("get_ground_height", world_xy))
	return 0.0

func _build_ribbon_node(xy_pts: PackedVector2Array, category: String, world_offset: Vector2, streamer: Node, title: String) -> Node3D:
	var root := Node3D.new()
	var is_coast := category == "coastline"
	var half_width := 48.0 if is_coast else 18.0
	var y_bias := 0.18 if is_coast else 0.10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(xy_pts.size() - 1):
		var a := xy_pts[i]
		var b := xy_pts[i + 1]
		var dir := b - a
		var len_ab := dir.length()
		if len_ab < 0.5:
			continue
		var perp := Vector2(-dir.y, dir.x) / len_ab * half_width
		var ya := _ground_height(streamer, a) + y_bias
		var yb := _ground_height(streamer, b) + y_bias
		var p0 := Vector3(a.x + perp.x - world_offset.x, ya, -(a.y + perp.y - world_offset.y))
		var p1 := Vector3(a.x - perp.x - world_offset.x, ya, -(a.y - perp.y - world_offset.y))
		var p2 := Vector3(b.x + perp.x - world_offset.x, yb, -(b.y + perp.y - world_offset.y))
		var p3 := Vector3(b.x - perp.x - world_offset.x, yb, -(b.y - perp.y - world_offset.y))
		st.set_normal(Vector3.UP)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.set_normal(Vector3.UP)
		st.add_vertex(p2)
		st.add_vertex(p1)
		st.add_vertex(p3)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _sea_mat if is_coast else _wadi_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	if is_coast:
		_water_meshes.append(mi)
		mi.add_to_group("water_volumes")
		var shore := MeshInstance3D.new()
		shore.mesh = mesh
		shore.material_override = _sand_mat
		shore.position = Vector3(0.0, -0.08, 0.0)
		shore.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(shore)
		var foam := MeshInstance3D.new()
		foam.mesh = mesh
		foam.material_override = _foam_mat
		foam.position = Vector3(0.0, 0.04, 0.0)
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(foam)
		var mid_pt: Vector2 = xy_pts[xy_pts.size() / 2]
		_water_zones.append({"lx": mid_pt.x - world_offset.x, "lz": -(mid_pt.y - world_offset.y), "radius": 68.0, "surface_y": _ground_height(streamer, mid_pt) + 0.18})
	if not title.is_empty():
		var mid := xy_pts[xy_pts.size() / 2]
		var my := _ground_height(streamer, mid) + (6.0 if is_coast else 5.0)
		var lbl := _make_label(title, Color(0.55, 0.88, 1.0) if is_coast else Color(0.95, 0.84, 0.62))
		lbl.position = Vector3(mid.x - world_offset.x, my, -(mid.y - world_offset.y))
		root.add_child(lbl)
	return root

func _build_volcano_node(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.add_to_group("volcano_lava")
	var cone := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 16.0
	cyl.bottom_radius = 68.0
	cyl.height = 42.0
	cyl.radial_segments = 14
	cone.mesh = cyl
	cone.position = Vector3(0.0, 21.0, 0.0)
	cone.material_override = _basalt_mat
	root.add_child(cone)

	# حوض حمم منصهرة متوهج داخل فوهة البركان
	var crater := MeshInstance3D.new()
	var inner := CylinderMesh.new()
	inner.top_radius = 13.0
	inner.bottom_radius = 8.0
	inner.height = 3.2
	inner.radial_segments = 14
	crater.mesh = inner
	crater.position = Vector3(0.0, 41.2, 0.0)
	crater.material_override = _lava_mat
	root.add_child(crater)

	# مسارات حمم مشتعلة تنساب على سفوح البركان
	for angle_deg in [20.0, 145.0, 265.0]:
		var ang: float = deg_to_rad(angle_deg)
		var flow := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(3.2, 0.7, 36.0)
		flow.mesh = fbox
		flow.material_override = _lava_mat
		flow.position = Vector3(sin(ang) * 29.0, 26.0, cos(ang) * 29.0)
		flow.rotation = Vector3(0.68, ang, 0.0)
		root.add_child(flow)

	# نار وشرر حقيقي متصاعد من فوهة البركان (آمن للهواتف الضعيفة)
	var low: bool = PerfOptimizer.is_low_end()
	var fire := CPUParticles3D.new()
	fire.position = Vector3(0.0, 42.8, 0.0)
	fire.amount = 18 if low else 40
	fire.lifetime = 1.8
	fire.direction = Vector3(0.0, 1.0, 0.0)
	fire.spread = 28.0
	fire.initial_velocity_min = 7.0
	fire.initial_velocity_max = 16.0
	fire.gravity = Vector3(0.0, 2.5, 0.0)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 9.0
	var f_mesh := SphereMesh.new()
	f_mesh.radius = 1.15
	f_mesh.height = 2.3
	f_mesh.material = _lava_mat
	fire.mesh = f_mesh
	root.add_child(fire)

	# دخان بركاني كثيف يتصاعد للأعلى
	var smoke := CPUParticles3D.new()
	smoke.position = Vector3(0.0, 46.0, 0.0)
	smoke.amount = 14 if low else 28
	smoke.lifetime = 4.2
	smoke.direction = Vector3(0.18, 1.0, 0.06)
	smoke.spread = 22.0
	smoke.initial_velocity_min = 4.5
	smoke.initial_velocity_max = 9.0
	smoke.gravity = Vector3(0.0, 0.8, 0.0)
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 8.0
	var s_mat := StandardMaterial3D.new()
	s_mat.albedo_color = Color(0.18, 0.16, 0.16, 0.62)
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.roughness = 1.0
	var s_mesh := SphereMesh.new()
	s_mesh.radius = 3.2
	s_mesh.height = 6.4
	s_mesh.material = s_mat
	smoke.mesh = s_mesh
	root.add_child(smoke)

	# إضاءة نارية متوهجة فوق الفوهة (بدون ظلال لحماية الأداء)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 45.5, 0.0)
	light.light_color = Color(1.0, 0.42, 0.10)
	light.light_energy = 2.6
	light.omni_range = 85.0
	light.shadow_enabled = false
	root.add_child(light)
	_lava_lights.append(light)

	var title := str(item.get("name_ar", "بركان نشط"))
	var ele := str(item.get("ele", ""))
	if not ele.is_empty():
		title += " (%s م)" % ele
	var lbl := _make_label(title, Color(1.0, 0.48, 0.22))
	lbl.position = Vector3(0.0, 56.0, 0.0)
	root.add_child(lbl)
	return root

func _build_pass_node(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	for side in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.2, 6.5, 2.2)
		pillar.mesh = box
		pillar.position = Vector3(side * 5.0, 3.25, 0.0)
		pillar.material_override = _stone_mat
		root.add_child(pillar)
	var lintel := MeshInstance3D.new()
	var lbox := BoxMesh.new()
	lbox.size = Vector3(13.0, 1.4, 2.6)
	lintel.mesh = lbox
	lintel.position = Vector3(0.0, 6.8, 0.0)
	lintel.material_override = _stone_mat
	root.add_child(lintel)
	var lbl := _make_label(str(item.get("name_ar", "عقبة جبلية")), Color(1.0, 0.88, 0.50))
	lbl.position = Vector3(0.0, 10.5, 0.0)
	root.add_child(lbl)
	return root

func _build_marine_marker(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	var kind := str(item.get("kind", "bay"))
	var text := str(item.get("name_ar", "معلم بحري"))
	var suffix := ""
	match kind:
		"island", "islet", "archipelago":
			suffix = " — جزيرة"
		"bay":
			suffix = " — خليج"
		"beach":
			suffix = " — شاطئ"
		"cape", "peninsula":
			suffix = " — رأس بحري"
		"strait":
			suffix = " — مضيق"
		"sea", "ocean":
			suffix = " — بحر"
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 12.0 if kind in ["island", "islet"] else 28.0
	cyl.bottom_radius = cyl.top_radius
	cyl.height = 0.6
	cyl.radial_segments = 16
	disc.mesh = cyl
	disc.position = Vector3(0.0, 0.3, 0.0)
	disc.material_override = _sand_mat if kind in ["island", "islet", "beach", "cape", "peninsula"] else _sea_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)

	var lbl := _make_label(text + suffix, Color(0.50, 0.90, 1.0))
	lbl.position = Vector3(0.0, 9.0, 0.0)
	root.add_child(lbl)
	return root

func _build_peak_marker(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	var title := str(item.get("name_ar", "قمة جبلية"))
	var ele := str(item.get("ele", ""))
	if not ele.is_empty():
		title += " (%s م)" % ele
	var lbl := _make_label(title, Color(0.92, 0.92, 0.92))
	lbl.position = Vector3(0.0, 14.0, 0.0)
	root.add_child(lbl)
	return root

func _make_label(text: String, color: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 44
	lbl.pixel_size = 0.14
	lbl.modulate = color
	lbl.outline_size = 8
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = false
	return lbl
