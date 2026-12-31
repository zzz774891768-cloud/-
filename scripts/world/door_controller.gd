class_name DoorController
extends Node3D

@export var door_width: float = 1.80
@export var door_height: float = 2.48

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

	# Outer fixed frame sealing left, right, and top edges flush against the wall
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.18, 0.12, 0.08)
	frame_mat.roughness = 0.78
	for fdata in [
		[Vector3(-0.04, door_height * 0.5, 0.0), Vector3(0.12, door_height + 0.08, 0.34)],
		[Vector3(door_width + 0.04, door_height * 0.5, 0.0), Vector3(0.12, door_height + 0.08, 0.34)],
		[Vector3(door_width * 0.5, door_height + 0.04, 0.0), Vector3(door_width + 0.24, 0.12, 0.36)],
	]:
		var fm := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = fdata[1]
		fm.mesh = fb
		fm.material_override = frame_mat
		fm.position = fdata[0]
		add_child(fm)

	_pivot = Node3D.new()
	add_child(_pivot)

	_col_body = StaticBody3D.new()
	_col_body.collision_layer = 1
	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(door_width, door_height, 0.14)
	_col_shape.shape = box
	_col_shape.position = Vector3(door_width * 0.5, door_height * 0.5, 0.0)
	_col_body.add_child(_col_shape)
	_pivot.add_child(_col_body)

	# Solid full-width tactical wood-and-steel door leaf (zero light gaps!)
	var leaf := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(door_width + 0.02, door_height + 0.02, 0.11)
	leaf.mesh = lbm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.36, 0.22, 0.12)
	lmat.roughness = 0.68
	leaf.material_override = lmat
	leaf.position = Vector3(door_width * 0.5, door_height * 0.5, 0.0)
	_pivot.add_child(leaf)

	# Decorative recessed panels & brass handle on both sides
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.26, 0.15, 0.08)
	panel_mat.roughness = 0.72
	for py in [door_height * 0.27, door_height * 0.70]:
		for px in [door_width * 0.28, door_width * 0.72]:
			var pm := MeshInstance3D.new()
			var pbm := BoxMesh.new()
			pbm.size = Vector3(door_width * 0.32, door_height * 0.30, 0.14)
			pm.mesh = pbm
			pm.material_override = panel_mat
			pm.position = Vector3(px, py, 0.0)
			_pivot.add_child(pm)

	var handle_mat := StandardMaterial3D.new()
	handle_mat.albedo_color = Color(0.85, 0.70, 0.28)
	handle_mat.metallic = 0.75
	handle_mat.roughness = 0.32
	for sz in [-0.09, 0.09]:
		var hm := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = Vector3(0.16, 0.045, 0.05)
		hm.mesh = hbm
		hm.material_override = handle_mat
		hm.position = Vector3(door_width - 0.24, 1.08, sz)
		_pivot.add_child(hm)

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

func set_open(open_state: bool, sync_net: bool = false, fast: bool = false, silent: bool = false) -> void:
	is_open = open_state
	_swing_speed = 15.0 if fast else 7.5
	_target_rot_y = deg_to_rad(105.0) if is_open else 0.0
	if _col_shape:
		_col_shape.disabled = is_open
	if _col_body:
		_col_body.collision_layer = 0 if is_open else 1
	if not silent:
		AudioManager.play_3d("door", global_position, 1.0 if fast else -2.0, 1.25 if fast else 1.0)
	if sync_net and door_id >= 0 and GameState.is_multiplayer:
		NetworkManager.broadcast_door_state(door_id, is_open)

func _process(delta: float) -> void:
	if _pivot and absf(wrapf(_target_rot_y - _pivot.rotation.y, -PI, PI)) > 0.002:
		_pivot.rotation.y = lerp_angle(_pivot.rotation.y, _target_rot_y, _swing_speed * delta)
