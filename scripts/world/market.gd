class_name Market
extends Node3D
## سوق صغير: بسطتان بمظلات وبضاعة وبائعان.

func _ready() -> void:
	var batch := StaticBatch.new(self)
	batch.CHUNK_OVERRIDE = 1.0
	var at := Transform3D.IDENTITY
	var wood := Color(0.45, 0.29, 0.16)
	for i in range(2):
		var z: float = i * -4.6
		var cloth: Color = Color(0.75, 0.2, 0.16) if i == 0 else Color(0.15, 0.45, 0.3)
		batch.box(at, Vector3(0, 0.5, z), Vector3(1.2, 1.0, 3.2), wood, true)
		for x in [-0.55, 1.6]:
			for dz in [-1.55, 1.55]:
				batch.box(at, Vector3(float(x), 1.35, z + float(dz)), Vector3(0.1, 2.7, 0.1), wood, false)
		for s in range(8):
			batch.box(at, Vector3(0.5, 2.75, z - 1.4 + s * 0.4), Vector3(2.5, 0.1, 0.4), cloth if s % 2 == 0 else Color(0.95, 0.93, 0.86), false)
		for k in range(10):
			var fruit: Color = Color.from_hsv(fmod(k * 0.13 + i * 0.3, 1.0), 0.75, 0.9)
			batch.sphere(at, Vector3(-0.2 + (k % 2) * 0.4, 1.12, z - 1.2 + int(k / 2) * 0.6), 0.16, 0.3, fruit)
		var spot := Node3D.new()
		spot.position = Vector3(1.2, 0.02, z)
		spot.rotation.y = -PI * 0.5
		spot.set_meta("type", "vendor")
		spot.add_to_group("person_spot")
		add_child(spot)
	batch.commit(200.0)
	var sign_label := Label3D.new()
	sign_label.text = "سوق المدينة"
	sign_label.position = Vector3(0, 3.6, -2.3)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.font_size = 80
	sign_label.pixel_size = 0.008
	sign_label.visibility_range_end = 90.0
	add_child(sign_label)
