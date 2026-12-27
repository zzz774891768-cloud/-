class_name RoadBuilder
extends Node3D
## كل الشوارع: أسفلت، أرصفة، خطوط حواف ووسط، وممرات مشاة عند التقاطعات.
## تُدمج في مجسم واحد لكل (لون، منطقة) لتقليل أوامر الرسم.

const ASPHALT := Color(0.17, 0.18, 0.20)
const SIDEWALK := Color(0.66, 0.64, 0.60)
const WHITE := Color(0.90, 0.90, 0.86)
const YELLOW := Color(0.95, 0.74, 0.15)

# [المحور: 0 شمال-جنوب / 1 شرق-غرب، الموضع، البداية، النهاية، العرض]
const ROADS := [
	[0, 0.0, -395.0, 395.0, 12.0],
	[0, -75.0, -139.0, 139.0, 8.0],
	[0, 75.0, -139.0, 139.0, 8.0],
	[1, 0.0, -395.0, 395.0, 12.0],
	[1, -75.0, -139.0, 139.0, 8.0],
	[1, 75.0, -139.0, 139.0, 8.0],
	[0, -290.0, -295.0, 85.0, 10.0],
	[0, 290.0, -295.0, 85.0, 10.0],
	[1, -290.0, -295.0, 295.0, 10.0],
	[0, 190.0, -295.0, 0.0, 8.0],
	[0, -190.0, -295.0, 0.0, 8.0],
	[0, -139.0, -143.0, 143.0, 8.0],
	[0, 139.0, -143.0, 143.0, 8.0],
	[1, -139.0, -143.0, 143.0, 8.0],
	[1, 139.0, -143.0, 143.0, 8.0],
	[0, -60.0, -374.0, -206.0, 6.0],
	[1, -350.0, -84.0, 84.0, 6.0],
	[0, -36.0, -374.0, -206.0, 6.0],
	[1, -326.0, -84.0, 84.0, 6.0],
	[0, 36.0, -374.0, -206.0, 6.0],
	[1, -254.0, -84.0, 84.0, 6.0],
	[0, 60.0, -374.0, -206.0, 6.0],
	[1, -230.0, -84.0, 84.0, 6.0],
	[0, 230.0, -84.0, 84.0, 6.0],
	[1, -60.0, 206.0, 374.0, 6.0],
	[0, 254.0, -84.0, 84.0, 6.0],
	[1, -36.0, 206.0, 374.0, 6.0],
	[0, 326.0, -84.0, 84.0, 6.0],
	[1, 36.0, 206.0, 374.0, 6.0],
	[0, 350.0, -84.0, 84.0, 6.0],
	[1, 60.0, 206.0, 374.0, 6.0],
	[0, -350.0, -84.0, 84.0, 6.0],
	[1, -60.0, -374.0, -206.0, 6.0],
	[0, -326.0, -84.0, 84.0, 6.0],
	[1, -36.0, -374.0, -206.0, 6.0],
	[0, -254.0, -84.0, 84.0, 6.0],
	[1, 36.0, -374.0, -206.0, 6.0],
	[0, -230.0, -84.0, 84.0, 6.0],
	[1, 60.0, -374.0, -206.0, 6.0],
]

var _tools: Dictionary = {}

func _ready() -> void:
	for r in ROADS:
		_road(r[0], r[1], r[2], r[3], r[4])
	for key in _tools:
		var mi := MeshInstance3D.new()
		mi.mesh = (_tools[key][0] as SurfaceTool).commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = _tools[key][1]
		m.roughness = 0.95
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_tools.clear()

# مواضع تقاطع الطريق مع الطرق المتعامدة: [المركز، نصف العرض]
func _crossings(axis: int, pos: float, from: float, to: float) -> Array:
	var out := []
	for o in ROADS:
		if o[0] != axis and pos >= o[2] and pos <= o[3] and o[1] >= from and o[1] <= to:
			out.append([o[1], o[4] * 0.5])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

func _road(axis: int, pos: float, from: float, to: float, width: float) -> void:
	var half := width * 0.5
	var cuts := _crossings(axis, pos, from, to)
	# طريق شمال-جنوب يبقى أسفلته متصلاً، والمتعامد يُقطع لتجنب وميض الأسطح
	if axis == 0:
		_strip(axis, pos, from, to, width, 0.05, ASPHALT)
	var gaps := []
	for c in cuts:
		gaps.append([c[0] - c[1], c[0] + c[1]])
	var start := from
	for g in gaps + [[to, to]]:
		var end: float = g[0]
		if end - start > 0.5:
			if axis == 1:
				_strip(axis, pos, start, end, width, 0.05, ASPHALT)
			for s in [-1.0, 1.0]:
				_strip(axis, pos + s * (half + 1.0), start, end, 2.0, 0.07, SIDEWALK)
				_strip(axis, pos + s * (half - 0.45), start, end, 0.15, 0.085, WHITE)
			var x := start + 5.0
			while x + 3.0 < end - 4.0:
				_strip(axis, pos, x, x + 3.0, 0.2, 0.085, YELLOW)
				x += 6.0
		start = maxf(start, g[1])
	for c in cuts:
		# ممرات المشاة عند التقاطعات الرئيسية فقط حتى لا تزدحم الأحياء
		if width < 8.0 or c[1] < 4.0:
			continue
		for s in [-1.0, 1.0]:
			var at: float = c[0] + s * (c[1] + 2.2)
			if at < from or at > to:
				continue
			var k := -half + 1.2
			while k <= half - 1.2:
				_strip(axis, pos + k, at - 1.2, at + 1.2, 0.6, 0.09, WHITE)
				k += 1.2

# شريط مقسّم إلى قطع قصيرة حتى يعمل الإخفاء خارج مجال الرؤية
func _strip(axis: int, pos: float, a: float, b: float, width: float, top: float, color: Color) -> void:
	var from := a
	while from < b - 0.01:
		var to := minf(b, from + 50.0)
		var mid := (from + to) * 0.5
		var center := Vector3(pos, top - 0.01, mid) if axis == 0 else Vector3(mid, top - 0.01, pos)
		var bm := BoxMesh.new()
		bm.size = Vector3(width, 0.02, to - from) if axis == 0 else Vector3(to - from, 0.02, width)
		var key := "%s:%d:%d" % [color.to_html(), floori(center.x / 160.0), floori(center.z / 160.0)]
		if not _tools.has(key):
			_tools[key] = [SurfaceTool.new(), color]
		(_tools[key][0] as SurfaceTool).append_from(bm, 0, Transform3D(Basis.IDENTITY, center))
		from = to
