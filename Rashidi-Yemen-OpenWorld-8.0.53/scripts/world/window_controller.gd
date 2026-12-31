class_name WindowController
extends Node3D
## نافذة خشبية/زجاجية قابلة للفتح والإغلاق بسلاسة حول مفصل جانبي (بنفس أسلوب DoorController).

@export var window_width: float = 1.40
@export var window_height: float = 1.25

var is_open: bool = false
var _pivot: Node3D
var _target_rot_y: float = 0.0
var _swing_speed: float = 7.0

func _ready() -> void:
	add_to_group("windows")
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.24, 0.16, 0.10)
	frame_mat.roughness = 0.80
	# إطار علوي وسفلي وجانبي ثابت يلتصق بالجدار دون فراغات
	for fdata in [
		[Vector3(-window_width * 0.5 - 0.04, window_height * 0.5, 0.0), Vector3(0.08, window_height + 0.10, 0.28)],
		[Vector3(window_width * 0.5 + 0.04, window_height * 0.5, 0.0), Vector3(0.08, window_height + 0.10, 0.28)],
		[Vector3(0.0, window_height + 0.04, 0.0), Vector3(window_width + 0.16, 0.08, 0.30)],
		[Vector3(0.0, -0.04, 0.0), Vector3(window_width + 0.20, 0.10, 0.32)],
	]:
		var fm := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = fdata[1]
		fm.mesh = fb
		fm.material_override = frame_mat
		fm.position = fdata[0]
		add_child(fm)

	# مصراع قابل للفتح حول المفصل الأيسر
	_pivot = Node3D.new()
	_pivot.position = Vector3(-window_width * 0.5, 0.0, 0.0)
	add_child(_pivot)

	var shutter := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(window_width, window_height, 0.06)
	shutter.mesh = sbm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.38, 0.25, 0.14)
	smat.roughness = 0.72
	shutter.material_override = smat
	shutter.position = Vector3(window_width * 0.5, window_height * 0.5, 0.0)
	_pivot.add_child(shutter)

	var glass := MeshInstance3D.new()
	var gbm := BoxMesh.new()
	gbm.size = Vector3(window_width * 0.76, window_height * 0.68, 0.08)
	glass.mesh = gbm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.55, 0.78, 0.90, 0.48)
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.roughness = 0.18
	glass.material_override = gmat
	glass.position = Vector3(window_width * 0.5, window_height * 0.5, 0.0)
	_pivot.add_child(glass)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(window_width, window_height, 0.10)
	col.shape = shape
	col.position = Vector3(window_width * 0.5, window_height * 0.5, 0.0)
	body.add_child(col)
	_pivot.add_child(body)

func toggle() -> void:
	is_open = not is_open
	_target_rot_y = deg_to_rad(-105.0) if is_open else 0.0

func _process(delta: float) -> void:
	if _pivot == null:
		return
	var diff := absf(_pivot.rotation.y - _target_rot_y)
	if diff > 0.004:
		_pivot.rotation.y = lerpf(_pivot.rotation.y, _target_rot_y, minf(1.0, delta * _swing_speed))
