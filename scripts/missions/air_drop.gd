class_name AirDrop
extends Node3D
## صندوق إمداد يهبط بمظلة، وعمود ضوء يدل عليه.

var player: PlayerController
var _life := 90.0
var _chute: MeshInstance3D

func _ready() -> void:
	_mesh(BoxMesh.new(), Vector3(0, 0.6, 0), Vector3(1.4, 1.2, 1.4), Color(0.85, 0.55, 0.1), false)
	_chute = _mesh(SphereMesh.new(), Vector3(0, 4.0, 0), Vector3(3.5, 1.6, 3.5), Color(0.9, 0.2, 0.15), false)
	_mesh(BoxMesh.new(), Vector3(0, 30, 0), Vector3(0.25, 58, 0.25), Color(1.0, 0.85, 0.3), true)

func _mesh(mesh: PrimitiveMesh, pos: Vector3, size: Vector3, color: Color, glow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = glow
	m.emission = color
	if glow:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.35
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	add_child(mi)
	return mi

func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if position.y > 0.05:
		position.y = maxf(0.0, position.y - 7.0 * delta)
		return
	_chute.visible = false
	if player.current_vehicle == null and not player.is_dead and player.global_position.distance_to(global_position) < 2.6:
		for kind in ["ammo", "medkit", "armor"]:
			player.apply_pickup(kind)
		GameState.add_money(150, "إمداد جوي")
		var tracker := get_tree().get_first_node_in_group("mission_tracker")
		if tracker:
			tracker.add_airdrop()
		queue_free()
