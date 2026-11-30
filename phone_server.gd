class_name NetworkController
extends FighterController
# Утаснаас ирсэн input. PhoneServer мессежийг handle()-д дамжуулна.
# Fighter-д ердийн PlayerController-тэй яг адилхан харагдана.

const SLOTS: Array[String] = ["style", "skill1", "skill2", "skill3", "mobility"]

var connected: bool = false

var _move: Vector2 = Vector2.ZERO
var _aim: Vector2 = Vector2.ZERO
var _held: Dictionary = {}   # {slot: true} дарагдсан байгаа товчнууд


func get_move() -> Vector2:
	return _move


func get_aim() -> Vector2:
	return _aim


# Мессеж:  m = хөдөлгөөн, a = чиглэл, p = товч дарсан, r = товч суллсан
func handle(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"m":
			_move = _vec(msg)
		"a":
			_aim = _vec(msg)
		"p":
			var slot := str(msg.get("s", ""))
			if slot in SLOTS:
				if msg.has("x"):
					_aim = _vec(msg)   # дарах мөчид чиглэл нь хамт ирнэ
				_held[slot] = true
				slot_pressed.emit(slot)
		"r":
			var slot := str(msg.get("s", ""))
			if slot in SLOTS and _held.has(slot):
				_held.erase(slot)
				slot_released.emit(slot)


# Утас салахад тоглогч түгжигдэж үлдэхгүй
func release_all() -> void:
	_move = Vector2.ZERO
	_aim = Vector2.ZERO
	for slot in _held.keys():
		slot_released.emit(slot)
	_held.clear()


func _vec(msg: Dictionary) -> Vector2:
	return Vector2(float(msg.get("x", 0.0)), float(msg.get("y", 0.0))).limit_length(1.0)
	
