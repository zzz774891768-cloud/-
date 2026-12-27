class_name RemotePlayer
extends CharacterBody3D

var peer_id: int = 0
var display_name: String = "لاعب"
var team: String = "red"
var hp: int = 100
var is_dead: bool = false
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _anim_player: AnimationPlayer = null
var _label: Label3D = null
var _team_dot_mat: StandardMaterial3D = null
var seated: bool = false
var _model: Node3D = null
var _shape: CollisionShape3D = null

func _ready() -> void:
	add_to_group("remote_players")
	add_to_group("combatants")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	_target_pos = global_position

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)
	_shape = col

	var mpath := _pick_team_model(team)
	if ResourceLoader.exists(mpath):
		var sc: PackedScene = load(mpath)
		if sc:
			var inst := sc.instantiate() as Node3D
			if inst:
				ModelUtils.fit_to_height(inst, 1.82, true)
				inst.rotation_degrees = Vector3(0, 180, 0)
				add_child(inst)
				_model = inst
				_anim_player = _find_anim_player(inst)
				if _anim_player:
					for n in _anim_player.get_animation_list():
						if n.to_lower().contains("idle_gun"):
							_anim_player.play(n)
							break

	var dot := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	dot.mesh = sph
	_team_dot_mat = StandardMaterial3D.new()
	_team_dot_mat.albedo_color = GameState.get_team_color(team)
	_team_dot_mat.emission_enabled = true
	_team_dot_mat.emission = _team_dot_mat.albedo_color
	dot.material_override = _team_dot_mat
	dot.position = Vector3(0, 2.08, 0)
	add_child(dot)

	_label = Label3D.new()
	_label.text = "%s (%s)" % [display_name, GameState.get_team_name(team)]
	_label.font_size = 32
	_label.modulate = GameState.get_team_color(team)
	_label.position = Vector3(0, 2.38, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_label)

func _pick_team_model(t: String) -> String:
	match t:
		"blue": return "res://assets/models/characters/swat.glb"
		"green": return "res://assets/models/characters/soldier.glb"
		_: return "res://assets/models/characters/soldier.glb"

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func apply_network_state(pos: Vector3, yaw: float, new_hp: int, new_team: String, new_name: String) -> void:
	_target_pos = pos
	_target_yaw = yaw
	hp = new_hp
	is_dead = (hp <= 0)
	team = new_team
	display_name = new_name
	var col := GameState.get_team_color(team)
	if _team_dot_mat:
		_team_dot_mat.albedo_color = col
		_team_dot_mat.emission = col
	if _label:
		_label.text = "%s (%s)" % [display_name, GameState.get_team_name(team)]
		_label.modulate = col

# داخل المركبة: تضعه المركبة في مقعده ولا يمشي وحده
func set_seated(value: bool) -> void:
	if seated == value:
		return
	seated = value
	if _shape:
		_shape.disabled = value
	if _model:
		_model.position.y += -0.55 if value else 0.55

func _process(delta: float) -> void:
	if seated:
		rotation.y = lerp_angle(rotation.y, _target_yaw, clampf(14.0 * delta, 0.0, 1.0))
		return
	global_position = global_position.lerp(_target_pos, clampf(14.0 * delta, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _target_yaw, clampf(14.0 * delta, 0.0, 1.0))

func take_damage(amount: int, attacker: Node = null) -> void:
	take_damage_check(amount, attacker)

func take_damage_check(amount: int, attacker: Node = null) -> bool:
	var a_name := GameState.player_name
	var a_team := GameState.player_team
	if attacker != null and "display_name" in attacker:
		a_name = str(attacker.display_name)
	if attacker != null and "team" in attacker:
		a_team = str(attacker.team)
	NetworkManager.send_damage_to_peer(peer_id, amount, a_name, a_team)
	return (hp - amount) <= 0
