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
	_build_roads(root, data.get("roads", []), heights, sample_count, tile_size)
	_build_road_signs(root, data.get("roads", []), heights, sample_count, tile_size)
	_build_buildings(root, data.get("buildings", []), heights, sample_count, tile_size)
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
	var fy := (1.0 - clampf(north / tile_size, 0.0, 1.0)) * float(count - 1)
	var ix := clampi(roundi(fx), 0, count - 1)
	var iy := clampi(roundi(fy), 0, count - 1)
	return heights[iy * count + ix]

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
			tool.set_color(_terrain_color(a.y))
			tool.add_vertex(a)
			tool.add_vertex(b)
			tool.add_vertex(c)
			tool.add_vertex(b)
			tool.add_vertex(d)
			tool.add_vertex(c)
	tool.generate_normals()
	var mesh := tool.commit()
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
	var index := z * count + x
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
		tool.set_color(_land_area_color(str(area.get("landuse", ""))))
		for index in range(0, triangles.size(), 3):
			var a := points[triangles[index]]
			var b := points[triangles[index + 1]]
			var c := points[triangles[index + 2]]
			tool.add_vertex(Vector3(a.x, _height_at(a.x, a.y, heights, count, tile_size) + 0.07, -a.y))
			tool.add_vertex(Vector3(b.x, _height_at(b.x, b.y, heights, count, tile_size) + 0.07, -b.y))
			tool.add_vertex(Vector3(c.x, _height_at(c.x, c.y, heights, count, tile_size) + 0.07, -c.y))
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
	instance.name = "OSM_Agricultural_And_Natural_Land"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

static func _land_area_color(landuse: String) -> Color:
	match landuse:
		"farmland", "farmyard": return Color(0.36, 0.39, 0.22)
		"orchard", "vineyard", "plant_nursery": return Color(0.25, 0.39, 0.20)
		"meadow", "grass": return Color(0.43, 0.46, 0.27)
		"forest": return Color(0.20, 0.31, 0.18)
		"scrub": return Color(0.47, 0.43, 0.28)
	return Color(0.39, 0.40, 0.27)

static func _build_roads(parent: Node3D, roads: Variant, heights: PackedFloat32Array, count: int, tile_size: float) -> void:
	if not roads is Array or roads.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road_limit := 1800 if PerfOptimizer.is_low_end() else 9000
	var processed_roads := 0
	for road_value in roads:
		if processed_roads >= road_limit:
			break
		if not road_value is Dictionary:
			continue
		var road: Dictionary = road_value
		processed_roads += 1
		var points: Variant = road.get("points", [])
		if not points is Array or points.size() < 2:
			continue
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

		var road_color := _road_color(str(road.get("highway", "road")), str(road.get("surface", "")))
		for segment_index in range(points.size() - 1):
			var center_a: Vector2 = _point2(points[segment_index])
			var center_b: Vector2 = _point2(points[segment_index + 1])
			if center_a.distance_squared_to(center_b) < 0.05:
				continue
			var a2: Vector2 = left_edge[segment_index]
			var b2: Vector2 = right_edge[segment_index]
			var c2: Vector2 = left_edge[segment_index + 1]
			var d2: Vector2 = right_edge[segment_index + 1]
			var y_a := _height_at(a2.x, a2.y, heights, count, tile_size) + 0.12
			var y_b := _height_at(b2.x, b2.y, heights, count, tile_size) + 0.12
			var y_c := _height_at(c2.x, c2.y, heights, count, tile_size) + 0.12
			var y_d := _height_at(d2.x, d2.y, heights, count, tile_size) + 0.12
			tool.set_color(road_color)
			tool.add_vertex(Vector3(a2.x, y_a, -a2.y))
			tool.add_vertex(Vector3(c2.x, y_c, -c2.y))
			tool.add_vertex(Vector3(b2.x, y_b, -b2.y))
			tool.add_vertex(Vector3(b2.x, y_b, -b2.y))
			tool.add_vertex(Vector3(c2.x, y_c, -c2.y))
			tool.add_vertex(Vector3(d2.x, y_d, -d2.y))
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
	var instance := MeshInstance3D.new()
	instance.name = "OSM_RoadNetwork_Mitered"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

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
	var building_count := 0
	var window_vertex_count := 0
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
	var car_limit := 2 if PerfOptimizer.is_low_end() else 5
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
	for offset in range(eligible.size()):
		if spawned >= car_limit:
			break
		var road: Dictionary = eligible[(start_index + offset * 7) % eligible.size()]
		var raw_points: Array = road.get("points", [])
		var route := PackedVector3Array()
		for raw in raw_points:
			var point := _point2(raw)
			var y := _height_at(point.x, point.y, heights, count, tile_size) + 0.16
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
		car.color_index = rng.randi_range(0, 4)
		var models := ["res://assets/models/vehicles/pickup_truck.glb", "res://assets/models/vehicles/suv.glb", "res://assets/models/vehicles/motorcycle.glb"]
		car.vehicle_model = models[rng.randi_range(0, models.size() - 1)]
		var posted_speed_mps := clampf(float(road.get("speed_mps", 8.0)), 3.0, 22.0)
		car.cruise = clampf(posted_speed_mps * rng.randf_range(0.70, 0.88), 3.5, 16.0)
		parent.add_child(car)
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
	var people_limit := 3 if PerfOptimizer.is_low_end() else 9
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
