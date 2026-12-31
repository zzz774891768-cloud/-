class_name PickupItem
extends Area3D

@export var kind: String = "medkit" # "medkit" | "ammo" | "armor" | "grenade" | "energy_drink" | "repair_kit" | "water" | "ration" | "cash" | "weapon_smg" | "weapon_shotgun" | "weapon_rifle" | "weapon_sniper"
@export var respawn_delay: float = 16.0
var _visual: Node3D = null
var _ring: MeshInstance3D = null
var _active: bool = true
var _respawn_timer: float = 0.0
var net_id: int = -1

func _ready() -> void:
	add_to_group("pickups")
	if not NetworkManager.pickup_state_received.is_connected(_on_network_pickup_state):
		NetworkManager.pickup_state_received.connect(_on_network_pickup_state)
	collision_layer = 8
	collision_mask = 2
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.25
	col.shape = sph
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)

	var model_path := "res://assets/models/props/boxes.glb"
	var target_dim := 0.72
	var ring_col := Color(0.95, 0.80, 0.25, 0.55)
	var is_weapon_loot := false

	if kind == "medkit":
		model_path = "res://assets/models/weapons/medkit.glb"
		target_dim = 0.68
		ring_col = Color(0.25, 0.95, 0.45, 0.55)
	elif kind == "armor":
		model_path = "res://assets/models/props/backpack.glb"
		target_dim = 0.72
		ring_col = Color(0.30, 0.72, 1.0, 0.55)
	elif kind == "grenade":
		model_path = "res://assets/models/weapons/grenade.glb"
		target_dim = 0.52
		ring_col = Color(1.0, 0.45, 0.18, 0.55)
	elif kind == "energy_drink":
		target_dim = 0.48
		ring_col = Color(0.98, 0.82, 0.22, 0.62)
	elif kind == "water":
		target_dim = 0.48
		ring_col = Color(0.25, 0.72, 1.0, 0.68)
	elif kind == "ration":
		target_dim = 0.52
		ring_col = Color(0.92, 0.68, 0.34, 0.68)
	elif kind == "repair_kit":
		model_path = "res://assets/models/props/boxes.glb"
		target_dim = 0.62
		ring_col = Color(0.32, 0.90, 0.96, 0.62)
	elif kind == "cash":
		target_dim = 0.60
		ring_col = Color(0.98, 0.84, 0.18, 0.78)
		respawn_delay = 28.0
	elif kind == "weapon_smg":
		model_path = "res://assets/models/weapons/smg.glb"
		target_dim = 0.85
		ring_col = Color(0.25, 0.88, 1.0, 0.75)
		is_weapon_loot = true
		respawn_delay = 36.0
	elif kind == "weapon_shotgun":
		model_path = "res://assets/models/weapons/shotgun.glb"
		target_dim = 0.98
		ring_col = Color(1.0, 0.62, 0.18, 0.75)
		is_weapon_loot = true
		respawn_delay = 40.0
	elif kind == "weapon_rifle":
		model_path = "res://assets/models/weapons/assault_rifle.glb"
		target_dim = 1.02
		ring_col = Color(0.35, 0.95, 0.55, 0.78)
		is_weapon_loot = true
		respawn_delay = 44.0
	elif kind == "weapon_sniper":
		model_path = "res://assets/models/weapons/sniper.glb"
		target_dim = 1.18
		ring_col = Color(0.95, 0.32, 0.95, 0.82)
		is_weapon_loot = true
		respawn_delay = 55.0

	if kind in ["water", "ration", "energy_drink", "cash"]:
		_build_supply_visual(kind)
	elif ResourceLoader.exists(model_path):
		var scene: PackedScene = load(model_path)
		if scene:
			var inst := scene.instantiate() as Node3D
			if inst:
				ModelUtils.fit_to_max_dim(inst, target_dim, true, false)
				if is_weapon_loot:
					inst.rotation_degrees = Vector3(0, 0, 14)
				_visual.add_child(inst)

	_ring = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.78 if is_weapon_loot else 0.65
	cyl.bottom_radius = 0.78 if is_weapon_loot else 0.65
	cyl.height = 0.04
	_ring.mesh = cyl
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = ring_col
	rmat.emission_enabled = true
	rmat.emission = Color(ring_col.r, ring_col.g, ring_col.b)
	rmat.emission_energy_multiplier = 1.65 if (is_weapon_loot or kind == "cash") else 1.4
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = rmat
	_ring.position = Vector3(0, -0.35, 0)
	add_child(_ring)

	body_entered.connect(_on_body_entered)


func _build_supply_visual(supply_kind: String) -> void:
	var body := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.metallic = 0.18 if supply_kind == "energy_drink" else 0.0
	mat.roughness = 0.32
	if supply_kind == "cash":
		var stack := BoxMesh.new()
		stack.size = Vector3(0.52, 0.20, 0.30)
		body.mesh = stack
		mat.albedo_color = Color(0.22, 0.78, 0.32)
		mat.emission_enabled = true
		mat.emission = Color(0.18, 0.65, 0.24)
		mat.emission_energy_multiplier = 0.45
		var band := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.12, 0.22, 0.32)
		band.mesh = bmesh
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.98, 0.84, 0.20)
		bmat.metallic = 0.65
		bmat.roughness = 0.25
		band.material_override = bmat
		_visual.add_child(band)
		var top_bill := MeshInstance3D.new()
		var tmesh := BoxMesh.new()
		tmesh.size = Vector3(0.46, 0.08, 0.26)
		top_bill.mesh = tmesh
		top_bill.position = Vector3(0.06, 0.14, 0.0)
		top_bill.rotation_degrees = Vector3(0, 12, 0)
		top_bill.material_override = mat
		_visual.add_child(top_bill)
	elif supply_kind == "water":
		var bottle := CylinderMesh.new()
		bottle.top_radius = 0.12
		bottle.bottom_radius = 0.16
		bottle.height = 0.46
		body.mesh = bottle
		mat.albedo_color = Color(0.22, 0.68, 0.96, 0.88)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = 0.075
		cap_mesh.bottom_radius = 0.075
		cap_mesh.height = 0.08
		cap.mesh = cap_mesh
		cap.position.y = 0.26
		var cap_mat := StandardMaterial3D.new()
		cap_mat.albedo_color = Color(0.9, 0.95, 1.0)
		cap.material_override = cap_mat
		_visual.add_child(cap)
	elif supply_kind == "ration":
		var pack := BoxMesh.new()
		pack.size = Vector3(0.42, 0.28, 0.32)
		body.mesh = pack
		mat.albedo_color = Color(0.55, 0.34, 0.18)
	else:
		var can := CylinderMesh.new()
		can.top_radius = 0.13
		can.bottom_radius = 0.13
		can.height = 0.38
		body.mesh = can
		mat.albedo_color = Color(0.94, 0.67, 0.12)
		mat.metallic = 0.55
	body.material_override = mat
	_visual.add_child(body)

func _process(delta: float) -> void:
	if GameState.is_multiplayer and not multiplayer.is_server():
		if _visual and _active:
			_visual.rotate_y(1.8 * delta)
			_visual.position.y = 0.35 + sin(float(Time.get_ticks_msec()) * 0.004) * 0.1
		return
	if _visual and _active:
		_visual.rotate_y(1.8 * delta)
		_visual.position.y = 0.35 + sin(float(Time.get_ticks_msec()) * 0.004) * 0.1
	elif not _active:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_active = true
			monitoring = true
			if _visual:
				_visual.visible = true
			if _ring:
				_ring.visible = true
			if GameState.is_multiplayer and multiplayer.is_server() and net_id >= 0:
				NetworkManager.broadcast_pickup_state(net_id, true, kind, -1, 0.0)

func get_late_join_state() -> Dictionary:
	return {"id": net_id, "kind": kind, "active": _active, "respawn_remaining": maxf(0.0, _respawn_timer)}

func apply_late_join_state(active: bool, respawn_remaining: float) -> void:
	if active:
		_active = true
		_respawn_timer = 0.0
		monitoring = true
		if _visual:
			_visual.visible = true
		if _ring:
			_ring.visible = true
	else:
		_hide_pickup(clampf(respawn_remaining, 0.0, respawn_delay + 5.0))

func is_network_active() -> bool:
	return _active

func _hide_pickup(respawn_remaining: float) -> void:
	_active = false
	_respawn_timer = maxf(0.0, respawn_remaining)
	monitoring = false
	if _visual:
		_visual.visible = false
	if _ring:
		_ring.visible = false

func authorize_network_pickup(recipient_peer_id: int) -> void:
	if not _active:
		return
	_hide_pickup(respawn_delay)
	NetworkManager.broadcast_pickup_state(net_id, false, kind, recipient_peer_id, respawn_delay)

func _on_network_pickup_state(item_id: int, active: bool, item_kind: String, recipient_peer_id: int, respawn_remaining: float) -> void:
	if item_id != net_id:
		return
	if active:
		_active = true
		_respawn_timer = 0.0
		monitoring = true
		if _visual:
			_visual.visible = true
		if _ring:
			_ring.visible = true
		return
	_hide_pickup(respawn_remaining)
	if recipient_peer_id == NetworkManager.get_my_peer_id():
		var local_player := get_tree().get_first_node_in_group("players") as PlayerController
		if local_player != null and is_instance_valid(local_player):
			local_player.apply_pickup(item_kind)
			AudioManager.play("pickup", -1.0)

func _on_body_entered(body: Node3D) -> void:
	if not _active or not body is PlayerController:
		return
	if GameState.is_multiplayer:
		if multiplayer.is_server():
			if body.apply_pickup(kind):
				_hide_pickup(respawn_delay)
				NetworkManager.broadcast_pickup_state(net_id, false, kind, -1, respawn_delay)
				AudioManager.play("pickup", -1.0)
		else:
			NetworkManager.request_pickup(net_id)
		return
	if body.apply_pickup(kind):
		_active = false
		_respawn_timer = respawn_delay
		monitoring = false
		if _visual:
			_visual.visible = false
		if _ring:
			_ring.visible = false
		AudioManager.play("pickup", -1.0)
