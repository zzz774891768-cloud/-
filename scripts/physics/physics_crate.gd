class_name PhysicsCrate
extends RigidBody3D
## صندوق فيزيائي: يُدفع بالجسم ويتأثر بالرصاص والانفجارات.

var size: float = 0.9

func _ready() -> void:
	add_to_group("pushable")
	mass = 8.0
	collision_layer = 1
	collision_mask = 1 | 2 | 4 | 8
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * size
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.43, 0.22)
	mesh.material_override = mat
	add_child(mesh)

func take_damage(amount: int, attacker: Node = null) -> void:
	if attacker is Node3D:
		var dir := (global_position - (attacker as Node3D).global_position).normalized()
		apply_central_impulse(dir * clampf(float(amount) * 0.35, 2.0, 40.0))
