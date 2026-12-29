class_name YemenTerrain
extends RefCounted
## الجزء 3: مولّد التضاريس الحقيقية لليمن (ارتفاعات، منحدرات، مدرجات، أودية، صحراء، سواحل، وسقطرى).
## يوفر ارتفاعاً متصلاً وقابلاً للتصادم والمشي والقيادة بدون حائط أفق مصطنع.

const REGISTRY := preload("res://data/places/yemen_registry.gd")

enum Biome { HIGHLANDS, MOUNTAINS, TIHAMA, DESERT, WADI, COASTAL, SOCOTRA }

## ارتفاع تقريبي بالأمتار فوق سطح البحر عند إحداثي كيلومتري عالمي (x, z)
static func height_at_km(km: Vector2) -> float:
	# جزيرة سقطرى في الجنوب/الشرق البحري (تمثيل منفصل)
	var soc_dist := km.distance_to(Vector2(275.3, 237.6))
	if soc_dist < 42.0:
		var island := clampf(1.0 - soc_dist / 42.0, 0.0, 1.0)
		var hajhir := sin(km.x * 0.35) * cos(km.y * 0.35) * 18.0
		return maxf(0.0, island * 34.0 + hajhir * island)

	# ارتفاع نسبي قابل للقيادة المريحة داخل اللعبة (مقيّس لتفادي جدران عمودية غير قابلة للصعود)
	var base := 0.0
	var b := biome_at_km(km)
	match b:
		Biome.MOUNTAINS:
			# جبال شاهقة + مدرجات زراعية (ريمة، المحويت، حراز، حجة، إب)
			var ridge := (sin(km.x * 0.085) * 0.5 + 0.5) * 28.0 + (cos(km.y * 0.075) * 0.5 + 0.5) * 22.0
			var terrace := floorf(ridge / 4.0) * 4.0
			base = lerpf(ridge, terrace, 0.45) + 12.0
		Biome.HIGHLANDS:
			# هضبة مرتفعة (صنعاء، ذمار، عمران، البيضاء) وجبال نقم وعيبان
			base = 18.0 + sin(km.x * 0.04) * 5.0 + cos(km.y * 0.04) * 5.0
			# جبل نقم شرق صنعاء، جبل عيبان غرب صنعاء
			base += 26.0 * exp(-km.distance_squared_to(Vector2(9.0, 0.0)) / 90.0)
			base += 24.0 * exp(-km.distance_squared_to(Vector2(-10.0, 2.0)) / 100.0)
		Biome.TIHAMA:
			# سهل ساحلي حار وكثبان خفيفة
			base = 1.5 + sin(km.x * 0.14) * 1.4 + cos(km.y * 0.11) * 1.1
		Biome.DESERT:
			# صحراء ورمال وتلال صخرية (مأرب، الجوف، شبوة)
			base = 6.0 + sin(km.x * 0.09 + km.y * 0.03) * 4.8 + absf(cos(km.y * 0.06)) * 3.2
		Biome.WADI:
			# وادي حضرموت: قاع وادٍ مستوٍ تحيط به هضاب ذات جروف
			var wadi_center := absf(km.y - 86.0)
			base = 5.0 if wadi_center < 14.0 else minf(34.0, 5.0 + (wadi_center - 14.0) * 0.9)
		Biome.COASTAL:
			# ساحل عدن وأبين والمهرة وفوهة كريتر
			base = 2.0 + sin(km.x * 0.06) * 2.2
			var crater := km.distance_to(Vector2(23.3, 224.4))
			if crater > 4.0 and crater < 11.0:
				base += 14.0 * (1.0 - absf(crater - 7.5) / 3.5)
	return base

static func biome_at_km(km: Vector2) -> int:
	if km.distance_to(Vector2(275.3, 237.6)) < 44.0:
		return Biome.SOCOTRA
	if km.x < -130.0:
		return Biome.TIHAMA
	if km.y > 205.0 or (km.x > 245.0 and km.y < 60.0):
		return Biome.COASTAL
	if km.x > 165.0 and km.y > 40.0 and km.y < 140.0:
		return Biome.WADI
	if km.x > 75.0:
		return Biome.DESERT
	if km.x < -38.0 and km.y > -120.0 and km.y < 205.0:
		return Biome.MOUNTAINS
	if km.y > 125.0 and km.y <= 205.0:
		return Biome.MOUNTAINS
	return Biome.HIGHLANDS

static func biome_name_ar(biome: int) -> String:
	match biome:
		Biome.MOUNTAINS: return "جبال ومدرجات"
		Biome.HIGHLANDS: return "هضبة مرتفعة"
		Biome.TIHAMA: return "سهل تهامة وكثبان"
		Biome.DESERT: return "صحراء وتلال صخرية"
		Biome.WADI: return "وادي وجروف حضرموت"
		Biome.COASTAL: return "ساحل وجبال بحرية"
		Biome.SOCOTRA: return "جزيرة سقطرى"
	return "هضبة"

static func ground_color_for_biome(biome: int) -> Color:
	match biome:
		Biome.MOUNTAINS: return Color(0.38, 0.50, 0.30)
		Biome.HIGHLANDS: return Color(0.66, 0.58, 0.44)
		Biome.TIHAMA: return Color(0.84, 0.74, 0.54)
		Biome.DESERT: return Color(0.82, 0.67, 0.43)
		Biome.WADI: return Color(0.76, 0.64, 0.48)
		Biome.COASTAL: return Color(0.72, 0.70, 0.58)
		Biome.SOCOTRA: return Color(0.58, 0.66, 0.52)
	return Color(0.72, 0.62, 0.46)

## حساب الميل التقريبي عند نقطة كيلومترية لمنع تعليق السيارات
static func normal_at_km(km: Vector2) -> Vector3:
	var e := 0.25
	var hx := height_at_km(km + Vector2(e, 0.0)) - height_at_km(km - Vector2(e, 0.0))
	var hz := height_at_km(km + Vector2(0.0, e)) - height_at_km(km - Vector2(0.0, e))
	return Vector3(-hx, 2.0 * e * 10.0, -hz).normalized()

## مستويات التفصيل (LOD) لتقليل الحمل على الهواتف الضعيفة
static func lod_step_for_distance(dist_m: float, low_end: bool) -> float:
	if low_end:
		return 16.0 if dist_m < 220.0 else (36.0 if dist_m < 600.0 else 80.0)
	return 8.0 if dist_m < 260.0 else (20.0 if dist_m < 700.0 else 48.0)

## معالم مائية موسمية وأودية وجسور
static func wadis() -> Array:
	return [
		{"name": "وادي حضرموت", "from_km": Vector2(165.0, 86.0), "to_km": Vector2(238.0, 86.0), "bridge": true},
		{"name": "وادي دوعن", "from_km": Vector2(198.0, 96.0), "to_km": Vector2(214.0, 128.0), "bridge": true},
		{"name": "وادي سهام", "from_km": Vector2(-110.0, 28.0), "to_km": Vector2(-180.0, 28.0), "bridge": true},
		{"name": "وادي بنا", "from_km": Vector2(18.0, 168.0), "to_km": Vector2(62.0, 232.0), "bridge": true},
	]
