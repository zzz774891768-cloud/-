class_name YemenGeoTileBuilder
extends RefCounted
## يحول بيانات OSM/DEM المستوردة إلى تضاريس وطرق وبصمات مبانٍ ثلاثية الأبعاد.

const TRAFFIC_SCRIPT := preload("res://scripts/npc/traffic_car.gd")
const CIVILIAN_SCRIPT := preload("res://scripts/world/streaming/yemen_geo_civilian.gd")
const TERRAIN_SAMPLE_DEFAULT := 34

static func build_tile(parent: Node3D, data: Dictionary, tile_id: String, tile_size: float, heights: PackedFloat32Array) -> Node3D:
	var root := Node3D.new()
	root.name = "GeoTile_%s" % tile_id
	parent.add_child(root)
	var sample_count := int(sqrt(float(heights.size()))) if not heights.is_empty() else 0
	if sample_count >= 2:
		_build_terrain(root, heights, sample_count, tile_size)
	else:
		_build_flat_fallback(root, tile_size)
	_build_land_areas(root, data.get("land_areas", []), heights, sample_count, tile_size)
	_build_waterways(root, data.get("waterways", []), heights, sample_count, tile_size)
	_build_roads(root, data.get("roads", []), heights, sample_count, tile_size)
	_build_road_signs(root, data.get("roads", []), heights, sample_count, tile_size)
	_build_buildings(root, _fill_town(data.get("buildings", []), data.get("roads", [])), heights, sample_count, tile_size)
	_build_sanaa_shops_and_props(root, data.get("roads", []), data.get("pois", []), heights, sample_count, tile_size, tile_id)
	_build_pois(root, data.get("pois", []), heights, sample_count, tile_size)
	_build_district_centers(root, data.get("district_centers", []), heights, sample_count, tile_size)
	_build_admin_boundaries(root, data.get("boundaries", []), heights, sample_count, tile_size)
	_build_geographic_traffic(root, data.get("roads", []), heights, sample_count, tile_size, tile_id)
	_build_geographic_people(root, data.get("roads", []), data.get("pois", []), data.get("land_areas", []), heights, sample_count, tile_size, tile_id)
	return root

static func _height_at(x: float, north: float, heights: PackedFloat32Array, count: int, tile_size: float) -> float:
	if count < 2 or heights.size() != count * count:
		return 0.0
	var fx := clampf(x / tile_size, 0.0, 1.0) * float(count - 1)
	var fz := clampf(north / tile_size, 0.0, 1.0) * float(count - 1)
	var ix := clampi(floori(fx), 0, count - 2)
	var iz := clampi(floori(fz), 0, count - 2)
	var u := fx - float(ix)
	var v := fz - float(iz)
	var south_row := (count - 1 - iz) * count
	var north_row := south_row - count
	var a := heights[south_row + ix]
	var b := heights[south_row + ix + 1]
	var c := heights[north_row + ix]
	var d := heights[north_row + ix + 1]
	if u + v <= 1.0:
		return a + (b - a) * u + (c - a) * v
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)

static func _build_terrain(parent: Node3D, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := tile_size / float(count - 1)
	for z in range(count - 1):
		for x in range(count - 1):
			var a := _terrain_vertex(x, z, heights, count, step)
			var b := _terrain_vertex(x + 1, z, heights, count, step)
			var c := _terrain_vertex(x, z + 1, heights, count, step)
			var d := _terrain_vertex(x + 1, z + 1, heights, count, step)
			# لا نضع تصادمًا على خلايا البحر؛ سطح الماء المنفصل مرئي لكنه غير قابل للمشي.
			if a.y <= 0.05 and b.y <= 0.05 and c.y <= 0.05 and d.y <= 0.05:
				continue
			var relief := maxf(maxf(a.y, b.y), maxf(c.y, d.y)) - minf(minf(a.y, b.y), minf(c.y, d.y))
			tool.set_color(_terrain_color(a.y).lerp(Color(0.45, 0.37, 0.29), clampf((relief / step - 0.25) * 2.0, 0.0, 1.0)))
			tool.add_vertex(a)
			tool.add_vertex(b)
			tool.add_vertex(c)
			tool.add_vertex(b)
			tool.add_vertex(d)
			tool.add_vertex(c)
	tool.generate_normals()
	var mesh := tool.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/desert_ground.png")
	material.vertex_color_use_as_albedo = true
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.roughness = 1.0
	var terrain := MeshInstance3D.new()
	terrain.name = "DEM_Terrain"
	terrain.mesh = mesh
	terrain.material_override = material
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(terrain)
	_add_static_mesh_collision(parent, mesh, "TerrainCollision")

static func _terrain_vertex(x: int, z: int, heights: PackedFloat32Array, count: int, step: float) -> Vector3:
	var index := (count - 1 - z) * count + x
	var elevation := heights[index] if index < heights.size() else 0.0
	return Vector3(float(x) * step, elevation, -float(z) * step)

static func _terrain_color(height: float) -> Color:
	if height > 2600.0:
		return Color(0.73, 0.72, 0.67)
	if height > 1800.0:
		return Color(0.68, 0.66, 0.56)
	if height > 900.0:
		return Color(0.77, 0.72, 0.58)
	return Color(0.84, 0.73, 0.55)

static func _build_flat_fallback(parent: Node3D, tile_size: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(tile_size, 0.5, tile_size)
	var instance := MeshInstance3D.new()
	instance.name = "MissingDEM_FlatPlaceholder"
	instance.mesh = mesh
	instance.position = Vector3(tile_size * 0.5, -0.25, -tile_size * 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.48, 0.36)
	instance.material_override = mat
	parent.add_child(instance)
	var body := StaticBody3D.new()
	body.position = instance.position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)

static func _build_land_areas(parent: Node3D, areas_value: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not areas_value is Array or areas_value.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var area_limit := 120 if PerfOptimizer.is_low_end() else 500
	var built := 0
	for area_value in areas_value:
		if built >= area_limit or not area_value is Dictionary:
			break
		var area: Dictionary = area_value
		var raw_points: Variant = area.get("points", [])
		if not raw_points is Array or raw_points.size() < 3:
			continue
		var points := PackedVector2Array()
		for raw in raw_points:
			points.append(_point2(raw))
		var triangles := Geometry2D.triangulate_polygon(points)
		if triangles.size() < 3:
			continue
		var is_water := str(area.get("area_type", "land")) == "water" or str(area.get("landuse", "")) == "water"
		tool.set_color(_land_area_color(str(area.get("landuse", ""))))
		for index in range(0, triangles.size(), 3):
			var a := points[triangles[index]]
			var b := points[triangles[index + 1]]
			var c := points[triangles[index + 2]]
			var water_bias := 0.18 if is_water else 0.07
			tool.add_vertex(Vector3(a.x, _height_at(a.x, a.y, heights, count, tile_size) + water_bias, -a.y))
			tool.add_vertex(Vector3(b.x, _height_at(b.x, b.y, heights, count, tile_size) + water_bias, -b.y))
			tool.add_vertex(Vector3(c.x, _height_at(c.x, c.y, heights, count, tile_size) + water_bias, -c.y))
		built += 1
	if built == 0:
		return
	tool.generate_normals()
	var mesh := tool.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "OSM_Land_Water_And_Natural_Areas"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

static func _land_area_color(landuse: String) -> Color:
	match landuse:
		"water": return Color(0.08, 0.34, 0.48, 0.86)
		"wetland": return Color(0.24, 0.40, 0.35)
		"beach": return Color(0.72, 0.62, 0.42)
		"residential": return Color(0.48, 0.43, 0.36)
		"commercial", "retail": return Color(0.50, 0.43, 0.34)
		"industrial", "quarry": return Color(0.42, 0.40, 0.36)
		"farmland", "farmyard": return Color(0.36, 0.39, 0.22)
		"orchard", "vineyard", "plant_nursery": return Color(0.25, 0.39, 0.20)
		"meadow", "grass": return Color(0.43, 0.46, 0.27)
		"forest": return Color(0.20, 0.31, 0.18)
		"scrub": return Color(0.47, 0.43, 0.28)
	return Color(0.39, 0.40, 0.27)

static func _build_waterways(parent: Node3D, waterways_value: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not waterways_value is Array or waterways_value.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var built := 0
	var limit := 80 if PerfOptimizer.is_low_end() else 260
	for value in waterways_value:
		if built >= limit or not value is Dictionary:
			break
		var item: Dictionary = value
		var raw: Variant = item.get("points", [])
		if not raw is Array or raw.size() < 2:
			continue
		var points := _densify(raw, 12.0)
		var waterway_kind := str(item.get("waterway", "stream"))
		var is_dry_channel := waterway_kind == "wadi" or str(item.get("intermittent", "no")) == "yes" or str(item.get("seasonal", "no")) == "yes"
		var width := clampf(float(item.get("width_m", 2.0)), 0.5, 24.0)
		var half_width := width * 0.5
		var channel_color := Color(0.48, 0.39, 0.28, 0.78) if is_dry_channel else Color(0.06, 0.31, 0.43, 0.92)
		for i in range(points.size() - 1):
			var a := _point2(points[i])
			var b := _point2(points[i + 1])
			var direction := b - a
			if direction.length_squared() < 0.01:
				continue
			var side := Vector2(-direction.normalized().y, direction.normalized().x) * half_width
			var a_l := a + side
			var a_r := a - side
			var b_l := b + side
			var b_r := b - side
			var ya := _height_at(a.x, a.y, heights, count, tile_size) + 0.24
			var yb := _height_at(b.x, b.y, heights, count, tile_size) + 0.24
			surface.set_color(channel_color)
			for vertex in [Vector3(a_l.x, ya, -a_l.y), Vector3(b_l.x, yb, -b_l.y), Vector3(a_r.x, ya, -a_r.y), Vector3(a_r.x, ya, -a_r.y), Vector3(b_l.x, yb, -b_l.y), Vector3(b_r.x, yb, -b_r.y)]:
				surface.add_vertex(vertex)
		built += 1
	if built == 0:
		return
	surface.generate_normals()
	var mesh := surface.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.18
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "OSM_Rivers_Streams_Canals"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

static func _build_roads(parent: Node3D, roads: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not roads is Array or roads.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curbs := SurfaceTool.new()
	curbs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curb_verts := 0
	var markings := SurfaceTool.new()
	markings.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marking_verts := 0
	var road_limit := 1800 if PerfOptimizer.is_low_end() else 9000
	var processed_roads := 0
	for road_value in _roads_by_importance(roads):
		if processed_roads >= road_limit:
			break
		if not road_value is Dictionary:
			continue
		var road: Dictionary = road_value
		processed_roads += 1
		var source_points: Variant = road.get("points", [])
		if not source_points is Array or source_points.size() < 2:
			continue
		var points := _densify(source_points, 8.0)
		var width := clampf(float(road.get("width_m", 4.0)), 1.2, 18.0)
		var half_width := width * 0.5
		var left_edge := PackedVector2Array()
		var right_edge := PackedVector2Array()
		left_edge.resize(points.size())
		right_edge.resize(points.size())
		# Build a bounded miter join at each OSM vertex. It preserves the source
		# centreline while closing the wedge gaps that simple per-segment quads leave.
		for point_index in range(points.size()):
			var current: Vector2 = _point2(points[point_index])
			var previous: Vector2 = current if point_index == 0 else _point2(points[point_index - 1])
			var following: Vector2 = current if point_index == points.size() - 1 else _point2(points[point_index + 1])
			var incoming := (current - previous).normalized()
			var outgoing := (following - current).normalized()
			if incoming.length_squared() < 0.0001:
				incoming = outgoing
			if outgoing.length_squared() < 0.0001:
				outgoing = incoming
			if incoming.length_squared() < 0.0001:
				incoming = Vector2.RIGHT
			if outgoing.length_squared() < 0.0001:
				outgoing = incoming
			var incoming_side := Vector2(-incoming.y, incoming.x)
			var outgoing_side := Vector2(-outgoing.y, outgoing.x)
			var join_offset: Vector2 = outgoing_side * half_width
			if point_index == points.size() - 1:
				join_offset = incoming_side * half_width
			elif point_index > 0:
				var miter_axis := incoming_side + outgoing_side
				if miter_axis.length_squared() > 0.0001:
					miter_axis = miter_axis.normalized()
					var denominator := absf(miter_axis.dot(outgoing_side))
					if denominator > 0.35:
						var miter_length := minf(half_width / denominator, half_width * 2.5)
						join_offset = miter_axis * miter_length
			left_edge[point_index] = current + join_offset
			right_edge[point_index] = current - join_offset

		var highway_type := str(road.get("highway", "road"))
		var road_color := _road_color(highway_type, str(road.get("surface", "")))
		var has_sidewalk := highway_type in ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street"]
		var has_markings := highway_type in ["motorway", "trunk", "primary", "secondary"]
		for segment_index in range(points.size() - 1):
			var center_a: Vector2 = _point2(points[segment_index])
			var center_b: Vector2 = _point2(points[segment_index + 1])
			var seg_vec := center_b - center_a
			var seg_len := seg_vec.length()
			if seg_len < 0.22:
				continue
			var a2: Vector2 = left_edge[segment_index]
			var b2: Vector2 = right_edge[segment_index]
			var c2: Vector2 = left_edge[segment_index + 1]
			var d2: Vector2 = right_edge[segment_index + 1]
			var y_a := _road_y(center_a, (a2 - b2).normalized(), half_width, heights, count, tile_size) + 0.12
			var y_b := _road_y(center_a, (a2 - b2).normalized(), half_width, heights, count, tile_size) + 0.12
			var y_c := _road_y(center_b, (c2 - d2).normalized(), half_width, heights, count, tile_size) + 0.12
			var y_d := _road_y(center_b, (c2 - d2).normalized(), half_width, heights, count, tile_size) + 0.12
			tool.set_color(road_color)
			tool.add_vertex(Vector3(a2.x, y_a, -a2.y))
			tool.add_vertex(Vector3(c2.x, y_c, -c2.y))
			tool.add_vertex(Vector3(b2.x, y_b, -b2.y))
			tool.add_vertex(Vector3(b2.x, y_b, -b2.y))
			tool.add_vertex(Vector3(c2.x, y_c, -c2.y))
			tool.add_vertex(Vector3(d2.x, y_d, -d2.y))
			for edge in [[a2, y_a, c2, y_c], [d2, y_d, b2, y_b]]:
				var p0: Vector2 = edge[0]
				var p1: Vector2 = edge[2]
				var g0 := _height_at(p0.x, p0.y, heights, count, tile_size)
				var g1 := _height_at(p1.x, p1.y, heights, count, tile_size)
				if edge[1] - g0 < 0.3 and edge[3] - g1 < 0.3:
					continue
				var top0 := Vector3(p0.x, edge[1], -p0.y)
				var top1 := Vector3(p1.x, edge[3], -p1.y)
				var low0 := Vector3(p0.x, g0 - 0.3, -p0.y)
				var low1 := Vector3(p1.x, g1 - 0.3, -p1.y)
				for vertex in [top0, low0, top1, top1, low0, low1]:
					tool.add_vertex(vertex)
			var seg_dir := seg_vec / seg_len
			var seg_side := Vector2(-seg_dir.y, seg_dir.x)
			if has_sidewalk and not PerfOptimizer.is_low_end():
				var sw_w := 1.45 if highway_type in ["primary", "secondary", "tertiary"] else 0.95
				curbs.set_color(Color(0.58, 0.53, 0.45))
				var la_out := a2 + seg_side * sw_w
				var lc_out := c2 + seg_side * sw_w
				var rb_out := b2 - seg_side * sw_w
				var rd_out := d2 - seg_side * sw_w
				curbs.add_vertex(Vector3(la_out.x, y_a + 0.08, -la_out.y))
				curbs.add_vertex(Vector3(lc_out.x, y_c + 0.08, -lc_out.y))
				curbs.add_vertex(Vector3(a2.x, y_a + 0.08, -a2.y))
				curbs.add_vertex(Vector3(a2.x, y_a + 0.08, -a2.y))
				curbs.add_vertex(Vector3(lc_out.x, y_c + 0.08, -lc_out.y))
				curbs.add_vertex(Vector3(c2.x, y_c + 0.08, -c2.y))
				curbs.add_vertex(Vector3(b2.x, y_b + 0.08, -b2.y))
				curbs.add_vertex(Vector3(d2.x, y_d + 0.08, -d2.y))
				curbs.add_vertex(Vector3(rb_out.x, y_b + 0.08, -rb_out.y))
				curbs.add_vertex(Vector3(rb_out.x, y_b + 0.08, -rb_out.y))
				curbs.add_vertex(Vector3(d2.x, y_d + 0.08, -d2.y))
				curbs.add_vertex(Vector3(rd_out.x, y_d + 0.08, -rd_out.y))
				curb_verts += 12
			if has_markings and seg_len >= 5.0:
				var dash_cursor := 1.0
				var mark_hw := 0.11
				markings.set_color(Color(0.87, 0.72, 0.24) if highway_type in ["motorway", "trunk", "primary"] else Color(0.86, 0.85, 0.80))
				while dash_cursor + 2.8 <= seg_len - 0.8:
					var m0 := center_a + seg_dir * dash_cursor
					var m1 := center_a + seg_dir * (dash_cursor + 2.8)
					var my0 := _height_at(m0.x, m0.y, heights, count, tile_size) + 0.165
					var my1 := _height_at(m1.x, m1.y, heights, count, tile_size) + 0.165
					var ml0 := m0 + seg_side * mark_hw
					var mr0 := m0 - seg_side * mark_hw
					var ml1 := m1 + seg_side * mark_hw
					var mr1 := m1 - seg_side * mark_hw
					markings.add_vertex(Vector3(ml0.x, my0, -ml0.y))
					markings.add_vertex(Vector3(ml1.x, my1, -ml1.y))
					markings.add_vertex(Vector3(mr0.x, my0, -mr0.y))
					markings.add_vertex(Vector3(mr0.x, my0, -mr0.y))
					markings.add_vertex(Vector3(ml1.x, my1, -ml1.y))
					markings.add_vertex(Vector3(mr1.x, my1, -mr1.y))
					marking_verts += 6
					dash_cursor += 6.2
	tool.generate_normals()
	var mesh := tool.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/asphalt_road.png")
	material.vertex_color_use_as_albedo = true
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.roughness = 0.93
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var instance := MeshInstance3D.new()
	instance.name = "OSM_RoadNetwork_Mitered"
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_static_mesh_collision(parent, mesh, "RoadCollision")
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	if curb_verts > 0:
		curbs.generate_normals()
		var curb_mesh := curbs.commit()
		var curb_mat := StandardMaterial3D.new()
		curb_mat.vertex_color_use_as_albedo = true
		curb_mat.roughness = 0.96
		var curb_inst := MeshInstance3D.new()
		curb_inst.name = "OSM_RoadSidewalks_And_Curbs"
		curb_inst.mesh = curb_mesh
		curb_inst.material_override = curb_mat
		curb_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(curb_inst)
	if marking_verts > 0:
		markings.generate_normals()
		var mark_mesh := markings.commit()
		var mark_mat := StandardMaterial3D.new()
		mark_mat.vertex_color_use_as_albedo = true
		mark_mat.roughness = 0.85
		var mark_inst := MeshInstance3D.new()
		mark_inst.name = "OSM_RoadLaneMarkings"
		mark_inst.mesh = mark_mesh
		mark_inst.material_override = mark_mat
		mark_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mark_inst)

static func _build_road_signs(parent: Node3D, roads_value: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not roads_value is Array:
		return
	var signs_built := 0
	for road_value in roads_value:
		if signs_built >= 2 or not road_value is Dictionary:
			break
		var road: Dictionary = road_value
		var road_ref := str(road.get("ref", "")).to_upper().replace(" ", "")
		var road_name := str(road.get("name", ""))
		var is_n3 := road_ref.contains("N3") or road_name.contains("صنعاء الحديدة") or road_name.to_lower().contains("sanaa-hodeidah")
		if not is_n3:
			continue
		var raw_points: Variant = road.get("points", [])
		if not raw_points is Array or raw_points.size() < 2:
			continue
		var total_length := 0.0
		for i in range(raw_points.size() - 1):
			total_length += _point2(raw_points[i]).distance_to(_point2(raw_points[i + 1]))
		if total_length < 45.0:
			continue
		var target_distance := total_length * 0.5
		var walked := 0.0
		var sign_point := _point2(raw_points[0])
		var sign_direction := Vector2.RIGHT
		for i in range(raw_points.size() - 1):
			var a := _point2(raw_points[i])
			var b := _point2(raw_points[i + 1])
			var segment_length := a.distance_to(b)
			if segment_length < 0.01:
				continue
			if walked + segment_length >= target_distance:
				var ratio := clampf((target_distance - walked) / segment_length, 0.0, 1.0)
				sign_point = a.lerp(b, ratio)
				sign_direction = (b - a).normalized()
				break
			walked += segment_length
		var side := Vector2(-sign_direction.y, sign_direction.x)
		var side_offset := clampf(float(road.get("width_m", 4.0)), 2.0, 18.0) * 0.5 + 1.5
		sign_point += side * side_offset
		var ground_y := _height_at(sign_point.x, sign_point.y, heights, count, tile_size)
		var sign_root := Node3D.new()
		sign_root.name = "Mapped_N3_RoadSign_%d" % signs_built
		sign_root.position = Vector3(sign_point.x, ground_y, -sign_point.y)
		parent.add_child(sign_root)
		var pole := MeshInstance3D.new()
		var pole_mesh := CylinderMesh.new()
		pole_mesh.top_radius = 0.045
		pole_mesh.bottom_radius = 0.065
		pole_mesh.height = 2.8
		pole.mesh = pole_mesh
		pole.position.y = 1.4
		var pole_material := StandardMaterial3D.new()
		pole_material.albedo_color = Color(0.27, 0.28, 0.26)
		pole.material_override = pole_material
		sign_root.add_child(pole)
		var board := MeshInstance3D.new()
		var board_mesh := BoxMesh.new()
		board_mesh.size = Vector3(2.7, 0.9, 0.14)
		board.mesh = board_mesh
		board.position.y = 2.55
		var board_material := StandardMaterial3D.new()
		board_material.albedo_color = Color(0.035, 0.20, 0.13)
		board_material.roughness = 0.75
		board.material_override = board_material
		sign_root.add_child(board)
		var label := Label3D.new()
		label.text = "N3\nطريق صنعاء - الحديدة"
		label.font_size = 34
		label.pixel_size = 0.009
		label.outline_size = 7
		label.modulate = Color(1.0, 0.97, 0.84)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position.y = 2.48
		sign_root.add_child(label)
		signs_built += 1

static func _roads_by_importance(roads: Array) -> Array:
	var order := ["motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential"]
	var buckets: Array = []
	for i in range(order.size() + 1):
		buckets.append([])
	for road in roads:
		var rank := order.size()
		if road is Dictionary:
			var found := order.find(str(road.get("highway", "")).trim_suffix("_link"))
			if found >= 0:
				rank = found
		buckets[rank].append(road)
	var sorted: Array = []
	for bucket in buckets:
		sorted.append_array(bucket)
	return sorted

static func _densify(points: Array, max_length: float) -> Array:
	var result: Array = [points[0]]
	var last := points.size() - 1
	for i in range(last):
		var a := _point2(points[i])
		var b := _point2(points[i + 1])
		var before := _point2(points[maxi(i - 1, 0)])
		var after := _point2(points[mini(i + 2, last)])
		var t1 := maxf(sqrt(a.distance_to(b)), 0.01)
		var t0 := -sqrt(before.distance_to(a))
		var t2 := t1 + sqrt(b.distance_to(after))
		var parts := maxi(1, ceili(a.distance_to(b) / max_length))
		for part in range(1, parts + 1):
			var p := a.cubic_interpolate_in_time(b, before, after, float(part) / float(parts), t1, t0, t2)
			result.append([p.x, p.y])
	return result

# مقطع عرضي مستوٍ للطريق فوق المنحدرات
static func _road_y(center: Vector2, side: Vector2, half: float, heights: PackedFloat32Array, count: int, tile_size: float) -> float:
	var l := center + side * half
	var r := center - side * half
	return maxf(_height_at(center.x, center.y, heights, count, tile_size), maxf(_height_at(l.x, l.y, heights, count, tile_size), _height_at(r.x, r.y, heights, count, tile_size)))

# بيوت تقديرية على الشوارع السكنية حيث لا توجد مبانٍ مرسومة في OSM
static func _fill_town(buildings: Array, roads: Array) -> Array:
	if buildings.size() >= 60:
		return buildings
	var result := buildings.duplicate()
	var centers: Array[Vector2] = []
	for building in buildings:
		var pts: Array = building.get("points", [])
		if not pts.is_empty():
			centers.append(_point2(pts[0]))
	var added := 0
	var limit := 40 if PerfOptimizer.is_low_end() else 120
	for road in roads:
		if str(road.get("highway", "")) not in ["residential", "living_street"]:
			continue
		var pts := _densify(road.get("points", [[0, 0]]), 16.0)
		for i in range(pts.size() - 1):
			var a := _point2(pts[i])
			var b := _point2(pts[i + 1])
			if a.distance_to(b) < 9.0:
				continue
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			for sign_value in [-1.0, 1.0]:
				if added >= limit:
					return result
				var c: Vector2 = a.lerp(b, 0.5) + side * sign_value * (float(road.get("width_m", 5.0)) * 0.5 + 7.0)
				if float(_nearest_road_segment(c, roads).get("distance", 0.0)) < 7.0:
					continue
				var taken := false
				for other in centers:
					if other.distance_to(c) < 12.0:
						taken = true
						break
				if taken:
					continue
				centers.append(c)
				var u := dir * 4.0
				var v := side * 3.5
				var corners: Array = []
				for p in [c - u - v, c + u - v, c + u + v, c - u + v]:
					corners.append([p.x, p.y])
				var levels := 2 + added % 3
				result.append({"id": "infill_%d" % added, "points": corners, "levels": levels, "height_m": levels * 3.0})
				added += 1
	return result

static func _road_color(highway: String, surface: String) -> Color:
	if highway in ["motorway", "trunk", "primary"]:
		return Color(0.22, 0.22, 0.21)
	if highway in ["secondary", "tertiary", "residential", "unclassified"]:
		return Color(0.31, 0.30, 0.28)
	if surface in ["dirt", "gravel", "ground", "sand"] or highway in ["track", "path"]:
		return Color(0.60, 0.48, 0.32)
	return Color(0.43, 0.41, 0.37)

static func _build_buildings(parent: Node3D, buildings: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not buildings is Array or buildings.is_empty():
		return
	var shells := SurfaceTool.new()
	shells.begin(Mesh.PRIMITIVE_TRIANGLES)
	var windows := SurfaceTool.new()
	windows.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trims := SurfaceTool.new()
	trims.begin(Mesh.PRIMITIVE_TRIANGLES)
	var building_count := 0
	var window_vertex_count := 0
	var trim_vertex_count := 0
	var building_limit := 350 if PerfOptimizer.is_low_end() else 1800
	for building_value in buildings:
		if building_count >= building_limit:
			break
		if not building_value is Dictionary:
			continue
		var building: Dictionary = building_value
		var raw_points: Variant = building.get("points", [])
		if not raw_points is Array or raw_points.size() < 3:
			continue
		var points := PackedVector2Array()
		for raw in raw_points:
			points.append(_point2(raw))
		if points.size() < 3:
			continue
		var center := Vector2.ZERO
		for p in points:
			center += p
		center /= float(points.size())
		var base_y := _height_at(center.x, center.y, heights, count, tile_size) + 0.08
		var height := clampf(float(building.get("height_m", 5.5)), 2.8, 48.0)
		var levels := clampi(int(building.get("levels", roundi(height / 3.0))), 1, 16)
		shells.set_color(_style_color(str(building.get("style", "central_stone")), str(building.get("id", ""))))
		for edge in range(points.size()):
			var p0 := points[edge]
			var p1 := points[(edge + 1) % points.size()]
			var edge_len := p0.distance_to(p1)
			if edge_len < 0.35:
				continue
			var edge_base_a := _height_at(p0.x, p0.y, heights, count, tile_size) + 0.08
			var edge_base_b := _height_at(p1.x, p1.y, heights, count, tile_size) + 0.08
			var bottom_a := Vector3(p0.x, edge_base_a, -p0.y)
			var bottom_b := Vector3(p1.x, edge_base_b, -p1.y)
			var top_a := Vector3(p0.x, edge_base_a + height, -p0.y)
			var top_b := Vector3(p1.x, edge_base_b + height, -p1.y)
			shells.add_vertex(bottom_a)
			shells.add_vertex(top_a)
			shells.add_vertex(bottom_b)
			shells.add_vertex(bottom_b)
			shells.add_vertex(top_a)
			shells.add_vertex(top_b)
			if not PerfOptimizer.is_low_end():
				window_vertex_count += _add_windows(windows, p0, p1, base_y, height, levels)
				if str(building.get("style", "central_stone")) in ["sanaani_tower", "central_stone"] and levels >= 2:
					trim_vertex_count += _add_sanaa_gypsum_bands(trims, p0, p1, edge_base_a, edge_base_b, height, levels)
		var triangles := Geometry2D.triangulate_polygon(points)
		for index in range(0, triangles.size(), 3):
			var p_a := points[triangles[index]]
			var p_b := points[triangles[index + 1]]
			var p_c := points[triangles[index + 2]]
			shells.add_vertex(Vector3(p_a.x, _height_at(p_a.x, p_a.y, heights, count, tile_size) + height + 0.08, -p_a.y))
			shells.add_vertex(Vector3(p_b.x, _height_at(p_b.x, p_b.y, heights, count, tile_size) + height + 0.08, -p_b.y))
			shells.add_vertex(Vector3(p_c.x, _height_at(p_c.x, p_c.y, heights, count, tile_size) + height + 0.08, -p_c.y))
		building_count += 1
	if building_count == 0:
		return
	shells.generate_normals()
	var shell_mesh := shells.commit()
	var shell_mat := StandardMaterial3D.new()
	shell_mat.albedo_texture = load("res://assets/textures/plaster_wall.png")
	shell_mat.vertex_color_use_as_albedo = true
	shell_mat.uv1_triplanar = true
	shell_mat.uv1_world_triplanar = true
	shell_mat.roughness = 0.95
	var shell_instance := MeshInstance3D.new()
	shell_instance.name = "OSM_BuildingFootprints_%d" % building_count
	shell_instance.mesh = shell_mesh
	shell_instance.material_override = shell_mat
	parent.add_child(shell_instance)
	_add_static_mesh_collision(parent, shell_mesh, "BuildingCollision")
	if window_vertex_count > 0:
		windows.generate_normals()
		var window_mesh := windows.commit()
		var window_mat := StandardMaterial3D.new()
		window_mat.albedo_color = Color(0.08, 0.12, 0.16)
		window_mat.roughness = 0.38
		var window_instance := MeshInstance3D.new()
		window_instance.name = "YemeniFacadeWindows"
		window_instance.mesh = window_mesh
		window_instance.material_override = window_mat
		window_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(window_instance)
	if trim_vertex_count > 0:
		trims.generate_normals()
		var trim_mesh := trims.commit()
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.95, 0.93, 0.89)
		trim_mat.roughness = 0.82
		var trim_instance := MeshInstance3D.new()
		trim_instance.name = "YemeniGypsumBands"
		trim_instance.mesh = trim_mesh
		trim_instance.material_override = trim_mat
		trim_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(trim_instance)

static func _add_windows(tool: SurfaceTool, p0: Vector2, p1: Vector2, base_y: float, height: float, levels: int) -> int:
	var vertex_count := 0
	var edge := p1 - p0
	var edge_length := edge.length()
	if edge_length < 3.0:
		return 0
	var direction := edge / edge_length
	var side := Vector2(-direction.y, direction.x) * 0.025
	var columns := clampi(floori(edge_length / 3.8), 1, 6)
	var floor_count := clampi(levels - 1, 1, 12)
	var floor_height := height / float(maxi(levels, 1))
	for floor_index in range(floor_count):
		var y0 := base_y + float(floor_index) * floor_height + 0.85
		if y0 + 0.85 > base_y + height - 0.2:
			continue
		for column in range(columns):
			var t := (float(column) + 0.5) / float(columns)
			var center := p0.lerp(p1, t)
			var half_w := minf(0.48, edge_length / float(columns) * 0.22)
			var left := center - direction * half_w + side
			var right := center + direction * half_w + side
			var v0 := Vector3(left.x, y0, -left.y)
			var v1 := Vector3(right.x, y0, -right.y)
			var v2 := Vector3(left.x, y0 + 0.78, -left.y)
			var v3 := Vector3(right.x, y0 + 0.78, -right.y)
			tool.add_vertex(v0)
			tool.add_vertex(v2)
			tool.add_vertex(v1)
			tool.add_vertex(v1)
			tool.add_vertex(v2)
			tool.add_vertex(v3)
			vertex_count += 6
	return vertex_count

static func _build_pois(parent: Node3D, pois: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not pois is Array:
		return
	var max_markers := 24
	var built := 0
	for poi_value in pois:
		if built >= max_markers or not poi_value is Dictionary:
			break
		var poi: Dictionary = poi_value
		var name := str(poi.get("name", ""))
		var category := str(poi.get("category", ""))
		var important := category.contains("place:") or category.contains("amenity:mosque") or category.contains("amenity:school") or category.contains("amenity:hospital") or category.contains("healthcare:") or category.contains("education:") or category.contains("historic:") or category.contains("tourism:") or category.contains("landuse:farmland") or category.contains("landuse:orchard") or category.contains("landuse:vineyard")
		if not important and name.is_empty():
			continue
		var x := float(poi.get("x", 0.0))
		var north := float(poi.get("y", 0.0))
		var elevation := _height_at(x, north, heights, count, tile_size) + 1.0
		var marker := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.55 if important else 0.28
		cylinder.bottom_radius = cylinder.top_radius
		cylinder.height = 1.8 if important else 0.8
		marker.mesh = cylinder
		marker.position = Vector3(x, elevation, -north)
		marker.name = "POI_" + str(poi.get("id", built))
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _poi_color(category)
		mat.roughness = 0.65
		marker.material_override = mat
		parent.add_child(marker)
		if important:
			var label := Label3D.new()
			label.text = name if not name.is_empty() else _poi_arabic_name(category)
			label.font_size = 36
			label.pixel_size = 0.008
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.position = Vector3(x, elevation + 1.6, -north)
			label.outline_size = 6
			parent.add_child(label)
		built += 1

static func _poi_arabic_name(category: String) -> String:
	if category.contains("amenity:school") or category.contains("education:"):
		return "مدرسة / مرفق تعليمي"
	if category.contains("amenity:hospital") or category.contains("healthcare:"):
		return "مرفق صحي"
	if category.contains("amenity:mosque") or category.contains("place_of_worship"):
		return "مسجد"
	if category.contains("bus_station") or category.contains("public_transport:"):
		return "محطة نقل"
	if category.contains("landuse:farmland") or category.contains("landuse:farmyard"):
		return "أرض زراعية"
	if category.contains("landuse:orchard") or category.contains("landuse:vineyard") or category.contains("landuse:plant_nursery"):
		return "بستان / مزرعة أشجار"
	if category.contains("shop:") or category.contains("amenity:marketplace"):
		return "سوق / متجر"
	if category.contains("place:"):
		return "تجمع سكاني مسجل"
	return "معلم مسجل في OpenStreetMap"

static func _build_district_centers(parent: Node3D, centers: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not centers is Array or centers.is_empty():
		return
	var shown := 0
	for value in centers:
		if shown >= 8 or not value is Dictionary:
			break
		var center: Dictionary = value
		var x := float(center.get("x", 0.0))
		var north := float(center.get("y", 0.0))
		var elevation := _height_at(x, north, heights, count, tile_size)
		var sign_root := Node3D.new()
		sign_root.name = "AdminCenterSign_" + str(center.get("id", shown))
		sign_root.position = Vector3(x, elevation, -north)
		parent.add_child(sign_root)
		var post := MeshInstance3D.new()
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.07
		post_mesh.bottom_radius = 0.10
		post_mesh.height = 3.0
		post.mesh = post_mesh
		post.position.y = 1.5
		var post_material := StandardMaterial3D.new()
		post_material.albedo_color = Color(0.25, 0.24, 0.21)
		post.material_override = post_material
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(post)
		var board := MeshInstance3D.new()
		var board_mesh := BoxMesh.new()
		board_mesh.size = Vector3(3.5, 1.0, 0.16)
		board.mesh = board_mesh
		board.position.y = 3.25
		var board_material := StandardMaterial3D.new()
		board_material.albedo_color = Color(0.055, 0.17, 0.20)
		board_material.metallic = 0.12
		board_material.roughness = 0.72
		board.material_override = board_material
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(board)
		var label := Label3D.new()
		label.text = "%s\nمديرية %s" % [str(center.get("governorate", "اليمن")), str(center.get("name", ""))]
		label.font_size = 38
		label.pixel_size = 0.009
		label.outline_size = 7
		label.modulate = Color(1.0, 0.91, 0.62)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(x, elevation + 3.05, -north)
		label.no_depth_test = true
		parent.add_child(label)
		shown += 1

static func _build_admin_boundaries(parent: Node3D, boundaries: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not boundaries is Array or boundaries.is_empty():
		return
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	var segments := 0
	for boundary_value in boundaries:
		if segments > 7000 or not boundary_value is Dictionary:
			break
		var points: Variant = boundary_value.get("points", [])
		if not points is Array or points.size() < 3:
			continue
		for index in range(points.size() - 1):
			var a := _point2(points[index])
			var b := _point2(points[index + 1])
			if a.distance_squared_to(b) < 1.0:
				continue
			lines.set_color(Color(0.93, 0.77, 0.28, 0.9))
			lines.add_vertex(Vector3(a.x, _height_at(a.x, a.y, heights, count, tile_size) + 0.55, -a.y))
			lines.add_vertex(Vector3(b.x, _height_at(b.x, b.y, heights, count, tile_size) + 0.55, -b.y))
			segments += 1
	if segments == 0:
		return
	var mesh := lines.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.93, 0.77, 0.28)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var instance := MeshInstance3D.new()
	instance.name = "OCHA_DistrictBoundaries"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

static func _build_geographic_traffic(parent: Node3D, roads: Variant, heights: PackedFloat32Array, count: int, tile_size: float, tile_id: String) -> void:
	if not roads is Array:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash("traffic:" + tile_id))
	var car_limit := 20 if PerfOptimizer.is_low_end() else 45
	var spawned := 0
	var eligible: Array = []
	for road_value in roads:
		if not road_value is Dictionary:
			continue
		var road: Dictionary = road_value
		var highway := str(road.get("highway", ""))
		if highway not in ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street", "service"]:
			continue
		var points: Variant = road.get("points", [])
		if not points is Array or points.size() < 2:
			continue
		var total_length := 0.0
		for i in range(points.size() - 1):
			total_length += _point2(points[i]).distance_to(_point2(points[i + 1]))
		if total_length >= 55.0:
			eligible.append(road)
	if eligible.is_empty():
		return
	var start_index := rng.randi_range(0, eligible.size() - 1)
	for offset in range(car_limit):
		if spawned >= car_limit:
			break
		var road: Dictionary = eligible[(start_index + offset * 7) % eligible.size()]
		var raw_points: Array = _densify(road.get("points", []), 6.0)
		var route := PackedVector3Array()
		for raw in raw_points:
			var point := _point2(raw)
			var y := _height_at(point.x, point.y, heights, count, tile_size) + 0.18
			if route.is_empty() or Vector2(route[route.size() - 1].x, -route[route.size() - 1].z).distance_to(point) >= 3.0:
				route.append(Vector3(point.x, y, -point.y))
		if route.size() < 2:
			continue
		var car := TRAFFIC_SCRIPT.new() as TrafficCar
		if car == null:
			continue
		car.route = route
		car.route_is_local = true
		car.add_to_group("traffic")
		car.add_to_group("geo_car")
		car.color_index = rng.randi_range(0, 4)
		var models := [
			"res://assets/models/vehicles/pickup_truck.glb",
			"res://assets/models/vehicles/suv.glb",
			"res://assets/models/vehicles/motorcycle.glb",
			"res://assets/models/vehicles/buggy.glb",
			"res://assets/models/districts/parked_car.glb",
		]
		var chosen_model: String = models[rng.randi_range(0, models.size() - 1)]
		car.vehicle_model = chosen_model
		var posted_speed_mps := clampf(float(road.get("speed_mps", 8.0)), 3.0, 22.0)
		car.cruise = clampf(posted_speed_mps * rng.randf_range(0.70, 0.88), 3.5, 16.0)
		parent.add_child(car)
		var start := rng.randi_range(0, route.size() - 2)
		car.position = route[start]
		car.target_index = start + 1
		car.visible = false
		car.process_mode = Node.PROCESS_MODE_DISABLED
		if chosen_model.ends_with("pickup_truck.glb") and rng.randf() < 0.65:
			var slogans := ["يا مسهّل", "ما شاء الله", "اليمن أصل العرب", "توكلت على الله"]
			var decal := Label3D.new()
			decal.text = slogans[rng.randi_range(0, slogans.size() - 1)]
			decal.font_size = 24
			decal.pixel_size = 0.008
			decal.outline_size = 4
			decal.modulate = Color(1.0, 0.96, 0.82)
			decal.position = Vector3(0.0, 1.15, -2.05)
			decal.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			car.add_child(decal)
		spawned += 1

static func _nearest_road_segment(point: Vector2, roads: Array) -> Dictionary:
	var best_distance := 999999.0
	var best_point := Vector2.ZERO
	var best_direction := Vector2.RIGHT
	for road_value in roads:
		if not road_value is Dictionary:
			continue
		var raw_points: Variant = road_value.get("points", [])
		if not raw_points is Array or raw_points.size() < 2:
			continue
		for i in range(raw_points.size() - 1):
			var a := _point2(raw_points[i])
			var b := _point2(raw_points[i + 1])
			var ab := b - a
			if ab.length_squared() < 0.2:
				continue
			var t := clampf((point - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var foot := a + ab * t
			var distance := point.distance_to(foot)
			if distance < best_distance:
				best_distance = distance
				best_point = foot
				best_direction = ab.normalized()
	return {"distance": best_distance, "point": best_point, "direction": best_direction}

static func _build_geographic_people(parent: Node3D, roads_value: Variant, pois_value: Variant, land_areas_value: Variant, heights: PackedFloat32Array, count: int, tile_size: float, tile_id: String) -> void:
	if not roads_value is Array:
		return
	var roads: Array = roads_value
	if roads.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash("people:" + tile_id))
	var people_limit := 30 if PerfOptimizer.is_low_end() else 67
	var candidates: Array[Dictionary] = []
	if pois_value is Array:
		for poi_value in pois_value:
			if not poi_value is Dictionary:
				continue
			var poi: Dictionary = poi_value
			var poi_category := str(poi.get("category", ""))
			var poi_is_farm := poi_category.contains("landuse:farmland") or poi_category.contains("landuse:orchard") or poi_category.contains("landuse:farmyard") or poi_category.contains("landuse:plant_nursery") or poi_category.contains("landuse:vineyard")
			var civilian_spot := poi_is_farm or poi_category.contains("shop:") or poi_category.contains("marketplace") or poi_category.contains("restaurant") or poi_category.contains("fuel") or poi_category.contains("cafe") or poi_category.contains("bus_station")
			if civilian_spot:
				candidates.append(poi)
			if candidates.size() >= 24:
				break
	# Most OSM agricultural areas are mapped as polygons, not POI nodes.
	# Add one representative farmer candidate per mapped field/orchard, without inventing a place name.
	if land_areas_value is Array:
		for area_value in land_areas_value:
			if candidates.size() >= 32 or not area_value is Dictionary:
				break
			var area: Dictionary = area_value
			var landuse := str(area.get("landuse", ""))
			if landuse not in ["farmland", "farmyard", "orchard", "vineyard", "plant_nursery"]:
				continue
			var raw_points: Variant = area.get("points", [])
			if not raw_points is Array or raw_points.size() < 3:
				continue
			var center := Vector2.ZERO
			for raw_point in raw_points:
				center += _point2(raw_point)
			center /= float(raw_points.size())
			candidates.append({"x": center.x, "y": center.y, "category": "landuse:" + landuse, "id": str(area.get("id", ""))})
	# مشاة على امتداد الشوارع
	for road in roads:
		if candidates.size() >= 160:
			break
		if str(road.get("highway", "")) not in ["residential", "living_street", "tertiary", "secondary", "primary"]:
			continue
		for raw in _densify(road.get("points", [[0, 0]]), 30.0):
			if candidates.size() >= 160:
				break
			var spot := _point2(raw)
			candidates.append({"x": spot.x, "y": spot.y, "category": "street"})
	if candidates.is_empty():
		return
	var start_index := rng.randi_range(0, candidates.size() - 1)
	var examined := 0
	var spawned := 0
	while examined < candidates.size() and spawned < people_limit:
		var candidate_index := (start_index + examined * 7) % candidates.size()
		examined += 1
		var poi: Dictionary = candidates[candidate_index]
		var category := str(poi.get("category", ""))
		var farm_spot := category.contains("landuse:farmland") or category.contains("landuse:orchard") or category.contains("landuse:farmyard") or category.contains("landuse:plant_nursery") or category.contains("landuse:vineyard")
		var point := Vector2(float(poi.get("x", 0.0)), float(poi.get("y", 0.0)))
		var nearest := _nearest_road_segment(point, roads)
		if float(nearest.get("distance", 999999.0)) > 40.0:
			continue
		var road_point: Vector2 = nearest.get("point", point)
		var direction: Vector2 = nearest.get("direction", Vector2.RIGHT)
		var side := (point - road_point).normalized()
		if side.length_squared() < 0.1:
			side = Vector2(-direction.y, direction.x)
		var center := road_point + side * (5.0 if farm_spot else 3.0)
		center.x = clampf(center.x, 2.0, tile_size - 2.0)
		center.y = clampf(center.y, 2.0, tile_size - 2.0)
		var a2 := center - direction * 2.3
		var b2 := center + direction * 2.3
		var a := Vector3(a2.x, _height_at(a2.x, a2.y, heights, count, tile_size) + 0.12, -a2.y)
		var b := Vector3(b2.x, _height_at(b2.x, b2.y, heights, count, tile_size) + 0.12, -b2.y)
		var civilian := CIVILIAN_SCRIPT.new() as Civilian
		if civilian == null:
			continue
		if farm_spot:
			civilian.type = "farmer"
		else:
			var choices := ["vendor", "thobe", "worker", "elder", "abaya"]
			civilian.type = choices[rng.randi_range(0, choices.size() - 1)]
		civilian.geographic_mode = true
		parent.add_child(civilian)
		civilian.place(a, b, rng.randf())
		civilian.add_to_group("geo_person")
		civilian.visible = false
		civilian.process_mode = Node.PROCESS_MODE_DISABLED
		spawned += 1

static func _poi_color(category: String) -> Color:
	if category.contains("mosque") or category.contains("place_of_worship"):
		return Color(0.15, 0.65, 0.39)
	if category.contains("school"):
		return Color(0.92, 0.70, 0.18)
	if category.contains("hospital") or category.contains("clinic") or category.contains("healthcare:"):
		return Color(0.84, 0.23, 0.22)
	if category.contains("landuse:farmland") or category.contains("landuse:orchard") or category.contains("landuse:vineyard"):
		return Color(0.31, 0.55, 0.22)
	return Color(0.20, 0.62, 0.85)

static func _style_color(style: String, seed_text: String) -> Color:
	var base := Color(0.64, 0.50, 0.37)
	match style:
		"sanaani_tower": base = Color(0.53, 0.34, 0.24)
		"hadrami_mud": base = Color(0.73, 0.54, 0.36)
		"mountain_stone": base = Color(0.47, 0.45, 0.40)
		"tihami_coastal": base = Color(0.72, 0.60, 0.43)
		"southern_coastal": base = Color(0.80, 0.75, 0.64)
		"socotra_stone": base = Color(0.62, 0.59, 0.49)
		"desert_mud": base = Color(0.69, 0.49, 0.32)
		"central_stone": base = Color(0.62, 0.54, 0.43)
	var hash_value: int = absi(hash(seed_text)) % 13
	return base.lightened(float(hash_value) * 0.008)

static func _point2(value: Variant) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO

static func _add_static_mesh_collision(parent: Node3D, mesh: Mesh, node_name: String) -> void:
	if mesh == null:
		return
	var faces := mesh.get_faces()
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)

static func _add_sanaa_gypsum_bands(tool: SurfaceTool, p0: Vector2, p1: Vector2, base_a: float, base_b: float, height: float, levels: int) -> int:
	var edge := p1 - p0
	var edge_length := edge.length()
	if edge_length < 2.8:
		return 0
	var direction := edge / edge_length
	var side := Vector2(-direction.y, direction.x) * 0.035
	var lp0 := p0 + side
	var lp1 := p1 + side
	var floor_h := height / float(maxi(levels, 1))
	var bands := mini(levels, 6)
	var verts := 0
	for b_idx in range(1, bands + 1):
		var y_off := float(b_idx) * floor_h - 0.14
		if y_off < 0.8 or y_off > height - 0.02:
			continue
		var band_h := 0.24 if b_idx == bands else 0.16
		var v0 := Vector3(lp0.x, base_a + y_off, -lp0.y)
		var v1 := Vector3(lp1.x, base_b + y_off, -lp1.y)
		var v2 := Vector3(lp0.x, base_a + y_off + band_h, -lp0.y)
		var v3 := Vector3(lp1.x, base_b + y_off + band_h, -lp1.y)
		tool.add_vertex(v0)
		tool.add_vertex(v2)
		tool.add_vertex(v1)
		tool.add_vertex(v1)
		tool.add_vertex(v2)
		tool.add_vertex(v3)
		verts += 6
	return verts

static func _build_sanaa_shops_and_props(parent: Node3D, roads_value: Variant, pois_value: Variant, heights: PackedFloat32Array, count: int, tile_size: float, tile_id: String) -> void:
	if not roads_value is Array or (roads_value as Array).is_empty():
		return
	var roads: Array = roads_value
	var rng := RandomNumberGenerator.new()
	var tile_seed: int = absi(hash("shops:" + tile_id))
	rng.seed = tile_seed
	var shop_names := [
		"بهارات صنعاء",
		"صيدلية الوادي",
		"زبيب ولوز خولان",
		"مخبز السلام • خبز يومي",
		"سوق الملح • عقيق وفضة",
		"سوق الزمر",
		"سمسرة القهوة اليمنية",
		"مطعم الديمة • أكلات شعبية",
		"بقالة باب اليمن",
		"تمور وعسل دوعني",
		"عطارة السائلة",
		"محلات الأقمشة والجنابي",
		"مطاحن وبهارات حجر",
		"شاي عدني ومقيل",
	]
	var awning_colors := [
		Color(0.68, 0.16, 0.14),
		Color(0.11, 0.40, 0.25),
		Color(0.14, 0.31, 0.56),
		Color(0.76, 0.50, 0.14),
		Color(0.45, 0.24, 0.14),
	]
	var board_colors := [
		Color(0.08, 0.23, 0.19),
		Color(0.32, 0.10, 0.08),
		Color(0.10, 0.18, 0.32),
		Color(0.28, 0.20, 0.09),
	]
	var shop_limit := 6 if PerfOptimizer.is_low_end() else 16
	var palm_limit := 4 if PerfOptimizer.is_low_end() else 10
	var shop_built := 0
	var urban_roads: Array[Dictionary] = []
	for road_value in roads:
		if not road_value is Dictionary:
			continue
		var r: Dictionary = road_value
		if str(r.get("highway", "")) in ["primary", "secondary", "tertiary", "residential", "living_street"]:
			var pts: Variant = r.get("points", [])
			if pts is Array and (pts as Array).size() >= 2:
				urban_roads.append(r)
	if urban_roads.is_empty():
		return
	var shop_group := Node3D.new()
	shop_group.name = "SanaaShops_And_Props"
	parent.add_child(shop_group)
	var step := maxi(1, int(ceil(float(urban_roads.size()) / float(maxi(shop_limit, 1)))))
	for i in range(0, urban_roads.size(), step):
		if shop_built >= shop_limit:
			break
		var road: Dictionary = urban_roads[i]
		var raw_points: Array = road.get("points", [])
		var p0 := _point2(raw_points[0])
		var p1 := _point2(raw_points[mini(1, raw_points.size() - 1)])
		var seg := p1 - p0
		if seg.length() < 10.0:
			continue
		var dir := seg.normalized()
		var side_sign := 1.0 if (shop_built % 2 == 0) else -1.0
		var normal := Vector2(-dir.y, dir.x) * side_sign
		var road_hw := clampf(float(road.get("width_m", 6.0)), 3.0, 16.0) * 0.5
		var pos2 := p0.lerp(p1, rng.randf_range(0.3, 0.7)) + normal * (road_hw + 2.6)
		if pos2.x < 4.0 or pos2.x > tile_size - 4.0 or pos2.y < 4.0 or pos2.y > tile_size - 4.0:
			continue
		var gy := _height_at(pos2.x, pos2.y, heights, count, tile_size)
		var shop_root := Node3D.new()
		shop_root.position = Vector3(pos2.x, gy, -pos2.y)
		shop_root.rotation.y = atan2(-normal.x, normal.y)
		shop_group.add_child(shop_root)
		var awning := MeshInstance3D.new()
		var awning_mesh := BoxMesh.new()
		awning_mesh.size = Vector3(3.8, 0.14, 1.55)
		awning.mesh = awning_mesh
		awning.position = Vector3(0.0, 2.55, 0.45)
		awning.rotation_degrees = Vector3(14.0, 0.0, 0.0)
		var awning_mat := StandardMaterial3D.new()
		awning_mat.albedo_color = awning_colors[rng.randi_range(0, awning_colors.size() - 1)]
		awning_mat.roughness = 0.88
		awning.material_override = awning_mat
		awning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		awning.visibility_range_end = 170.0
		shop_root.add_child(awning)
		var sign_board := MeshInstance3D.new()
		var sign_mesh := BoxMesh.new()
		sign_mesh.size = Vector3(3.6, 0.72, 0.14)
		sign_board.mesh = sign_mesh
		sign_board.position = Vector3(0.0, 3.12, 0.0)
		var sign_mat := StandardMaterial3D.new()
		sign_mat.albedo_color = board_colors[rng.randi_range(0, board_colors.size() - 1)]
		sign_mat.roughness = 0.72
		sign_board.material_override = sign_mat
		sign_board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_board.visibility_range_end = 190.0
		shop_root.add_child(sign_board)
		var label := Label3D.new()
		label.text = shop_names[rng.randi_range(0, shop_names.size() - 1)]
		label.font_size = 30
		label.pixel_size = 0.008
		label.outline_size = 5
		label.modulate = Color(1.0, 0.94, 0.72)
		label.position = Vector3(0.0, 3.12, 0.10)
		label.visibility_range_end = 140.0
		shop_root.add_child(label)
		shop_built += 1
	var palm_paths := ["res://assets/models/districts/palm_date.glb", "res://assets/models/districts/palm_young.glb"]
	var palm_built := 0
	for j in range(0, urban_roads.size(), maxi(1, int(ceil(float(urban_roads.size()) / float(maxi(palm_limit, 1)))))):
		if palm_built >= palm_limit:
			break
		var proad: Dictionary = urban_roads[j]
		var pr_pts: Array = proad.get("points", [])
		var pp0 := _point2(pr_pts[0])
		var pp1 := _point2(pr_pts[mini(1, pr_pts.size() - 1)])
		var pseg := pp1 - pp0
		if pseg.length() < 12.0:
			continue
		var pdir := pseg.normalized()
		var pnorm := Vector2(-pdir.y, pdir.x) * (1.0 if palm_built % 2 == 0 else -1.0)
		var p_hw := clampf(float(proad.get("width_m", 6.0)), 3.0, 16.0) * 0.5
		var ppos := pp0.lerp(pp1, 0.5) + pnorm * (p_hw + 1.9)
		if ppos.x < 4.0 or ppos.x > tile_size - 4.0 or ppos.y < 4.0 or ppos.y > tile_size - 4.0:
			continue
		var chosen_palm: String = palm_paths[rng.randi_range(0, palm_paths.size() - 1)]
		if not ResourceLoader.exists(chosen_palm):
			continue
		var packed := ModelUtils.load_scene(chosen_palm)
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		if inst == null:
			continue
		ModelUtils.fit_to_height(inst, rng.randf_range(5.8, 8.2), true)
		ModelUtils.set_view_range(inst, 210.0)
		inst.position = Vector3(ppos.x, _height_at(ppos.x, ppos.y, heights, count, tile_size), -ppos.y)
		inst.rotation.y = rng.randf() * TAU
		shop_group.add_child(inst)
		palm_built += 1
