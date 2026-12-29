class_name YemeniHouseBuilder
extends RefCounted
## الجزء 5: مولّد البيوت اليمنية الحقيقية بالأنماط الـ 8 (كلها مدمجة عبر StaticBatch وخفيفة على الأجهزة الضعيفة).
## يدعم: أبواب منقوشة، زجاج وقمريات ملونة، درج حقيقي لكل الأدوار، حوش بسور وبوابة، خزان ماء، لوح شمسي، وأثاث داخلي.

const STYLES := {
	"sanaani_tower": {
		"name": "صنعاني برجي",
		"floors_min": 3, "floors_max": 5,
		"base_col": Color(0.36, 0.32, 0.28),
		"wall_col": Color(0.68, 0.44, 0.30),
		"trim_col": Color(0.95, 0.94, 0.90), # جص أبيض (قضاض)
		"has_qamariya": true, "has_mafraj": true,
	},
	"mountain_stone": {
		"name": "حجري جبلي",
		"floors_min": 2, "floors_max": 4,
		"base_col": Color(0.42, 0.40, 0.37),
		"wall_col": Color(0.58, 0.54, 0.48),
		"trim_col": Color(0.88, 0.86, 0.80),
		"has_qamariya": true, "has_mafraj": false,
	},
	"saada_mud": {
		"name": "طيني صعدي (زابور)",
		"floors_min": 2, "floors_max": 4,
		"base_col": Color(0.64, 0.46, 0.30),
		"wall_col": Color(0.76, 0.56, 0.36),
		"trim_col": Color(0.92, 0.86, 0.74),
		"has_qamariya": false, "has_mafraj": false,
	},
	"hadrami_mud": {
		"name": "طيني حضرمي (أبراج)",
		"floors_min": 4, "floors_max": 6,
		"base_col": Color(0.74, 0.62, 0.46),
		"wall_col": Color(0.84, 0.76, 0.62),
		"trim_col": Color(0.96, 0.96, 0.94), # تبييض أعلى البرج
		"has_qamariya": false, "has_mafraj": true,
	},
	"tihama": {
		"name": "تهامي",
		"floors_min": 1, "floors_max": 2,
		"base_col": Color(0.78, 0.66, 0.50),
		"wall_col": Color(0.90, 0.82, 0.68),
		"trim_col": Color(0.74, 0.38, 0.24),
		"has_qamariya": false, "has_mafraj": false,
	},
	"coastal": {
		"name": "ساحلي",
		"floors_min": 2, "floors_max": 3,
		"base_col": Color(0.72, 0.76, 0.80),
		"wall_col": Color(0.88, 0.90, 0.92),
		"trim_col": Color(0.28, 0.48, 0.64),
		"has_qamariya": false, "has_mafraj": true,
	},
	"desert": {
		"name": "صحراوي",
		"floors_min": 1, "floors_max": 2,
		"base_col": Color(0.76, 0.62, 0.42),
		"wall_col": Color(0.84, 0.72, 0.50),
		"trim_col": Color(0.58, 0.42, 0.26),
		"has_qamariya": false, "has_mafraj": false,
	},
	"socotri": {
		"name": "سقطري",
		"floors_min": 1, "floors_max": 2,
		"base_col": Color(0.68, 0.66, 0.60),
		"wall_col": Color(0.82, 0.80, 0.74),
		"trim_col": Color(0.42, 0.56, 0.58),
		"has_qamariya": false, "has_mafraj": false,
	},
}

const QAMARIYA_COLORS := [
	Color(0.88, 0.22, 0.20), Color(0.20, 0.62, 0.88),
	Color(0.95, 0.74, 0.16), Color(0.22, 0.72, 0.40),
]

## بناء بيت يمني كامل قابل للدخول بتفاصيله الخارجية والداخلية وحوشه وسطحه
static func build_house(parent: Node3D, xf: Transform3D, style_id: String, seed_index: int) -> void:
	var st: Dictionary = STYLES.get(style_id, STYLES["mountain_stone"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 4099 + seed_index * 131
	var floors := rng.randi_range(int(st["floors_min"]), int(st["floors_max"]))
	var w := rng.randf_range(9.2, 11.4)
	var d := rng.randf_range(8.8, 10.8)
	var fh := 3.1
	var wall_t := 0.28

	var batch := StaticBatch.new(parent)
	var base_col: Color = st["base_col"]
	var wall_col: Color = (st["wall_col"] as Color).lerp(Color(0.94, 0.90, 0.82), rng.randf_range(0.0, 0.16))
	var trim_col: Color = st["trim_col"]
	var wood_col := Color(0.38, 0.24, 0.13)
	var glass_col := Color(0.16, 0.24, 0.30)

	# حوش بسور وبوابة خارجية
	var yw := w * 0.5 + 2.2
	var yd := d * 0.5 + 2.4
	batch.box(xf, Vector3(-yw, 0.85, 0.0), Vector3(0.26, 1.7, yd * 2.0), base_col, true)
	batch.box(xf, Vector3(yw, 0.85, 0.0), Vector3(0.26, 1.7, yd * 2.0), base_col, true)
	batch.box(xf, Vector3(0.0, 0.85, -yd), Vector3(yw * 2.0, 1.7, 0.26), base_col, true)
	batch.box(xf, Vector3(-yw * 0.55, 0.85, yd), Vector3(yw * 0.9, 1.7, 0.26), base_col, true)
	batch.box(xf, Vector3(yw * 0.55, 0.85, yd), Vector3(yw * 0.9, 1.7, 0.26), base_col, true)

	# الأرضية الأساسية
	batch.box(xf, Vector3(0.0, 0.1, 0.0), Vector3(w, 0.2, d), Color(0.56, 0.52, 0.46), false)

	for f in range(floors):
		var yb := 0.2 + float(f) * fh
		var wc := base_col if f == 0 else wall_col
		# الجدران الخارجية (مع فتحة باب أمامية في الطابق الأرضي)
		if f == 0:
			var side := (w - 2.2) * 0.5
			batch.box(xf, Vector3(-(1.1 + side * 0.5), yb + fh * 0.5, d * 0.5 - wall_t * 0.5), Vector3(side, fh, wall_t), wc, true)
			batch.box(xf, Vector3((1.1 + side * 0.5), yb + fh * 0.5, d * 0.5 - wall_t * 0.5), Vector3(side, fh, wall_t), wc, true)
			batch.box(xf, Vector3(0.0, yb + 2.75, d * 0.5 - wall_t * 0.5), Vector3(2.2, fh - 2.4, wall_t), wc, false)
			# إطار باب منقوش
			batch.box(xf, Vector3(-1.12, yb + 1.25, d * 0.5 + 0.02), Vector3(0.14, 2.5, 0.34), wood_col, false)
			batch.box(xf, Vector3(1.12, yb + 1.25, d * 0.5 + 0.02), Vector3(0.14, 2.5, 0.34), wood_col, false)
			batch.box(xf, Vector3(0.0, yb + 2.52, d * 0.5 + 0.04), Vector3(2.5, 0.18, 0.38), trim_col, false)
		else:
			batch.box(xf, Vector3(0.0, yb + fh * 0.5, d * 0.5 - wall_t * 0.5), Vector3(w, fh, wall_t), wc, true)
		batch.box(xf, Vector3(0.0, yb + fh * 0.5, -d * 0.5 + wall_t * 0.5), Vector3(w, fh, wall_t), wc, true)
		batch.box(xf, Vector3(-w * 0.5 + wall_t * 0.5, yb + fh * 0.5, 0.0), Vector3(wall_t, fh, d - wall_t * 2.0), wc, true)
		batch.box(xf, Vector3(w * 0.5 - wall_t * 0.5, yb + fh * 0.5, 0.0), Vector3(wall_t, fh, d - wall_t * 2.0), wc, true)

		# حزام قضاض أبيض بين الأدوار
		batch.box(xf, Vector3(0.0, yb + fh, 0.0), Vector3(w + 0.22, 0.16, d + 0.22), trim_col, false)

		# نوافذ بزجاج وقمريات ملونة فوقها (في الطوابق العليا)
		if f > 0:
			for sx in [-1.0, 1.0]:
				var wx: float = float(sx) * w * 0.26
				batch.box(xf, Vector3(wx, yb + 1.4, d * 0.5 + 0.03), Vector3(1.25, 1.0, 0.06), glass_col, false)
				batch.box(xf, Vector3(wx, yb + 0.88, d * 0.5 + 0.08), Vector3(1.42, 0.10, 0.16), trim_col, false)
				if bool(st["has_qamariya"]):
					var qc: Color = QAMARIYA_COLORS[(seed_index + f) % QAMARIYA_COLORS.size()]
					batch.box(xf, Vector3(wx, yb + 2.18, d * 0.5 + 0.05), Vector3(1.22, 0.48, 0.08), qc, false)

		# أثاث داخلي: مجلس يمني ومطبخ بتنور ودبة غاز أو سرير وتلفاز
		if f == 0:
			# سجادة + متاكئ + تنور + دبة غاز
			batch.box(xf, Vector3(-w * 0.22, yb + 0.03, -d * 0.15), Vector3(3.2, 0.05, 2.4), Color(0.62, 0.16, 0.14), false)
			batch.box(xf, Vector3(-w * 0.22, yb + 0.22, -d * 0.34), Vector3(3.0, 0.34, 0.6), Color(0.50, 0.12, 0.14), true)
			batch.box(xf, Vector3(w * 0.25, yb + 0.46, -d * 0.28), Vector3(1.1, 0.92, 1.1), Color(0.62, 0.46, 0.32), true) # تنور
			batch.box(xf, Vector3(w * 0.25, yb + 0.30, -d * 0.08), Vector3(0.32, 0.60, 0.32), Color(0.20, 0.42, 0.72), true) # دبة غاز
		else:
			# سرير وتلفاز
			batch.box(xf, Vector3(-w * 0.22, yb + 0.28, -d * 0.18), Vector3(1.7, 0.44, 2.0), wood_col, true)
			batch.box(xf, Vector3(-w * 0.22, yb + 0.54, -d * 0.18), Vector3(1.56, 0.16, 1.85), Color(0.90, 0.90, 0.92), false)
			batch.box(xf, Vector3(w * 0.22, yb + 1.05, -d * 0.42), Vector3(1.4, 0.75, 0.08), Color(0.10, 0.11, 0.13), false) # تلفاز

		# درج داخلي يصل كل الأدوار
		if f < floors - 1:
			for s in range(8):
				var sy := yb + (float(s) + 0.5) * (fh / 8.0)
				var sz := d * 0.32 - float(s) * 0.55
				batch.box(xf, Vector3(w * 0.32, sy, sz), Vector3(1.6, 0.16, 0.58), Color(0.48, 0.38, 0.26), true)

	# السطح: خزان ماء + ألواح شمسية + سترة + مفرج في الأنماط البرجية
	var roof_y := 0.2 + float(floors) * fh
	batch.box(xf, Vector3(0.0, roof_y + 0.08, 0.0), Vector3(w + 0.1, 0.16, d + 0.1), Color(0.46, 0.44, 0.40), false)
	batch.box(xf, Vector3(-w * 0.28, roof_y + 0.85, -d * 0.24), Vector3(1.3, 1.5, 1.3), Color(0.84, 0.86, 0.88), true) # خزان ماء
	batch.box(xf, Vector3(w * 0.18, roof_y + 0.48, -d * 0.18), Vector3(2.2, 0.10, 1.4), Color(0.10, 0.16, 0.30), false) # لوح شمسي
	if bool(st["has_mafraj"]):
		batch.box(xf, Vector3(0.0, roof_y + 1.45, d * 0.12), Vector3(w * 0.48, 2.6, d * 0.42), wall_col, true)
		batch.box(xf, Vector3(0.0, roof_y + 2.82, d * 0.12), Vector3(w * 0.52, 0.22, d * 0.46), trim_col, false)

	batch.commit(0.0)
