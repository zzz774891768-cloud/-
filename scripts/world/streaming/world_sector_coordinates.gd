class_name WorldSectorCoordinates
extends RefCounted
## إحداثيات قطاعات عامة مستقرة لتخزين المواقع دون أرقام عائمة ضخمة.
## لا تُستخدم مباشرة في اللعب الجماعي قبل ترحيل جميع Snapshot الكيانات إلى هذا التنسيق.

const SECTOR_SIZE_M := 4400.0
const SECTOR_HALF_M := SECTOR_SIZE_M * 0.5

static func normalize(sector: Vector2i, local_position: Vector3) -> Dictionary:
	var offset_x := floori((local_position.x + SECTOR_HALF_M) / SECTOR_SIZE_M)
	var offset_z := floori((local_position.z + SECTOR_HALF_M) / SECTOR_SIZE_M)
	var normalized := Vector3(
		local_position.x - float(offset_x) * SECTOR_SIZE_M,
		local_position.y,
		local_position.z - float(offset_z) * SECTOR_SIZE_M
	)
	return {
		"sector": sector + Vector2i(offset_x, offset_z),
		"local": normalized
	}

static func encode(sector: Vector2i, local_position: Vector3) -> Dictionary:
	var normalized := normalize(sector, local_position)
	var normalized_sector: Vector2i = normalized["sector"]
	var p: Vector3 = normalized["local"]
	return {"sx": normalized_sector.x, "sz": normalized_sector.y, "x": p.x, "y": p.y, "z": p.z}

static func decode(payload: Dictionary) -> Dictionary:
	if not payload.has("sx") or not payload.has("sz"):
		return {}
	var local := Vector3(
		float(payload.get("x", 0.0)),
		float(payload.get("y", 0.0)),
		float(payload.get("z", 0.0))
	)
	if absf(local.x) > SECTOR_HALF_M + 0.01 or absf(local.z) > SECTOR_HALF_M + 0.01:
		return {}
	return {"sector": Vector2i(int(payload["sx"]), int(payload["sz"])), "local": local}

static func relative_position(from_sector: Vector2i, from_local: Vector3, to_sector: Vector2i, to_local: Vector3) -> Vector3:
	var sector_delta := to_sector - from_sector
	return Vector3(
		float(sector_delta.x) * SECTOR_SIZE_M + to_local.x - from_local.x,
		to_local.y - from_local.y,
		float(sector_delta.y) * SECTOR_SIZE_M + to_local.z - from_local.z
	)

static func to_sector_local(global_x_m: float, global_z_m: float) -> Dictionary:
	return normalize(Vector2i.ZERO, Vector3(global_x_m, 0.0, global_z_m))
