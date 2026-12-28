class_name LanSmokeCloud
extends Node3D

var owner_peer_id: int = 0
var _life_left: float = 10.0
var _area_id: int = -1
var _area: Area3D

func _ready() -> void:
	add_to_group("lan_smoke_clouds")
	_area_id = int(get_instance_id())
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.82, 0.84, 0.86, 0.72)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for offset in [Vector3.ZERO, Vector3(1.5, 0.4, 0.6), Vector3(-1.4, 0.3, -0.8), Vector3(0.2, 1.3, 0.0)]:
		var instance := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 2.4
		sphere.height = 4.2
		instance.mesh = sphere
		instance.material_override = material
		instance.position = offset
		add_child(instance)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	_area.monitoring = true
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 4.2
	collision.shape = shape
	_area.add_child(collision)
	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)
	add_child(_area)
	AudioManager.play("smoke_hiss", -1.0)

func get_late_join_state() -> Dictionary:
	return {"owner": owner_peer_id, "pos": global_position, "remaining": clampf(_life_left, 0.0, 10.0)}

func restore_late_join_life(remaining: float) -> void:
	_life_left = clampf(remaining, 0.1, 10.0)

func _process(delta: float) -> void:
	_life_left -= delta
	if _life_left <= 0.0:
		_clear_cover_state()
		queue_free()

func _exit_tree() -> void:
	_clear_cover_state()

func _clear_cover_state() -> void:
	if not is_inside_tree():
		return
	for combatant in get_tree().get_nodes_in_group("combatants"):
		if is_instance_valid(combatant) and combatant.has_method("set_cover_zone"):
			combatant.call("set_cover_zone", false, _area_id)

func _on_body_entered(body: Node3D) -> void:
	if body.has_method("set_cover_zone"):
		body.call("set_cover_zone", true, _area_id)

func _on_body_exited(body: Node3D) -> void:
	if body.has_method("set_cover_zone"):
		body.call("set_cover_zone", false, _area_id)
