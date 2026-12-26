class_name DoorController
extends Node3D

var door_id: int = -1
var is_open: bool = false
var _closed_rot_y: float = 0.0
var _target_rot_y: float = 0.0
var _pivot: Node3D = null
var _col_body: StaticBody3D = null
var _col_shape: CollisionShape3D = null
var _swing_speed: float = 7.5

func _ready() -> void:
	add_to_group("doors")
	_closed_rot_y = rotation.y
	_target_rot_y = 0.0
	_pivot = Node3D.new()
	add_child(_pivot)

	_col_body = StaticBody3D.new()
	_col_body.collision_layer = 1
	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.22, 2.30, 0.14)
	_col_shape.shape = box
	_col_shape.position = Vector3(0.61, 1.15, 0.0)
	_col_body.add_child(_col_shape)
	_pivot.add_child(_col_body)

	var path := "res://assets/models/buildings/door.glb"
	if ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		if scene:
			var inst := scene.instantiate() as Node3D
			if inst:
				var aabb := ModelUtils.fit_to_height(inst, 2.32, true)
				# Align hinge on x=0
				inst.position.x = 0.61 - (aabb.position.x + aabb.size.x * 0.5)
				_pivot.add_child(inst)
	else:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		m.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.28, 0.15)
		m.material_override = mat
		m.position = _col_shape.position
		_pivot.add_child(m)

func toggle(actor_team: String = "", kicked: bool = false) -> void:
	var next_open := not is_open
	set_open(next_open, true, kicked)
	var noise_r := 20.0 if kicked else 9.0
	GameState.emit_noise(global_position, noise_r, actor_team)

func kick_open(actor_team: String = "") -> void:
	if is_open:
		return
	set_open(true, true, true)
	GameState.emit_noise(global_position, 22.0, actor_team)

func set_open(open_state: bool, sync_net: bool = false, fast: bool = false) -> void:
	is_open = open_state
	_swing_speed = 15.0 if fast else 7.5
	_target_rot_y = deg_to_rad(105.0) if is_open else 0.0
	if _col_shape:
		_col_shape.disabled = is_open
	if _col_body:
		_col_body.collision_layer = 0 if is_open else 1
	AudioManager.play_3d("door", global_position, 1.0 if fast else -2.0, 1.25 if fast else 1.0)
	if sync_net and door_id >= 0 and GameState.is_multiplayer:
		NetworkManager.broadcast_door_state(door_id, is_open)

func _process(delta: float) -> void:
	if _pivot:
		_pivot.rotation.y = lerp_angle(_pivot.rotation.y, _target_rot_y, _swing_speed * delta)
