class_name VehicleDust
extends RefCounted
## جسيمات غبار خفيفة (CPU) تصلح للهواتف.

static var _meshes: Dictionary = {}

static func _quad(size: float) -> QuadMesh:
	var key := "%.2f" % size
	if not _meshes.has(key):
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		var mesh := QuadMesh.new()
		mesh.size = Vector2(size, size)
		mesh.material = mat
		_meshes[key] = mesh
	return _meshes[key]

static func create(amount: int, size: float, lifetime: float, color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _quad(size)
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	p.color = color
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	p.color_ramp = fade
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## غبار خلف مركبة (تُضاف كابن لها).
static func trail() -> CPUParticles3D:
	var weak := PerfOptimizer.is_low_end()
	var p := create(14 if weak else 64, 2.6, 1.5, Color(0.62, 0.48, 0.30, 0.7))
	p.position = Vector3(0, 0.35, -2.1)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.9, 0.1, 0.3)
	p.direction = Vector3(0, 1, 0)
	p.spread = 55.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, 0.25, 0)
	return p
