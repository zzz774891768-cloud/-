class_name Park
extends Node3D
## حديقة المدينة وبرج الساعة (معلَم يُرى من بعيد). مجسم واحد مدمج.

func _ready() -> void:
	var batch := StaticBatch.new(self)
	batch.CHUNK_OVERRIDE = 1.0
	var at := Transform3D.IDENTITY
	var grass := Color(0.32, 0.55, 0.25)
	var wood := Color(0.45, 0.29, 0.16)
	var stone := Color(0.82, 0.76, 0.64)
	batch.box(at, Vector3(0, 0.04, 0), Vector3(8.4, 0.06, 8.4), grass, false)
	batch.box(at, Vector3(0, 0.08, 0), Vector3(1.6, 0.03, 8.4), stone, false)
	batch.box(at, Vector3(0, 0.08, 0), Vector3(8.4, 0.03, 1.6), stone, false)
	for x in [-2.8, 2.8]:
		for z in [-2.8, 2.8]:
			batch.box(at, Vector3(float(x), 1.1, float(z)), Vector3(0.3, 2.2, 0.3), wood, true)
			batch.sphere(at, Vector3(float(x), 2.7, float(z)), 1.1, 1.9, grass.darkened(0.15))
	for x in [-1.5, 1.5]:
		batch.box(at, Vector3(float(x), 0.45, 1.6), Vector3(0.5, 0.1, 1.7), wood, true)
		batch.box(at, Vector3(float(x) * 1.17, 0.8, 1.6), Vector3(0.08, 0.6, 1.7), wood, false)
	# برج الساعة
	batch.box(at, Vector3(0, 4.0, 0), Vector3(1.4, 8.0, 1.4), stone, true)
	batch.box(at, Vector3(0, 8.6, 0), Vector3(1.9, 1.2, 1.9), stone.darkened(0.25), false)
	batch.box(at, Vector3(0, 9.6, 0), Vector3(1.1, 0.8, 1.1), Color(0.16, 0.45, 0.3), false)
	for side in [-1.0, 1.0]:
		batch.box(at, Vector3(0, 8.6, float(side) * 0.98), Vector3(0.9, 0.9, 0.05), Color(0.97, 0.96, 0.9), false)
		batch.box(at, Vector3(0, 8.75, float(side) * 1.02), Vector3(0.07, 0.35, 0.03), Color.BLACK, false)
		batch.box(at, Vector3(float(side) * 0.98, 8.6, 0), Vector3(0.05, 0.9, 0.9), Color(0.97, 0.96, 0.9), false)
		batch.box(at, Vector3(float(side) * 1.02, 8.6, 0.14), Vector3(0.03, 0.07, 0.3), Color.BLACK, false)
	batch.commit(320.0)
