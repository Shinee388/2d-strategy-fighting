class_name FighterController
extends Node
# Fighter-ийн input-ийн эх сурвалж. Fighter зөвхөн энэ интерфейсийг мэднэ.
# Үүнийг өвлөж PlayerController, AIController, DummyController гэх мэтийг хийнэ.

signal slot_pressed(slot: String)    # "style", "skill1", "skill2", "skill3", "mobility"
signal slot_released(slot: String)


func get_move() -> Vector2:
	return Vector2.ZERO
