class_name HorizonMountains
extends MeshInstance3D
## سلسلتا جبال في الأفق تتبعان الكاميرا، رسمة واحدة خفيفة.

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1967
	var tint := Color.WHITE
	if GameState.time_of_day == 1:
		tint = Color(1.0, 0.72, 0.58)
	elif GameState.time_of_day == 2:
		tint = Color(0.16, 0.20, 0.34)
	var v := PackedVector3Array()
	var c := PackedColorArray()
	# [نصف القطر، أقل ارتفاع، أعلى ارتفاع، لون القاعدة، لون القمة] نسبةً إلى نصف القطر 1
	for layer in [
		[1.0, 0.075, 0.170, Color(0.73, 0.73, 0.74), Color(0.55, 0.60, 0.72)],
		[0.97, 0.025, 0.085, Color(0.76, 0.65, 0.50), Color(0.55, 0.45, 0.40)],
	]:
		const N := 120
		var heights: Array[float] = []
		for i in range(N):
			var wave := 0.5 + 0.5 * sin(i * TAU * 7.0 / N + layer[0] * 40.0)
			heights.append(lerpf(layer[1], layer[2], clampf(wave * 0.65 + rng.randf() * 0.45, 0.0, 1.0)))
		for i in range(N):
			var a0 := TAU * i / N
			var a1 := TAU * (i + 1) / N
			var r: float = layer[0]
			var b0 := Vector3(cos(a0) * r, -0.35, sin(a0) * r)
			var b1 := Vector3(cos(a1) * r, -0.35, sin(a1) * r)
			var t0 := Vector3(b0.x, heights[i], b0.z)
			var t1 := Vector3(b1.x, heights[(i + 1) % N], b1.z)
			var low: Color = layer[3] * tint
			var high: Color = layer[4] * tint
			v.append_array([b0, t0, t1, b0, t1, b1])
			c.append_array([low, high, high, low, high, low])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	am.surface_set_material(0, mat)
	mesh = am
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var radius := cam.far * 0.92
	global_position = Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	scale = Vector3(radius, radius, radius)
