class_name AirDropSpawner
extends Node
## يُسقط إمداداً كل 75 ثانية على أرض مكشوفة قرب اللاعب.

var player: PlayerController
var _timer := 25.0
var _drop: AirDrop = null

func _physics_process(delta: float) -> void:
	if is_instance_valid(_drop) or not GameState.match_active:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	var space := player.get_world_3d().direct_space_state
	for attempt in range(8):
		var offset := Vector3(randf_range(30.0, 55.0), 0, 0).rotated(Vector3.UP, randf() * TAU)
		var p := player.global_position + offset
		p.x = clampf(p.x, -390.0, 390.0)
		p.z = clampf(p.z, -390.0, 390.0)
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -5, p.z), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or hit["position"].y > 0.6:
			continue
		_drop = AirDrop.new()
		_drop.player = player
		_drop.position = Vector3(p.x, 40.0, p.z)
		get_parent().add_child(_drop)
		GameState.show_toast("إمداد جوي قادم! اتبع عمود الضوء")
		_timer = 75.0
		return
	_timer = 5.0
