class_name YemenExplorerPlayer
extends CharacterBody3D
## تحكم استكشاف مستقل وخفيف؛ لا يغيّر شخصية القتال أو مزامنة LAN.

const WALK_SPEED := 6.5
const SPRINT_SPEED := 10.0
const JUMP_SPEED := 5.0
const GRAVITY := 19.0

var camera: Camera3D
var _move_buttons: Dictionary = {"forward": false, "back": false, "left": false, "right": false}
var _look_touch_id := -1
var _look_sensitivity := 0.0032
var _pitch := deg_to_rad(-8.0)
var _yaw := 0.0
var _sprinting := false

func _ready() -> void:
	name = "YemenExplorerPlayer"
	add_to_group("player")
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.62, 0)
	camera.current = true
	camera.fov = 76.0
	camera.near = 0.08
	camera.far = 650.0
	add_child(camera)
	floor_snap_length = 0.35

func set_move_button(direction: String, pressed: bool) -> void:
	if _move_buttons.has(direction):
		_move_buttons[direction] = pressed

func set_sprinting(active: bool) -> void:
	_sprinting = active

func apply_look_delta(delta_pixels: Vector2) -> void:
	_yaw -= delta_pixels.x * _look_sensitivity
	_pitch = clampf(_pitch - delta_pixels.y * _look_sensitivity, deg_to_rad(-78.0), deg_to_rad(65.0))
	rotation.y = _yaw
	camera.rotation.x = _pitch

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		apply_look_delta(event.relative)
	elif event is InputEventScreenTouch:
		if event.pressed and event.position.x > get_viewport().get_visible_rect().size.x * 0.38:
			_look_touch_id = event.index
		elif not event.pressed and event.index == _look_touch_id:
			_look_touch_id = -1
	elif event is InputEventScreenDrag and event.index == _look_touch_id:
		apply_look_delta(event.relative)

func _physics_process(delta: float) -> void:
	var input_axis := Vector2.ZERO
	input_axis.x += float(_move_buttons["right"]) - float(_move_buttons["left"])
	input_axis.y += float(_move_buttons["back"]) - float(_move_buttons["forward"])
	input_axis += Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	input_axis = input_axis.limit_length(1.0)
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var direction := (right * input_axis.x + forward * -input_axis.y)
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		direction = direction.normalized()
	var speed := SPRINT_SPEED if _sprinting or Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	velocity.x = move_toward(velocity.x, direction.x * speed, 24.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 24.0 * delta)
	if is_on_floor():
		if Input.is_key_pressed(KEY_SPACE):
			velocity.y = JUMP_SPEED
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
