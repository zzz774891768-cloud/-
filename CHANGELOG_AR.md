## v8.0.34 — إصلاح خطأ البناء في GDScript 4.3 (`yemeni_house_builder.gd`)
- إصلاح خطأ `Parse Error: Cannot infer the type of "wx" variable` في السطر 131 من `scripts/world/buildings/yemeni_house_builder.gd` عبر تحديد النوع صراحةً: `var wx: float = float(sx) * w * 0.26`.

