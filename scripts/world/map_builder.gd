extends Node3D

signal world_initialization_completed
var world_initialized := false
var _loading_status: String = "بدء تهيئة العالم…"
var _district_builder: Districts = null
var _road_builder: RoadBuilder = null
var _perf_optimizer: PerfOptimizer = null

func wait_until_initialized() -> void:
	# polling آمن حتى لا نفقد إشارة الجاهزية إذا اكتمل المشهد قبل اتصال المنتظر.
	while not world_initialized and is_inside_tree():
		await get_tree().process_frame

func is_world_initialized() -> bool:
	return world_initialized

func get_loading_status() -> String:
	return _loading_status

func _set_loading_status(value: String) -> void:
	_loading_status = value
	if is_instance_valid(Loader):
		Loader.set_loading_status(value)

const ConstructionSiteScript = preload("res://scripts/world/construction_site.gd")

const WORLD_HALF := 2200.0 # يُستخدم فقط لمسارات قديمة غير مستدعاة في عالم اليمن الوطني.
const YEMEN_STREAMER_SCRIPT := preload("res://scripts/world/streaming/yemen_geo_streamer.gd")
const YEMEN_PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
var _yemen_streamer: YemenGeoStreamer = null
var _yemen_start_world_xy := Vector2.ZERO
var _yemen_ocean_surface: MeshInstance3D = null
const LandmarkKit := preload("res://scripts/world/landmarks.gd")
var _player: PlayerController = null
var _hud: CanvasLayer = null
var _match_timer_accum: float = 0.0
var _dom_zones: Array = [] # {pos, team, mat, name}
var _remote_players: Dictionary = {} # peer_id -> RemotePlayer
var _doors: Dictionary = {} # door_id -> DoorController
var _next_door_id: int = 0
var _bomb_ring_mat: StandardMaterial3D = null
var _bomb_site_pos := Vector3(0, 0.1, -24)
var _bomb_bot_state := "idle"
var _bomb_work := 0
var _construction: Node3D = null
var _ai_fighters_spawned: bool = false
var _free_roam_encounter_timer: float = 0.0
var _free_roam_encounter_cursor: int = 0
var _stream_anchor_refresh_timer: float = 0.0
var _team_selection_pending: bool = false
var _team_picker_shown: bool = false
var _match_start_pending: bool = true
var _multiplayer_ready_reported: bool = false
var _next_bot_network_id: int = 1
var _world_snapshot_timer: float = 0.0
const WORLD_SNAPSHOT_INTERVAL := 0.2
var _snapshot_tick: int = 0
var _sent_vehicle_states: Dictionary = {} # vehicle_id -> آخر حالة أُرسلت
var _match_snapshot_timer: float = 0.0
var _last_match_active_sent: bool = false
var _network_broadcast_sequence: int = 0
var _grenade_script: Script = preload("res://scripts/weapons/lan_grenade.gd")
var _smoke_script: Script = preload("res://scripts/weapons/lan_smoke_cloud.gd")

var _mat_sand: StandardMaterial3D
var _mat_road: StandardMaterial3D
var _mat_tile: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_roof: StandardMaterial3D
var _mat_curb: StandardMaterial3D
var _mat_stripe: StandardMaterial3D
var _houses: StaticBatch
var _house_detail: StaticBatch

func _ready() -> void:
	if GameState.is_multiplayer and GameState.multiplayer_world_seed != 0:
		seed(GameState.multiplayer_world_seed)
	GameState.reset_match()
	GameState.game_mode = GameState.GameMode.FREE_ROAM # عالم دائم بلا مؤقت أو نهاية جولة.
	GameState.player_team = "blue" # يبقى اللاعبون في فصيل واحد، والأعداء في الفصيل الأحمر.
	GameState.selected_map = 0 # لا توجد خرائط قتال منفصلة؛ اليمن هو عالم المباراة دائماً.
	if GameState.is_multiplayer:
		GameState.match_active = false
	_match_start_pending = true
	_team_selection_pending = _requires_team_selection() and not NetworkManager.is_late_joining_client()
	CrashTrace.mark("بدء عالم اليمن المفتوح للمباراة")
	_set_loading_status("تهيئة عالم اليمن الكامل…")
	_perf_optimizer = PerfOptimizer.new()
	_perf_optimizer.world = self
	add_child(_perf_optimizer)
	_init_materials()
	_setup_environment()
	await get_tree().process_frame

	_yemen_streamer = YEMEN_STREAMER_SCRIPT.new() as YemenGeoStreamer
	_yemen_streamer.name = "YemenLiveGameWorld"
	_yemen_streamer.set_initial_world_offset(Vector2.ZERO)
	if not _yemen_streamer.has_full_yemen_world_data():
		var missing_msg := "بيانات اليمن الوطني الكاملة غير موجودة أو غير مكتملة داخل الحزمة. شغّل GitHub Actions بنطاق full_yemen (OSM + حدود المديريات + DEM + أقنعة اليابسة) ثم أعد التصدير. لم يتم إنشاء ساحة بديلة."
		push_error(missing_msg)
		Loader.show_failure(missing_msg)
		world_initialized = true
		world_initialization_completed.emit()
		return
	add_child(_yemen_streamer)
	_yemen_streamer.tile_status_changed.connect(_on_yemen_tile_status_changed)
	_yemen_start_world_xy = _resolve_yemen_start_world_xy()
	if not _yemen_streamer.has_sector_data_at_world_xy(_yemen_start_world_xy):
		var start_msg := "تعذر العثور على قطاع يابسة صالح لنقطة بداية صنعاء. تحقّق من تغطية DEM وقناع اليابسة وبيانات OSM في حزمة اليمن."
		push_error(start_msg)
		Loader.show_failure(start_msg)
		world_initialized = true
		world_initialization_completed.emit()
		return

	_build_yemen_ocean_surface()
	_spawn_player_and_hud()
	_yemen_streamer.configure(_player)
	_yemen_streamer.teleport_to_world_xy(_yemen_world_xy_for_team(GameState.player_team), 1.25)
	_set_local_player_controls(false)
	_set_loading_status("تحميل تضاريس صنعاء والطرق والمباني القريبة…")
	# لا تبدأ المباراة قبل تحميل قطاعات الأرض الفعلية حول اللاعب.
	await _yemen_streamer.wait_until_initial_tiles_ready()
	if not is_inside_tree():
		return
	if _yemen_streamer.get_loaded_tile_count() <= 0:
		var tile_msg := "لم يتم تحميل أي قطاع جغرافي حول صنعاء. أُوقفت المباراة منعاً للعب فوق أرض وهمية."
		push_error(tile_msg)
		Loader.show_failure(tile_msg)
		world_initialized = true
		world_initialization_completed.emit()
		return

	_setup_multiplayer_hooks()
	_set_loading_status("تجهيز المركبات والإمدادات على تضاريس اليمن…")
	await _spawn_vehicles()
	_setup_construction_site()
	await _spawn_pickups()
	_setup_mode_objects()
	_set_local_player_controls(false)
	_set_loading_status("ربط اللاعبين والأنظمة الجماعية…")
	if GameState.is_multiplayer and not _team_selection_pending:
		await _spawn_ai_fighters()
	world_initialized = true
	_loading_status = "اكتمل تحميل عالم اليمن. جارٍ اعتماد المباراة…"
	CrashTrace.mark("اكتمل تحميل قطاعات عالم اليمن")
	world_initialization_completed.emit()
	var loader_hidden: bool = await Loader.wait_until_hidden()
	if not loader_hidden or not is_inside_tree():
		return
	if GameState.is_multiplayer:
		_setup_multiplayer_extras()
	else:
		if _team_selection_pending:
			_show_team_picker()
		else:
			await _finish_singleplayer_startup()

func _resolve_yemen_start_world_xy() -> Vector2:
	var candidates: Array[Vector2] = [
		YEMEN_PROJECTION.lat_lon_to_xy(15.35386, 44.20588),
		YEMEN_PROJECTION.lat_lon_to_xy(15.3694, 44.1910),
		YEMEN_PROJECTION.lat_lon_to_xy(15.3510, 44.2146),
		YEMEN_PROJECTION.lat_lon_to_xy(15.3490, 44.1980)
	]
	for candidate in candidates:
		if _yemen_streamer.has_sector_data_at_world_xy(candidate):
			return candidate
	return candidates[0]

func _yemen_team_offset(team: String) -> Vector2:
	match team:
		"blue": return Vector2(-22.0, 16.0)
		"red": return Vector2(22.0, -16.0)
		"green": return Vector2(-24.0, -18.0)
		"yellow": return Vector2(24.0, 18.0)
		_: return Vector2(0.0, 22.0)

func _yemen_world_xy_for_team(team: String) -> Vector2:
	var offset := _yemen_team_offset(team)
	return _yemen_start_world_xy + Vector2(offset.x, -offset.y)

func _yemen_grounded_local_position(offset: Vector3, height_offset: float = 0.1) -> Vector3:
	if _yemen_streamer == null:
		return offset
	# كي تتطابق المركبات والإمدادات والأهداف بين المضيف وكل العملاء، تُربط
	# عناصر العالم الثابتة بأصل يمني واحد، لا بموقع لاعب كل جهاز/فريق.
	var world_xy := _yemen_start_world_xy + Vector2(offset.x, -offset.z)
	var local_xy := world_xy - _yemen_streamer.get_world_offset()
	return Vector3(local_xy.x, _yemen_streamer.get_ground_height(world_xy) + height_offset, -local_xy.y)

func _on_yemen_tile_status_changed(message: String) -> void:
	if not world_initialized:
		_set_loading_status(message)

func _build_yemen_ocean_surface() -> void:
	# سطح البحر العالمي عند منسوب الصفر؛ اليابسة ترتفع وفق DEM ويمثل الماء عبر طبقات السواحل.
	var ocean := MeshInstance3D.new()
	ocean.name = "YemenSeaLevelSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600000.0, 2600000.0)
	ocean.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.025, 0.16, 0.25)
	material.roughness = 0.22
	material.metallic = 0.12
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ocean.material_override = material
	ocean.position.y = -0.35
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)
	_yemen_ocean_surface = ocean

func _init_materials() -> void:
	if GameState.selected_map == 1:
		# Urban concrete tint for Mini City map
		_mat_sand = _tex_mat("res://assets/textures/plaster_wall.png", Vector3(28, 28, 1), Color(0.58, 0.60, 0.64))
		_mat_wall = _tex_mat("res://assets/textures/plaster_wall.png", Vector3(2, 1.5, 1), Color(0.84, 0.85, 0.88))
		_mat_roof = StandardMaterial3D.new()
		_mat_roof.albedo_color = Color(0.38, 0.40, 0.44)
	else:
		_mat_sand = _tex_mat("res://assets/textures/desert_ground.png", Vector3.ONE / 14.0, Color(1, 1, 1))
		_mat_sand.uv1_triplanar = true
		_mat_sand.uv1_world_triplanar = true
		_mat_sand.roughness = 1.0
		_mat_wall = _tex_mat("res://assets/textures/plaster_wall.png", Vector3(2, 1.5, 1), Color(1, 1, 1))
		_mat_roof = StandardMaterial3D.new()
		_mat_roof.albedo_color = Color(0.66, 0.56, 0.42)
	_mat_road = _tex_mat("res://assets/textures/asphalt_road.png", Vector3(1, 16, 1), Color(1, 1, 1))
	_mat_tile = _tex_mat("res://assets/textures/tile_floor.png", Vector3(4, 4, 1), Color(1, 1, 1))
	_mat_curb = StandardMaterial3D.new()
	_mat_curb.albedo_color = Color(0.76, 0.72, 0.64)
	_mat_stripe = StandardMaterial3D.new()
	_mat_stripe.albedo_color = Color(0.95, 0.88, 0.68)

func _tex_mat(path: String, uv_scale: Vector3, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	if ResourceLoader.exists(path):
		var tex = load(path)
		if tex is Texture2D:
			mat.albedo_texture = tex
			mat.uv1_scale = uv_scale
	return mat

func _setup_environment() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()

	match GameState.time_of_day:
		1: # Golden Sunset
			sky_mat.sky_top_color = Color(0.24, 0.28, 0.48)
			sky_mat.sky_horizon_color = Color(0.96, 0.56, 0.30)
			sky_mat.ground_horizon_color = Color(0.78, 0.48, 0.32)
			sky_mat.ground_bottom_color = Color(0.25, 0.18, 0.14)
			env.ambient_light_color = Color(0.92, 0.64, 0.46)
			env.ambient_light_energy = 0.65
			env.fog_light_color = Color(0.92, 0.58, 0.38)
			env.fog_density = 0.0046
			sun.rotation_degrees = Vector3(-18, -58, 0)
			sun.light_color = Color(1.0, 0.74, 0.46)
			sun.light_energy = 1.45
		2: # Tactical Night
			sky_mat.sky_top_color = Color(0.03, 0.05, 0.12)
			sky_mat.sky_horizon_color = Color(0.09, 0.13, 0.24)
			sky_mat.ground_horizon_color = Color(0.06, 0.08, 0.14)
			sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.06)
			env.ambient_light_color = Color(0.32, 0.42, 0.66)
			env.ambient_light_energy = 0.55
			env.fog_light_color = Color(0.07, 0.10, 0.18)
			env.fog_density = 0.0058
			sun.rotation_degrees = Vector3(-52, 35, 0)
			sun.light_color = Color(0.56, 0.68, 0.96)
			sun.light_energy = 0.65
		_: # Clear Desert Day (vivid crisp azure sky, neutral clean desert contrast)
			sky_mat.sky_top_color = Color(0.16, 0.48, 0.90)
			sky_mat.sky_horizon_color = Color(0.76, 0.88, 0.96)
			sky_mat.ground_horizon_color = Color(0.82, 0.74, 0.58)
			sky_mat.ground_bottom_color = Color(0.48, 0.39, 0.28)
			env.ambient_light_color = Color(0.88, 0.86, 0.82)
			env.ambient_light_energy = 0.40
			env.fog_light_color = Color(0.82, 0.85, 0.88)
			env.fog_density = 0.0011
			sun.rotation_degrees = Vector3(-46, -34, 0)
			sun.light_color = Color(1.0, 0.97, 0.90)
			sun.light_energy = 1.02
			env.adjustment_enabled = true
			env.adjustment_contrast = 1.06
			env.adjustment_saturation = 1.10

	if GameState.graphics_quality >= 1:
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = sky_mat.sky_horizon_color
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR

	env.fog_enabled = (GameState.graphics_quality >= 1) or (GameState.weather > 0)
	match GameState.weather:
		1: # Sandstorm
			env.fog_enabled = true
			env.fog_light_color = Color(0.78, 0.58, 0.34)
			env.fog_density = 0.022
		2: # Heavy Fog
			env.fog_enabled = true
			env.fog_light_color = Color(0.68, 0.72, 0.76)
			env.fog_density = 0.028
		3: # Tactical Rain
			env.fog_enabled = true
			env.fog_light_color = Color(0.32, 0.38, 0.46)
			env.fog_density = 0.011
	if GameState.graphics_quality == 2 and not PerfOptimizer.is_low_end():
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
	if PerfOptimizer.is_low_end():
		env.fog_enabled = false
		sun.shadow_enabled = false

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun.shadow_enabled = (GameState.graphics_quality >= 1)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 62.0
	add_child(sun)

func _add_solid_box(pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	col.shape = bx
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	add_child(sb)
	return sb

func _add_collider_only(pos: Vector3, size: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	col.shape = bx
	sb.add_child(col)
	add_child(sb)
	return sb

func _build_backdrop_scaled() -> void:
	# نُبعد الأفق ليبقى خارج الخريطة الموسّعة، مع توزيع تحميله على إطارات.
	var first := get_child_count()
	await _build_map_backdrop()
	var k := WORLD_HALF / 145.0
	for i in range(first, get_child_count()):
		var n := get_child(i) as Node3D
		if n and not n is HorizonMountains:
			n.position = Vector3(n.position.x * k, n.position.y, n.position.z * k)
			n.scale = Vector3(n.scale.x * k, n.scale.y, n.scale.z * k)

func _build_cities() -> void:
	var specs := []
	for yc in YemenWorld.CITIES:
		specs.append([str(yc["id"]), str(yc["name"]), yc["pos"], yc["tint"], str(yc.get("architecture", "central_stone"))])
	for city_index in range(specs.size()):
		var spec: Array = specs[city_index]
		var city := City.new()
		city.city_id = spec[0]
		city.city_name = spec[1]
		city.position = spec[2]
		city.tint = spec[3]
		city.architecture_style = str(spec[4]) if spec.size() > 4 else "central_stone"
		add_child(city)
		await get_tree().process_frame
		var car := VehicleController.new()
		car.position = city.position + Vector3(3, 0.2, 12)
		car.set_meta("net_id", 100 + city_index)
		add_child(car)
		if not GameState.is_multiplayer and GameState.game_mode != GameState.GameMode.ZOMBIE:
			var garrison := CityGarrison.new()
			garrison.city = city
			garrison.player = _player
			add_child(garrison)
		await get_tree().process_frame
	# احتفظ بالمدنيين في كل الأطوار؛ يتطابق عددهم الابتدائي في LAN، أما حركة NPC الحية فستدخل مزامنتها ضمن الجزء الرابع.
	_build_highway_signs()
	await _spawn_civilians()
	var compass := CityCompass.new()
	compass.player = _player
	add_child(compass)
	if not GameState.is_multiplayer:
		var tracker := MissionTracker.new()
		tracker.player = _player
		add_child(tracker)
		var drops := AirDropSpawner.new()
		drops.player = _player
		add_child(drops)
	var map_screen := MapScreen.new()
	map_screen.player = _player
	add_child(map_screen)
	var panel := DevelopmentPanel.new()
	panel.player = _player
	add_child(panel)

func _build_highway_signs() -> void:
	var sign_batch := StaticBatch.new(self)
	var post_col := Color(0.26, 0.28, 0.31)
	var board_col := Color(0.08, 0.36, 0.22)
	var signs := YemenWorld.HIGHWAY_SIGNS
	for sp in signs:
		var pos: Vector3 = sp[0]
		var yaw := deg_to_rad(float(sp[1]))
		var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
		sign_batch.box(xf, Vector3(0, 2.8, 0), Vector3(0.22, 5.6, 0.22), post_col, true)
		sign_batch.box(xf, Vector3(0, 5.0, 0.08), Vector3(5.6, 1.35, 0.14), board_col, false)
		var lbl := Label3D.new()
		lbl.text = str(sp[2])
		lbl.font_size = 44
		lbl.pixel_size = 0.0085
		lbl.modulate = Color(0.96, 0.96, 0.90)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = pos + Vector3(0, 5.05, 0)
		add_child(lbl)
	sign_batch.commit(220.0, false)

func _spawn_civilians() -> void:
	var crowd := CivilianManager.new()
	for road in RoadBuilder.ROADS:
		var vertical: bool = road[0] == 0
		var a := Vector2(road[1], road[2]) if vertical else Vector2(road[2], road[1])
		var b := Vector2(road[1], road[3]) if vertical else Vector2(road[3], road[1])
		crowd.roads.append({"a": a, "b": b, "w": road[4]})
	crowd.wander_areas = [{"pos": Vector3(0, 0.06, 0), "r": 9.0}, {"pos": Vector3(-30, 0.06, 204), "r": 9.0}]
	for node in get_tree().get_nodes_in_group("city_hall"):
		var city: Node3D = node.get_meta("city")
		crowd.wander_areas.append({"pos": city.global_position + Vector3(0, 0.06, 0), "r": 8.0})
	crowd.player = _player
	add_child(crowd)
	await get_tree().process_frame

func _build_ground_and_roads() -> void:
	_add_solid_box(Vector3(0, -0.5, 0), Vector3(WORLD_HALF * 2.0, 1.0, WORLD_HALF * 2.0), _mat_sand)
	# Perimeter boundary walls
	_add_solid_box(Vector3(0, 2.0, -WORLD_HALF), Vector3(WORLD_HALF * 2.0, 4.0, 2.0), _mat_wall)
	_add_solid_box(Vector3(0, 2.0, WORLD_HALF), Vector3(WORLD_HALF * 2.0, 4.0, 2.0), _mat_wall)
	_add_solid_box(Vector3(-WORLD_HALF, 2.0, 0), Vector3(2.0, 4.0, WORLD_HALF * 2.0), _mat_wall)
	_add_solid_box(Vector3(WORLD_HALF, 2.0, 0), Vector3(2.0, 4.0, WORLD_HALF * 2.0), _mat_wall)

	_road_builder = RoadBuilder.new()
	add_child(_road_builder)
	_district_builder = Districts.new()
	add_child(_district_builder)

func _build_district_roads() -> void:
	pass # صارت ضمن RoadBuilder

func _build_street_lights() -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.22, 0.24, 0.28)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.92, 0.72)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.86, 0.56)
	bulb_mat.emission_energy_multiplier = 4.0 if GameState.time_of_day >= 1 else 0.8

	var positions := [
		Vector3(-7.0, 0, -14), Vector3(7.0, 0, -14),
		Vector3(-7.0, 0, 14),  Vector3(7.0, 0, 14),
		Vector3(-24, 0, -7.0), Vector3(24, 0, 7.0),
	]
	for lane_z in [-120.0, -60.0, 60.0, 120.0]:
		positions.append(Vector3(-8.0, 0, lane_z))
		positions.append(Vector3(8.0, 0, lane_z))
	for lane_x in [-120.0, -60.0, 60.0, 120.0]:
		positions.append(Vector3(lane_x, 0, -8.0))
		positions.append(Vector3(lane_x, 0, 8.0))
	for lane_z in [-120.0, 0.0, 120.0]:
		positions.append(Vector3(-82.0, 0, lane_z))
		positions.append(Vector3(82.0, 0, lane_z))
	for lane_x in [-120.0, 0.0, 120.0]:
		positions.append(Vector3(lane_x, 0, -82.0))
		positions.append(Vector3(lane_x, 0, 82.0))
	var built := 0
	for p in positions:
		# Concrete pedestal base rooted cleanly in ground
		var base := MeshInstance3D.new()
		var bcm := CylinderMesh.new()
		bcm.top_radius = 0.20; bcm.bottom_radius = 0.26; bcm.height = 0.42
		base.mesh = bcm
		base.material_override = _mat_curb
		base.position = p + Vector3(0, 0.21, 0)
		add_child(base)

		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.075
		cm.bottom_radius = 0.11
		cm.height = 5.7
		pole.mesh = cm
		pole.material_override = pole_mat
		pole.position = p + Vector3(0, 3.05, 0)
		add_child(pole)

		# Horizontal streetlamp arm facing inward toward road
		var arm_dir: float = -1.0 if p.x > 0.0 else 1.0
		var arm := MeshInstance3D.new()
		var abm := BoxMesh.new()
		abm.size = Vector3(1.15, 0.08, 0.09)
		arm.mesh = abm
		arm.material_override = pole_mat
		arm.position = p + Vector3(arm_dir * 0.52, 5.82, 0)
		add_child(arm)

		var hood := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = Vector3(0.46, 0.10, 0.26)
		hood.mesh = hbm
		hood.material_override = pole_mat
		hood.position = p + Vector3(arm_dir * 1.05, 5.82, 0)
		add_child(hood)

		var lamp := MeshInstance3D.new()
		var lbm := BoxMesh.new()
		lbm.size = Vector3(0.36, 0.05, 0.18)
		lamp.mesh = lbm
		lamp.material_override = bulb_mat
		lamp.position = p + Vector3(arm_dir * 1.05, 5.75, 0)
		add_child(lamp)

		if GameState.time_of_day >= 1 and GameState.graphics_quality >= 2 and not PerfOptimizer.is_low_end():
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.84, 0.54)
			l.light_energy = 2.6 if GameState.time_of_day == 2 else 1.4
			l.omni_range = 18.0
			l.position = p + Vector3(0, 5.6, 0)
			add_child(l)
		built += 1
		if built % 2 == 0:
			await get_tree().process_frame

func _build_map_backdrop() -> void:
	if GameState.selected_map == 1:
		# أفق المدينة مبني بالكود: كان city_mini.glb يضيف مئات أسطح الرسم.
		var corner := 0
		for cfg in [
			{"pos": Vector3(-188, -1, -188), "rot": 0.0},
			{"pos": Vector3(188, -1, -188),  "rot": 90.0},
			{"pos": Vector3(188, -1, 188),   "rot": 180.0},
			{"pos": Vector3(-188, -1, 188),  "rot": -90.0},
		]:
			var holder := Node3D.new()
			holder.position = cfg["pos"]
			holder.rotation_degrees = Vector3(0, float(cfg["rot"]), 0)
			add_child(holder)
			var batch := StaticBatch.new(holder)
			batch.CHUNK_OVERRIDE = 1.0
			LandmarkKit.skyline(batch, Transform3D.IDENTITY, 4100 + corner)
			batch.commit(0.0, false)
			corner += 1
			await get_tree().process_frame
	else:
		add_child(HorizonMountains.new())

func _build_enterable_houses() -> void:
	# كل البيوت الستة عشر تبقى متاحة؛ توزيع الإنشاء على إطارات يمنع قفزة التحميل.
	_houses = StaticBatch.new(self)
	_house_detail = StaticBatch.new(self)
	var house_positions := [
		{"pos": Vector3(-20, 0, -20), "rot": 0.0},
		{"pos": Vector3(20, 0, -20), "rot": 180.0},
		{"pos": Vector3(-20, 0, 20), "rot": 0.0},
		{"pos": Vector3(20, 0, 20), "rot": 180.0},
		{"pos": Vector3(-48, 0, -48), "rot": 90.0},
		{"pos": Vector3(48, 0, -48), "rot": -90.0},
		{"pos": Vector3(-48, 0, 48), "rot": 90.0},
		{"pos": Vector3(48, 0, 48), "rot": -90.0},
	]
	for cfg in house_positions:
		_build_single_enterable_house(cfg["pos"], cfg["rot"])
		await get_tree().process_frame
	var simple_homes := [
		{"pos": Vector3(-108, 0, -48), "rot": 90.0, "tint": Color(0.72, 0.60, 0.44)},
		{"pos": Vector3(108, 0, -48), "rot": -90.0, "tint": Color(0.62, 0.66, 0.68)},
		{"pos": Vector3(-108, 0, 48), "rot": 90.0, "tint": Color(0.66, 0.52, 0.39)},
		{"pos": Vector3(108, 0, 48), "rot": -90.0, "tint": Color(0.72, 0.68, 0.54)},
		{"pos": Vector3(-48, 0, -108), "rot": 0.0, "tint": Color(0.64, 0.61, 0.55)},
		{"pos": Vector3(48, 0, -108), "rot": 180.0, "tint": Color(0.68, 0.57, 0.46)},
		{"pos": Vector3(-48, 0, 108), "rot": 0.0, "tint": Color(0.58, 0.62, 0.60)},
		{"pos": Vector3(48, 0, 108), "rot": 180.0, "tint": Color(0.72, 0.61, 0.49)},
	]
	for cfg in simple_homes:
		_build_simple_walk_in_house(cfg["pos"], float(cfg["rot"]), cfg["tint"])
		await get_tree().process_frame
	_houses.commit(0.0)
	_house_detail.commit(90.0, false)
	_houses = null
	_house_detail = null

func _house_part(base: Transform3D, pos: Vector3, size: Vector3, material: Material, solid: bool) -> void:
	var sm := material as StandardMaterial3D
	if sm.albedo_texture != null:
		_houses.box(base, pos, size, Color.WHITE, solid, sm)
	elif sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		_houses.box(base, pos, size, Color.WHITE, solid, _houses.special("glass", sm.albedo_color))
	else:
		_houses.box(base, pos, size, sm.albedo_color, solid)

func _build_simple_walk_in_house(origin: Vector3, rot_deg: float, tint: Color) -> void:
	var house := Node3D.new()
	house.position = origin
	house.rotation_degrees.y = rot_deg
	add_child(house)
	var house_collision := StaticBody3D.new()
	house_collision.collision_layer = 1
	house.add_child(house_collision)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = tint
	wall_mat.roughness = 0.92
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = tint.darkened(0.28)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.20, 0.43, 0.56, 0.72)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var add_part := func(pos: Vector3, sz: Vector3, mat: Material, solid: bool):
		_house_part(house.transform, pos, sz, mat, solid)

	# Floor and four walls. A 1.8 m doorway remains open on the street-facing side.
	add_part.call(Vector3(0, 0.10, 0), Vector3(10.5, 0.20, 8.5), _mat_tile, true)
	add_part.call(Vector3(0, 1.75, -4.1), Vector3(10.5, 3.5, 0.30), wall_mat, true)
	add_part.call(Vector3(-5.1, 1.75, 0), Vector3(0.30, 3.5, 8.5), wall_mat, true)
	add_part.call(Vector3(5.1, 1.75, 0), Vector3(0.30, 3.5, 8.5), wall_mat, true)
	add_part.call(Vector3(-3.0, 1.75, 4.1), Vector3(4.3, 3.5, 0.30), wall_mat, true)
	add_part.call(Vector3(3.0, 1.75, 4.1), Vector3(4.3, 3.5, 0.30), wall_mat, true)
	add_part.call(Vector3(0, 3.00, 4.1), Vector3(1.9, 1.05, 0.32), wall_mat, true)
	add_part.call(Vector3(0, 3.55, 0), Vector3(11.1, 0.28, 9.1), roof_mat, true)
	# Interior dividing wall creating 2 rooms with open passage
	add_part.call(Vector3(-2.6, 1.75, 0.0), Vector3(4.8, 3.5, 0.22), wall_mat, true)
	add_part.call(Vector3(3.4, 1.75, 0.0), Vector3(3.2, 3.5, 0.22), wall_mat, true)
	# Roof parapets finish the flat roof silhouette.
	add_part.call(Vector3(0, 4.0, -4.4), Vector3(11.0, 0.8, 0.25), wall_mat, true)
	add_part.call(Vector3(-5.4, 4.0, 0), Vector3(0.25, 0.8, 8.8), wall_mat, true)
	add_part.call(Vector3(5.4, 4.0, 0), Vector3(0.25, 0.8, 8.8), wall_mat, true)
	add_part.call(Vector3(0, 4.0, 4.4), Vector3(11.0, 0.8, 0.25), wall_mat, true)
	# Sealed full-width interactive door matching the 1.80m doorway opening.
	var entry_door := DoorController.new()
	entry_door.door_id = _next_door_id
	_doors[_next_door_id] = entry_door
	_next_door_id += 1
	entry_door.position = Vector3(-0.90, 0.0, 4.10)
	house.add_child(entry_door)
	# Front windows and a simple interior partition/furniture silhouette.
	add_part.call(Vector3(-3.25, 2.05, 4.27), Vector3(1.10, 0.85, 0.06), glass_mat, false)
	add_part.call(Vector3(3.25, 2.05, 4.27), Vector3(1.10, 0.85, 0.06), glass_mat, false)
	# Small exterior step helps the doorway read clearly.
	add_part.call(Vector3(0, 0.04, 4.9), Vector3(2.2, 0.08, 1.2), _mat_curb, false)
	var entry_ramp := CollisionShape3D.new()
	var er_box := BoxShape3D.new()
	er_box.size = Vector3(2.1, 0.12, 1.85)
	entry_ramp.shape = er_box
	entry_ramp.position = Vector3(0.0, 0.04, 4.82)
	entry_ramp.rotation_degrees = Vector3(7.5, 0.0, 0.0)
	house_collision.add_child(entry_ramp)

	if PerfOptimizer.is_low_end() or GameState.is_multiplayer:
		return
	var d := func(pos: Vector3, sz: Vector3, color: Color, _solid: bool):
		_house_detail.box(house.transform, pos, sz, color, false)
	var n := int(absf(origin.x) + absf(origin.z))
	var y := 0.16
	# المجلس (الغرفة الأمامية)
	HouseProps.majlis(d, Vector3(-3.1, y, 3.55), 3.2, false, 1.0, n)
	HouseProps.majlis(d, Vector3(-4.55, y, 1.8), 2.6, true, -1.0, n)
	HouseProps.rug(d, Vector3(-2.3, y, 1.9), Vector2(3.0, 2.2), HouseProps.tone(n, 0.7, 0.5))
	HouseProps.table_set(d, Vector3(-2.3, y, 1.9), n)
	HouseProps.television(d, Vector3(4.6, y, 2.0), true)
	HouseProps.plant(d, Vector3(4.45, y, 3.55), true)
	HouseProps.picture(d, Vector3(-4.92, 2.05, 1.8), true, n)
	# غرفة النوم والمطبخ (الخلفية)
	HouseProps.bed(d, Vector3(-3.4, y, -2.6), n)
	HouseProps.wardrobe(d, Vector3(-0.4, y, -3.65), false)
	HouseProps.shelf(d, Vector3(4.7, y, -1.6), true, n)
	d.call(Vector3(2.6, 0.62, -3.65), Vector3(1.8, 0.92, 0.6), HouseProps.WHITE, false)
	HouseProps.kitchen_top(d, Vector3(2.75, 1.08, -3.65), false)
	for z in [-2.0, 2.0]:
		HouseProps.lamp(d, Vector3(0.0, 3.4, z))
	# الخارج
	for x in [-1.3, 1.3]:
		HouseProps.lantern(d, Vector3(x, 2.3, 4.32))
		HouseProps.plant(d, Vector3(x * 1.55, 0, 4.6))
	HouseProps.bench(d, Vector3(-3.6, 0, 4.65))
	for x in [-3.25, 3.25]:
		HouseProps.flower_box(d, Vector3(x, 1.5, 4.36), false, n)
	HouseProps.air_unit(d, Vector3(5.42, 2.4, -2.0), true)
	HouseProps.dish(d, Vector3(3.6, 3.69, -2.8))

func _build_single_enterable_house(origin: Vector3, rot_deg: float) -> void:
	var root := Node3D.new()
	root.position = origin
	root.rotation_degrees = Vector3(0, rot_deg, 0)
	add_child(root)

	var w := 11.0
	var d := 9.0
	var h := 3.6
	var t := 0.35

	var add_local = func(lp: Vector3, sz: Vector3, mat: Material):
		_house_part(root.transform, lp, sz, mat, true)

	add_local.call(Vector3(0, 0.1, 0), Vector3(w, 0.2, d), _mat_tile)
	add_local.call(Vector3(0, h, 0), Vector3(w + 0.4, 0.3, d + 0.4), _mat_roof)
	# Full 4-side roof parapet walls
	add_local.call(Vector3(0, h + 0.55, -d / 2), Vector3(w + 0.4, 0.85, 0.3), _mat_wall)
	add_local.call(Vector3(0, h + 0.55, d / 2), Vector3(w + 0.4, 0.85, 0.3), _mat_wall)
	add_local.call(Vector3(w / 2, h + 0.55, 0), Vector3(0.3, 0.85, d + 0.4), _mat_wall)
	add_local.call(Vector3(-w / 2, h + 0.55, -2.3), Vector3(0.3, 0.85, 4.4), _mat_wall)

	add_local.call(Vector3(0, h / 2, -d / 2), Vector3(w, h, t), _mat_wall)
	add_local.call(Vector3(-w / 2, h / 2, 0), Vector3(t, h, d), _mat_wall)
	# Right wall with window opening
	add_local.call(Vector3(w / 2, 0.65, 0), Vector3(t, 1.3, d), _mat_wall)
	add_local.call(Vector3(w / 2, 3.05, 0), Vector3(t, 1.1, d), _mat_wall)
	add_local.call(Vector3(w / 2, h / 2, -3.0), Vector3(t, h, 3.0), _mat_wall)
	add_local.call(Vector3(w / 2, h / 2, 3.0), Vector3(t, h, 3.0), _mat_wall)

	# Front wall with doorway opening
	add_local.call(Vector3(-3.2, h / 2, d / 2), Vector3(4.6, h, t), _mat_wall)
	add_local.call(Vector3(3.2, h / 2, d / 2), Vector3(4.6, h, t), _mat_wall)
	add_local.call(Vector3(0, 3.14, d / 2), Vector3(1.9, 0.92, t), _mat_wall)
	# Interior dividing wall (living room + bedroom) with open doorway
	add_local.call(Vector3(-2.6, h / 2, -0.4), Vector3(5.2, h, 0.22), _mat_wall)
	add_local.call(Vector3(3.6, h / 2, -0.4), Vector3(3.4, h, 0.22), _mat_wall)
	# Terracotta architectural cornice trim along first-floor roofline
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.68, 0.42, 0.28)
	trim_mat.roughness = 0.82
	add_local.call(Vector3(0.0, h - 0.16, d / 2.0 + 0.12), Vector3(w + 0.45, 0.24, 0.22), trim_mat)
	# Second-floor penthouse room on roof (open balcony terrace in front!)
	var h2 := 3.1
	add_local.call(Vector3(0.0, h + h2, -1.6), Vector3(8.4, 0.26, 5.4), _mat_roof)
	# Rooftop water tank & AC silhouette for realistic desert skyline
	var tank_mat := StandardMaterial3D.new()
	tank_mat.albedo_color = Color(0.84, 0.86, 0.88)
	tank_mat.roughness = 0.45
	add_local.call(Vector3(2.8, h + h2 + 0.72, -2.6), Vector3(1.2, 1.35, 1.2), tank_mat)
	add_local.call(Vector3(-2.6, h + h2 + 0.42, -2.8), Vector3(1.1, 0.72, 0.85), _mat_curb)
	add_local.call(Vector3(0.0, h + h2 * 0.5, -4.15), Vector3(8.2, h2, 0.28), _mat_wall)
	add_local.call(Vector3(-3.95, h + h2 * 0.5, -1.6), Vector3(0.28, h2, 5.2), _mat_wall)
	add_local.call(Vector3(3.95, h + h2 * 0.5, -1.6), Vector3(0.28, h2, 5.2), _mat_wall)
	add_local.call(Vector3(-2.35, h + h2 * 0.5, 0.95), Vector3(3.2, h2, 0.28), _mat_wall)
	add_local.call(Vector3(2.35, h + h2 * 0.5, 0.95), Vector3(3.2, h2, 0.28), _mat_wall)
	add_local.call(Vector3(0.0, h + h2 - 0.36, 0.95), Vector3(1.7, 0.72, 0.28), _mat_wall)

	# Doorway threshold ramp (smoothly climbs 0.20m floor lip!)
	var door_ramp_sb := StaticBody3D.new()
	door_ramp_sb.collision_layer = 1
	var dr_col := CollisionShape3D.new()
	var dr_box := BoxShape3D.new()
	dr_box.size = Vector3(2.0, 0.12, 1.65)
	dr_col.shape = dr_box
	door_ramp_sb.position = Vector3(0.0, 0.04, d / 2.0 + 0.65)
	door_ramp_sb.rotation_degrees = Vector3(7.5, 0.0, 0.0)
	door_ramp_sb.add_child(dr_col)
	root.add_child(door_ramp_sb)

	# Smooth 10-step exterior stairs visual + continuous invisible climbable ramp!
	for step in range(10):
		var sy: float = 0.18 + float(step) * 0.35
		var sz: float = -4.2 + float(step) * 0.72
		var step_mi := MeshInstance3D.new()
		var step_bm := BoxMesh.new()
		step_bm.size = Vector3(1.7, 0.36, 0.78)
		step_mi.mesh = step_bm
		step_mi.material_override = _mat_curb
		step_mi.position = Vector3(-w / 2.0 - 1.0, sy, sz)
		root.add_child(step_mi)
	var stair_ramp_sb := StaticBody3D.new()
	stair_ramp_sb.collision_layer = 1
	var sr_col := CollisionShape3D.new()
	var sr_box := BoxShape3D.new()
	sr_box.size = Vector3(2.5, 0.16, 9.4)
	sr_col.shape = sr_box
	# Bottom edge starts BELOW y=0.0 so CharacterBody3D glides up effortlessly with zero lip!
	stair_ramp_sb.position = Vector3(-w / 2.0 - 1.0, 1.62, -0.95)
	stair_ramp_sb.rotation_degrees = Vector3(-24.8, 0.0, 0.0)
	stair_ramp_sb.add_child(sr_col)
	root.add_child(stair_ramp_sb)
	add_local.call(Vector3(-w / 2.0 - 0.65, h - 0.05, 3.0), Vector3(2.2, 0.25, 1.9), _mat_curb)

	var door := DoorController.new()
	door.door_id = _next_door_id
	_doors[_next_door_id] = door
	_next_door_id += 1
	door.position = Vector3(-0.90, 0.2, d / 2)
	root.add_child(door)

	if PerfOptimizer.is_low_end() or GameState.is_multiplayer:
		return
	var d_box := func(pos: Vector3, sz: Vector3, color: Color, _solid: bool):
		_house_detail.box(root.transform, pos, sz, color, false)
	var n := int(absf(origin.x) * 0.5 + absf(origin.z))
	var y := 0.16
	# المجلس (الغرفة الأمامية)
	HouseProps.majlis(d_box, Vector3(-3.2, y, 3.9), 3.4, false, 1.0, n)
	HouseProps.majlis(d_box, Vector3(-4.95, y, 1.9), 2.8, true, -1.0, n)
	HouseProps.rug(d_box, Vector3(-2.6, y, 2.1), Vector2(3.0, 2.3), HouseProps.tone(n, 0.7, 0.5))
	HouseProps.table_set(d_box, Vector3(-2.6, y, 2.1), n)
	HouseProps.television(d_box, Vector3(2.9, y, 0.0), false)
	HouseProps.plant(d_box, Vector3(4.9, y, 3.9), true)
	HouseProps.shelf(d_box, Vector3(5.1, y, 1.9), true, n)
	HouseProps.picture(d_box, Vector3(-5.3, 2.2, 1.9), true, n)
	# غرفة النوم
	HouseProps.rug(d_box, Vector3(-1.0, y, -2.4), Vector2(2.4, 2.0), HouseProps.tone(n + 3, 0.55, 0.55))
	HouseProps.picture(d_box, Vector3(-3.3, 2.1, -4.3), false, n + 2)
	HouseProps.shelf(d_box, Vector3(5.1, y, -1.8), true, n + 4, true)
	for z in [-2.4, 2.0]:
		HouseProps.lamp(d_box, Vector3(0.0, h - 0.15, z))
	# الخارج
	for x in [-1.3, 1.3]:
		HouseProps.lantern(d_box, Vector3(x, 2.3, 4.72))
		HouseProps.plant(d_box, Vector3(x * 1.55, 0, 5.0))
	HouseProps.bench(d_box, Vector3(3.6, 0, 5.1))
	HouseProps.mat(d_box, Vector3(0, 0.08, 5.0), n)
	for x in [-3.2, 3.2]:
		HouseProps.flower_box(d_box, Vector3(x, 1.3, 4.82), false, n)
	HouseProps.air_unit(d_box, Vector3(5.82, 2.7, -3.0), true)

	var lamp_light := OmniLight3D.new()
	lamp_light.light_color = Color(1.0, 0.88, 0.65)
	lamp_light.light_energy = 2.4 if GameState.time_of_day == 2 else 1.5
	lamp_light.omni_range = 10.0
	lamp_light.visible = (GameState.time_of_day >= 1)
	lamp_light.position = Vector3(0, 2.9, 0)
	root.add_child(lamp_light)

	_place_glb_fitted(root, "res://assets/models/props/bed_twin.glb", Vector3(-3.3, 0.2, -2.5), Vector3(0, 90, 0), 2.15, false, true)
	_place_glb_fitted(root, "res://assets/models/props/night_stand.glb", Vector3(-4.5, 0.2, -1.0), Vector3.ZERO, 0.65, true, true)
	_place_glb_fitted(root, "res://assets/models/props/table_lamp.glb", Vector3(-4.5, 0.85, -1.0), Vector3.ZERO, 0.45, true, false)
	_place_glb_fitted(root, "res://assets/models/props/boxes.glb", Vector3(3.5, 0.2, -2.8), Vector3(0, 20, 0), 1.15, true, true)
	# Interior hiding wardrobe (crouch beside/inside shadow zone to hide)
	var ward := MeshInstance3D.new()
	var wbm := BoxMesh.new()
	wbm.size = Vector3(1.4, 2.2, 0.65)
	ward.mesh = wbm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.28, 0.20, 0.14)
	ward.material_override = wmat
	ward.position = Vector3(-1.2, 1.3, -3.95)
	root.add_child(ward)
	var hide_area := Area3D.new()
	hide_area.collision_layer = 0
	hide_area.collision_mask = 2
	hide_area.position = Vector3(3.4, 1.1, -1.6)
	var hide_area_id := hide_area.get_instance_id()
	var hcol := CollisionShape3D.new()
	var hbox := BoxShape3D.new()
	hbox.size = Vector3(2.8, 2.2, 2.6)
	hcol.shape = hbox
	hide_area.add_child(hcol)
	hide_area.body_entered.connect(func(b):
		if b is PlayerController: b.set_cover_zone(true, hide_area_id)
	)
	hide_area.body_exited.connect(func(b):
		if b is PlayerController: b.set_cover_zone(false, hide_area_id)
	)
	root.add_child(hide_area)

func _place_glb_fitted(parent: Node3D, path: String, pos: Vector3, rot_deg: Vector3, target_size: float, by_height: bool = true, add_solid_col: bool = false) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var sc: PackedScene = load(path)
	if sc == null:
		return null
	var inst := sc.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees = rot_deg
	var aabb := ModelUtils.fit_to_height(inst, target_size, true) if by_height else ModelUtils.fit_to_max_dim(inst, target_size, false, true)
	parent.add_child(inst)
	if add_solid_col:
		var col_sz := Vector3(maxf(aabb.size.x * 0.85, 0.6), maxf(aabb.size.y * 0.9, 1.0), maxf(aabb.size.z * 0.85, 0.6))
		var body := _add_collider_only(pos + Vector3(0, col_sz.y * 0.5, 0), col_sz)
		# التصادم يتبع البيت نفسه، وإلا تكدّس أثاث كل البيوت غير مرئي وسط التقاطع
		if parent != self:
			body.reparent(parent, false)
	return inst

func _build_scenic_town_and_cover() -> void:
	# مبانٍ معلمية تُنشأ بالتتابع حتى لا تتجمع كلفة المجسمات والتصادمات في إطار واحد.
	var landmarks := StaticBatch.new(self)
	var landmark_detail: StaticBatch = null if (PerfOptimizer.is_low_end() or GameState.is_multiplayer) else StaticBatch.new(self)
	for spec in [
		["apartments", Vector3(-116, 0, -106), 90.0], ["house_dome", Vector3(116, 0, -106), -90.0],
		["town_house", Vector3(-116, 0, 106), 90.0], ["old_hotel", Vector3(116, 0, 106), -90.0],
		["villa", Vector3(-27, 0, -122), 0.0],
	]:
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(spec[2])), spec[1])
		TownBuilding.build(landmarks, self, xf, spec[0], landmark_detail)
		await get_tree().process_frame
	# بوابة الطريق: كانت مجسماً بتصادم مصمت يسد الطريق الرئيسي.
	LandmarkKit.gate(landmarks, Transform3D(Basis.IDENTITY, Vector3(0, 0, 126)), 13.0, 4.0, 9.0, LandmarkKit.STONE_DARK.lightened(0.15))
	landmarks.commit(0.0)
	if landmark_detail != null:
		landmark_detail.commit(110.0, false)
	await get_tree().process_frame
	# Tactical cover walls around central plaza.
	var cover_walls := [
		{"pos": Vector3(-11, 0, -11), "rot": Vector3(0, 45, 0)},
		{"pos": Vector3(11, 0, -11), "rot": Vector3(0, -45, 0)},
		{"pos": Vector3(-11, 0, 11), "rot": Vector3(0, -45, 0)},
		{"pos": Vector3(11, 0, 11), "rot": Vector3(0, 45, 0)},
		{"pos": Vector3(-15, 0, -20), "rot": Vector3(0, 90, 0)},
	]
	for cw in cover_walls:
		_place_glb_fitted(self, "res://assets/models/buildings/wall.glb", cw["pos"], cw["rot"], 1.55, true, true)
		await get_tree().process_frame
	var barrels := [
		Vector3(-8, 0, -8), Vector3(8, 0, -8), Vector3(-8, 0, 8), Vector3(8, 0, 8),
		Vector3(-12, 0, 8.5), Vector3(12, 0, -8.5)
	]
	for bp in barrels:
		_place_glb_fitted(self, "res://assets/models/props/barrel.glb", bp, Vector3.ZERO, 1.15, true, false)
		_add_collider_only(bp + Vector3(0, 0.57, 0), Vector3(0.85, 1.15, 0.85))
		await get_tree().process_frame
	var palms := [
		Vector3(-30, 0, -10), Vector3(30, 0, -10), Vector3(-30, 0, 10), Vector3(30, 0, 10),
		Vector3(-14, 0, -42), Vector3(14, 0, -42), Vector3(-14, 0, 42), Vector3(14, 0, 42),
		Vector3(-55, 0, 10), Vector3(55, 0, -10), Vector3(-92, 0, -92), Vector3(92, 0, -92),
		Vector3(-92, 0, 92), Vector3(92, 0, 92), Vector3(-132, 0, 10), Vector3(132, 0, -10),
		Vector3(10, 0, -132), Vector3(-10, 0, 132),
	]
	for pp in palms:
		_spawn_clean_palm(pp, randf_range(0.90, 1.20))
		_add_collider_only(pp + Vector3(0, 2.5, 0), Vector3(0.65, 5.0, 0.65))
		await get_tree().process_frame
	var rocks := [
		Vector3(-129, 0, -129), Vector3(129, 0, -129), Vector3(-129, 0, 129), Vector3(129, 0, 129),
		Vector3(-88, 0, -18), Vector3(88, 0, 18), Vector3(-18, 0, 88), Vector3(18, 0, -88),
	]
	for rp in rocks:
		_place_glb_fitted(self, "res://assets/models/props/rock.glb", rp, Vector3(0, randf() * 360.0, 0), 2.5, true, true)
		await get_tree().process_frame

func _get_team_spawn(team: String) -> Vector3:
	if _yemen_streamer != null:
		var world_xy := _yemen_world_xy_for_team(team)
		var offset := world_xy - _yemen_streamer.get_world_offset()
		return Vector3(offset.x, _yemen_streamer.get_ground_height(world_xy) + 1.25, -offset.y)
	match team:
		"blue": return Vector3(0, 1.2, 26)
		"red": return Vector3(0, 1.2, -26)
		"green": return Vector3(-28, 1.2, 0)
		"yellow": return Vector3(28, 1.2, 0)
		_: return Vector3(0, 1.2, 24)

func _build_cover_bushes_and_beacons() -> void:
	var bush_spots := [
		Vector3(-12, 0, -10), Vector3(12, 0, -10),
		Vector3(-12, 0, 10), Vector3(12, 0, 10),
		Vector3(-33, 0, -12), Vector3(32.5, 0, 18),
		Vector3(14, 0, 30.5), Vector3(-12, 0, -23),
	]
	var bush_mat := StandardMaterial3D.new()
	bush_mat.albedo_color = Color(0.22, 0.42, 0.18)
	bush_mat.roughness = 0.92
	for bp in bush_spots:
		var bnode := Node3D.new()
		bnode.position = bp
		for offset in [Vector3(0, 0.72, 0), Vector3(0.7, 0.56, 0.4), Vector3(-0.65, 0.58, -0.35)]:
			var m := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.95
			sm.height = 1.45
			m.mesh = sm
			m.material_override = bush_mat
			m.position = offset
			bnode.add_child(m)
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 2
		var area_id := area.get_instance_id()
		var col := CollisionShape3D.new()
		var shp := SphereShape3D.new()
		shp.radius = 1.85
		col.shape = shp
		col.position = Vector3(0, 0.85, 0)
		area.add_child(col)
		area.body_entered.connect(func(b):
			if b is PlayerController: b.set_cover_zone(true, area_id)
		)
		area.body_exited.connect(func(b):
			if b is PlayerController: b.set_cover_zone(false, area_id)
		)
		bnode.add_child(area)
		add_child(bnode)
		await get_tree().process_frame
	for t in GameState.get_active_teams():
		var sp := _get_team_spawn(t)
		var beacon := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.14
		bm.bottom_radius = 0.14
		bm.height = 3.2
		beacon.mesh = bm
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = GameState.get_team_color(t)
		tmat.emission_enabled = true
		tmat.emission = tmat.albedo_color
		beacon.material_override = tmat
		beacon.position = Vector3(sp.x, 1.6, sp.z)
		add_child(beacon)
		await get_tree().process_frame

func _spawn_vehicles() -> void:
	if _yemen_streamer != null:
		await _spawn_yemen_vehicles()
		return
	var specs := [
		{"net_id": 0, "id": "pickup", "name": "بيك أب شاص", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.76, 0.66, 0.46), "pos": Vector3(-3.2, 0.1, 16.0), "rot": 0.0, "target_h": 1.85, "speed": 22.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 1, "id": "suv", "name": "دفع رباعي SUV", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.92, 0.92, 0.90), "pos": Vector3(3.2, 0.1, -16.0), "rot": 180.0, "target_h": 1.72, "speed": 20.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 2, "id": "buggy", "name": "عربة صحراوية", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.84, 0.42, 0.14), "pos": Vector3(14.0, 0.1, 3.0), "rot": -90.0, "target_h": 1.40, "speed": 26.0, "hp": 180, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 3, "id": "motorcycle", "name": "دراجة نارية", "model": "res://assets/models/vehicles/motorcycle.glb", "pos": Vector3(-14.0, 0.1, -3.0), "rot": 90.0, "target_h": 1.35, "speed": 28.0, "hp": 130, "tint": Color(0.84, 0.16, 0.14), "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
		{"net_id": 4, "id": "pickup", "name": "بيك أب أزرق", "model": "res://assets/models/vehicles/pickup_truck.glb", "pos": Vector3(-42.0, 0.1, -24.0), "rot": 90.0, "target_h": 1.85, "speed": 22.0, "hp": 260, "tint": Color(0.18, 0.34, 0.58), "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 5, "id": "suv", "name": "دفع رباعي عسكري", "model": "res://assets/models/vehicles/suv.glb", "pos": Vector3(42.0, 0.1, 24.0), "rot": -90.0, "target_h": 1.72, "speed": 20.0, "hp": 300, "tint": Color(0.28, 0.36, 0.24), "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 6, "id": "motorcycle", "name": "دراجة رياضية", "model": "res://assets/models/vehicles/motorcycle.glb", "pos": Vector3(18.0, 0.1, -18.0), "rot": 0.0, "target_h": 1.35, "speed": 29.0, "hp": 130, "tint": Color(0.14, 0.42, 0.82), "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
		# سيارات الحي التجاري (استبدلت المجسمات الثابتة بسيارات حقيقية قابلة للركوب والقيادة)
		{"net_id": 7, "id": "suv", "name": "دفع رباعي تجاري", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.26, 0.30, 0.36), "pos": Vector3(182.6, 0.1, -262.0), "rot": 0.0, "target_h": 1.72, "speed": 21.0, "hp": 290, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 8, "id": "pickup", "name": "بيك أب تجاري", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.70, 0.24, 0.20), "pos": Vector3(182.6, 0.1, -202.0), "rot": 0.0, "target_h": 1.85, "speed": 22.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 9, "id": "suv", "name": "دفع رباعي فضي", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.76, 0.78, 0.80), "pos": Vector3(182.6, 0.1, -142.0), "rot": 180.0, "target_h": 1.72, "speed": 21.0, "hp": 290, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		# سيارات خط السفر ومحطات البنزين
		{"net_id": 10, "id": "pickup", "name": "بيك أب محطة صنعاء الشرقية", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.84, 0.78, 0.62), "pos": Vector3(410.0, 0.1, 18.0), "rot": 90.0, "target_h": 1.85, "speed": 24.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 11, "id": "buggy", "name": "عربة خط ذمار", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.22, 0.56, 0.82), "pos": Vector3(16.0, 0.1, 360.0), "rot": 0.0, "target_h": 1.40, "speed": 30.0, "hp": 200, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 12, "id": "suv", "name": "دفع رباعي خط عمران", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.20, 0.42, 0.34), "pos": Vector3(16.0, 0.1, -420.0), "rot": 180.0, "target_h": 1.72, "speed": 24.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 13, "id": "motorcycle", "name": "دراجة خط الحديدة", "model": "res://assets/models/vehicles/motorcycle.glb", "tint": Color(0.92, 0.56, 0.12), "pos": Vector3(-410.0, 0.1, -18.0), "rot": -90.0, "target_h": 1.35, "speed": 32.0, "hp": 140, "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
		{"net_id": 14, "id": "pickup", "name": "بيك أب خط عدن", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.28, 0.54, 0.74), "pos": Vector3(16.0, 0.1, 1480.0), "rot": 0.0, "target_h": 1.85, "speed": 26.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 15, "id": "suv", "name": "دفع رباعي خط حضرموت", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.86, 0.82, 0.70), "pos": Vector3(1150.0, 0.1, 38.0), "rot": 90.0, "target_h": 1.72, "speed": 24.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		# سيارات القرى اليمنية (net_id 16..23)
		{"net_id": 16, "id": "pickup", "name": "شاص شبام كوكبان", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.76, 0.68, 0.50), "pos": Vector3(-95.0, 0.1, -480.0), "rot": 90.0, "target_h": 1.85, "speed": 23.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 17, "id": "suv", "name": "دفع رباعي حوث", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.90, 0.90, 0.88), "pos": Vector3(95.0, 0.1, -1080.0), "rot": -90.0, "target_h": 1.72, "speed": 23.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 18, "id": "buggy", "name": "عربة حدة", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.28, 0.64, 0.36), "pos": Vector3(95.0, 0.1, 290.0), "rot": 0.0, "target_h": 1.40, "speed": 28.0, "hp": 200, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 19, "id": "pickup", "name": "بيك أب يريم", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.22, 0.44, 0.26), "pos": Vector3(-95.0, 0.1, 960.0), "rot": 180.0, "target_h": 1.85, "speed": 23.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 20, "id": "motorcycle", "name": "دراجة المخا", "model": "res://assets/models/vehicles/motorcycle.glb", "tint": Color(0.16, 0.58, 0.84), "pos": Vector3(-1040.0, 0.1, 520.0), "rot": 90.0, "target_h": 1.35, "speed": 31.0, "hp": 140, "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
		{"net_id": 21, "id": "suv", "name": "دفع رباعي زبيد", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.84, 0.74, 0.54), "pos": Vector3(-920.0, 0.1, 90.0), "rot": -90.0, "target_h": 1.72, "speed": 22.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 22, "id": "buggy", "name": "عربة صرواح", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.86, 0.48, 0.14), "pos": Vector3(480.0, 0.1, -120.0), "rot": 90.0, "target_h": 1.40, "speed": 29.0, "hp": 200, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 23, "id": "pickup", "name": "بيك أب تريم", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.92, 0.90, 0.84), "pos": Vector3(1220.0, 0.1, 140.0), "rot": 0.0, "target_h": 1.85, "speed": 24.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		# سيارات المدن والقرى والمحطات الإضافية (net_id 24..35)
		{"net_id": 24, "id": "suv", "name": "دفع رباعي حجة", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.68, 0.62, 0.50), "pos": Vector3(-760.0, 0.1, -808.0), "rot": 0.0, "target_h": 1.72, "speed": 24.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 25, "id": "pickup", "name": "شاص شبوة", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.82, 0.66, 0.42), "pos": Vector3(1140.0, 0.1, 992.0), "rot": 90.0, "target_h": 1.85, "speed": 25.0, "hp": 270, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 26, "id": "buggy", "name": "عربة المحويت", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.32, 0.62, 0.42), "pos": Vector3(-420.0, 0.1, -540.0), "rot": 0.0, "target_h": 1.40, "speed": 29.0, "hp": 200, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 27, "id": "pickup", "name": "بيك أب السدة", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.28, 0.56, 0.34), "pos": Vector3(240.0, 0.1, 1140.0), "rot": -90.0, "target_h": 1.85, "speed": 24.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 28, "id": "suv", "name": "دفع رباعي باجل", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.46, 0.66, 0.68), "pos": Vector3(-720.0, 0.1, -110.0), "rot": 90.0, "target_h": 1.72, "speed": 24.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 29, "id": "pickup", "name": "شاص بيحان", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.84, 0.68, 0.44), "pos": Vector3(840.0, 0.1, 560.0), "rot": 0.0, "target_h": 1.85, "speed": 25.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 30, "id": "suv", "name": "دفع رباعي شبام حضرموت", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.90, 0.86, 0.78), "pos": Vector3(1220.0, 0.1, 290.0), "rot": 180.0, "target_h": 1.72, "speed": 24.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 31, "id": "motorcycle", "name": "دراجة لحج", "model": "res://assets/models/vehicles/motorcycle.glb", "tint": Color(0.24, 0.62, 0.44), "pos": Vector3(-140.0, 0.1, 1580.0), "rot": 0.0, "target_h": 1.35, "speed": 32.0, "hp": 140, "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
		{"net_id": 32, "id": "buggy", "name": "عربة خط حجة", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.84, 0.50, 0.16), "pos": Vector3(-560.0, 0.1, -668.0), "rot": 0.0, "target_h": 1.40, "speed": 30.0, "hp": 200, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 33, "id": "pickup", "name": "بيك أب محطة إب", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.36, 0.62, 0.40), "pos": Vector3(26.0, 0.1, 1034.0), "rot": 180.0, "target_h": 1.85, "speed": 24.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 34, "id": "suv", "name": "دفع رباعي خط شبوة", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.80, 0.64, 0.40), "pos": Vector3(980.0, 0.1, 670.0), "rot": -90.0, "target_h": 1.72, "speed": 25.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 35, "id": "motorcycle", "name": "دراجة خط الحديدة الساحلي", "model": "res://assets/models/vehicles/motorcycle.glb", "tint": Color(0.20, 0.58, 0.80), "pos": Vector3(-1240.0, 0.1, 40.0), "rot": 90.0, "target_h": 1.35, "speed": 32.0, "hp": 140, "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
	]
	for sp in specs:
		var v := VehicleController.new()
		v.vehicle_id = str(sp["id"])
		v.display_name_ar = str(sp["name"])
		v.model_path = str(sp["model"])
		v.target_height = float(sp["target_h"])
		v.max_speed = float(sp["speed"])
		v.max_hp = int(sp["hp"])
		if sp.has("tint"):
			v.body_tint = sp["tint"]
		var s_arr: Array[Vector3] = []
		for sv in sp["seats"]:
			s_arr.append(sv)
		v.seat_offsets = s_arr
		v.set_meta("net_id", int(sp["net_id"]))
		v.position = sp["pos"]
		v.rotation_degrees = Vector3(0, float(sp["rot"]), 0)
		add_child(v)
		await get_tree().process_frame


func _spawn_yemen_vehicles() -> void:
	# مجموعة بداية مشتركة ومتطابقة على كل جهاز؛ لاحقاً تُحفظ وتُزامن بواسطة VehicleNet.
	var specs: Array[Dictionary] = [
		{"net_id": 0, "id": "pickup", "name": "شاص يمني", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.76, 0.66, 0.46), "offset": Vector3(-34, 0, 28), "rot": 0.0, "height": 1.85, "speed": 22.0, "hp": 260, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 1, "id": "suv", "name": "دفع رباعي", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.86, 0.86, 0.82), "offset": Vector3(36, 0, -30), "rot": 180.0, "height": 1.72, "speed": 20.0, "hp": 300, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]},
		{"net_id": 2, "id": "buggy", "name": "عربة صحراوية", "model": "res://assets/models/vehicles/buggy.glb", "tint": Color(0.84, 0.42, 0.14), "offset": Vector3(-42, 0, -36), "rot": -90.0, "height": 1.40, "speed": 26.0, "hp": 180, "seats": [Vector3(-0.35, 0.58, 0.0), Vector3(0.35, 0.58, 0.0)]},
		{"net_id": 3, "id": "motorcycle", "name": "دراجة نارية", "model": "res://assets/models/vehicles/motorcycle.glb", "tint": Color(0.84, 0.16, 0.14), "offset": Vector3(44, 0, 36), "rot": 90.0, "height": 1.35, "speed": 28.0, "hp": 130, "seats": [Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.80, -0.52)]},
		{"net_id": 4, "id": "pickup", "name": "شاص عسكري", "model": "res://assets/models/vehicles/pickup_truck.glb", "tint": Color(0.22, 0.34, 0.24), "offset": Vector3(-58, 0, 0), "rot": 90.0, "height": 1.85, "speed": 24.0, "hp": 270, "seats": [Vector3(-0.48, 0.72, 0.25), Vector3(0.48, 0.72, 0.25), Vector3(-0.48, 0.78, -1.15), Vector3(0.48, 0.78, -1.15)]},
		{"net_id": 5, "id": "suv", "name": "دفع رباعي مدني", "model": "res://assets/models/vehicles/suv.glb", "tint": Color(0.25, 0.38, 0.58), "offset": Vector3(58, 0, 4), "rot": -90.0, "height": 1.72, "speed": 21.0, "hp": 290, "seats": [Vector3(-0.48, 0.68, 0.2), Vector3(0.48, 0.68, 0.2), Vector3(-0.48, 0.68, -0.95), Vector3(0.48, 0.68, -0.95)]}
	]
	for spec in specs:
		var vehicle := VehicleController.new()
		vehicle.vehicle_id = str(spec["id"])
		vehicle.display_name_ar = str(spec["name"])
		vehicle.model_path = str(spec["model"])
		vehicle.body_tint = spec["tint"]
		vehicle.target_height = float(spec["height"])
		vehicle.max_speed = float(spec["speed"])
		vehicle.max_hp = int(spec["hp"])
		var seats: Array[Vector3] = []
		for seat_offset in spec["seats"]:
			seats.append(seat_offset)
		vehicle.seat_offsets = seats
		vehicle.set_meta("net_id", int(spec["net_id"]))
		vehicle.position = _yemen_grounded_local_position(spec["offset"], 0.15)
		vehicle.rotation_degrees.y = float(spec["rot"])
		add_child(vehicle)
		await get_tree().process_frame

func _spawn_pickups() -> void:
	var locs := [
		{"pos": Vector3(-20, 0.65, -20), "kind": "medkit"}, {"pos": Vector3(20, 0.65, 20), "kind": "medkit"},
		{"pos": Vector3(20, 0.65, -20), "kind": "ammo"}, {"pos": Vector3(-20, 0.65, 20), "kind": "armor"},
		{"pos": Vector3(0, 0.65, 0), "kind": "ammo"}, {"pos": Vector3(-10, 0.65, 22), "kind": "grenade"},
		{"pos": Vector3(10, 0.65, -22), "kind": "grenade"}, {"pos": Vector3(-14, 0.65, 0), "kind": "energy_drink"},
		{"pos": Vector3(14, 0.65, 0), "kind": "energy_drink"}, {"pos": Vector3(0, 0.65, 16), "kind": "repair_kit"},
		{"pos": Vector3(0, 0.65, -16), "kind": "repair_kit"},
		{"pos": Vector3(-103, 0.65, -42), "kind": "ammo"}, {"pos": Vector3(103, 0.65, -42), "kind": "medkit"},
		{"pos": Vector3(-103, 0.65, 42), "kind": "armor"}, {"pos": Vector3(103, 0.65, 42), "kind": "grenade"},
		{"pos": Vector3(-42, 0.65, -103), "kind": "repair_kit"}, {"pos": Vector3(42, 0.65, -103), "kind": "ammo"},
		{"pos": Vector3(-42, 0.65, 103), "kind": "medkit"}, {"pos": Vector3(42, 0.65, 103), "kind": "armor"},
	]
	if GameState.game_mode == GameState.GameMode.ZOMBIE:
		locs.append_array([
			{"pos": Vector3(-26, 0.65, 4), "kind": "water"}, {"pos": Vector3(26, 0.65, -4), "kind": "water"},
			{"pos": Vector3(-4, 0.65, -26), "kind": "ration"}, {"pos": Vector3(4, 0.65, 26), "kind": "ration"},
			{"pos": Vector3(-98, 0.65, -64), "kind": "water"}, {"pos": Vector3(98, 0.65, 64), "kind": "water"},
			{"pos": Vector3(-64, 0.65, 98), "kind": "ration"}, {"pos": Vector3(64, 0.65, -98), "kind": "ration"},
		])
	var pickup_id := 1
	for lc in locs:
		var p := PickupItem.new()
		p.kind = str(lc["kind"])
		p.net_id = pickup_id
		p.set_meta("net_id", pickup_id)
		if _yemen_streamer != null:
			p.position = _yemen_grounded_local_position(Vector3(lc["pos"].x, 0.0, lc["pos"].z), 0.65)
		else:
			p.position = lc["pos"]
		add_child(p)
		pickup_id += 1
		await get_tree().process_frame
	await _spawn_random_loot()

func _spawn_random_loot() -> void:
	var candidate_spots: Array[Vector3] = [
		Vector3(-8, 0.65, -8), Vector3(8, 0.65, 8), Vector3(-28, 0.65, 16),
		Vector3(24, 0.65, 14), Vector3(-16, 0.65, 36), Vector3(18, 0.65, 38),
		Vector3(-38, 0.65, -18), Vector3(-36, 0.65, -36), Vector3(-52, 0.65, 12),
		Vector3(48, 0.65, 18), Vector3(54, 0.65, -14), Vector3(44, 0.65, -42),
		Vector3(-68, 0.65, -52), Vector3(68, 0.65, 52), Vector3(-76, 0.65, 28),
		Vector3(76, 0.65, -28), Vector3(-48, 0.65, 62), Vector3(48, 0.65, -62),
		Vector3(-88, 0.65, -16), Vector3(88, 0.65, 16), Vector3(-18, 0.65, -54),
		Vector3(18, 0.65, 54), Vector3(-92, 0.65, 64), Vector3(92, 0.65, -64),
		Vector3(-112, 0.65, 8), Vector3(112, 0.65, -8), Vector3(0, 0.65, 74), Vector3(0, 0.65, -74),
	]
	var loot_pool: Array[String] = [
		"cash", "cash", "cash", "cash", "cash", "cash", "cash", "cash",
		"weapon_smg", "weapon_smg", "weapon_shotgun", "weapon_shotgun", "weapon_rifle", "weapon_rifle",
		"weapon_sniper", "medkit", "medkit", "armor", "armor", "ammo", "grenade", "cash",
	]
	if GameState.is_multiplayer:
		var loot_rng := RandomNumberGenerator.new()
		loot_rng.seed = int(GameState.multiplayer_world_seed) + 0x51A7
		for i in range(candidate_spots.size() - 1, 0, -1):
			var j := loot_rng.randi_range(0, i)
			var swap_value := candidate_spots[i]
			candidate_spots[i] = candidate_spots[j]
			candidate_spots[j] = swap_value
	else:
		candidate_spots.shuffle()
	var count: int = mini(loot_pool.size(), candidate_spots.size())
	for i in range(count):
		var lp := PickupItem.new()
		lp.kind = loot_pool[i]
		lp.net_id = 1000 + i
		lp.set_meta("net_id", lp.net_id)
		if _yemen_streamer != null:
			lp.position = _yemen_grounded_local_position(Vector3(candidate_spots[i].x, 0.0, candidate_spots[i].z), 0.65)
		else:
			lp.position = candidate_spots[i]
		add_child(lp)
		await get_tree().process_frame

func _setup_construction_site() -> void:
	if ConstructionSiteScript == null:
		return
	_construction = ConstructionSiteScript.new()
	if _construction.has_method("setup"):
		var site_position := _yemen_grounded_local_position(Vector3(14.0, 0.0, -9.0), 0.0) if _yemen_streamer != null else Vector3(14.0, 0.0, -9.0)
		_construction.call("setup", site_position, _doors)
	add_child(_construction)

func _spawn_new_world_props() -> void:
	var props := [
		["res://assets/models/apoc/water_tower.glb", Vector3(-48, 0, -48), Vector3.ZERO, 12.5, true, true],
		["res://assets/models/apoc/container_green.glb", Vector3(-24, 0, -34), Vector3.ZERO, 3.2, true, true],
		["res://assets/models/apoc/container_green.glb", Vector3(44, 0, 26), Vector3(0, 90, 0), 3.2, true, true],
		["res://assets/models/apoc/plastic_barrier.glb", Vector3(-9.2, 0, -14), Vector3.ZERO, 1.2, true, true],
		["res://assets/models/apoc/plastic_barrier.glb", Vector3(9.2, 0, 14), Vector3(0, 180, 0), 1.2, true, true],
		["res://assets/models/apoc/traffic_barrier.glb", Vector3(-9.2, 0, 24), Vector3(0, 15, 0), 1.25, true, true],
		["res://assets/models/apoc/traffic_barrier.glb", Vector3(9.2, 0, -24), Vector3(0, -15, 0), 1.25, true, true],
		["res://assets/models/survival/fence_fortified.glb", Vector3(-22, 0, 8), Vector3(0, 90, 0), 2.1, true, true],
		["res://assets/models/survival/fence_fortified.glb", Vector3(22, 0, 32), Vector3.ZERO, 2.1, true, true],
		["res://assets/models/survival/chest.glb", Vector3(-16, 0, -18), Vector3(0, 25, 0), 0.9, true, true],
	]
	for item in props:
		_place_glb_fitted(self, item[0], item[1], item[2], item[3], item[4], item[5])
		await get_tree().process_frame

func _setup_mode_objects() -> void:
	if GameState.game_mode == GameState.GameMode.DOMINATION:
		var pts := [
			{"pos": _yemen_grounded_local_position(Vector3(-28, 0, 0), 0.08) if _yemen_streamer != null else Vector3(-28, 0.08, 0), "name": "A"},
			{"pos": _yemen_grounded_local_position(Vector3(0, 0, 0), 0.08) if _yemen_streamer != null else Vector3(0, 0.08, 0), "name": "B"},
			{"pos": _yemen_grounded_local_position(Vector3(28, 0, 0), 0.08) if _yemen_streamer != null else Vector3(28, 0.08, 0), "name": "C"},
		]
		for pt in pts:
			var ring := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 4.2
			cyl.bottom_radius = 4.2
			cyl.height = 0.08
			ring.mesh = cyl
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.95, 0.82, 0.25, 0.35)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ring.material_override = mat
			ring.position = pt["pos"]
			add_child(ring)
			_dom_zones.append({"pos": pt["pos"], "name": pt["name"], "team": "neutral", "mat": mat})
		GameState.objective_changed.emit("السيطرة: A: محايد | B: محايد | C: محايد")
	elif GameState.game_mode == GameState.GameMode.BOMB:
		var site := Node3D.new()
		site.name = "BombSite"
		_bomb_site_pos = _yemen_grounded_local_position(Vector3(0, 0, -24), 0.12) if _yemen_streamer != null else _bomb_site_pos
		site.position = _bomb_site_pos
		site.add_to_group("bomb_site")
		add_child(site)
		_place_glb_fitted(site, "res://assets/models/weapons/bomb.glb", Vector3(0, 0.0, 0), Vector3.ZERO, 0.72, true, false)

		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 3.2
		cyl.bottom_radius = 3.2
		cyl.height = 0.06
		ring.mesh = cyl
		_bomb_ring_mat = StandardMaterial3D.new()
		_bomb_ring_mat.albedo_color = Color(1.0, 0.82, 0.2, 0.42)
		_bomb_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = _bomb_ring_mat
		site.add_child(ring)
		GameState.objective_changed.emit("مهمة القنبلة: توجه إلى موقع القنبلة (شمال التقاطع)")
	elif GameState.game_mode == GameState.GameMode.ZOMBIE:
		GameState.objective_changed.emit("موجة الزومبي 1")
	elif GameState.game_mode == GameState.GameMode.FREE_ROAM:
		GameState.objective_changed.emit("عالم اليمن مفتوح — تنقّل وقُد وقاتل مع اللاعبين في المدن والطرق")

func trigger_bomb_interact(actor_team: String) -> void:
	if not GameState.match_active or GameState.game_mode != GameState.GameMode.BOMB:
		return
	if GameState.bomb_state == "idle":
		GameState.bomb_state = "planted"
		GameState.bomb_team = actor_team
		GameState.bomb_time_left = 35.0
		if _bomb_ring_mat:
			_bomb_ring_mat.albedo_color = Color(1.0, 0.2, 0.15, 0.55)
		AudioManager.play("pickup", 0.0, 0.8)
		GameState.kill_feed_added.emit("تم زرع القنبلة! 35 ثانية للانفجار")
	elif GameState.bomb_state == "planted" and actor_team != GameState.bomb_team:
		GameState.bomb_state = "defused"
		if _bomb_ring_mat:
			_bomb_ring_mat.albedo_color = Color(0.2, 0.9, 0.35, 0.55)
		GameState.kill_feed_added.emit("تم إبطال القنبلة بنجاح!")
		GameState.end_match(actor_team)

func _spawn_player_and_hud() -> void:
	_player = PlayerController.new()
	GameState.ensure_valid_player_team()
	_player.spawn_pos = _get_team_spawn(GameState.player_team)
	add_child(_player)
	_attach_weather_particles(_player)

	var hud_script = load("res://scripts/ui/hud.gd")
	_hud = hud_script.new()
	add_child(_hud)
	if _hud.has_method("bind_player"):
		_hud.bind_player(_player)

func _spawn_zombie_wave(wave_num: int) -> void:
	var count := mini(3 + wave_num, 8) if PerfOptimizer.is_low_end() else (mini(4 + wave_num, 12) if GameState.is_multiplayer else mini(4 + wave_num * 2, 20))
	GameState.zombie_alive = count
	GameState.objective_changed.emit("موجة الزومبي %d — متبقٍ: %d" % [wave_num, count])
	# ننتظر حتى تُسجَّل أجسام العالم في الفيزياء قبل فحص المكان
	for i in range(2):
		await get_tree().physics_frame
	for i in range(count):
		_set_loading_status("إنشاء موجة الزومبي: %d / %d" % [i + 1, count])
		var z := BotAI.new()
		z.net_id = _next_bot_network_id
		_next_bot_network_id += 1
		z.is_zombie = true
		z.display_name = "زومبي %d" % (i + 1)
		z.position = _free_spot_near_player(float(i) * (TAU / float(count)))
		z.zombie_defeated.connect(_on_zombie_defeated)
		add_child(z)
		if GameState.is_multiplayer and not GameState.match_active:
			_set_node_tree_processing(z, false)
		await get_tree().physics_frame

func _free_spot_near_player(angle: float) -> Vector3:
	var center := _player.global_position if _player else Vector3.ZERO
	center.y = 0.0
	var shape := CapsuleShape3D.new()
	shape.radius = 0.6
	shape.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 4
	var p := center
	for attempt in range(12):
		var a := angle + attempt * 0.55
		p = center + Vector3(cos(a), 0.0, sin(a)) * (28.0 + float(attempt % 3) * 4.0)
		if _yemen_streamer != null:
			var world_xy := _yemen_streamer.get_current_world_xy() + Vector2(p.x - center.x, -(p.z - center.z))
			p.y = _yemen_streamer.get_ground_height(world_xy) + 0.3
		else:
			p.x = clampf(p.x, -WORLD_HALF + 5.0, WORLD_HALF - 5.0)
			p.z = clampf(p.z, -WORLD_HALF + 5.0, WORLD_HALF - 5.0)
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.3, 0))
		if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			break
	return p + Vector3(0, 0.3, 0)

# زومبي ابتعد كثيراً أو سقط خارج العالم يعود قرب اللاعب حتى لا تتوقف الموجة
func _recall_stray_zombies() -> void:
	if _player == null or _player.is_dead:
		return
	for n in get_tree().get_nodes_in_group("zombies"):
		var z := n as BotAI
		if z and not z.is_dead and (z.global_position.y < -20.0 or z.global_position.distance_to(_player.global_position) > 90.0):
			z.global_position = _free_spot_near_player(randf() * TAU)
			z.velocity = Vector3.ZERO

func _on_zombie_defeated(_bot: BotAI) -> void:
	if GameState.game_mode != GameState.GameMode.ZOMBIE or not GameState.match_active:
		return
	GameState.zombie_alive = maxi(0, GameState.zombie_alive - 1)
	if GameState.zombie_alive == 0:
		GameState.zombie_wave += 1
		if _player:
			_player.apply_pickup("medkit")
			_player.apply_pickup("ammo")
		GameState.kill_feed_added.emit("اكتملت الموجة! تبدأ الموجة %d" % GameState.zombie_wave)
		get_tree().create_timer(2.2).timeout.connect(func():
			if GameState.match_active and GameState.game_mode == GameState.GameMode.ZOMBIE:
				_spawn_zombie_wave(GameState.zombie_wave)
		)
	else:
		GameState.objective_changed.emit("موجة الزومبي %d — متبقٍ: %d" % [GameState.zombie_wave, GameState.zombie_alive])

func _setup_multiplayer_hooks() -> void:
	if not NetworkManager.match_start_committed.is_connected(_on_network_match_start_committed):
		NetworkManager.match_start_committed.connect(_on_network_match_start_committed)
	if not NetworkManager.peer_state_received.is_connected(_on_peer_state):
		NetworkManager.peer_state_received.connect(_on_peer_state)
	if not NetworkManager.peer_left.is_connected(_on_peer_left):
		NetworkManager.peer_left.connect(_on_peer_left)
	if not NetworkManager.peer_shot_received.is_connected(_on_peer_shot):
		NetworkManager.peer_shot_received.connect(_on_peer_shot)
	if not NetworkManager.bot_shot_received.is_connected(_on_bot_shot_net):
		NetworkManager.bot_shot_received.connect(_on_bot_shot_net)
	if not NetworkManager.door_state_received.is_connected(_on_door_state_net):
		NetworkManager.door_state_received.connect(_on_door_state_net)
	if not NetworkManager.kill_received.is_connected(_on_kill_net):
		NetworkManager.kill_received.connect(_on_kill_net)
	if not NetworkManager.build_order_received.is_connected(_on_build_order_net):
		NetworkManager.build_order_received.connect(_on_build_order_net)
	if not NetworkManager.peer_snapshot_received.is_connected(_on_peer_snapshot_net):
		NetworkManager.peer_snapshot_received.connect(_on_peer_snapshot_net)
	if not NetworkManager.authoritative_world_state_received.is_connected(_on_authoritative_world_state):
		NetworkManager.authoritative_world_state_received.connect(_on_authoritative_world_state)
	if not NetworkManager.grenade_spawn_received.is_connected(_on_grenade_spawn_net):
		NetworkManager.grenade_spawn_received.connect(_on_grenade_spawn_net)
	if not NetworkManager.grenade_explosion_received.is_connected(_on_grenade_explosion_net):
		NetworkManager.grenade_explosion_received.connect(_on_grenade_explosion_net)
	if not NetworkManager.smoke_spawn_received.is_connected(_on_smoke_spawn_net):
		NetworkManager.smoke_spawn_received.connect(_on_smoke_spawn_net)

	# استرجاع آخر حالة وصلت أثناء انتقال المشهد قبل اكتمال ربط الإشارات.
	for state in NetworkManager.get_peer_state_snapshot():
		var peer_id: int = int(state.get("peer_id", 0))
		var peer_pos: Vector3 = state.get("pos", Vector3.ZERO)
		var peer_yaw: float = float(state.get("yaw", 0.0))
		var peer_hp: int = int(state.get("hp", 100))
		var peer_team: String = str(state.get("team", "red"))
		var peer_name: String = str(state.get("name", "لاعب"))
		_on_peer_state(peer_id, peer_pos, peer_yaw, peer_hp, peer_team, peer_name)
	for peer_value in NetworkManager._peer_latest_snapshots.keys():
		_on_peer_snapshot_net(int(peer_value), NetworkManager.get_peer_snapshot(int(peer_value)))

	# إرسال تعريف موثوق للاعب المحلي بعد أن أصبح العالم جاهزاً لاستقبال اللاعبين.
	if _player != null and GameState.is_multiplayer:
		NetworkManager.announce_player_presence(_player.global_position, _player.rotation.y, _player.hp, _player.team, _player.display_name)

func _requires_team_selection() -> bool:
	# اختيار الفريق مطلوب في أطوار الفرق سواء لعب المستخدم منفرداً أو عبر الشبكة.
	return GameState.game_mode == GameState.GameMode.TDM \
		or GameState.game_mode == GameState.GameMode.DOMINATION \
		or GameState.game_mode == GameState.GameMode.BOMB

func _show_team_picker() -> void:
	if _team_picker_shown or not _team_selection_pending or not is_inside_tree():
		return
	_team_picker_shown = true
	_set_local_player_controls(false)
	var picker := TeamPicker.new()
	picker.team_chosen.connect(_on_team_chosen)
	add_child(picker)

func _finish_singleplayer_startup() -> void:
	if not is_inside_tree():
		return
	_match_start_pending = true
	_set_local_player_controls(false)
	Loader.begin_task("تجهيز المقاتلين والذكاء الاصطناعي…")
	await _spawn_ai_fighters()
	if not is_inside_tree():
		return
	_match_start_pending = false
	_set_local_player_controls(true)
	Loader.finish_task()

func _spawn_ai_fighters() -> void:
	if _ai_fighters_spawned:
		return
	_ai_fighters_spawned = true
	# الذكاء الاصطناعي كيان authoritative واحد: المضيف ينشئه ويحركه فقط.
	# العملاء ينشئون نسخ العرض عند استلام معرفات وحالات المضيف.
	if GameState.is_multiplayer and not multiplayer.is_server():
		return
	if GameState.game_mode == GameState.GameMode.FREE_ROAM:
		var worker_position := _yemen_grounded_local_position(Vector3(12, 0, 16), 0.0) if _yemen_streamer != null else Vector3(12, 0, 16)
		_place_glb_fitted(self, "res://assets/models/characters/worker.glb", worker_position, Vector3(0, -35, 0), 1.78, true, true)
		# يبدأ العالم الحر باشتباك حي، ثم تُدار المواجهات حسب مواقع اللاعبين أثناء السفر.
		_maintain_free_roam_encounters()
		return
	if GameState.game_mode == GameState.GameMode.ZOMBIE:
		await _spawn_zombie_wave(GameState.zombie_wave)
		return
	var active := GameState.get_active_teams()
	var q := clampi(GameState.graphics_quality, 0, 2)
	var per_team: int = 1 if PerfOptimizer.is_low_end() else (2 if GameState.is_multiplayer else ([3, 4, 5][q] if active.size() == 2 else [2, 3, 3][q]))
	var spawned := 0
	var total_to_spawn := 0
	for team_name in active:
		if GameState.is_multiplayer:
			total_to_spawn += per_team
		else:
			total_to_spawn += per_team if team_name != GameState.player_team else maxi(1, per_team - 1)
	for team_name in active:
		var base_sp := _get_team_spawn(team_name)
		var bot_count := per_team if GameState.is_multiplayer or team_name != GameState.player_team else maxi(1, per_team - 1)
		for i in range(bot_count):
			spawned += 1
			_set_loading_status("إنشاء مقاتلي %s: %d / %d" % [GameState.get_team_name(team_name), spawned, total_to_spawn])
			var bot := BotAI.new()
			bot.net_id = _next_bot_network_id
			_next_bot_network_id += 1
			bot.team = team_name
			bot.display_name = "%s %d" % [GameState.get_team_name(team_name), i + 1]
			var angle := float(i) * (TAU / float(maxi(1, bot_count)))
			bot.position = base_sp + Vector3(cos(angle) * 3.5, 0.0, sin(angle) * 3.5)
			add_child(bot)
			if GameState.is_multiplayer and not GameState.match_active:
				_set_node_tree_processing(bot, false)
			await get_tree().physics_frame

func _refresh_network_streaming_anchors() -> void:
	if _yemen_streamer == null or not GameState.is_multiplayer or not multiplayer.is_server():
		return
	var anchors: Array[Vector3] = []
	for peer_value in _remote_players.values():
		var remote := peer_value as RemotePlayer
		if remote != null and is_instance_valid(remote) and not remote.is_dead:
			anchors.append(remote.global_position)
	_yemen_streamer.set_additional_streaming_anchors(anchors)

func _get_open_world_anchors() -> Array[Vector3]:
	var anchors: Array[Vector3] = []
	if _player != null and is_instance_valid(_player):
		if _player.current_vehicle != null and is_instance_valid(_player.current_vehicle):
			anchors.append(_player.current_vehicle.global_position)
		else:
			anchors.append(_player.global_position)
	if GameState.is_multiplayer and multiplayer.is_server():
		for peer_value in _remote_players.values():
			var remote := peer_value as RemotePlayer
			if remote != null and is_instance_valid(remote) and not remote.is_dead:
				anchors.append(remote.global_position)
	return anchors

func _maintain_free_roam_encounters() -> void:
	if GameState.game_mode != GameState.GameMode.FREE_ROAM or _yemen_streamer == null:
		return
	if GameState.is_multiplayer and not multiplayer.is_server():
		return
	var anchors := _get_open_world_anchors()
	if anchors.is_empty():
		return
	var low_end := PerfOptimizer.is_low_end()
	var total_cap := 6 if low_end else (10 if GameState.graphics_quality < 2 else 14)
	var per_anchor := 2 if low_end else 3
	var active_bots: Array[BotAI] = []
	for node in get_tree().get_nodes_in_group("bots"):
		var bot := node as BotAI
		if bot == null or not is_instance_valid(bot) or bot.is_zombie:
			continue
		active_bots.append(bot)
		var nearest := INF
		for anchor in anchors:
			nearest = minf(nearest, bot.global_position.distance_to(anchor))
		# لا نترك قوات قديمة تستهلك الذاكرة بعد سفر المجموعة إلى محافظة أخرى.
		if nearest > 1800.0:
			bot.queue_free()
			active_bots.erase(bot)
	var total := active_bots.size()
	if total >= total_cap:
		return
	for anchor_index in range(anchors.size()):
		var anchor := anchors[anchor_index]
		var near_count := 0
		for bot in active_bots:
			if is_instance_valid(bot) and bot.global_position.distance_to(anchor) <= 700.0:
				near_count += 1
		while near_count < per_anchor and total < total_cap:
			if not _spawn_open_world_bandit(anchor):
				break
			near_count += 1
			total += 1

func _spawn_open_world_bandit(anchor: Vector3) -> bool:
	if _yemen_streamer == null:
		return false
	var world_center := _yemen_streamer.get_world_offset() + Vector2(anchor.x, -anchor.z)
	for attempt in range(24):
		var angle := randf_range(0.0, TAU)
		var distance := randf_range(75.0, 155.0)
		var candidate := world_center + Vector2(cos(angle), sin(angle)) * distance
		if not _yemen_streamer.has_sector_data_at_world_xy(candidate):
			continue
		var local_xy := candidate - _yemen_streamer.get_world_offset()
		var spawn_position := Vector3(local_xy.x, _yemen_streamer.get_ground_height(candidate) + 0.18, -local_xy.y)
		if spawn_position.distance_to(anchor) < 65.0:
			continue
		var bot := BotAI.new()
		bot.net_id = _next_bot_network_id
		_next_bot_network_id += 1
		bot.team = "red"
		bot.display_name = ["مسلح محلي", "حارس طريق", "مقاتل معادٍ", "قاطع طريق"][_free_roam_encounter_cursor % 4]
		_free_roam_encounter_cursor += 1
		bot.position = spawn_position
		bot.set_meta("open_world_encounter", true)
		add_child(bot)
		return true
	return false

func _set_node_tree_processing(root: Node, enabled: bool) -> void:
	if not is_instance_valid(root):
		return
	root.set_process(enabled)
	root.set_physics_process(enabled)
	for child in root.get_children():
		_set_node_tree_processing(child, enabled)

func _set_multiplayer_bots_enabled(enabled: bool) -> void:
	for node in get_tree().get_nodes_in_group("bots"):
		var bot := node as BotAI
		if bot == null or not is_instance_valid(bot):
			continue
		if GameState.is_multiplayer and not multiplayer.is_server():
			bot.set_network_remote(true)
		else:
			bot.set_network_remote(false)
			_set_node_tree_processing(bot, enabled)

func _set_local_player_controls(enabled: bool) -> void:
	if _player != null and is_instance_valid(_player):
		_player.set_process(enabled)
		_player.set_physics_process(enabled)
		_player.set_process_input(enabled)
		_player.set_process_unhandled_input(enabled)
		# PlayerInput يعمل PROCESS_MODE_ALWAYS لمعالجة زر الإيقاف؛ عطّله صراحةً أثناء التحميل والاختيار.
		for child in _player.get_children():
			if child.has_method("set_controls_enabled"):
				child.call("set_controls_enabled", enabled)
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = enabled

func _setup_multiplayer_extras() -> void:
	if not GameState.is_multiplayer:
		return
	var net := VehicleNet.new()
	net.player = _player
	net.remotes = _remote_players
	add_child(net)
	if _team_selection_pending:
		_show_team_picker()
	elif NetworkManager.is_late_joining_client():
		_report_late_join_world_ready()
	else:
		_report_multiplayer_world_ready()

func _report_late_join_world_ready() -> void:
	if not NetworkManager.is_late_joining_client() or _player == null or not is_inside_tree():
		return
	_match_start_pending = true
	_set_local_player_controls(false)
	Loader.begin_task("اكتمل تحميل الخريطة. جارٍ استلام اللاعبين والمركبات وحالة المباراة الحالية…")
	NetworkManager.notify_local_late_join_world_ready(_player.get_network_snapshot())

func build_late_join_snapshot() -> Dictionary:
	if not GameState.is_multiplayer or not multiplayer.is_server() or not GameState.match_active or _player == null:
		return {}
	var players: Array = []
	players.append({"peer_id": NetworkManager.get_my_peer_id(), "snapshot": _player.get_network_snapshot()})
	for peer_value in NetworkManager._peer_latest_snapshots.keys():
		var peer_id := int(peer_value)
		var player_state: Dictionary = NetworkManager.get_peer_snapshot(peer_id)
		if not player_state.is_empty():
			players.append({"peer_id": peer_id, "snapshot": player_state})
	var bots: Array = []
	for node in get_tree().get_nodes_in_group("bots"):
		var bot := node as BotAI
		if bot != null and bot.net_id >= 0:
			bots.append(bot.get_network_snapshot())
	var vehicles: Array = []
	for node in get_tree().get_nodes_in_group("vehicles"):
		var vehicle := node as VehicleController
		if vehicle != null:
			var vehicle_id := int(vehicle.get_meta("net_id", -1))
			if vehicle_id >= 0:
				vehicles.append({"id": vehicle_id, "pos": vehicle.global_position, "yaw": vehicle.rotation.y, "speed": vehicle.current_speed, "hp": vehicle.hp, "destroyed": vehicle.is_destroyed})
	var civilians: Array = []
	for node in get_tree().get_nodes_in_group("civilians"):
		var civilian := node as Civilian
		if civilian != null and civilian.has_method("get_network_snapshot"):
			civilians.append(civilian.get_network_snapshot())
	var pickups: Array = []
	for node in get_tree().get_nodes_in_group("pickups"):
		var pickup := node as PickupItem
		if pickup != null and pickup.net_id >= 0:
			pickups.append(pickup.get_late_join_state())
	var doors: Array = []
	for door_value in _doors.keys():
		var door := _doors[door_value] as DoorController
		if door != null and is_instance_valid(door):
			doors.append({"id": int(door_value), "open": door.is_open})
	var seats: Array = []
	for peer_value in NetworkManager._peer_vehicle_seats.keys():
		var peer_id := int(peer_value)
		var seat_info: Vector2i = NetworkManager._peer_vehicle_seats[peer_value]
		seats.append({"peer_id": peer_id, "vehicle_id": seat_info.x, "seat": seat_info.y})
	if _player.current_vehicle != null and is_instance_valid(_player.current_vehicle):
		seats.append({"peer_id": NetworkManager.get_my_peer_id(), "vehicle_id": int(_player.current_vehicle.get_meta("net_id", -1)), "seat": _player.current_seat})
	var zones: Array = []
	for i in range(_dom_zones.size()):
		zones.append({"id": i, "team": str(_dom_zones[i].get("team", "neutral"))})
	var match_state := {
		"active": true, "time_left": GameState.time_left, "scores": GameState.team_scores.duplicate(true),
		"winner": GameState.last_winner, "bomb_state": GameState.bomb_state, "bomb_team": GameState.bomb_team,
		"bomb_time_left": GameState.bomb_time_left, "zombies_killed": GameState.zombies_killed,
		"zombie_wave": GameState.zombie_wave, "zombie_alive": GameState.zombie_alive, "zones": zones, "_entities_snapshot": true
	}
	var construction_states: Array = []
	if _construction != null and is_instance_valid(_construction) and _construction.has_method("get_plot_states"):
		construction_states = _construction.call("get_plot_states")
	var grenades: Array = []
	for node in get_tree().get_nodes_in_group("lan_grenades"):
		var grenade := node as LanGrenade
		if grenade != null and grenade.authoritative and not grenade.exploded and grenade.grenade_id > 0:
			grenades.append(grenade.get_late_join_state())
	var smoke_clouds: Array = []
	for node in get_tree().get_nodes_in_group("lan_smoke_clouds"):
		var cloud := node as LanSmokeCloud
		if cloud != null and is_instance_valid(cloud):
			var smoke_state := cloud.get_late_join_state()
			if float(smoke_state.get("remaining", 0.0)) > 0.1:
				smoke_clouds.append(smoke_state)
	return {"players": players, "bots": bots, "vehicles": vehicles, "civilians": civilians, "match_state": match_state, "pickups": pickups, "doors": doors, "seats": seats, "construction": construction_states, "grenades": grenades, "smoke": smoke_clouds}

func apply_late_join_snapshot(payload: Dictionary) -> bool:
	if not GameState.is_multiplayer or multiplayer.is_server() or _player == null:
		return false
	var players: Variant = payload.get("players", [])
	var bots: Variant = payload.get("bots", [])
	var vehicles: Variant = payload.get("vehicles", [])
	var civilians: Variant = payload.get("civilians", [])
	var pickups: Variant = payload.get("pickups", [])
	var doors: Variant = payload.get("doors", [])
	var seats: Variant = payload.get("seats", [])
	var construction: Variant = payload.get("construction", [])
	var grenades: Variant = payload.get("grenades", [])
	var smoke: Variant = payload.get("smoke", [])
	var match_state: Variant = payload.get("match_state", {})
	if not (players is Array) or not (bots is Array) or not (vehicles is Array) or not (civilians is Array) or not (pickups is Array) or not (doors is Array) or not (seats is Array) or not (construction is Array) or not (grenades is Array) or not (smoke is Array) or not (match_state is Dictionary):
		return false
	if players.is_empty() or players.size() > 12 or bots.size() > 32 or vehicles.size() > 24 or civilians.size() > 16 or pickups.size() > 512 or doors.size() > 256 or seats.size() > 12 or grenades.size() > 12 or smoke.size() > 12:
		return false
	if not bool(match_state.get("active", false)):
		return false
	var local_player_state_found := false
	for entry_value in players:
		if not (entry_value is Dictionary):
			continue
		var entry: Dictionary = entry_value
		var snapshot_value: Variant = entry.get("snapshot", {})
		if not (snapshot_value is Dictionary):
			continue
		var peer_id := int(entry.get("peer_id", -1))
		var player_state: Dictionary = snapshot_value
		if peer_id <= 0:
			continue
		if peer_id == NetworkManager.get_my_peer_id():
			local_player_state_found = true
			var p: Variant = player_state.get("pos", _player.global_position)
			if typeof(p) == TYPE_VECTOR3:
				_player.global_position = p
			_player.velocity = player_state.get("velocity", Vector3.ZERO) if typeof(player_state.get("velocity", Vector3.ZERO)) == TYPE_VECTOR3 else Vector3.ZERO
			_player.rotation.y = float(player_state.get("yaw", _player.rotation.y))
			_player.hp = clampi(int(player_state.get("hp", _player.hp)), 0, _player.max_hp)
			_player.armor = clampi(int(player_state.get("armor", _player.armor)), 0, 100)
			_player.weapon_idx = clampi(int(player_state.get("weapon", _player.weapon_idx)), 0, WeaponData.WEAPONS.size() - 1)
		else:
			_on_peer_snapshot_net(peer_id, player_state)
	if not local_player_state_found:
		return false
	_on_authoritative_world_state(bots, vehicles, civilians, match_state)
	for raw_grenade_value in grenades:
		if not (raw_grenade_value is Dictionary):
			continue
		var grenade_state: Dictionary = raw_grenade_value
		var grenade_pos: Variant = grenade_state.get("pos", Vector3.ZERO)
		var grenade_velocity: Variant = grenade_state.get("velocity", Vector3.ZERO)
		if typeof(grenade_pos) != TYPE_VECTOR3 or typeof(grenade_velocity) != TYPE_VECTOR3:
			continue
		_on_grenade_spawn_net(int(grenade_state.get("id", -1)), int(grenade_state.get("owner", 0)), grenade_pos, grenade_velocity)
	for old_cloud in get_tree().get_nodes_in_group("lan_smoke_clouds"):
		if is_instance_valid(old_cloud):
			old_cloud.queue_free()
	for raw_smoke_value in smoke:
		if not (raw_smoke_value is Dictionary):
			continue
		var smoke_state: Dictionary = raw_smoke_value
		var smoke_pos: Variant = smoke_state.get("pos", Vector3.ZERO)
		var remaining := float(smoke_state.get("remaining", 0.0))
		if typeof(smoke_pos) != TYPE_VECTOR3 or remaining <= 0.1 or _smoke_script == null:
			continue
		var cloud := _smoke_script.new() as LanSmokeCloud
		if cloud == null:
			continue
		cloud.owner_peer_id = int(smoke_state.get("owner", 0))
		cloud.position = smoke_pos
		cloud.restore_late_join_life(remaining)
		add_child(cloud)
	for raw_pickup in pickups:
		if not raw_pickup is Dictionary:
			continue
		var pickup_id := int(raw_pickup.get("id", -1))
		for node in get_tree().get_nodes_in_group("pickups"):
			var pickup := node as PickupItem
			if pickup != null and pickup.net_id == pickup_id:
				pickup.kind = str(raw_pickup.get("kind", pickup.kind))
				pickup.apply_late_join_state(bool(raw_pickup.get("active", true)), float(raw_pickup.get("respawn_remaining", 0.0)))
				break
	if _construction != null and is_instance_valid(_construction) and _construction.has_method("apply_plot_states"):
		if not bool(_construction.call("apply_plot_states", construction)):
			return false
	for raw_door in doors:
		if not raw_door is Dictionary:
			continue
		var door_id := int(raw_door.get("id", -1))
		if _doors.has(door_id):
			var door := _doors[door_id] as DoorController
			if door != null:
				door.set_open(bool(raw_door.get("open", false)), false, true, true)
	var vehicle_net := get_tree().get_first_node_in_group("vehicle_net")
	if vehicle_net != null and vehicle_net.has_method("apply_late_join_seats"):
		if not bool(vehicle_net.call("apply_late_join_seats", seats)):
			return false
	GameState.apply_authoritative_network_state(match_state)
	_match_start_pending = true
	_set_local_player_controls(false)
	return true

func complete_late_join() -> void:
	if not GameState.match_active:
		return
	_match_start_pending = false
	_match_timer_accum = 0.0
	_world_snapshot_timer = 0.0
	_match_snapshot_timer = 0.0
	_last_match_active_sent = true
	_set_multiplayer_bots_enabled(true)
	_set_local_player_controls(true)
	if is_instance_valid(Loader):
		Loader.finish_task()

func _report_multiplayer_world_ready() -> void:
	if _multiplayer_ready_reported or not GameState.is_multiplayer or not is_inside_tree():
		return
	_multiplayer_ready_reported = true
	_match_start_pending = true
	_set_local_player_controls(false)
	Loader.begin_task("اكتمل تجهيز هذا الجهاز. ننتظر جاهزية بقية الهواتف وإشارة البدء من المضيف…")
	if _player != null:
		NetworkManager.announce_player_presence(_player.global_position, _player.rotation.y, _player.hp, _player.team, _player.display_name)
	NetworkManager.notify_local_match_world_ready()

func _on_network_match_start_committed(_match_token: String) -> void:
	if not GameState.is_multiplayer or not is_inside_tree() or _team_selection_pending:
		return
	_match_start_pending = false
	GameState.match_active = true
	CrashTrace.mark("LAN: بدأت المباراة")
	_match_timer_accum = 0.0
	_world_snapshot_timer = 0.0
	_match_snapshot_timer = 0.0
	_last_match_active_sent = true
	_set_multiplayer_bots_enabled(true)
	_set_local_player_controls(true)
	Loader.finish_task()

func _on_team_chosen(team: String) -> void:
	if not _team_selection_pending or not GameState.get_active_teams().has(team):
		return
	_match_start_pending = true
	_set_local_player_controls(false)
	Loader.begin_task("تم اختيار الفريق. جارٍ تجهيز المقاتل والمشهد…")
	GameState.player_team = team
	if _player != null:
		_player.team = team
		_player.spawn_pos = _get_team_spawn(team)
		_player.respawn()
	await _spawn_ai_fighters()
	if not is_inside_tree():
		return
	GameState.save_settings()
	_team_selection_pending = false
	if GameState.is_multiplayer:
		if _player != null:
			NetworkManager.announce_player_presence(_player.global_position, _player.rotation.y, _player.hp, _player.team, _player.display_name)
		_multiplayer_ready_reported = false
		_report_multiplayer_world_ready()
	else:
		_match_start_pending = false
		_set_local_player_controls(true)
		Loader.finish_task()

func _on_peer_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not _remote_players.has(peer_id):
		var rp := RemotePlayer.new()
		rp.peer_id = peer_id
		rp.team = team
		rp.display_name = pname
		rp.position = pos
		add_child(rp)
		_remote_players[peer_id] = rp
	var existing: RemotePlayer = _remote_players[peer_id]
	existing.apply_network_state(pos, yaw, hp, team, pname)

func _on_peer_snapshot_net(peer_id: int, snapshot: Dictionary) -> void:
	if peer_id <= 0 or peer_id == NetworkManager.get_my_peer_id() or snapshot.is_empty():
		return
	if not _remote_players.has(peer_id) or not is_instance_valid(_remote_players.get(peer_id)):
		var remote := RemotePlayer.new()
		remote.peer_id = peer_id
		CrashTrace.mark("LAN: ظهور لاعب آخر")
		remote.team = str(snapshot.get("team", "red"))
		remote.display_name = str(snapshot.get("name", "لاعب"))
		remote.position = snapshot.get("pos", Vector3.ZERO)
		add_child(remote)
		_remote_players[peer_id] = remote
	var remote_player: RemotePlayer = _remote_players[peer_id]
	remote_player.apply_network_snapshot(snapshot)
	var seated_vehicle_id := int(snapshot.get("vehicle_id", -1))
	if bool(snapshot.get("seated", false)) and seated_vehicle_id >= 0:
		var seated_vehicle := _find_network_vehicle(seated_vehicle_id)
		var seat_index := int(snapshot.get("seat", -1))
		if seated_vehicle != null and seat_index >= 0 and seat_index < seated_vehicle.seat_offsets.size():
			remote_player.bind_network_vehicle_seat(seated_vehicle, seated_vehicle.seat_offsets[seat_index] + Vector3(0.0, 0.12, 0.0))
		else:
			remote_player.bind_network_vehicle_seat(null, Vector3.ZERO)
	else:
		remote_player.bind_network_vehicle_seat(null, Vector3.ZERO)

func _on_authoritative_world_state(bots: Array, vehicles: Array, civilians: Array, match_state: Dictionary) -> void:
	if not GameState.is_multiplayer or multiplayer.is_server():
		return
	var entity_snapshot := bool(match_state.get("_entities_snapshot", false))
	var seen_bots: Dictionary = {}
	for raw in bots:
		if not raw is Dictionary:
			continue
		var bot_id := int(raw.get("id", -1))
		if bot_id < 0:
			continue
		seen_bots[bot_id] = true
		var bot := _find_network_bot(bot_id)
		if bot == null:
			bot = BotAI.new()
			bot.net_id = bot_id
			bot.is_zombie = bool(raw.get("zombie", false))
			bot.team = str(raw.get("team", "red"))
			bot.display_name = str(raw.get("name", "مقاتل"))
			bot.network_variant_override = int(raw.get("class_idx", 0))
			bot.position = raw.get("pos", Vector3.ZERO)
			bot.set_meta("net_id", bot_id)
			add_child(bot)
			bot.set_network_remote(true)
		bot.apply_network_snapshot(raw)
	if entity_snapshot:
		for node in get_tree().get_nodes_in_group("bots"):
			var bot := node as BotAI
			if bot != null and bot.net_id >= 0 and not seen_bots.has(bot.net_id):
				bot.queue_free()

	for raw_vehicle in vehicles:
		if not raw_vehicle is Dictionary:
			continue
		var vehicle_id := int(raw_vehicle.get("id", -1))
		var vehicle := _find_network_vehicle(vehicle_id)
		if vehicle == null:
			continue
		# لا نستبدل تحويل المركبة المتوقع محلياً لدى السائق، لكن نطبّق دائماً الصحة والتدمير المعتمدين من المضيف.
		var local_driver: bool = vehicle.seats.size() > 0 and vehicle.seats[0] == _player
		vehicle.apply_network_state(raw_vehicle, not local_driver)

	var seen_civilians: Dictionary = {}
	for raw_civilian in civilians:
		if not raw_civilian is Dictionary:
			continue
		var civilian_id := int(raw_civilian.get("id", -1))
		if civilian_id < 0:
			continue
		seen_civilians[civilian_id] = true
		var civilian := _find_network_civilian(civilian_id)
		if civilian == null:
			civilian = Civilian.new()
			civilian.type = str(raw_civilian.get("type", "thobe"))
			civilian.set_meta("net_id", civilian_id)
			civilian.position = raw_civilian.get("pos", Vector3.ZERO)
			add_child(civilian)
		civilian.apply_network_snapshot(raw_civilian)
	if entity_snapshot and bool(match_state.get("_has_civilians", false)):
		for node in get_tree().get_nodes_in_group("civilians"):
			var civilian := node as Civilian
			if civilian != null and civilian.has_meta("net_id") and not seen_civilians.has(int(civilian.get_meta("net_id"))):
				if civilian.get_parent() == self:
					civilian.queue_free()

	if not match_state.is_empty() and match_state.has("active"):
		GameState.apply_authoritative_network_state(match_state)
		_apply_network_zone_state(match_state.get("zones", []))

func _find_network_bot(bot_id: int) -> BotAI:
	for node in get_tree().get_nodes_in_group("bots"):
		var bot := node as BotAI
		if bot != null and bot.net_id == bot_id:
			return bot
	return null

func _find_network_vehicle(vehicle_id: int) -> VehicleController:
	for node in get_tree().get_nodes_in_group("vehicles"):
		var vehicle := node as VehicleController
		if vehicle != null and int(vehicle.get_meta("net_id", -1)) == vehicle_id:
			return vehicle
	return null

func _find_network_civilian(civilian_id: int) -> Civilian:
	for node in get_tree().get_nodes_in_group("civilians"):
		var civilian := node as Civilian
		if civilian != null and int(civilian.get_meta("net_id", -1)) == civilian_id:
			return civilian
	return null

func _apply_network_zone_state(zone_states: Array) -> void:
	for raw_zone in zone_states:
		if not raw_zone is Dictionary:
			continue
		var zone_id := int(raw_zone.get("id", -1))
		if zone_id < 0 or zone_id >= _dom_zones.size():
			continue
		var team := str(raw_zone.get("team", "neutral"))
		_dom_zones[zone_id]["team"] = team
		var mat: StandardMaterial3D = _dom_zones[zone_id].get("mat")
		if mat != null:
			if GameState.get_active_teams().has(team):
				var col := GameState.get_team_color(team)
				mat.albedo_color = Color(col.r, col.g, col.b, 0.45)
			else:
				mat.albedo_color = Color(0.65, 0.65, 0.65, 0.25)

func _on_grenade_spawn_net(grenade_id: int, owner_peer_id: int, origin: Vector3, initial_velocity: Vector3) -> void:
	if grenade_id <= 0 or _grenade_script == null:
		return
	var existing := _find_lan_grenade(grenade_id)
	if existing != null:
		existing.owner_peer_id = owner_peer_id
		existing.apply_network_state(origin, initial_velocity)
		return
	var grenade := _grenade_script.new() as LanGrenade
	if grenade == null:
		return
	grenade.grenade_id = grenade_id
	grenade.owner_peer_id = owner_peer_id
	grenade.authoritative = multiplayer.is_server()
	grenade.position = origin
	grenade.initial_velocity = initial_velocity
	add_child(grenade)

func _find_lan_grenade(grenade_id: int) -> LanGrenade:
	for node in get_tree().get_nodes_in_group("lan_grenades"):
		var grenade := node as LanGrenade
		if grenade != null and grenade.grenade_id == grenade_id:
			return grenade
	return null

func _on_grenade_explosion_net(grenade_id: int, position: Vector3) -> void:
	var grenade := _find_lan_grenade(grenade_id)
	if grenade != null:
		grenade.detonate_visual(position)
	else:
		Fx.puff(get_tree(), position, 3.5, Color(1.0, 0.55, 0.12, 0.75), 0.32)
		AudioManager.play_3d("explosion", position, 5.0)

func _on_smoke_spawn_net(owner_peer_id: int, position: Vector3) -> void:
	if _smoke_script == null:
		return
	var cloud := _smoke_script.new() as LanSmokeCloud
	if cloud == null:
		return
	cloud.owner_peer_id = owner_peer_id
	cloud.position = position
	add_child(cloud)

func _on_peer_left(peer_id: int) -> void:
	# حرّر مقعد اللاعب قبل حذف جسمه حتى لا تبقى المركبة مرتبطة بعقدة خرجت من الغرفة.
	for vehicle_net in get_tree().get_nodes_in_group("vehicle_net"):
		if is_instance_valid(vehicle_net) and vehicle_net.has_method("release_peer"):
			vehicle_net.call("release_peer", peer_id)
	if _remote_players.has(peer_id):
		var rp: RemotePlayer = _remote_players[peer_id]
		if is_instance_valid(rp):
			rp.queue_free()
		_remote_players.erase(peer_id)

func _on_peer_shot(_peer_id: int, origin: Vector3, end_pos: Vector3) -> void:
	AudioManager.play_3d("shot_rifle", origin, -5.0, randf_range(0.95, 1.08))
	if origin.distance_to(end_pos) > 0.5:
		Fx.tracer(get_tree(), origin, end_pos)

func _on_bot_shot_net(bot_id: int, origin: Vector3, end_pos: Vector3) -> void:
	# إطلاق البوت يُحسم ضرره على المضيف، ويستقبل العملاء صوته ووميضه وارتداده وخط الرصاصة.
	var bot := _find_network_bot(bot_id)
	var flash_pos := origin
	if bot != null and is_instance_valid(bot):
		bot.play_muzzle_fx(origin)
		flash_pos = origin
	else:
		Fx.puff(get_tree(), origin, 0.14, Color(1.0, 0.85, 0.35, 0.95), 0.055)
	AudioManager.play_3d("shot_rifle", flash_pos, -12.0, randf_range(0.92, 1.06))
	if origin.distance_to(end_pos) > 0.5:
		Fx.tracer(get_tree(), origin, end_pos)

func _on_door_state_net(door_id: int, is_open: bool) -> void:
	if _doors.has(door_id):
		var dr: DoorController = _doors[door_id]
		if is_instance_valid(dr):
			dr.set_open(is_open, false, false)

func _on_kill_net(killer_team: String, killer_name: String, victim_name: String) -> void:
	GameState.add_kill(killer_team, killer_name, victim_name)

func _on_build_order_net(plot_id: int, tier: int, buyer_name: String) -> void:
	if _construction != null and is_instance_valid(_construction) and _construction.has_method("start_build_order"):
		_construction.call("start_build_order", plot_id, tier, buyer_name)

func _process(delta: float) -> void:
	# العميل لا يحسب الزمن أو النتيجة أو الأهداف محلياً؛ يتلقى حالة المضيف فقط.
	if not world_initialized or _team_selection_pending or _match_start_pending:
		return
	if GameState.is_multiplayer:
		if not multiplayer.is_server():
			return
		_stream_anchor_refresh_timer -= delta
		if _stream_anchor_refresh_timer <= 0.0:
			_stream_anchor_refresh_timer = 0.30 if PerfOptimizer.is_low_end() else 0.20
			_refresh_network_streaming_anchors()
		_world_snapshot_timer += delta
		_match_snapshot_timer += delta
		if GameState.match_active and _world_snapshot_timer >= WORLD_SNAPSHOT_INTERVAL:
			_world_snapshot_timer = 0.0
			_broadcast_authoritative_entities()
		if _match_snapshot_timer >= 0.35 and (GameState.match_active or _last_match_active_sent):
			_match_snapshot_timer = 0.0
			_broadcast_authoritative_match_state()
			_last_match_active_sent = GameState.match_active
		if not GameState.match_active:
			return
	elif not GameState.match_active:
		return

	if GameState.game_mode == GameState.GameMode.FREE_ROAM:
		_free_roam_encounter_timer -= delta
		if _free_roam_encounter_timer <= 0.0:
			_free_roam_encounter_timer = 5.0 if PerfOptimizer.is_low_end() else 3.5
			_maintain_free_roam_encounters()

	if GameState.game_mode == GameState.GameMode.BOMB and GameState.bomb_state == "planted":
		GameState.bomb_time_left = maxf(0.0, GameState.bomb_time_left - delta)
		GameState.objective_changed.emit("القنبلة مزروعة! انفجار خلال %.0f ث" % GameState.bomb_time_left)
		if GameState.bomb_time_left <= 0.0:
			GameState.bomb_state = "exploded"
			AudioManager.play_3d("explosion", _bomb_site_pos, 8.0)
			GameState.end_match(GameState.bomb_team)
			return

	_match_timer_accum += delta
	if _match_timer_accum >= 1.0:
		_match_timer_accum -= 1.0
		if GameState.game_mode != GameState.GameMode.FREE_ROAM:
			GameState.time_left = maxi(0, GameState.time_left - 1)
			GameState.match_time_changed.emit(GameState.time_left)
			if GameState.time_left == 0:
				if GameState.game_mode == GameState.GameMode.ZOMBIE:
					GameState.end_match("survival")
				else:
					var winner := GameState.get_leading_team()
					GameState.end_match(winner)
		if GameState.game_mode == GameState.GameMode.DOMINATION:
			_tick_domination()
		elif GameState.game_mode == GameState.GameMode.BOMB and not GameState.is_multiplayer:
			_tick_bomb_bots()
		elif GameState.game_mode == GameState.GameMode.ZOMBIE:
			_recall_stray_zombies()

func _broadcast_authoritative_entities() -> void:
	_snapshot_tick += 1
	# السيارات الساكنة لا تُرسل إلا كل ثانية؛ المدنيون بنصف المعدل.
	# الروبوتات تُرسل كاملة دائماً لأن العميل يحذف الغائب منها.
	var all_vehicles := _snapshot_tick % 5 == 0
	var send_civilians := _snapshot_tick % 2 == 0
	var bot_states: Array = []
	for node in get_tree().get_nodes_in_group("bots"):
		var bot := node as BotAI
		if bot != null and bot.net_id >= 0:
			bot_states.append(bot.get_network_snapshot())
	var vehicle_states: Array = []
	for node in get_tree().get_nodes_in_group("vehicles"):
		var vehicle := node as VehicleController
		if vehicle == null:
			continue
		var vehicle_id := int(vehicle.get_meta("net_id", -1))
		if vehicle_id < 0:
			continue
		var state := {
			"id": vehicle_id,
			"pos": vehicle.global_position.snapped(Vector3.ONE * 0.01),
			"yaw": snappedf(vehicle.rotation.y, 0.001),
			"speed": snappedf(vehicle.current_speed, 0.01),
			"hp": vehicle.hp,
			"destroyed": vehicle.is_destroyed
		}
		if all_vehicles or _sent_vehicle_states.get(vehicle_id) != state:
			_sent_vehicle_states[vehicle_id] = state
			vehicle_states.append(state)
	var civilian_states: Array = []
	if send_civilians:
		for node in get_tree().get_nodes_in_group("civilians"):
			var civilian := node as Civilian
			if civilian != null and civilian.has_method("get_network_snapshot"):
				civilian_states.append(civilian.get_network_snapshot())
	NetworkManager.broadcast_authoritative_world_state(bot_states, vehicle_states, civilian_states, {"_entities_snapshot": true, "_has_civilians": send_civilians})
	for node in get_tree().get_nodes_in_group("lan_grenades"):
		var grenade := node as LanGrenade
		if grenade != null and grenade.authoritative and not grenade.exploded:
			NetworkManager.broadcast_grenade_state(grenade.grenade_id, grenade.global_position, grenade.linear_velocity)

func _broadcast_authoritative_match_state() -> void:
	var zones: Array = []
	for i in range(_dom_zones.size()):
		zones.append({"id": i, "team": str(_dom_zones[i].get("team", "neutral"))})
	var state := {
		"active": GameState.match_active,
		"time_left": GameState.time_left,
		"scores": GameState.team_scores.duplicate(true),
		"winner": GameState.last_winner,
		"bomb_state": GameState.bomb_state,
		"bomb_team": GameState.bomb_team,
		"bomb_time_left": GameState.bomb_time_left,
		"zombies_killed": GameState.zombies_killed,
		"zombie_wave": GameState.zombie_wave,
		"zombie_alive": GameState.zombie_alive,
		"zones": zones
	}
	NetworkManager.broadcast_authoritative_world_state([], [], [], state)

# الأعداء يتوجهون لموقع القنبلة ليزرعوها، ومن ليس زارعها يحاول إبطالها
func _tick_bomb_bots() -> void:
	var state := GameState.bomb_state
	if state != _bomb_bot_state:
		_bomb_bot_state = state
		_bomb_work = 0
	if state != "idle" and state != "planted":
		return
	if state == "idle" and GameState.match_duration - GameState.time_left < 25:
		return
	var worker_team := ""
	for n in get_tree().get_nodes_in_group("bots"):
		var b := n as BotAI
		if b == null or b.is_dead or b.is_zombie or b.home != Vector3.INF:
			continue
		if state == "idle" and b.team == GameState.player_team:
			continue
		if state == "planted" and b.team == GameState.bomb_team:
			continue
		if b.global_position.distance_to(_bomb_site_pos) < 4.0:
			worker_team = b.team
		elif b._last_seen_timer <= 0.0:
			b._investigate_pos = _bomb_site_pos + Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
			b._investigate_timer = 2.0
	_bomb_work = _bomb_work + 1 if worker_team != "" else 0
	if _bomb_work >= 5:
		_bomb_work = 0
		trigger_bomb_interact(worker_team)

func _tick_domination() -> void:
	var status_parts: PackedStringArray = []
	var active := GameState.get_active_teams()
	for z in _dom_zones:
		var counts: Dictionary = {}
		for c in get_tree().get_nodes_in_group("combatants"):
			if c is Node3D and ("is_dead" in c and not c.is_dead):
				if c.global_position.distance_to(z["pos"]) <= 5.2 and active.has(str(c.team)):
					var ct := str(c.team)
					counts[ct] = int(counts.get(ct, 0)) + 1
		var best_t := ""
		var best_n := 0
		var tie := false
		for tk in counts.keys():
			var nv: int = int(counts[tk])
			if nv > best_n:
				best_n = nv
				best_t = str(tk)
				tie = false
			elif nv == best_n and nv > 0:
				tie = true
		var mat: StandardMaterial3D = z["mat"]
		if best_n > 0 and not tie:
			z["team"] = best_t
			var tc := GameState.get_team_color(best_t)
			mat.albedo_color = Color(tc.r, tc.g, tc.b, 0.45)
		var ar: String = "محايد" if str(z["team"]) == "neutral" else GameState.get_team_name(str(z["team"]))
		status_parts.append("%s: %s" % [z["name"], ar])
		if active.has(str(z["team"])):
			GameState.add_zone_point(str(z["team"]))
	GameState.objective_changed.emit("السيطرة: " + " | ".join(status_parts))

func _attach_weather_particles(target: Node3D) -> void:
	if GameState.weather != 1 and GameState.weather != 3:
		return
	var cp := CPUParticles3D.new()
	cp.amount = 90 if GameState.graphics_quality == 0 else (150 if GameState.graphics_quality == 1 else 220)
	cp.lifetime = 1.6 if GameState.weather == 3 else 2.6
	cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cp.emission_box_extents = Vector3(22, 1, 22)
	cp.position = Vector3(0, 12, 0) if GameState.weather == 3 else Vector3(0, 4, 0)
	cp.direction = Vector3(0, -1, 0) if GameState.weather == 3 else Vector3(1, -0.15, 0.3)
	cp.spread = 8.0 if GameState.weather == 3 else 22.0
	cp.initial_velocity_min = 14.0 if GameState.weather == 3 else 8.0
	cp.initial_velocity_max = 19.0 if GameState.weather == 3 else 13.0
	cp.gravity = Vector3(0, -12, 0) if GameState.weather == 3 else Vector3(0, -0.5, 0)
	var pm := BoxMesh.new()
	pm.size = Vector3(0.03, 0.55, 0.03) if GameState.weather == 3 else Vector3(0.16, 0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.70, 0.85, 1.0, 0.48) if GameState.weather == 3 else Color(0.84, 0.65, 0.38, 0.42)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = mat
	cp.mesh = pm
	target.add_child(cp)

func _spawn_clean_palm(pos: Vector3, scale_f: float = 1.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = Vector3(0, randf() * 360.0, 0)
	add_child(root)

	# Stone ground planter ring so every palm sits intentionally & never floats
	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 1.05; rm.bottom_radius = 1.15; rm.height = 0.24
	ring.mesh = rm
	ring.material_override = _mat_curb
	ring.position = Vector3(0, 0.12, 0)
	root.add_child(ring)

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.42, 0.28, 0.16)
	trunk_mat.roughness = 0.92
	var leaf_dark := StandardMaterial3D.new()
	leaf_dark.albedo_color = Color(0.18, 0.42, 0.16)
	leaf_dark.roughness = 0.78
	var leaf_bright := StandardMaterial3D.new()
	leaf_bright.albedo_color = Color(0.28, 0.56, 0.20)
	leaf_bright.roughness = 0.74

	# Gently curved 5-segment trunk rooted below ground (y=-0.1)
	var top_pos := Vector3.ZERO
	for seg in range(5):
		var h_s: float = 1.25 * scale_f
		var seg_m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.bottom_radius = (0.30 - float(seg) * 0.032) * scale_f
		cm.top_radius = (0.27 - float(seg) * 0.032) * scale_f
		cm.height = h_s
		seg_m.mesh = cm
		seg_m.material_override = trunk_mat
		var bend_x: float = float(seg) * 0.08 * scale_f
		seg_m.position = Vector3(bend_x, -0.05 + (float(seg) + 0.5) * (h_s * 0.94), 0.0)
		seg_m.rotation_degrees = Vector3(0, 0, -4.5)
		root.add_child(seg_m)
		top_pos = Vector3(bend_x + 0.08 * scale_f, (float(seg) + 1.0) * (h_s * 0.94), 0.0)

	# Two-tier radiating lush palm crown (7 drooping fronds)
	for i in range(7):
		var ang := float(i) * (TAU / 7.0)
		var frond_piv := Node3D.new()
		frond_piv.position = top_pos
		frond_piv.rotation = Vector3(0, ang, 0)
		root.add_child(frond_piv)
		var frond := MeshInstance3D.new()
		var fbm := BoxMesh.new()
		fbm.size = Vector3(0.58 * scale_f, 0.08 * scale_f, 3.0 * scale_f)
		frond.mesh = fbm
		frond.material_override = leaf_dark if (i % 2 == 0) else leaf_bright
		frond.position = Vector3(0, 0.25 * scale_f, 1.38 * scale_f)
		frond.rotation_degrees = Vector3(24.0 if (i % 2 == 0) else 8.0, 0, 0)
		frond_piv.add_child(frond)
