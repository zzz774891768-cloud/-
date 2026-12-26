class_name DoorController
extends Node3D

var is_open: bool = false
var _closed_rot_y: float = 0.0
var _target_rot_y: float = 0.0
var _pivot: Node3D = null

func _ready() -> void:
	add_to_group("doors")
	_closed_rot_y = rotation.y
	_target_rot_y = _closed_rot_y
	_pivot = Node3D.new()
	add_child(_pivot)

	var col_body := StaticBody3D.new()
	col_body.collision_layer = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.15, 2.35, 0.14)
	col.shape = box
	col.position = Vector3(0.55, 1.18, 0.0)
	col_body.add_child(col)
	_pivot.add_child(col_body)

	var path := "res://assets/models/buildings/door.glb"
	if ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		if scene:
			var inst := scene.instantiate()
			inst.scale = Vector3(1.05, 1.05, 1.05)
			inst.position = Vector3(0.55, 0.0, 0.0)
			_pivot.add_child(inst)
	else:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		m.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.28, 0.15)
		m.material_override = mat
		m.position = col.position
		_pivot.add_child(m)

func toggle() -> void:
	is_open = not is_open
	_target_rot_y = deg_to_rad(95.0) if is_open else 0.0
	AudioManager.play_3d("door", global_position, -2.0)

func _process(delta: float) -> void:
	if _pivot:
		_pivot.rotation.y = lerp_angle(_pivot.rotation.y, _target_rot_y, 7.0 * delta)
