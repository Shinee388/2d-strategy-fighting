class_name PlayerController
extends FighterController
# Keyboard-оор тоглогчийн input уншина (InputSetup дээрх товчнууд).

const SLOTS: Array[String] = ["style", "skill1", "skill2", "skill3", "mobility"]

var player_id: int = 1

var _move_actions: Array[StringName] = []
var _slot_actions: Dictionary = {}  # {slot: action}


func setup(id: int) -> void:
	player_id = id
	_move_actions = [
		InputSetup.action(id, "left"),
		InputSetup.action(id, "right"),
		InputSetup.action(id, "up"),
		InputSetup.action(id, "down"),
	]
	_slot_actions.clear()
	for slot in SLOTS:
		_slot_actions[slot] = InputSetup.action(id, slot)


func get_move() -> Vector2:
	if _move_actions.is_empty():
		return Vector2.ZERO
	return Input.get_vector(_move_actions[0], _move_actions[1], _move_actions[2], _move_actions[3])


func _unhandled_input(event: InputEvent) -> void:
	for slot in _slot_actions:
		var action: StringName = _slot_actions[slot]
		if event.is_action_pressed(action):   # echo-г автоматаар тооцохгүй
			slot_pressed.emit(slot)
			return
		if event.is_action_released(action):
			slot_released.emit(slot)
			return
