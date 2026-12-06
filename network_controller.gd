class_name NetworkController
extends FighterController
# Утаснаас ирсэн input. PhoneServer мессежийг handle()-д дамжуулна.
# Fighter-д ердийн PlayerController-тэй яг адилхан харагдана.

const SLOTS: Array[String] = ["style", "skill1", "skill2", "skill3", "mobility"]

var connected: bool = false

var _move: Vector2 = Vector2.ZERO
var _aims: Dictionary = {}      # {slot: Vector2} одоо чиглүүлж байгаа товчнууд
var _aim_slot: String = ""      # хамгийн сүүлд чиглүүлсэн slot
var _held: Dictionary = {}      # {slot: true} дарагдсан байгаа товчнууд


func get_move() -> Vector2:
	return _move


# Зөвхөн чиглүүлж байх хугацаанд тэг биш. Харвасны дараа (r), цуцлахад (c) арилна.
func get_aim() -> Vector2:
	return _aims.get(_aim_slot, Vector2.ZERO)


# Мессеж:  m = хөдөлгөөн, a = чиглэл, p = товч дарсан, r = товч суллсан, c = цуцалсан
func handle(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"m":
			_move = _vec(msg)
		"a":
			var slot := str(msg.get("s", ""))
			if slot in SLOTS:
				_set_aim(slot, _vec(msg))
		"p":
			var slot := str(msg.get("s", ""))
			if slot in SLOTS:
				if msg.has("x"):
					_set_aim(slot, _vec(msg))   # дарах мөчид чиглэл нь хамт ирнэ
				_held[slot] = true
				slot_pressed.emit(slot)
		"r":
			var slot := str(msg.get("s", ""))
			if slot in SLOTS:
				if _held.has(slot):
					_held.erase(slot)
					slot_released.emit(slot)
				_clear_aim(slot)   # харвасны дараа сум алга болно
		"c":
			var slot := str(msg.get("s", ""))
			if slot in SLOTS:
				_clear_aim(slot)   # цуцлахад юу ч харваагүй, сум алга болно


# Утас салахад тоглогч түгжигдэж үлдэхгүй
func release_all() -> void:
	_move = Vector2.ZERO
	_aims.clear()
	_aim_slot = ""
	for slot in _held.keys():
		slot_released.emit(slot)
	_held.clear()


func _set_aim(slot: String, value: Vector2) -> void:
	_aims[slot] = value
	_aim_slot = slot


func _clear_aim(slot: String) -> void:
	_aims.erase(slot)
	if _aim_slot == slot:
		_aim_slot = ""
		for other in _aims:   # өөр товч чиглүүлж байвал түүнийг сумаар үзүүлнэ
			_aim_slot = other


func _vec(msg: Dictionary) -> Vector2:
	return Vector2(float(msg.get("x", 0.0)), float(msg.get("y", 0.0))).limit_length(1.0)
