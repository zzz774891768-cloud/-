class_name PickupItem
extends Area3D

@export var kind: String = "medkit" # "medkit" | "ammo" | "armor"
var _visual: Node3D = null
var _active: bool = true
var _respawn_timer: float = 0.0

func _ready() -> void:
	add_to_group("pickups")
	collision_layer = 8
	collision_mask = 2
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.05
	col.shape = sph
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)
	var model_path := "res://assets/models/weapons/medkit.glb" if kind == "medkit" else "res://assets/models/props/boxes.glb"
	if ResourceLoader.exists(model_path):
		var scene: PackedScene = load(model_path)
		if scene:
			var inst := scene.instantiate()
			inst.scale = Vector3.ONE * (0.9 if kind == "medkit" else 0.45)
			_visual.add_child(inst)

	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if _visual and _active:
		_visual.rotate_y(1.8 * delta)
		_visual.position.y = 0.35 + sin(float(Time.get_ticks_msec()) * 0.004) * 0.1
	elif not _active:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_active = true
			if _visual:
				_visual.visible = true

func _on_body_entered(body: Node3D) -> void:
	if not _active:
		return
	if not body.has_method("apply_pickup"):
		return
	if body.apply_pickup(kind):
		_active = false
		_respawn_timer = 16.0
		if _visual:
			_visual.visible = false
		AudioManager.play("pickup", -1.0)
