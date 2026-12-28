class_name ModelUtils
extends RefCounted

## Recursively computes the true local-space AABB of a Node3D subtree
## relative to `root`, properly accounting for every intermediate node's
## translation, rotation, and scale (critical for Quaternius/GLB assets whose
## root child nodes carry scale=100 or rotation offsets).
static func compute_local_aabb(root: Node3D) -> AABB:
	var state := {"valid": false, "aabb": AABB()}
	_accumulate_aabb(root, Transform3D.IDENTITY, state)
	if state["valid"]:
		return state["aabb"]
	return AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))

static func _accumulate_aabb(node: Node, parent_xform: Transform3D, state: Dictionary) -> void:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		var local_box: AABB = node.mesh.get_aabb()
		for cx in range(2):
			for cy in range(2):
				for cz in range(2):
					var corner := Vector3(
						local_box.position.x + (local_box.size.x if cx == 1 else 0.0),
						local_box.position.y + (local_box.size.y if cy == 1 else 0.0),
						local_box.position.z + (local_box.size.z if cz == 1 else 0.0)
					)
					var pt := cur_xform * corner
					if not state["valid"]:
						state["aabb"] = AABB(pt, Vector3.ZERO)
						state["valid"] = true
					else:
						state["aabb"] = (state["aabb"] as AABB).expand(pt)
	for ch in node.get_children():
		_accumulate_aabb(ch, cur_xform, state)

## يحافظ على اتجاه وموقع القبضة، ويزيل المقياس الصغير المضمّن في بيانات التحويل.
## بعض قبضات GLB مخزنة بمقياس 0.01؛ ضربها في مقياس السلاح مرة أخرى يخفي المجسم.
static func normalized_scaled_transform(source: Transform3D, uniform_scale: float) -> Transform3D:
	var bx := source.basis.x.normalized() if source.basis.x.length_squared() > 0.000001 else Vector3.RIGHT
	var by := source.basis.y.normalized() if source.basis.y.length_squared() > 0.000001 else Vector3.UP
	var bz := source.basis.z.normalized() if source.basis.z.length_squared() > 0.000001 else Vector3.BACK
	var safe_scale := clampf(uniform_scale, 0.0001, 100.0)
	return Transform3D(Basis(bx * safe_scale, by * safe_scale, bz * safe_scale), source.origin)

static var _scenes: Dictionary = {}

## تحميل المشهد مرة واحدة والاحتفاظ به
static func load_scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]

## Uniformly scales `inst` so its world height matches `target_height` meters
## and optionally shifts it vertically so its bottom touches y = 0.
static func fit_to_height(inst: Node3D, target_height: float, ground_y_zero: bool = true) -> AABB:
	var box := compute_local_aabb(inst)
	var h: float = max(box.size.y, 0.0001)
	var s: float = clampf(target_height / h, 0.005, 80.0)
	inst.scale = inst.scale * s
	if ground_y_zero:
		inst.position.y -= box.position.y * s
	return AABB(box.position * s, box.size * s)

## Uniformly scales `inst` so its largest dimension equals `target_dim` meters.
static func fit_to_max_dim(inst: Node3D, target_dim: float, center_origin: bool = false, ground_y_zero: bool = false) -> AABB:
	var box := compute_local_aabb(inst)
	var max_d: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if max_d < 0.0001:
		return box
	var s: float = clampf(target_dim / max_d, 0.005, 80.0)
	inst.scale = inst.scale * s
	var scaled_pos := box.position * s
	var scaled_size := box.size * s
	if center_origin:
		var c := scaled_pos + scaled_size * 0.5
		inst.position -= c
	elif ground_y_zero:
		inst.position.y -= scaled_pos.y
	return AABB(scaled_pos, scaled_size)

## مدى رؤية كل المجسمات تحت العقدة (لا يزيد على المدى المضبوط سابقاً)
static func set_view_range(node: Node, far: float) -> void:
	if node is GeometryInstance3D and (node.visibility_range_end <= 0.0 or node.visibility_range_end > far):
		node.visibility_range_end = far
	for c in node.get_children():
		set_view_range(c, far)
