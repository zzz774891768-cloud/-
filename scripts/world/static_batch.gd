class_name StaticBatch
extends RefCounted

## Merges static geometry into one mesh per (chunk, material) so that large
## cities stay cheap to draw on phones. Flat colours share a single
## vertex-colour material; textured / emissive / glass surfaces keep their own.

const CHUNK := 64.0

# خامة ومكعب مشتركان بين كل الدفعات (مئات المباني)
static var _shared_mat: StandardMaterial3D
static var _shared_box: Array = []

var _groups: Dictionary = {}
var _bodies: Dictionary = {}
var _mats: Dictionary = {}
var _vc_mat: StandardMaterial3D
var _unit_box: Array
var root: Node3D
## Small meshes centred on the origin must not be split across chunks.
var CHUNK_OVERRIDE := 0.0

func _init(target: Node3D) -> void:
	root = target
	if _shared_mat == null:
		_shared_mat = StandardMaterial3D.new()
		_shared_mat.vertex_color_use_as_albedo = true
		_shared_mat.vertex_color_is_srgb = true
		_shared_mat.roughness = 0.9
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE
		_shared_box = bm.get_mesh_arrays()
	_vc_mat = _shared_mat
	_unit_box = _shared_box

func _chunk_of(p: Vector3) -> Vector2i:
	var size := CHUNK_OVERRIDE if CHUNK_OVERRIDE > 0.0 else CHUNK
	if CHUNK_OVERRIDE > 0.0:
		return Vector2i.ZERO
	return Vector2i(int(floor(p.x / size)), int(floor(p.z / size)))

## Shared special material. kind: "glass", "glow" or a texture path.
func special(kind: String, color: Color = Color.WHITE, energy: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%.2f" % [kind, color.to_html(), energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	if kind == "glass":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.2
	elif kind == "glow":
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
	elif ResourceLoader.exists(kind):
		m.albedo_texture = load(kind)
	_mats[key] = m
	return m

func _group(center: Vector3, mat: Material) -> Dictionary:
	var ck := _chunk_of(center)
	var key := "%d,%d,%d" % [ck.x, ck.y, mat.get_instance_id() if mat != null else 0]
	if not _groups.has(key):
		_groups[key] = {
			"mat": mat if mat != null else _vc_mat,
			"v": PackedVector3Array(), "n": PackedVector3Array(),
			"uv": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()
		}
	return _groups[key]

## world_uv > 0 generates planar UVs in world space (tiles per metre).
func _append(arrays: Array, xform: Transform3D, color: Color, mat: Material, world_uv: float, uv_scale: Vector2) -> void:
	var g := _group(xform.origin, mat)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := xform.basis.inverse().transposed()
	# Packed arrays are value types inside a Dictionary: take, fill, put back.
	var v: PackedVector3Array = g["v"]
	var n: PackedVector3Array = g["n"]
	var u: PackedVector2Array = g["uv"]
	var c: PackedColorArray = g["c"]
	var ind: PackedInt32Array = g["i"]
	g["v"] = null
	g["n"] = null
	g["uv"] = null
	g["c"] = null
	g["i"] = null
	var base := v.size()
	for k in range(verts.size()):
		var p: Vector3 = xform * verts[k]
		var nn: Vector3 = (nb * norms[k]).normalized()
		v.append(p)
		n.append(nn)
		c.append(color)
		if world_uv > 0.0:
			if absf(nn.y) > 0.6:
				u.append(Vector2(p.x, p.z) * world_uv)
			elif absf(nn.x) > absf(nn.z):
				u.append(Vector2(p.z, -p.y) * world_uv)
			else:
				u.append(Vector2(p.x, -p.y) * world_uv)
		else:
			u.append(uvs[k] * uv_scale)
	for k in range(idx.size()):
		ind.append(base + idx[k])
	g["v"] = v
	g["n"] = n
	g["uv"] = u
	g["c"] = c
	g["i"] = ind

func add_collider(xform: Transform3D, size: Vector3) -> void:
	var ck := _chunk_of(xform.origin)
	if not _bodies.has(ck):
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		root.add_child(sb)
		_bodies[ck] = sb
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.transform = xform
	(_bodies[ck] as StaticBody3D).add_child(col)

## Box in the space of `base` (a building transform).
func box(base: Transform3D, pos: Vector3, size: Vector3, color: Color, solid: bool = true, mat: Material = null, world_uv: float = 0.0, rot: Vector3 = Vector3.ZERO) -> void:
	var local := Transform3D(Basis.from_euler(rot), pos)
	var xf := base * local
	_append(_unit_box, xf * Transform3D(Basis.from_scale(size), Vector3.ZERO), color, mat, world_uv, Vector2.ONE)
	if solid:
		add_collider(xf, size)

func cylinder(base: Transform3D, pos: Vector3, r_top: float, r_bot: float, h: float, color: Color, solid: bool = false, mat: Material = null, segments: int = 8) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segments
	cm.rings = 0
	var xf := base * Transform3D(Basis.IDENTITY, pos)
	_append(cm.get_mesh_arrays(), xf, color, mat, 0.0, Vector2.ONE)
	if solid:
		var r := maxf(r_top, r_bot)
		add_collider(xf, Vector3(r * 1.7, h, r * 1.7))

func sphere(base: Transform3D, pos: Vector3, radius: float, height: float, color: Color) -> void:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = height
	sm.radial_segments = 9
	sm.rings = 4
	_append(sm.get_mesh_arrays(), base * Transform3D(Basis.IDENTITY, pos), color, null, 0.0, Vector2.ONE)

## Creates the merged MeshInstance3D nodes. Call once, after all geometry.
func commit(view_distance: float, shadows: bool = true) -> int:
	var made := 0
	for key in _groups:
		var g: Dictionary = _groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g["v"]
		arrays[Mesh.ARRAY_NORMAL] = g["n"]
		arrays[Mesh.ARRAY_TEX_UV] = g["uv"]
		arrays[Mesh.ARRAY_COLOR] = g["c"]
		arrays[Mesh.ARRAY_INDEX] = g["i"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, g["mat"])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.add_to_group("batched")
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		if view_distance > 0.0:
			mi.visibility_range_end = view_distance
		made += 1
	_groups.clear()
	return made
