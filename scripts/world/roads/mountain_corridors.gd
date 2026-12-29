class_name MountainCorridors
extends RefCounted
## مقاطع الطرق الجبلية والمرتفعات الكاملة المستندة إلى الجغرافيا اليمنية الحقيقية:
## 1) طريق الرباط -> الجبين (محافظة ريمة)
## 2) طريق باجل -> صنعاء (عبر نقيل مناخة / حراز)

const CORRIDORS := {
	"ribat_to_jabin": {
		"name": "طريق الرباط — الجبين (ريمة)",
		"description": "طريق جبلي شديد الانحدار بمنعطفات حلزونية وضباب يصعد من قرية الرباط إلى الجبين عاصمة محافظة ريمة.",
		"road_type": "mountain_pass",
		"guardrails": true,
		"fog_above_m": 1600.0,
		"waypoints": [
			{"name": "الرباط", "t": 0.00, "elev_m": 780.0, "switchbacks": 2, "note": "بداية الصعود من أسفل وادي ريمة"},
			{"name": "المقصاب", "t": 0.28, "elev_m": 1160.0, "switchbacks": 5, "note": "منعطفات حجرية حادة"},
			{"name": "وادي حلمة / محاذاة الجعفرية", "t": 0.56, "elev_m": 1540.0, "switchbacks": 6, "note": "مرتفعات ومدرجات زراعية وضباب"},
			{"name": "حصن دنوة (مدخل الجبين)", "t": 0.80, "elev_m": 1860.0, "switchbacks": 4, "note": "مطب وتخفيف سرعة عند المدخل"},
			{"name": "الجبين (مركز ريمة)", "t": 1.00, "elev_m": 2080.0, "switchbacks": 1, "note": "القمة والمدينة الجبلية"},
		],
	},
	"bajil_to_sanaa": {
		"name": "طريق باجل — صنعاء (عبر نقيل مناخة)",
		"description": "خط رئيسي يبدأ من سهل تهامة (باجل) ويصعد الجبال عبر نقيل مناخة (2,302 م) وصولاً إلى هضبة صنعاء (2,257 م).",
		"road_type": "highway",
		"guardrails": true,
		"fog_above_m": 1950.0,
		"waypoints": [
			{"name": "باجل", "t": 0.00, "elev_m": 210.0, "switchbacks": 0, "note": "سهل تهامة الحار (~53 كم شرق الحديدة)"},
			{"name": "بداية الصعود (سفح الجبل)", "t": 0.22, "elev_m": 620.0, "switchbacks": 3, "note": "تغير المناخ وبداية المنحدرات"},
			{"name": "نقيل مناخة (حراز)", "t": 0.55, "elev_m": 2302.0, "switchbacks": 9, "note": "أعلى نقطة في الطريق — مدرجات وبن حرازي وضباب"},
			{"name": "الهضبة الغربية (باتجاه متنة)", "t": 0.80, "elev_m": 2480.0, "switchbacks": 2, "note": "هضبة عالية باردة ومفتوحة"},
			{"name": "صنعاء", "t": 1.00, "elev_m": 2257.0, "switchbacks": 0, "note": "العاصمة في قاع صنعاء المحاط بجبلَي نقم وعيبان"},
		],
	},
}

## استيفاء خطي للارتفاع الحقيقي (بالمتر فوق سطح البحر) على طول المسار t ∈ [0.0, 1.0]
static func elevation_at(corridor_id: String, t: float) -> float:
	var c: Dictionary = CORRIDORS.get(corridor_id, {})
	if c.is_empty():
		return 0.0
	var wps: Array = c["waypoints"]
	var ct := clampf(t, 0.0, 1.0)
	for i in range(wps.size() - 1):
		var a: Dictionary = wps[i]
		var b: Dictionary = wps[i + 1]
		var ta := float(a["t"])
		var tb := float(b["t"])
		if ct >= ta and ct <= tb:
			var k := (ct - ta) / maxf(0.0001, tb - ta)
			return lerpf(float(a["elev_m"]), float(b["elev_m"]), k)
	return float(wps[wps.size() - 1]["elev_m"])

## ارتفاع مُقيَّس للقيادة السلسة داخل اللعبة (تجنب المنحدرات العمودية المستحيلة على السيارات)
static func playable_height_at(corridor_id: String, t: float) -> float:
	var elev := elevation_at(corridor_id, t)
	return maxf(0.0, (elev - 200.0) * 0.025)

## هل هذه النقطة داخل منطقة ضباب جبلي؟
static func is_fog_zone(corridor_id: String, t: float) -> bool:
	var c: Dictionary = CORRIDORS.get(corridor_id, {})
	if c.is_empty():
		return false
	return elevation_at(corridor_id, t) >= float(c.get("fog_above_m", 9999.0))
