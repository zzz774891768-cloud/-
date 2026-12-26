extends Node3D

var _player: PlayerController = null
var _hud: CanvasLayer = null
var _match_timer_accum: float = 0.0
var _dom_zones: Array = [] # {pos, team, ring}

var _mat_sand: StandardMaterial3D
var _mat_road: StandardMaterial3D
var _mat_tile: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_roof: StandardMaterial3D
var _mat_curb: StandardMaterial3D

func _ready() -> void:
	GameState.reset_match()
	_init_materials()
	_setup_environment()
	_build_ground_and_roads()
	_build_enterable_houses()
	_build_scenic_town_and_cover()
	_spawn_vehicles()
	_spawn_pickups()
	_setup_mode_objects()
	_spawn_player_and_hud()
	_spawn_ai_fighters()

func _init_materials() -> void:
	_mat_sand = _tex_mat("res://assets/textures/desert_sand.png", Vector3(24, 24, 1), Color(1, 1, 1))
	_mat_road = _tex_mat("res://assets/textures/asphalt_road.png", Vector3(1, 16, 1), Color(1, 1, 1))
	_mat_tile = _tex_mat("res://assets/textures/tile_floor.png", Vector3(4, 4, 1), Color(1, 1, 1))
	_mat_wall = _tex_mat("res://assets/textures/plaster_wall.png", Vector3(2, 1.5, 1), Color(1, 1, 1))
	_mat_roof = StandardMaterial3D.new()
	_mat_roof.albedo_color = Color(0.66, 0.56, 0.42)
	_mat_curb = StandardMaterial3D.new()
	_mat_curb.albedo_color = Color(0.76, 0.72, 0.64)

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
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.74, 0.91)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.88, 0.84, 0.76)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.78, 0.64)
	env.fog_density = 0.0042

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_color = Color(1.0, 0.95, 0.84)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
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

func _build_ground_and_roads() -> void:
	# Desert floor
	_add_solid_box(Vector3(0, -0.5, 0), Vector3(190, 1.0, 190), _mat_sand)
	# Perimeter boundary walls so vehicles & players stay inside the town
	_add_solid_box(Vector3(0, 2.0, -90), Vector3(184, 4.0, 2.0), _mat_wall)
	_add_solid_box(Vector3(0, 2.0, 90), Vector3(184, 4.0, 2.0), _mat_wall)
	_add_solid_box(Vector3(-90, 2.0, 0), Vector3(2.0, 4.0, 184), _mat_wall)
	_add_solid_box(Vector3(90, 2.0, 0), Vector3(2.0, 4.0, 184), _mat_wall)

	# North-South asphalt road
	var road_ns := MeshInstance3D.new()
	var r1 := BoxMesh.new()
	r1.size = Vector3(10.5, 0.06, 174)
	road_ns.mesh = r1
	road_ns.material_override = _mat_road
	road_ns.position = Vector3(0, 0.03, 0)
	add_child(road_ns)

	# East-West asphalt road
	var road_ew := MeshInstance3D.new()
	var r2 := BoxMesh.new()
	r2.size = Vector3(174, 0.06, 10.5)
	road_ew.mesh = r2
	road_ew.material_override = _mat_road
	road_ew.rotation_degrees = Vector3(0, 90, 0)
	road_ew.position = Vector3(0, 0.04, 0)
	add_child(road_ew)

	# Sidewalk curbs along the main intersection
	for sx in [-6.0, 6.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(1.2, 0.14, 70.0)
		curb.mesh = cm
		curb.material_override = _mat_curb
		curb.position = Vector3(sx, 0.07, 45.0)
		add_child(curb)

func _build_enterable_houses() -> void:
	# 4 corner enterable houses facing the main intersection with real doors, furniture & roof access
	var house_positions := [
		{"pos": Vector3(-20, 0, -20), "rot": 0.0},
		{"pos": Vector3(20, 0, -20),  "rot": 180.0},
		{"pos": Vector3(-20, 0, 20),  "rot": 0.0},
		{"pos": Vector3(20, 0, 20),   "rot": 180.0},
	]
	for cfg in house_positions:
		_build_single_enterable_house(cfg["pos"], cfg["rot"])

func _build_single_enterable_house(origin: Vector3, rot_deg: float) -> void:
	var root := Node3D.new()
	root.position = origin
	root.rotation_degrees = Vector3(0, rot_deg, 0)
	add_child(root)

	var w := 11.0
	var d := 9.0
	var h := 3.6
	var t := 0.35

	# Helper local box
	var add_local = func(lp: Vector3, sz: Vector3, mat: Material):
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = lp
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = sz
		col.shape = bx
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = mat
		sb.add_child(mi)
		root.add_child(sb)

	# Tile floor & flat walkable roof
	add_local.call(Vector3(0, 0.1, 0), Vector3(w, 0.2, d), _mat_tile)
	add_local.call(Vector3(0, h, 0), Vector3(w + 0.4, 0.3, d + 0.4), _mat_roof)
	# Roof parapet low cover walls
	add_local.call(Vector3(0, h + 0.55, -d/2), Vector3(w + 0.4, 0.8, 0.3), _mat_wall)
	add_local.call(Vector3(0, h + 0.55, d/2), Vector3(w + 0.4, 0.8, 0.3), _mat_wall)

	# Back & side walls
	add_local.call(Vector3(0, h/2, -d/2), Vector3(w, h, t), _mat_wall)
	add_local.call(Vector3(-w/2, h/2, 0), Vector3(t, h, d), _mat_wall)
	# Right wall with window opening
	add_local.call(Vector3(w/2, 0.65, 0), Vector3(t, 1.3, d), _mat_wall)
	add_local.call(Vector3(w/2, 3.05, 0), Vector3(t, 1.1, d), _mat_wall)
	add_local.call(Vector3(w/2, h/2, -3.0), Vector3(t, h, 3.0), _mat_wall)
	add_local.call(Vector3(w/2, h/2, 3.0), Vector3(t, h, 3.0), _mat_wall)

	# Front wall with real doorway opening (width 1.6m)
	add_local.call(Vector3(-3.2, h/2, d/2), Vector3(4.6, h, t), _mat_wall)
	add_local.call(Vector3(3.2, h/2, d/2), Vector3(4.6, h, t), _mat_wall)
	add_local.call(Vector3(0, 3.0, d/2), Vector3(1.8, 1.2, t), _mat_wall)

	# Exterior stairs leading to the roof
	for step in range(8):
		var sy := 0.22 + step * 0.42
		var sz := -4.0 + step * 0.85
		add_local.call(Vector3(-w/2 - 1.0, sy, sz), Vector3(1.6, 0.44, 0.9), _mat_curb)

	# Interactive swinging GLB Door
	var door := DoorController.new()
	door.position = Vector3(-0.62, 0.18, d/2)
	root.add_child(door)

	# Real GLB Furniture inside every enterable house!
	_place_glb_in(root, "res://assets/models/props/bed_twin.glb", Vector3(-3.3, 0.2, -2.5), Vector3(0, 90, 0), 1.05)
	_place_glb_in(root, "res://assets/models/props/night_stand.glb", Vector3(-4.5, 0.2, -1.0), Vector3.ZERO, 1.0)
	_place_glb_in(root, "res://assets/models/props/table_lamp.glb", Vector3(-4.5, 0.78, -1.0), Vector3.ZERO, 0.9)
	_place_glb_in(root, "res://assets/models/props/boxes.glb", Vector3(3.5, 0.2, -2.8), Vector3(0, 20, 0), 0.75)

func _place_glb_in(parent: Node3D, path: String, pos: Vector3, rot_deg: Vector3, scl: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var sc: PackedScene = load(path)
	if sc == null:
		return
	var inst := sc.instantiate()
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = Vector3.ONE * scl
	parent.add_child(inst)

func _build_scenic_town_and_cover() -> void:
	# Outer town buildings from uploaded GLBs
	_place_glb_in(self, "res://assets/models/buildings/apartment.glb", Vector3(-44, 0, -34), Vector3(0, 90, 0), 1.0)
	_place_glb_in(self, "res://assets/models/buildings/house_a.glb", Vector3(42, 0, -36), Vector3(0, -90, 0), 1.2)
	_place_glb_in(self, "res://assets/models/buildings/house_b.glb", Vector3(-44, 0, 36), Vector3(0, 0, 0), 1.2)
	_place_glb_in(self, "res://assets/models/buildings/large_building.glb", Vector3(44, 0, 34), Vector3(0, 180, 0), 3.0)
	_place_glb_in(self, "res://assets/models/buildings/house_interior.glb", Vector3(0, 0, -56), Vector3.ZERO, 0.9)
	_place_glb_in(self, "res://assets/models/buildings/wall_tower.glb", Vector3(0, 0, 62), Vector3(0, 180, 0), 1.15)

	# Cover walls, barrels & boxes around central road plaza
	var barrels := [
		Vector3(-8, 0, -8), Vector3(8, 0, -8), Vector3(-8, 0, 8), Vector3(8, 0, 8),
		Vector3(-12, 0, 0), Vector3(12, 0, 0)
	]
	for bp in barrels:
		_place_glb_in(self, "res://assets/models/props/barrel.glb", bp, Vector3.ZERO, 1.1)
		_add_solid_box(bp + Vector3(0, 0.55, 0), Vector3(0.9, 1.1, 0.9), StandardMaterial3D.new()).visible = false

	# Palm trees & desert rocks
	var palms := [
		Vector3(-30, 0, -6), Vector3(30, 0, -6), Vector3(-30, 0, 6), Vector3(30, 0, 6),
		Vector3(-14, 0, -42), Vector3(14, 0, -42), Vector3(-14, 0, 42), Vector3(14, 0, 42),
		Vector3(-55, 0, 0), Vector3(55, 0, 0)
	]
	for pp in palms:
		_place_glb_in(self, "res://assets/models/props/palm_tree.glb", pp, Vector3(0, randf() * 360.0, 0), 1.25)

	var rocks := [
		Vector3(-60, 0, -55), Vector3(62, 0, -52), Vector3(-58, 0, 58), Vector3(60, 0, 56)
	]
	for rp in rocks:
		_place_glb_in(self, "res://assets/models/props/rock.glb", rp, Vector3(0, randf() * 360.0, 0), 1.8)

func _spawn_vehicles() -> void:
	var specs := [
		{
			"id": "pickup", "name": "بيك أب شاص", "model": "res://assets/models/vehicles/pickup_truck.glb",
			"pos": Vector3(-3.2, 0.2, 16.0), "rot": 0.0, "scale": 1.15, "speed": 21.0, "hp": 260,
			"seats": [Vector3(-0.48, 1.05, 0.25), Vector3(0.48, 1.05, 0.25), Vector3(-0.48, 1.15, -1.15), Vector3(0.48, 1.15, -1.15)]
		},
		{
			"id": "suv", "name": "دفع رباعي SUV", "model": "res://assets/models/vehicles/suv.glb",
			"pos": Vector3(3.2, 0.2, -16.0), "rot": 180.0, "scale": 1.1, "speed": 19.0, "hp": 300,
			"seats": [Vector3(-0.48, 1.05, 0.2), Vector3(0.48, 1.05, 0.2), Vector3(-0.48, 1.05, -0.95), Vector3(0.48, 1.05, -0.95)]
		},
		{
			"id": "buggy", "name": "عربة صحراوية", "model": "res://assets/models/vehicles/buggy.glb",
			"pos": Vector3(14.0, 0.2, 3.0), "rot": -90.0, "scale": 1.0, "speed": 25.0, "hp": 180,
			"seats": [Vector3(-0.35, 0.9, 0.0), Vector3(0.35, 0.9, 0.0)]
		},
		{
			"id": "motorcycle", "name": "دراجة نارية", "model": "res://assets/models/vehicles/motorcycle.glb",
			"pos": Vector3(-14.0, 0.2, -3.0), "rot": 90.0, "scale": 0.95, "speed": 27.0, "hp": 130,
			"seats": [Vector3(0.0, 0.95, 0.0), Vector3(0.0, 0.98, -0.55)]
		}
	]
	for sp in specs:
		var v := VehicleController.new()
		v.vehicle_id = str(sp["id"])
		v.display_name_ar = str(sp["name"])
		v.model_path = str(sp["model"])
		v.model_scale = float(sp["scale"])
		v.max_speed = float(sp["speed"])
		v.max_hp = int(sp["hp"])
		var s_arr: Array[Vector3] = []
		for sv in sp["seats"]:
			s_arr.append(sv)
		v.seat_offsets = s_arr
		v.position = sp["pos"]
		v.rotation_degrees = Vector3(0, float(sp["rot"]), 0)
		add_child(v)

func _spawn_pickups() -> void:
	var locs := [
		{"pos": Vector3(-20, 0.6, -20), "kind": "medkit"},
		{"pos": Vector3(20, 0.6, 20), "kind": "medkit"},
		{"pos": Vector3(20, 0.6, -20), "kind": "ammo"},
		{"pos": Vector3(-20, 0.6, 20), "kind": "armor"},
		{"pos": Vector3(0, 0.6, 0), "kind": "ammo"},
	]
	for lc in locs:
		var p := PickupItem.new()
		p.kind = str(lc["kind"])
		p.position = lc["pos"]
		add_child(p)

func _setup_mode_objects() -> void:
	if GameState.game_mode == GameState.GameMode.DOMINATION:
		var pts := [Vector3(-28, 0.08, 0), Vector3(0, 0.08, 0), Vector3(28, 0.08, 0)]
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
			ring.position = pt
			add_child(ring)
			_dom_zones.append({"pos": pt, "team": "neutral", "mat": mat})
	elif GameState.game_mode == GameState.GameMode.BOMB:
		_place_glb_in(self, "res://assets/models/weapons/bomb.glb", Vector3(0, 0.5, -24), Vector3.ZERO, 1.4)

func _spawn_player_and_hud() -> void:
	_player = PlayerController.new()
	_player.spawn_pos = Vector3(0, 1.2, 24)
	add_child(_player)

	var hud_script = load("res://scripts/ui/hud.gd")
	_hud = hud_script.new()
	add_child(_hud)
	if _hud.has_method("bind_player"):
		_hud.bind_player(_player)

func _spawn_ai_fighters() -> void:
	if GameState.game_mode == GameState.GameMode.FREE_ROAM:
		return
	if GameState.game_mode == GameState.GameMode.ZOMBIE:
		for i in range(6):
			var z := BotAI.new()
			z.is_zombie = true
			z.display_name = "زومبي %d" % (i + 1)
			var ang := float(i) * (TAU / 6.0)
			z.position = Vector3(cos(ang) * 32.0, 0.6, sin(ang) * 32.0)
			add_child(z)
		return

	# Squad modes: 3 allies + 4 enemies
	var ally_team := GameState.player_team
	var enemy_team := "red" if ally_team == "blue" else "blue"
	for i in range(3):
		var ally := BotAI.new()
		ally.team = ally_team
		ally.display_name = "حليف %d" % (i + 1)
		ally.position = Vector3(-6.0 + i * 6.0, 0.6, 26.0)
		add_child(ally)
	for i in range(4):
		var en := BotAI.new()
		en.team = enemy_team
		en.display_name = "عدو %d" % (i + 1)
		en.position = Vector3(-12.0 + i * 8.0, 0.6, -26.0)
		add_child(en)

func _process(delta: float) -> void:
	if not GameState.match_active:
		return
	_match_timer_accum += delta
	if _match_timer_accum >= 1.0:
		_match_timer_accum -= 1.0
		if GameState.game_mode != GameState.GameMode.FREE_ROAM:
			GameState.time_left = max(0, GameState.time_left - 1)
			GameState.match_time_changed.emit(GameState.time_left)
			if GameState.time_left == 0:
				var winner := "blue" if GameState.blue_score >= GameState.red_score else "red"
				GameState.end_match(winner)
		if GameState.game_mode == GameState.GameMode.DOMINATION:
			_tick_domination()

func _tick_domination() -> void:
	for z in _dom_zones:
		var blue_n := 0
		var red_n := 0
		for c in get_tree().get_nodes_in_group("combatants"):
			if c is Node3D and ("is_dead" in c and not c.is_dead):
				if c.global_position.distance_to(z["pos"]) <= 5.0:
					if c.team == "blue":
						blue_n += 1
					elif c.team == "red":
						red_n += 1
		var mat: StandardMaterial3D = z["mat"]
		if blue_n > red_n:
			z["team"] = "blue"
			mat.albedo_color = Color(0.2, 0.55, 1.0, 0.42)
		elif red_n > blue_n:
			z["team"] = "red"
			mat.albedo_color = Color(1.0, 0.25, 0.2, 0.42)
		if z["team"] == "blue" or z["team"] == "red":
			GameState.add_zone_point(str(z["team"]))
