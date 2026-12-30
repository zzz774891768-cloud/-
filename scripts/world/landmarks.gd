extends RefCounted
## معالم مبنية بالكود بدل مجسمات GLB الثقيلة أو المسدودة.
## كلها تُدمج في StaticBatch وتصادمها صناديق بسيطة، والممرات تبقى مفتوحة فعلاً.

const STONE := Color(0.80, 0.68, 0.48)
const STONE_DARK := Color(0.58, 0.47, 0.32)
const TRIM := Color(0.92, 0.86, 0.72)
const WOOD := Color(0.45, 0.29, 0.16)
const DARK := Color(0.10, 0.09, 0.09)
const ROOF := Color(0.55, 0.20, 0.14)


## برج مربع بشرفات ونوافذ. size هو عرض القاعدة وارتفاع البرج.
static func tower(b, base, pos, width, height, color):
	b.box(base, pos + Vector3(0, height * 0.5, 0), Vector3(width, height, width), color, true)
	b.box(base, pos + Vector3(0, 0.4, 0), Vector3(width + 0.3, 0.8, width + 0.3), STONE_DARK, false)
	b.box(base, pos + Vector3(0, height + 0.15, 0), Vector3(width + 0.5, 0.3, width + 0.5), TRIM, true)
	var edge = width * 0.5 + 0.05
	for x in [-1.0, 0.0, 1.0]:
		for z in [-1.0, 0.0, 1.0]:
			if x != 0.0 or z != 0.0:
				b.box(base, pos + Vector3(x * edge, height + 0.65, z * edge), Vector3(width * 0.2, 0.7, width * 0.2), color, false)
	for level in [0.45, 0.72]:
		for s in [-1.0, 1.0]:
			b.box(base, pos + Vector3(0, height * level, s * (width * 0.5 + 0.03)), Vector3(width * 0.18, 1.1, 0.08), DARK, false)
			b.box(base, pos + Vector3(s * (width * 0.5 + 0.03), height * level, 0), Vector3(0.08, 1.1, width * 0.18), DARK, false)


## بوابة فوق طريق: برجان وقوس. الفتحة clear × 6م خالية من أي تصادم.
static func gate(b, base, clear, tower_width, height, color):
	var side = clear * 0.5 + tower_width * 0.5
	for s in [-1.0, 1.0]:
		tower(b, base, Vector3(s * side, 0, 0), tower_width, height, color)
	var depth = tower_width * 0.7
	b.box(base, Vector3(0, 7.0, 0), Vector3(clear, 2.0, depth), color, true)
	b.box(base, Vector3(0, 8.15, 0), Vector3(clear, 0.3, depth + 0.3), TRIM, false)
	# زوايا القوس المتدرجة (فوق ارتفاع أي مركبة)
	for s in [-1.0, 1.0]:
		for i in range(3):
			var w = 1.8 - i * 0.55
			b.box(base, Vector3(s * (clear * 0.5 - w * 0.5), 5.85 - i * 0.4, 0), Vector3(w, 0.4, depth), STONE_DARK, false)
	for i in range(7):
		b.box(base, Vector3(-clear * 0.5 + (i + 0.5) * clear / 7.0, 8.65, 0), Vector3(clear / 14.0, 0.7, depth), color, false)


## سوق مسقوف مفتوح من كل الجهات: أعمدة، مظلة مخططة، طاولات وبضائع.
static func market(b, base, variant):
	b.box(base, Vector3(0, 0.04, 0), Vector3(11.0, 0.08, 12.0), Color(0.55, 0.45, 0.34), false)
	for x in [-5.0, 5.0]:
		for z in [-5.5, 0.0, 5.5]:
			b.box(base, Vector3(x, 1.7, z), Vector3(0.3, 3.4, 0.3), WOOD, true)
	var first = Color(0.75, 0.16, 0.12)
	if variant == 1:
		first = Color(0.10, 0.45, 0.40)
	for i in range(8):
		var color = first
		if i % 2 == 1:
			color = TRIM
		b.box(base, Vector3(-4.9 + i * 1.4, 3.5, 0), Vector3(1.4, 0.16, 12.2), color, false)
	b.box(base, Vector3(0, 3.75, 0), Vector3(2.8, 0.35, 12.4), ROOF, false)
	for x in [-3.0, 3.0]:
		for z in [-3.0, 3.0]:
			b.box(base, Vector3(x, 0.5, z), Vector3(2.2, 1.0, 1.0), WOOD, true)
			b.box(base, Vector3(x, 1.03, z), Vector3(2.4, 0.08, 1.2), TRIM, false)
			for i in range(5):
				var fruit = Color(0.90, 0.45, 0.08)
				if (i + variant) % 3 == 1:
					fruit = Color(0.75, 0.10, 0.10)
				if (i + variant) % 3 == 2:
					fruit = Color(0.35, 0.60, 0.15)
				b.sphere(base, Vector3(x - 0.8 + i * 0.4, 1.22, z), 0.17, 0.3, fruit)
	for z in [-5.0, 5.0]:
		b.cylinder(base, Vector3(0.9, 0.45, z), 0.28, 0.40, 0.9, Color(0.68, 0.38, 0.22), true)
		b.cylinder(base, Vector3(-0.9, 0.45, z), 0.28, 0.40, 0.9, Color(0.68, 0.38, 0.22), true)


## كتلة مدينة بعيدة (منظر فقط، بلا تصادم). تأخذ مكان city_mini.glb.
static func skyline(b, base, seed_value):
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var palette = [Color(0.66, 0.60, 0.52), Color(0.52, 0.58, 0.66), Color(0.70, 0.52, 0.40), Color(0.78, 0.74, 0.66)]
	for gx in range(5):
		for gz in range(5):
			var w = rng.randf_range(8.0, 12.0)
			var d = rng.randf_range(8.0, 12.0)
			var h = rng.randf_range(8.0, 28.0)
			var at = Vector3(-32.0 + gx * 16.0, 0, -32.0 + gz * 16.0)
			b.box(base, at + Vector3(0, h * 0.5, 0), Vector3(w, h, d), palette[rng.randi_range(0, 3)], false)
			b.box(base, at + Vector3(0, h + 0.3, 0), Vector3(w * 0.6, 0.6, d * 0.6), STONE_DARK, false)
			var y = 2.5
			while y < h - 1.0:
				b.box(base, at + Vector3(0, y, 0), Vector3(w + 0.1, 0.9, d + 0.1), Color(0.16, 0.22, 0.30), false)
				y += 3.6
