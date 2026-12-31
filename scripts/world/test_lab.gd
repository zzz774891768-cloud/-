extends Node3D
## ساحة اختبار الجزء الأول: درج، منحدر، نفق انحناء، صناديق، منصة سقوط، مركبة.

var _player: PlayerController
var _old_mode: int

func _ready() -> void:
	_old_mode = GameState.game_mode
	GameState.game_mode = GameState.GameMode.TDM
	GameState.reset_match()
	for i in range(WeaponData.WEAPONS.size()):
		GameState.unlock_weapon(i)
	_setup_light()

	_block(Vector3(0, -0.5, 0), Vector3(70, 1, 70), Color(0.55, 0.52, 0.46))
	for s in [-1.0, 1.0]:
		_block(Vector3(35 * s, 1.5, 0), Vector3(1, 3, 71), Color(0.4, 0.4, 0.45))
		_block(Vector3(0, 1.5, 35 * s), Vector3(71, 3, 1), Color(0.4, 0.4, 0.45))

	# درج (كل درجة 0.3م) يؤدي إلى منصة
	for i in range(10):
		var h := 0.3 * (i + 1)
		_block(Vector3(-10, h * 0.5, -4.0 - i * 0.6), Vector3(4, h, 0.6), Color(0.5, 0.6, 0.7))
	_block(Vector3(-10, 1.5, -12.6), Vector3(4, 3, 6), Color(0.5, 0.6, 0.7))
	_label(Vector3(-10, 4.6, -12), "درج")

	# منحدر 25 درجة
	var ramp := _block(Vector3(10, 1.6, -9), Vector3(4, 0.4, 9), Color(0.6, 0.7, 0.5))
	ramp.rotation_degrees.x = 22.0
	_label(Vector3(10, 4.5, -9), "منحدر")

	# نفق انحناء (ارتفاع 1.35م)
	_block(Vector3(0, 1.55, -12), Vector3(3, 0.4, 5), Color(0.75, 0.45, 0.3))
	for s in [-1.0, 1.0]:
		_block(Vector3(1.7 * s, 0.9, -12), Vector3(0.4, 1.8, 5), Color(0.6, 0.35, 0.25))
	_label(Vector3(0, 2.6, -9.4), "نفق: انحنِ (C)")

	# منصة سقوط (7م) ودرج طويل إليها
	for i in range(24):
		var h := 0.3 * (i + 1)
		_block(Vector3(22, h * 0.5, 14.0 - i * 0.55), Vector3(3, h, 0.55), Color(0.55, 0.55, 0.65))
	_block(Vector3(22, 3.6, -0.9), Vector3(5, 7.2, 4), Color(0.55, 0.55, 0.65))
	_label(Vector3(22, 9.0, -1), "اقفز: ضرر السقوط")

	for x in range(4):
		for y in range(3):
			var c := PhysicsCrate.new()
			c.position = Vector3(-4.0 + x * 0.95 + y * 0.2, 0.46 + y * 0.91, 6)
			add_child(c)
	_label(Vector3(-2.5, 3.6, 6), "ادفع / أطلق النار / قنبلة")

	var v := VehicleController.new()
	v.position = Vector3(12, 0.2, 10)
	add_child(v)

	_player = PlayerController.new()
	_player.spawn_pos = Vector3(0, 0.2, 18)
	add_child(_player)
	var hud = load("res://scripts/ui/hud.gd").new()
	add_child(hud)
	hud.bind_player(_player)
	_add_buttons()

func _add_buttons() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	var box := HBoxContainer.new()
	box.position = Vector2(470, 90)
	layer.add_child(box)
	_button(box, "الشخصية: " + CharacterData.current_name(), func():
		CharacterData.cycle()
		get_tree().reload_current_scene())
	_button(box, "أضف خصماً", _spawn_bot)
	_button(box, "إعادة الساحة", func(): get_tree().reload_current_scene())
	_button(box, "القائمة", func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

func _button(parent: Node, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)

func _spawn_bot() -> void:
	var bot := BotAI.new()
	bot.team = "red" if _player.team != "red" else "blue"
	bot.display_name = "خصم تجريبي"
	bot.position = Vector3(randf_range(-8, 8), 0.3, -24)
	add_child(bot)

func _setup_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.72, 0.88)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.6
	env.environment = e
	add_child(env)

func _block(pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)
	return body

func _label(pos: Vector3, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 72
	l.pixel_size = 0.006
	add_child(l)

func _exit_tree() -> void:
	GameState.game_mode = _old_mode
