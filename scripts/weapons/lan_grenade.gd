class_name LanGrenade
extends RigidBody3D

var grenade_id: int = -1
var owner_peer_id: int = 0
var authoritative: bool = false
var initial_velocity: Vector3 = Vector3.ZERO
var exploded: bool = false
var _fuse_left: float = 2.0
var _visual_played: bool = false
var _net_target: Vector3 = Vector3.ZERO
var _net_velocity: Vector3 = Vector3.ZERO

func _ready() -> void:
	add_to_group("lan_grenades")
	collision_layer = 8 if authoritative else 0
	collision_mask = (1 | 2 | 4) if authoritative else 0
	continuous_cd = true
	contact_monitor = authoritative
	max_contacts_reported = 4 if authoritative else 0
	can_sleep = false
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.16
	col.shape = sphere
	add_child(col)
	var model_path := "res://assets/models/weapons/grenade.glb"
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			var model := packed.instantiate() as Node3D
			if model != null:
				ModelUtils.fit_to_max_dim(model, 0.30, true, false)
				add_child(model)
	else:
		var mesh := MeshInstance3D.new()
		var sphere_mesh := SphereMesh.new()
		sphere_mesh.radius = 0.16
		sphere_mesh.height = 0.32
		mesh.mesh = sphere_mesh
		add_child(mesh)
	if authoritative:
		freeze = false
		linear_velocity = initial_velocity
		angular_velocity = Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
		_net_target = global_position
	else:
		freeze = true
		_net_target = global_position
		_net_velocity = initial_velocity

func get_network_snapshot() -> Dictionary:
	return {"id": grenade_id, "pos": global_position, "velocity": linear_velocity}

func get_late_join_state() -> Dictionary:
	return {"id": grenade_id, "owner": owner_peer_id, "pos": global_position, "velocity": linear_velocity, "fuse_remaining": clampf(_fuse_left, 0.0, 2.0)}

func apply_network_state(pos: Vector3, remote_velocity: Vector3) -> void:
	if authoritative or exploded:
		return
	if absf(pos.x) > 600.0 or absf(pos.y) > 100.0 or absf(pos.z) > 600.0:
		return
	_net_target = pos
	_net_velocity = Vector3(clampf(remote_velocity.x, -40.0, 40.0), clampf(remote_velocity.y, -40.0, 40.0), clampf(remote_velocity.z, -40.0, 40.0))

func _process(delta: float) -> void:
	if not authoritative and not exploded:
		var distance := global_position.distance_to(_net_target)
		global_position = _net_target if distance > 4.0 else global_position.lerp(_net_target, clampf(delta * 15.0, 0.0, 1.0))
		linear_velocity = _net_velocity

func _physics_process(delta: float) -> void:
	if not authoritative or exploded or not GameState.is_multiplayer or not multiplayer.is_server():
		return
	_fuse_left -= delta
	if _fuse_left <= 0.0:
		_detonate_authoritative()

func _find_attacker() -> Node:
	if owner_peer_id == 1:
		return get_tree().get_first_node_in_group("players")
	for node in get_tree().get_nodes_in_group("remote_players"):
		if is_instance_valid(node) and int(node.get("peer_id")) == owner_peer_id:
			return node
	return null

func _detonate_authoritative() -> void:
	if exploded or not authoritative or not multiplayer.is_server():
		return
	exploded = true
	var blast_position := global_position
	var attacker := _find_attacker()
	var attacker_team := str(attacker.get("team")) if attacker != null else "blue"
	for combatant in get_tree().get_nodes_in_group("combatants"):
		if not is_instance_valid(combatant) or not combatant is Node3D:
			continue
		var target_pos := (combatant as Node3D).global_position
		var distance := blast_position.distance_to(target_pos)
		if distance >= 9.0 or bool(combatant.get("is_dead")):
			continue
		if combatant != attacker and "team" in combatant and str(combatant.get("team")) == attacker_team and attacker_team != "zombie":
			continue
		var ray := PhysicsRayQueryParameters3D.create(blast_position + Vector3(0.0, 0.35, 0.0), target_pos + Vector3(0.0, 0.9, 0.0))
		ray.collision_mask = 1
		ray.exclude = [self]
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		var amount := int(130.0 * (1.0 - distance / 9.0))
		if combatant == attacker:
			amount = int(amount * 0.45)
		if combatant is PlayerController:
			(combatant as PlayerController).take_damage(amount, attacker)
		elif combatant.has_method("take_damage_check"):
			combatant.call("take_damage_check", amount, attacker)
		elif combatant.has_method("take_damage"):
			combatant.call("take_damage", amount, attacker)
	for vehicle_node in get_tree().get_nodes_in_group("vehicles"):
		var vehicle := vehicle_node as VehicleController
		if vehicle != null and not vehicle.is_destroyed:
			var distance := blast_position.distance_to(vehicle.global_position)
			if distance < 8.5:
				vehicle.apply_authoritative_damage(int(110.0 * (1.0 - distance / 8.5)), attacker)
	NetworkManager.broadcast_grenade_explosion(grenade_id, blast_position)
	detonate_visual(blast_position)

func detonate_visual(pos: Vector3) -> void:
	if _visual_played:
		return
	_visual_played = true
	exploded = true
	global_position = pos
	freeze = true
	collision_layer = 0
	collision_mask = 0
	AudioManager.play_3d("explosion", pos, 6.0)
	if get_tree().current_scene:
		Fx.puff(get_tree(), pos, 3.5, Color(1.0, 0.55, 0.12, 0.75), 0.32)
	get_tree().create_timer(0.22).timeout.connect(queue_free)
