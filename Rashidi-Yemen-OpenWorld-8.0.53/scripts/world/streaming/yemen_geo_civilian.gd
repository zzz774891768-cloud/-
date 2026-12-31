extends "res://scripts/npc/civilian.gd"
## مشاة خاصة بوضع الاستكشاف؛ تستخدم مجسمات وحركات السكان الموجودة.
func _process(delta: float) -> void:
	if is_inside_tree():
		tick(delta)
