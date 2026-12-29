class_name CharacterData
extends RefCounted
## المصدر الموحد للشخصيات القابلة للعب (المظهر، العتاد المضاف بالكود، الخصائص، الحركات، والسلاح).
## يُحفظ الاختيار في user://character.cfg

const SAVE_PATH := "user://character.cfg"

const CHARACTERS := [
	{
		"name": "المقتحم",
		"role": "قتال متوازن",
		"base": "soldier",
		"hp": 100, "armor": 50, "speed": 6.2, "sprint": 9.0, "jump": 6.8,
		"uniform": Color(0.32, 0.38, 0.25),
		"accent": Color(0.18, 0.20, 0.16),
		"visor": Color(0.18, 0.22, 0.26),
		"gear": ["helmet", "vest", "backpack"],
	},
	{
		"name": "الكشاف",
		"role": "سرعة ومناورة",
		"base": "swat",
		"hp": 85, "armor": 30, "speed": 7.0, "sprint": 10.2, "jump": 7.4,
		"uniform": Color(0.18, 0.28, 0.42),
		"accent": Color(0.10, 0.14, 0.20),
		"visor": Color(0.20, 0.65, 0.90),
		"gear": ["goggles", "radio"],
	},
	{
		"name": "المدرّع",
		"role": "تحمّل ثقيل",
		"base": "swat",
		"hp": 135, "armor": 95, "speed": 5.3, "sprint": 7.8, "jump": 6.3,
		"uniform": Color(0.24, 0.26, 0.29),
		"accent": Color(0.42, 0.44, 0.48),
		"visor": Color(0.95, 0.62, 0.15),
		"gear": ["helmet", "vest", "shoulders", "neck_guard"],
	},
	{
		"name": "القناص",
		"role": "مدى بعيد",
		"base": "soldier",
		"hp": 90, "armor": 35, "speed": 6.4, "sprint": 9.3, "jump": 7.0,
		"uniform": Color(0.48, 0.42, 0.30),
		"accent": Color(0.28, 0.24, 0.16),
		"visor": Color(0.15, 0.35, 0.25),
		"gear": ["scarf", "goggles", "backpack"],
	},
	{
		"name": "المسعف",
		"role": "دعم وإسعاف",
		"base": "swat",
		"hp": 110, "armor": 45, "speed": 6.3, "sprint": 9.1, "jump": 6.8,
		"uniform": Color(0.76, 0.80, 0.82),
		"accent": Color(0.14, 0.56, 0.40),
		"visor": Color(0.20, 0.78, 0.56),
		"gear": ["helmet", "medpack", "vest"],
	},
	{
		"name": "المهندس",
		"role": "تكتيك ودعم",
		"base": "soldier",
		"hp": 115, "armor": 65, "speed": 5.8, "sprint": 8.5, "jump": 6.6,
		"uniform": Color(0.56, 0.44, 0.24),
		"accent": Color(0.24, 0.20, 0.16),
		"visor": Color(0.95, 0.76, 0.20),
		"gear": ["helmet", "goggles", "backpack", "radio"],
	},
	{
		"name": "الصحراوي",
		"role": "عمليات رملية",
		"base": "soldier",
		"hp": 98, "armor": 45, "speed": 6.5, "sprint": 9.4, "jump": 7.0,
		"uniform": Color(0.72, 0.60, 0.39),
		"accent": Color(0.42, 0.32, 0.20),
		"visor": Color(0.22, 0.16, 0.12),
		"gear": ["scarf", "vest", "goggles"],
	},
	{
		"name": "القائد",
		"role": "قيادة الميدان",
		"base": "swat",
		"hp": 120, "armor": 70, "speed": 6.0, "sprint": 8.8, "jump": 6.7,
		"uniform": Color(0.16, 0.18, 0.22),
		"accent": Color(0.84, 0.64, 0.20),
		"visor": Color(0.98, 0.82, 0.30),
		"gear": ["helmet", "shoulders", "radio", "vest"],
	},
	{
		"name": "الشبح",
		"role": "تسلل وتخفي",
		"base": "swat",
		"hp": 88, "armor": 40, "speed": 6.8, "sprint": 10.0, "jump": 7.3,
		"uniform": Color(0.09, 0.10, 0.12),
		"accent": Color(0.18, 0.20, 0.24),
		"visor": Color(0.22, 0.90, 0.96),
		"gear": ["goggles", "scarf", "shoulders"],
	},
	{
		"name": "الحارس",
		"role": "دفاع متقدم",
		"base": "soldier",
		"hp": 128, "armor": 80, "speed": 5.6, "sprint": 8.2, "jump": 6.5,
		"uniform": Color(0.18, 0.32, 0.20),
		"accent": Color(0.12, 0.18, 0.14),
		"visor": Color(0.45, 0.85, 0.48),
		"gear": ["helmet", "vest", "shoulders", "neck_guard"],
	},
]

# يُقرأ الملف مرة واحدة؛ لقطة الشبكة تستدعي هذه الدالة عشرات المرات في الثانية.
static var _cached_index: int = -1
static var _gear_mats: Dictionary = {}

static func selected() -> int:
	if _cached_index < 0:
		var c := ConfigFile.new()
		_cached_index = 0
		if c.load(SAVE_PATH) == OK:
			_cached_index = clampi(int(c.get_value("character", "index", 0)), 0, CHARACTERS.size() - 1)
	return _cached_index

static func is_confirmed() -> bool:
	var c := ConfigFile.new()
	if c.load(SAVE_PATH) != OK:
		return false
	return bool(c.get_value("character", "confirmed", false))

static func confirm_selection() -> void:
	var c := ConfigFile.new()
	c.load(SAVE_PATH)
	c.set_value("character", "index", selected())
	c.set_value("character", "confirmed", true)
	c.save(SAVE_PATH)

static func info(index: int = -1) -> Dictionary:
	var safe_index := selected() if index < 0 else clampi(index, 0, CHARACTERS.size() - 1)
	return CHARACTERS[safe_index]

static func base_model_key(index: int = -1) -> String:
	return str(info(index).get("base", "soldier"))

static func model_path(index: int = -1) -> String:
	if base_model_key(index) == "swat":
		return "res://assets/models/characters/swat.glb"
	return "res://assets/models/characters/soldier.glb"

static func cycle() -> String:
	var c := ConfigFile.new()
	var next := (selected() + 1) % CHARACTERS.size()
	c.set_value("character", "index", next)
	_cached_index = next
	c.set_value("character", "confirmed", false)
	c.save(SAVE_PATH)
	return str(CHARACTERS[next]["name"])

static func select(index: int) -> void:
	var c := ConfigFile.new()
	_cached_index = clampi(index, 0, CHARACTERS.size() - 1)
	c.set_value("character", "index", _cached_index)
	c.set_value("character", "confirmed", false)
	c.save(SAVE_PATH)

static func current_name() -> String:
	return str(CHARACTERS[selected()]["name"])

static func _gear_mat(color: Color, metallic: float = 0.25, roughness: float = 0.65, emission: bool = false) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f_%s" % [color.to_html(false), metallic, roughness, str(emission)]
	if not _gear_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metallic
		m.roughness = roughness
		if emission:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 0.85
		_gear_mats[key] = m
	return _gear_mats[key]

static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

static func _add_box_part(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _attach_gear_root(skeleton: Skeleton3D, bone_name: String, root_name: String) -> BoneAttachment3D:
	if skeleton == null:
		return null
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return null
	var att := BoneAttachment3D.new()
	att.name = root_name
	att.bone_name = skeleton.get_bone_name(bone)
	skeleton.add_child(att)
	return att

## تطبيق المظهر والألوان والعتاد المضاف بالكود من مصدر واحد لكل من اللاعب البعيد والمعاينة 3D.
static func apply_appearance(model_root: Node3D, index: int) -> void:
	if model_root == null or not is_instance_valid(model_root):
		return
	var spec := info(index)
	var uniform: Color = spec.get("uniform", Color(0.32, 0.38, 0.25))
	var accent: Color = spec.get("accent", Color(0.18, 0.20, 0.16))
	var visor_col: Color = spec.get("visor", Color(0.20, 0.65, 0.90))
	var gear: Array = spec.get("gear", [])

	# إزالة أي عتاد سابق
	for old in model_root.find_children("CharacterGear_*", "BoneAttachment3D", true, false):
		old.queue_free()

	# تلوين خامات المجسم (نسخة مستقلة حتى لا يتأثر غيره من المجسمات)
	for node in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var src := mi.mesh.surface_get_material(s)
			if not (src is StandardMaterial3D):
				continue
			var rname := src.resource_name.to_lower()
			var mat := src.duplicate() as StandardMaterial3D
			if rname.contains("visor"):
				mat.albedo_color = visor_col
				mat.emission_enabled = true
				mat.emission = visor_col
				mat.emission_energy_multiplier = 0.7
			elif rname.contains("swat_black") or rname == "black":
				mat.albedo_color = accent
			elif rname.contains("swat"):
				mat.albedo_color = uniform
			elif rname.contains("brown") or rname.contains("grey"):
				mat.albedo_color = accent.lerp(uniform, 0.45)
			else:
				continue
			mi.set_surface_override_material(s, mat)

	var skeleton := _find_skeleton(model_root)
	if skeleton == null or gear.is_empty():
		return

	# مقياس عظام مجسمات Quaternius (soldier/swat) صغير (~0.01 لأن الهيكل مكبر ×100)
	var u := 0.01
	var armor_mat := _gear_mat(accent, 0.35, 0.55)
	var trim_mat := _gear_mat(uniform.lightened(0.18), 0.25, 0.6)
	var visor_mat := _gear_mat(visor_col, 0.6, 0.25, true)

	if gear.has("helmet") or gear.has("goggles"):
		var head_att := _attach_gear_root(skeleton, "Head", "CharacterGear_Head")
		if head_att != null:
			if gear.has("helmet"):
				_add_box_part(head_att, "HelmetTop", Vector3(0.28 * u, 0.14 * u, 0.30 * u), Vector3(0, 0.26 * u, 0), armor_mat)
				_add_box_part(head_att, "HelmetRim", Vector3(0.31 * u, 0.05 * u, 0.33 * u), Vector3(0, 0.20 * u, 0.01 * u), trim_mat)
			if gear.has("goggles"):
				_add_box_part(head_att, "Goggles", Vector3(0.23 * u, 0.07 * u, 0.09 * u), Vector3(0, 0.17 * u, 0.14 * u), visor_mat)

	if gear.has("vest") or gear.has("backpack") or gear.has("medpack") or gear.has("radio") or gear.has("neck_guard") or gear.has("scarf"):
		var chest_att := _attach_gear_root(skeleton, "Chest", "CharacterGear_Chest")
		if chest_att != null:
			if gear.has("vest"):
				_add_box_part(chest_att, "PlateFront", Vector3(0.34 * u, 0.34 * u, 0.08 * u), Vector3(0, 0.16 * u, 0.14 * u), armor_mat)
				_add_box_part(chest_att, "PlateBack", Vector3(0.34 * u, 0.34 * u, 0.08 * u), Vector3(0, 0.16 * u, -0.14 * u), armor_mat)
				_add_box_part(chest_att, "PouchRow", Vector3(0.28 * u, 0.09 * u, 0.06 * u), Vector3(0, 0.06 * u, 0.19 * u), trim_mat)
			if gear.has("neck_guard"):
				_add_box_part(chest_att, "Collar", Vector3(0.30 * u, 0.10 * u, 0.26 * u), Vector3(0, 0.36 * u, 0), armor_mat)
			if gear.has("scarf"):
				_add_box_part(chest_att, "Scarf", Vector3(0.30 * u, 0.10 * u, 0.28 * u), Vector3(0, 0.35 * u, 0.02 * u), trim_mat)
			if gear.has("backpack"):
				_add_box_part(chest_att, "Backpack", Vector3(0.30 * u, 0.36 * u, 0.16 * u), Vector3(0, 0.18 * u, -0.22 * u), armor_mat)
			if gear.has("medpack"):
				var white_mat := _gear_mat(Color(0.92, 0.94, 0.94), 0.1, 0.6)
				var red_mat := _gear_mat(Color(0.86, 0.16, 0.16), 0.1, 0.5)
				_add_box_part(chest_att, "MedPack", Vector3(0.28 * u, 0.30 * u, 0.15 * u), Vector3(0, 0.18 * u, -0.22 * u), white_mat)
				_add_box_part(chest_att, "CrossV", Vector3(0.05 * u, 0.16 * u, 0.02 * u), Vector3(0, 0.18 * u, -0.30 * u), red_mat)
				_add_box_part(chest_att, "CrossH", Vector3(0.16 * u, 0.05 * u, 0.02 * u), Vector3(0, 0.18 * u, -0.30 * u), red_mat)
			if gear.has("radio"):
				_add_box_part(chest_att, "RadioBox", Vector3(0.08 * u, 0.16 * u, 0.07 * u), Vector3(-0.16 * u, 0.24 * u, -0.18 * u), armor_mat)
				_add_box_part(chest_att, "Antenna", Vector3(0.015 * u, 0.28 * u, 0.015 * u), Vector3(-0.16 * u, 0.44 * u, -0.18 * u), visor_mat)

	if gear.has("shoulders"):
		for side in [["UpperArm.L", "L"], ["UpperArm.R", "R"]]:
			var arm_att := _attach_gear_root(skeleton, str(side[0]), "CharacterGear_Arm_%s" % str(side[1]))
			if arm_att != null:
				_add_box_part(arm_att, "Pauldron", Vector3(0.18 * u, 0.12 * u, 0.20 * u), Vector3(0, 0.04 * u, 0), armor_mat)

## ضبط وضع التكرار لكل حركات المجسم (الوقوف والمشي والجري والانحناء مستمرة).
static func configure_animations(anim_player: AnimationPlayer) -> void:
	if anim_player == null:
		return
	for raw_name in anim_player.get_animation_list():
		var anim := anim_player.get_animation(raw_name)
		if anim == null:
			continue
		var low := String(raw_name).to_lower()
		var is_oneshot := (
			low.contains("death")
			or low.contains("hitrec")
			or low.contains("hitreact")
			or low.contains("wave")
			or low.contains("interact")
			or low.contains("punch")
			or low.contains("kick")
			or low.contains("slash")
			or low.contains("stab")
			or low.contains("jump_land")
		)
		anim.loop_mode = Animation.LOOP_NONE if is_oneshot else Animation.LOOP_LINEAR

## مطابقة اسم الحركة المطلوبة مع أسماء الحركات الفعلية داخل soldier.glb وswat.glb.
static func find_clip(anim_player: AnimationPlayer, action: String) -> String:
	if anim_player == null:
		return ""
	var candidates: Array[String] = []
	match action.to_lower():
		"death":
			candidates = ["death"]
		"hit":
			candidates = ["hitrecieve", "hitreact"]
		"shoot":
			candidates = ["gun_shoot", "idle_gun_shoot", "shoot"]
		"run_shoot":
			candidates = ["run_shoot", "gun_shoot", "run"]
		"reload":
			# لا توجد حركة reload في مجسمات GLB الحالية
			candidates = ["idle_gun_pointing", "idle_gun", "idle"]
		"crouch":
			candidates = ["duck", "crouch", "idle_neutral", "idle_gun"]
		"jump":
			candidates = ["roll", "jump", "run"]
		"run":
			candidates = ["run", "walk"]
		"walk":
			candidates = ["walk", "run"]
		_:
			candidates = ["idle_gun", "idle"]
	var list := anim_player.get_animation_list()
	for target in candidates:
		for raw_name in list:
			var low := String(raw_name).to_lower()
			var short_name := low.get_slice("|", low.get_slice_count("|") - 1)
			if short_name == target:
				return String(raw_name)
	for target in candidates:
		for raw_name in list:
			if String(raw_name).to_lower().contains(target):
				return String(raw_name)
	return ""

## تركيب السلاح على يد المجسم باستخدام نفس القبضة في اللاعب البعيد والمعاينة 3D.
static func attach_weapon_to_model(model_root: Node3D, char_index: int, weapon_idx: int) -> Dictionary:
	var result := {"attachment": null, "holder": null, "gun": null, "muzzle": null}
	if model_root == null or not is_instance_valid(model_root):
		return result
	if weapon_idx < 0 or weapon_idx >= WeaponData.WEAPONS.size():
		return result
	var weapon_info: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var path := str(weapon_info.get("model", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return result
	var packed := ModelUtils.load_scene(path)
	if packed == null:
		return result
	var gun := packed.instantiate() as Node3D
	if gun == null:
		return result
	var box := ModelUtils.compute_local_aabb(gun)
	var desired_len := float(weapon_info.get("desired_len", 0.62))
	var size := desired_len / maxf(0.001, box.size.x)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(box.position.x + box.size.x, box.position.y + box.size.y * 0.55, box.position.z + box.size.z * 0.5)
	gun.add_child(muzzle)

	var skeleton := _find_skeleton(model_root)
	var bone := -1
	if skeleton != null:
		for bone_name in ["Wrist.R", "Wrist_R", "Hand.R", "Hand_R", "LowerArm.R", "LowerArm_R"]:
			bone = skeleton.find_bone(str(bone_name))
			if bone >= 0:
				break
	if skeleton == null or bone < 0:
		model_root.add_child(gun)
		gun.position = Vector3(0.28, 1.18, -0.22)
		gun.rotation_degrees = Vector3(0, 90, 0)
		gun.scale = Vector3.ONE * size
		result["holder"] = gun
		result["gun"] = gun
		result["muzzle"] = muzzle
		return result

	var holder := Node3D.new()
	holder.name = "CharacterWeapon_%d" % weapon_idx
	holder.transform = ModelUtils.grip_transform(BotClass.grip(base_model_key(char_index)), size)
	var attachment := BoneAttachment3D.new()
	attachment.name = "CharacterWeaponAttachment"
	attachment.bone_name = skeleton.get_bone_name(bone)
	skeleton.add_child(attachment)
	attachment.add_child(holder)
	holder.add_child(gun)
	result["attachment"] = attachment
	result["holder"] = holder
	result["gun"] = gun
	result["muzzle"] = muzzle
	return result
