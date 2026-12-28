class_name ConstructionSiteManager
extends Node3D

const TIER_INFO: Array = [
	{
		"id": 0,
		"name_ar": "ملجأ تكتيكي صغير",
		"desc_ar": "غرفة محصنة بنوافذ وسقف وصندوق غنائم",
		"price": 250,
		"build_interval": 0.78
	},
	{
		"id": 1,
		"name_ar": "بيت محصن متكامل",
		"desc_ar": "بيت واسع بأثاث كامل وطاولة تطوير وسياج",
		"price": 450,
		"build_interval": 0.75
	},
	{
		"id": 2,
		"name_ar": "حصن الفرقة (طابقين)",
		"desc_ar": "حصن بدورين وسلم قنص وسواتر وأثاث كامل",
		"price": 750,
		"build_interval": 0.72
	}
]

const PLOT_POSITIONS: Array[Vector3] = [
	Vector3(31.0, 0.0, -9.0),
	Vector3(31.0, 0.0, -27.0),
	Vector3(14.0, 0.0, -29.0)
]

const WORKER_HOME_OFFSETS: Array[Vector3] = [
	Vector3(-2.6, 0.0, 2.2),
	Vector3(0.0, 0.0, 2.8),
	Vector3(2.6, 0.0, 2.2)
]

var shop_origin: Vector3 = Vector3(14.0, 0.0, -9.0)
var _workers: Array[Dictionary] = []
var _plots: Array[Dictionary] = []
var _next_door_id: int = 800
var _active_plot_idx: int = -1
var _build_timer: float = 0.0
var _door_registry: Dictionary = {}
var _restoring_state: bool = false
var _forced_next_door_id: int = -1

func setup(origin: Vector3, door_registry: Dictionary) -> void:
	shop_origin = origin
	_door_registry = door_registry

func _ready() -> void:
	add_to_group("construction_manager")
	_build_shop_hub()
	_spawn_workers()
	_build_empty_plots()

func get_tier_info() -> Array:
	return TIER_INFO

func get_plot_states() -> Array:
	var out: Array = []
	for i in range(_plots.size()):
		var p: Dictionary = _plots[i]
		var door_ids: Array[int] = []
		var door_states: Dictionary = {}
		var content: Node = p.get("content") as Node
		if content != null:
			for door_node in content.find_children("*", "DoorController", true, false):
				var door := door_node as DoorController
				if door != null:
					door_ids.append(door.door_id)
					door_states[door.door_id] = door.is_open
		out.append({
			"id": i,
			"state": str(p["state"]),
			"tier": int(p["tier"]),
			"step_idx": int(p.get("step_idx", 0)),
			"progress": float(p["step_idx"]) / float(maxi(1, (p["steps"] as Array).size())),
			"door_ids": door_ids,
			"door_states": door_states,
			"pos": p["origin"]
		})
	return out

func apply_plot_states(states: Array) -> bool:
	if states.size() > _plots.size():
		return false
	_active_plot_idx = -1
	_restoring_state = true
	for raw in states:
		if not raw is Dictionary:
			continue
		var plot_id := int(raw.get("id", -1))
		if plot_id < 0 or plot_id >= _plots.size():
			continue
		var saved_state := str(raw.get("state", "empty"))
		if saved_state == "empty":
			continue
		var p: Dictionary = _plots[plot_id]
		var tier := clampi(int(raw.get("tier", 0)), 0, TIER_INFO.size() - 1)
		p["tier"] = tier
		p["steps"] = _generate_steps_for_tier(tier)
		var steps: Array = p["steps"]
		var step_count := clampi(int(raw.get("step_idx", roundi(float(raw.get("progress", 0.0)) * float(steps.size())))), 0, steps.size())
		var door_ids: Array = raw.get("door_ids", [])
		var door_cursor := 0
		p["state"] = "building"
		p["step_idx"] = 0
		for step_index in range(step_count):
			var step: Dictionary = steps[step_index]
			if str(step.get("type", "")) == "door":
				if door_cursor < door_ids.size():
					_forced_next_door_id = int(door_ids[door_cursor])
					door_cursor += 1
			_spawn_step_piece(p, step)
			p["step_idx"] = step_index + 1
		var complete := saved_state == "done" or step_count >= steps.size()
		if complete:
			p["state"] = "done"
			var done_label: Label3D = p.get("label") as Label3D
			if done_label:
				done_label.text = "جاهز! ادخل وتحصن"
				done_label.modulate = Color(0.38, 1.0, 0.55)
				done_label.visible = true
			var done_marker: MeshInstance3D = p.get("marker") as MeshInstance3D
			if done_marker:
				done_marker.visible = false
		else:
			p["state"] = "building"
			_active_plot_idx = plot_id
			p["interval"] = float(TIER_INFO[tier].get("build_interval", 0.7))
			var progress_label: Label3D = p.get("label") as Label3D
			if progress_label:
				progress_label.text = "جاري البناء %d%% (%d/%d)" % [int(roundf(float(step_count) / float(maxi(1, steps.size())) * 100.0)), step_count, steps.size()]
				progress_label.modulate = Color(1.0, 0.88, 0.28)
				progress_label.visible = true
			var progress_marker: MeshInstance3D = p.get("marker") as MeshInstance3D
			if progress_marker:
				progress_marker.visible = true
		_plots[plot_id] = p
		# استعد حالة فتح أبواب المباني المنشأة أيضاً، وليس معرفاتها فقط.
		var saved_door_states: Variant = raw.get("door_states", {})
		if saved_door_states is Dictionary:
			for door_id_value in saved_door_states.keys():
				var restored_door := _door_registry.get(int(door_id_value)) as DoorController
				if restored_door != null:
					restored_door.set_open(bool(saved_door_states[door_id_value]), false, true, true)
	_restoring_state = false
	return true

func get_free_plot_id() -> int:
	for i in range(_plots.size()):
		if str(_plots[i]["state"]) == "empty":
			return i
	return -1

func request_build_by_player(tier: int) -> bool:
	var t_idx: int = clampi(tier, 0, TIER_INFO.size() - 1)
	var plot_id: int = get_free_plot_id()
	if plot_id < 0:
		GameState.show_toast("كل الأراضي تم بناؤها بالفعل!", Color(1.0, 0.65, 0.25))
		return false
	if _active_plot_idx >= 0:
		GameState.show_toast("العمال مشغولون ببناء بيت الآن — انتظر لحظات!", Color(1.0, 0.80, 0.30))
		return false
	var origin: Vector3 = _plots[plot_id]["origin"]
	for n in get_tree().get_nodes_in_group("players"):
		var pl := n as Node3D
		if pl and Vector2(pl.global_position.x - origin.x, pl.global_position.z - origin.z).length() < 7.0:
			GameState.show_toast("ابتعد عن أرض البناء أولاً", Color(1.0, 0.80, 0.30))
			return false
	var info: Dictionary = TIER_INFO[t_idx]
	var price: int = int(info["price"])
	if not GameState.spend_money(price, "طلب " + str(info["name_ar"])):
		return false
	start_build_order(plot_id, t_idx, GameState.player_name)
	if GameState.is_multiplayer:
		NetworkManager.broadcast_build_order(plot_id, t_idx, GameState.player_name)
	return true

func start_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	if plot_id < 0 or plot_id >= _plots.size():
		return
	var p: Dictionary = _plots[plot_id]
	if str(p["state"]) != "empty":
		return
	var t_idx: int = clampi(tier, 0, TIER_INFO.size() - 1)
	var info: Dictionary = TIER_INFO[t_idx]
	p["state"] = "building"
	p["tier"] = t_idx
	p["step_idx"] = 0
	p["steps"] = _generate_steps_for_tier(t_idx)
	p["interval"] = float(info["build_interval"])
	_plots[plot_id] = p
	_active_plot_idx = plot_id
	_build_timer = 0.35

	var lbl: Label3D = p["label"] as Label3D
	if lbl:
		lbl.text = "جاري البناء 0%"
		lbl.modulate = Color(1.0, 0.88, 0.28)
		lbl.visible = true

	var marker: MeshInstance3D = p["marker"] as MeshInstance3D
	if marker:
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(1.0, 0.65, 0.15, 0.35)
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		marker.material_override = mm

	GameState.show_toast("العمال بدأوا بناء: %s (%s)" % [str(info["name_ar"]), buyer_name], Color(0.40, 0.90, 1.0))
	AudioManager.play("door", -2.0, 0.9)

func _build_shop_hub() -> void:
	var hub := Node3D.new()
	hub.name = "ShopHub"
	hub.position = shop_origin
	hub.add_to_group("shop_hub")
	add_child(hub)

	# Ground pad
	var pad := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 6.2
	pmesh.bottom_radius = 6.5
	pmesh.height = 0.12
	pad.mesh = pmesh
	pad.position.y = 0.06
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.28, 0.24, 0.18)
	pmat.roughness = 0.92
	pad.material_override = pmat
	hub.add_child(pad)

	# Glowing gold beacon ring
	var ring := MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 5.4
	rmesh.outer_radius = 5.75
	ring.mesh = rmesh
	ring.position.y = 0.14
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.80, 0.20)
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.72, 0.12)
	rmat.emission_energy_multiplier = 1.6
	ring.material_override = rmat
	hub.add_child(ring)

	# Tent & workbenches
	_place_glb(hub, "res://assets/models/survival/tent.glb", Vector3(0.0, 0.0, -2.5), Vector3(0, 0, 0), 4.6, true, true)
	_place_glb(hub, "res://assets/models/survival/workbench.glb", Vector3(-3.0, 0.0, -0.4), Vector3(0, 25, 0), 1.4, true, true)
	_place_glb(hub, "res://assets/models/survival/workbench_anvil.glb", Vector3(3.0, 0.0, -0.4), Vector3(0, -25, 0), 1.4, true, true)
	_place_glb(hub, "res://assets/models/survival/chest.glb", Vector3(1.8, 0.0, -2.2), Vector3(0, -15, 0), 0.9, true, true)
	_place_glb(hub, "res://assets/models/survival/campfire.glb", Vector3(-2.6, 0.0, 3.2), Vector3(0, 0, 0), 0.75, true, false)
	_place_glb(hub, "res://assets/models/survival/fence_fortified.glb", Vector3(-4.6, 0.0, -2.4), Vector3(0, 65, 0), 2.1, true, true)
	_place_glb(hub, "res://assets/models/survival/fence_fortified.glb", Vector3(4.6, 0.0, -2.4), Vector3(0, -65, 0), 2.1, true, true)

	# Signboard
	var sign_lbl := Label3D.new()
	sign_lbl.text = "متجر الأسلحة وعمال البناء"
	sign_lbl.font_size = 54
	sign_lbl.pixel_size = 0.012
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.modulate = Color(1.0, 0.90, 0.30)
	sign_lbl.outline_size = 10
	sign_lbl.outline_modulate = Color(0.08, 0.08, 0.12)
	sign_lbl.position = Vector3(0.0, 4.4, -0.5)
	hub.add_child(sign_lbl)

func _spawn_workers() -> void:
	var w_path := "res://assets/models/characters/worker.glb"
	if not ResourceLoader.exists(w_path):
		w_path = "res://assets/models/characters/soldier.glb"
	for i in range(WORKER_HOME_OFFSETS.size()):
		var w_root := Node3D.new()
		w_root.name = "BuilderWorker_%d" % i
		var home_pos: Vector3 = shop_origin + WORKER_HOME_OFFSETS[i]
		w_root.position = home_pos
		add_child(w_root)

		var anim_player: AnimationPlayer = null
		if ResourceLoader.exists(w_path):
			var scn: PackedScene = load(w_path)
			if scn:
				var inst := scn.instantiate() as Node3D
				if inst:
					ModelUtils.fit_to_height(inst, 1.80, true)
					inst.rotation_degrees = Vector3(0, 180, 0)
					w_root.add_child(inst)
					anim_player = _find_anim_player(inst)

		var tag := Label3D.new()
		tag.text = "عامل بناء"
		tag.font_size = 32
		tag.pixel_size = 0.0085
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = Color(1.0, 0.85, 0.25)
		tag.outline_size = 6
		tag.position = Vector3(0, 2.25, 0)
		w_root.add_child(tag)

		# الحركات تتكرر، وإلا يتجمد العامل بعد دورة واحدة
		if anim_player:
			for a in anim_player.get_animation_list():
				if a.contains("Idle") or a.contains("Run") or a.contains("Punch"):
					anim_player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		_play_worker_anim(anim_player, "Idle")
		_workers.append({
			"node": w_root,
			"anim": anim_player,
			"home": home_pos,
			"target": home_pos,
			"look_at": shop_origin,
			"state": "idle",
			"cur_anim": "Idle"
		})

func _build_empty_plots() -> void:
	for i in range(PLOT_POSITIONS.size()):
		var origin: Vector3 = PLOT_POSITIONS[i]
		var plot_node := Node3D.new()
		plot_node.name = "BuildPlot_%d" % i
		plot_node.position = origin
		plot_node.add_to_group("build_plot")
		add_child(plot_node)

		var marker := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(8.4, 0.08, 8.4)
		marker.mesh = bmesh
		marker.position.y = 0.04
		var mmat := StandardMaterial3D.new()
		mmat.albedo_color = Color(0.32, 0.78, 0.96, 0.24)
		mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		marker.material_override = mmat
		plot_node.add_child(marker)

		# Corner stakes
		for cx in [-4.0, 4.0]:
			for cz in [-4.0, 4.0]:
				var stake := MeshInstance3D.new()
				var smesh := BoxMesh.new()
				smesh.size = Vector3(0.22, 1.1, 0.22)
				stake.mesh = smesh
				stake.position = Vector3(cx, 0.55, cz)
				var smat := StandardMaterial3D.new()
				smat.albedo_color = Color(0.95, 0.75, 0.20)
				stake.material_override = smat
				plot_node.add_child(stake)

		var lbl := Label3D.new()
		lbl.text = "أرض للبناء %d" % (i + 1)
		lbl.font_size = 42
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(0.55, 0.92, 1.0)
		lbl.outline_size = 8
		lbl.position = Vector3(0, 2.8, 0)
		plot_node.add_child(lbl)

		var content := Node3D.new()
		content.name = "ConstructedContent"
		plot_node.add_child(content)

		_plots.append({
			"id": i,
			"node": plot_node,
			"content": content,
			"marker": marker,
			"label": lbl,
			"origin": origin,
			"state": "empty",
			"tier": -1,
			"steps": [],
			"step_idx": 0,
			"interval": 0.75
		})

func _generate_steps_for_tier(tier: int) -> Array:
	var steps: Array = []
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.84, 0.74, 0.58)
	wall_mat.roughness = 0.90

	if tier == 0:
		# Small tactical shelter (6x6)
		steps.append({"type": "floor", "pos": Vector3(0, 0.08, 0), "size": Vector3(6.2, 0.16, 6.2), "glb": "res://assets/models/modular/floor.glb", "fit": 6.0})
		steps.append({"type": "wall", "pos": Vector3(-3.0, 1.55, 0), "size": Vector3(0.32, 3.1, 6.2), "glb": "res://assets/models/modular/wall_window.glb", "rot": 90.0, "fit": 3.1})
		steps.append({"type": "wall", "pos": Vector3(3.0, 1.55, 0), "size": Vector3(0.32, 3.1, 6.2), "glb": "res://assets/models/modular/wall_window.glb", "rot": 90.0, "fit": 3.1})
		steps.append({"type": "wall", "pos": Vector3(0, 1.55, -3.0), "size": Vector3(6.2, 3.1, 0.32), "glb": "res://assets/models/modular/wall.glb", "rot": 0.0, "fit": 3.1})
		steps.append({"type": "wall", "pos": Vector3(-2.0, 1.55, 3.0), "size": Vector3(2.2, 3.1, 0.32), "glb": "res://assets/models/modular/wall_doorway.glb", "rot": 0.0, "fit": 3.1})
		steps.append({"type": "wall", "pos": Vector3(2.0, 1.55, 3.0), "size": Vector3(2.2, 3.1, 0.32), "glb": "res://assets/models/modular/wall_doorway.glb", "rot": 0.0, "fit": 3.1})
		steps.append({"type": "door", "pos": Vector3(0, 0.0, 3.0), "rot": 0.0})
		steps.append({"type": "roof", "pos": Vector3(0, 3.18, 0), "size": Vector3(6.6, 0.24, 6.6), "glb": "res://assets/models/modular/roof_flat.glb", "fit": 6.4})
		steps.append({"type": "prop", "pos": Vector3(-1.8, 0.16, -1.7), "glb": "res://assets/models/furniture/bed_single.glb", "rot": 0.0, "fit": 2.0, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(1.8, 0.16, -1.7), "glb": "res://assets/models/survival/chest.glb", "rot": 0.0, "fit": 1.0, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(0.0, 0.0, 4.4), "glb": "res://assets/models/modular/barricade.glb", "rot": 0.0, "fit": 1.4, "solid": true})
	else:
		# Fortified house (8x8) — base for both Tier 1 & Tier 2
		steps.append({"type": "floor", "pos": Vector3(0, 0.08, 0), "size": Vector3(8.2, 0.16, 8.2), "glb": "res://assets/models/modular/floor.glb", "fit": 8.0})
		steps.append({"type": "wall", "pos": Vector3(-4.0, 1.65, 0), "size": Vector3(0.35, 3.3, 8.2), "glb": "res://assets/models/modular/wall_window.glb", "rot": 90.0, "fit": 3.3})
		steps.append({"type": "wall", "pos": Vector3(4.0, 1.65, 0), "size": Vector3(0.35, 3.3, 8.2), "glb": "res://assets/models/modular/wall_window.glb", "rot": 90.0, "fit": 3.3})
		steps.append({"type": "wall", "pos": Vector3(0, 1.65, -4.0), "size": Vector3(8.2, 3.3, 0.35), "glb": "res://assets/models/modular/wall_window.glb", "rot": 0.0, "fit": 3.3})
		steps.append({"type": "wall", "pos": Vector3(-2.55, 1.65, 4.0), "size": Vector3(3.1, 3.3, 0.35), "glb": "res://assets/models/modular/wall.glb", "rot": 0.0, "fit": 3.3})
		steps.append({"type": "wall", "pos": Vector3(2.55, 1.65, 4.0), "size": Vector3(3.1, 3.3, 0.35), "glb": "res://assets/models/modular/wall.glb", "rot": 0.0, "fit": 3.3})
		steps.append({"type": "lintel", "pos": Vector3(0, 2.75, 4.0), "size": Vector3(2.2, 1.1, 0.35)})
		steps.append({"type": "door", "pos": Vector3(0, 0.0, 4.0), "rot": 0.0})
		steps.append({"type": "roof", "pos": Vector3(0, 3.38, 0), "size": Vector3(8.6, 0.26, 8.6), "glb": "res://assets/models/modular/roof_flat.glb", "fit": 8.4})
		steps.append({"type": "prop", "pos": Vector3(-2.3, 0.16, -2.2), "glb": "res://assets/models/furniture/bed_single.glb", "rot": 0.0, "fit": 2.1, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(2.2, 0.16, -2.1), "glb": "res://assets/models/furniture/couch.glb", "rot": 180.0, "fit": 2.1, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(0.0, 0.16, -0.4), "glb": "res://assets/models/furniture/table_round.glb", "rot": 0.0, "fit": 1.6, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(-2.7, 0.16, 1.4), "glb": "res://assets/models/survival/workbench.glb", "rot": 90.0, "fit": 1.5, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(2.7, 0.16, 1.5), "glb": "res://assets/models/survival/chest.glb", "rot": -90.0, "fit": 1.0, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(-2.8, 0.0, 5.2), "glb": "res://assets/models/survival/fence_fortified.glb", "rot": 0.0, "fit": 2.4, "solid": true})
		steps.append({"type": "prop", "pos": Vector3(2.8, 0.0, 5.2), "glb": "res://assets/models/survival/fence_fortified.glb", "rot": 0.0, "fit": 2.4, "solid": true})

		if tier == 2:
			# 2nd floor sniper deck + exterior stairs!
			steps.append({"type": "stairs", "pos": Vector3(5.2, 0.0, 0.0), "size": Vector3(2.0, 3.3, 4.6), "glb": "res://assets/models/modular/stairs.glb", "rot": 0.0})
			steps.append({"type": "wall", "pos": Vector3(-4.0, 4.10, 0), "size": Vector3(0.32, 1.25, 8.2), "glb": "res://assets/models/modular/barricade.glb", "rot": 90.0, "fit": 1.25})
			steps.append({"type": "wall", "pos": Vector3(0, 4.10, -4.0), "size": Vector3(8.2, 1.25, 0.32), "glb": "res://assets/models/modular/barricade.glb", "rot": 0.0, "fit": 1.25})
			steps.append({"type": "wall", "pos": Vector3(0, 4.10, 4.0), "size": Vector3(8.2, 1.25, 0.32), "glb": "res://assets/models/modular/barricade.glb", "rot": 0.0, "fit": 1.25})
			steps.append({"type": "prop", "pos": Vector3(0.0, 3.52, -1.8), "glb": "res://assets/models/furniture/shelf.glb", "rot": 0.0, "fit": 1.8, "solid": true})
			steps.append({"type": "prop", "pos": Vector3(-2.6, 3.52, 2.2), "glb": "res://assets/models/modular/barricade_window.glb", "rot": 0.0, "fit": 1.3, "solid": true})

	return steps

func _spawn_step_piece(plot: Dictionary, step: Dictionary) -> void:
	var content: Node3D = plot["content"] as Node3D
	var stype: String = str(step.get("type", "prop"))
	var piece := Node3D.new()
	piece.position = step.get("pos", Vector3.ZERO)
	content.add_child(piece)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.74, 0.56)
	mat.roughness = 0.88

	if stype in ["floor", "wall", "roof", "lintel"]:
		var sz: Vector3 = step.get("size", Vector3(2, 2, 0.3))
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		sb.add_child(col)
		var mesh_inst := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mesh_inst.mesh = bm
		if stype == "floor":
			mat.albedo_color = Color(0.46, 0.44, 0.40)
		elif stype == "roof":
			mat.albedo_color = Color(0.38, 0.35, 0.30)
		mesh_inst.material_override = mat
		sb.add_child(mesh_inst)
		piece.add_child(sb)

		# Accent GLB trim for rich modular look
		var gpath: String = str(step.get("glb", ""))
		if gpath != "" and ResourceLoader.exists(gpath) and stype == "wall":
			var accent: Node3D = _place_glb(piece, gpath, Vector3(0, -sz.y * 0.5, 0), Vector3(0, float(step.get("rot", 0.0)), 0), minf(sz.y, 2.8), true, false)
			if accent:
				accent.scale *= Vector3(1.0, 1.0, 1.02)
	elif stype == "door":
		var dr := DoorController.new()
		if _forced_next_door_id >= 0:
			dr.door_id = _forced_next_door_id
			_next_door_id = maxi(_next_door_id, dr.door_id + 1)
			_forced_next_door_id = -1
		else:
			dr.door_id = _next_door_id
			_next_door_id += 1
		dr.position = Vector3(-0.92, 0.0, 0.0)
		dr.rotation_degrees = Vector3(0, float(step.get("rot", 0.0)), 0)
		piece.add_child(dr)
		_door_registry[dr.door_id] = dr
	elif stype == "stairs":
		# Walkable ramp collider so player climbs easily to the roof deck
		var ramp_sb := StaticBody3D.new()
		ramp_sb.collision_layer = 1
		ramp_sb.collision_mask = 0
		var rcol := CollisionShape3D.new()
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(2.0, 0.25, 5.6)
		rcol.shape = rbox
		ramp_sb.add_child(rcol)
		var rmesh := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = rbox.size
		rmesh.mesh = rbm
		mat.albedo_color = Color(0.55, 0.42, 0.28)
		rmesh.material_override = mat
		ramp_sb.add_child(rmesh)
		ramp_sb.position = Vector3(0.0, 1.65, 0.2)
		ramp_sb.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
		piece.add_child(ramp_sb)
		_place_glb(piece, "res://assets/models/modular/stairs.glb", Vector3(0.0, 0.0, 0.0), Vector3(0, 0, 0), 3.3, true, false)
	else:
		var ppath: String = str(step.get("glb", ""))
		if ppath != "":
			_place_glb(piece, ppath, Vector3.ZERO, Vector3(0, float(step.get("rot", 0.0)), 0), float(step.get("fit", 1.5)), true, bool(step.get("solid", true)))

	# أثناء استعادة Snapshot نثبت القطع فوراً دون مؤثرات متراكمة أو صوت متكرر.
	if not _restoring_state:
		piece.scale = Vector3(0.08, 0.08, 0.08)
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK)
		tw.set_ease(Tween.EASE_OUT)
		tw.tween_property(piece, "scale", Vector3.ONE, 0.28)
		if piece.is_inside_tree():
			AudioManager.play_3d("ui_click", piece.global_position, -3.0, randf_range(0.85, 1.15))

func _process(delta: float) -> void:
	# Build step timer
	if _active_plot_idx >= 0 and _active_plot_idx < _plots.size():
		var p: Dictionary = _plots[_active_plot_idx]
		if str(p["state"]) == "building":
			_build_timer -= delta
			if _build_timer <= 0.0:
				var steps: Array = p["steps"]
				var si: int = int(p["step_idx"])
				if si < steps.size():
					var step: Dictionary = steps[si]
					_spawn_step_piece(p, step)
					si += 1
					p["step_idx"] = si
					_plots[_active_plot_idx] = p
					var pct: int = int(roundf(float(si) / float(maxi(1, steps.size())) * 100.0))
					var lbl: Label3D = p["label"] as Label3D
					if lbl:
						lbl.text = "جاري البناء %d%% (%d/%d)" % [pct, si, steps.size()]
					_assign_workers_to_plot(p, step.get("pos", Vector3.ZERO))
					_build_timer = float(p["interval"])
				else:
					# Completed!
					p["state"] = "done"
					_plots[_active_plot_idx] = p
					var lbl_done: Label3D = p["label"] as Label3D
					if lbl_done:
						lbl_done.text = "جاهز! ادخل وتحصن"
						lbl_done.modulate = Color(0.38, 1.0, 0.55)
					var marker: MeshInstance3D = p["marker"] as MeshInstance3D
					if marker:
						marker.visible = false
					GameState.show_toast("اكتمل البناء! تقدر تدخل البيت وتتحصن الآن", Color(0.38, 1.0, 0.55))
					AudioManager.play("pickup", 0.0, 1.15)
					_send_workers_home()
					_active_plot_idx = -1

	# Move workers smoothly
	for i in range(_workers.size()):
		var w: Dictionary = _workers[i]
		var node: Node3D = w["node"] as Node3D
		var target: Vector3 = w["target"]
		var diff: Vector3 = target - node.position
		diff.y = 0.0
		var dist: float = diff.length()
		var anim_p: AnimationPlayer = w["anim"] as AnimationPlayer
		if dist > 0.35:
			var step_vec: Vector3 = diff.normalized() * minf(dist, 4.6 * delta)
			node.position += step_vec
			node.look_at(node.position + diff.normalized(), Vector3.UP)
			node.rotate_y(PI)
			if str(w["cur_anim"]) != "Run":
				_play_worker_anim(anim_p, "Run")
				w["cur_anim"] = "Run"
		else:
			var look_pt: Vector3 = w["look_at"]
			look_pt.y = node.position.y
			if node.position.distance_to(look_pt) > 0.25:
				node.look_at(look_pt, Vector3.UP)
				node.rotate_y(PI)
			var desired_idle: String = "Punch" if str(w["state"]) == "work" else "Idle"
			if str(w["cur_anim"]) != desired_idle:
				_play_worker_anim(anim_p, desired_idle)
				w["cur_anim"] = desired_idle
		_workers[i] = w

func _assign_workers_to_plot(plot: Dictionary, local_step_pos: Vector3) -> void:
	var base_pos: Vector3 = plot["origin"]
	var offsets: Array[Vector3] = [
		Vector3(-5.0, 0.0, 2.2),
		Vector3(5.0, 0.0, 2.2),
		Vector3(0.0, 0.0, 5.8)
	]
	for i in range(_workers.size()):
		var w: Dictionary = _workers[i]
		w["target"] = base_pos + offsets[i % offsets.size()]
		w["look_at"] = base_pos + Vector3(local_step_pos.x, 0.0, local_step_pos.z)
		w["state"] = "work"
		_workers[i] = w

func _send_workers_home() -> void:
	for i in range(_workers.size()):
		var w: Dictionary = _workers[i]
		w["target"] = w["home"]
		w["look_at"] = shop_origin
		w["state"] = "idle"
		_workers[i] = w

func _place_glb(parent: Node3D, path: String, pos: Vector3, rot_deg: Vector3, target_size: float, by_height: bool, add_col: bool) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scn: PackedScene = load(path)
	if not scn:
		return null
	var inst := scn.instantiate() as Node3D
	if not inst:
		return null
	var aabb: AABB = AABB()
	if by_height:
		aabb = ModelUtils.fit_to_height(inst, target_size, true)
	else:
		aabb = ModelUtils.fit_to_max_dim(inst, target_size, false, true)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = rot_deg
	holder.add_child(inst)
	parent.add_child(holder)
	if add_col:
		var col_sz: Vector3 = Vector3(maxf(0.4, aabb.size.x * 0.88), maxf(0.4, aabb.size.y * 0.9), maxf(0.4, aabb.size.z * 0.88))
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = col_sz
		col.shape = box
		col.position = Vector3(0.0, col_sz.y * 0.5, 0.0)
		sb.add_child(col)
		holder.add_child(sb)
	return holder

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found: AnimationPlayer = _find_anim_player(c)
		if found != null:
			return found
	return null

func _play_worker_anim(ap: AnimationPlayer, anim_short: String) -> void:
	if ap == null:
		return
	var anims: PackedStringArray = ap.get_animation_list()
	for a in anims:
		if a.ends_with(anim_short) or a.contains(anim_short):
			ap.play(a)
			return
	if anims.size() > 0:
		ap.play(anims[0])
