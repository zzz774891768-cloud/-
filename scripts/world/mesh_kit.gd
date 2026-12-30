class_name MeshKit
extends RefCounted

## Small cached vertex-colour meshes (one draw call each) for props and people.

static var _cache: Dictionary = {}

static func build(key: String, fill: Callable) -> Mesh:
	if _cache.has(key):
		return _cache[key]
	var holder := Node3D.new()
	var b := StaticBatch.new(holder)
	b.CHUNK_OVERRIDE = 100000.0
	fill.call(b)
	b.commit(0.0)
	var mesh: Mesh = (holder.get_child(0) as MeshInstance3D).mesh
	holder.free()
	_cache[key] = mesh
	return mesh
