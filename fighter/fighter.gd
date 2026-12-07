class_name Fighter
extends CharacterBody2D

signal health_changed(current: float, max_hp: float)
signal mana_changed(current: float, max_mp: float)
signal not_enough_mana(slot_name: String)
signal died(player_id: int)
signal state_changed(new_state: int)
signal status_changed(status: StringName, active: bool)   # HUD-д статусын дүрс харуулахад

enum State { IDLE, CASTING, STUNNED }

@export var player_id: int = 1
@export var speed: float = 300.0
@export var acceleration: float = 500.0
@export var friction: float = 1000.0
@export var max_health: float = 100.0
@export var max_mana: float = 100.0

# Тооноуд эцэслээгүй (balance хийгдээгүй), inspector-оос тохируулна
@export_group("Status")
@export var burn_damage: float = 2.0                # шатаж байх үед tick бүрийн damage
@export var burn_tick: float = 0.5
@export var shock_time: float = 1.0                 # чийгтэй байхад цахилгаан тусвал саажих хугацаа
@export var wet_lightning_multiplier: float = 1.5   # чийгтэй байхад цахилгааны damage үржвэр
@export var knockback_decay: float = 1200.0         # түлхэлт хэр хурдан сулрах

const SLOT_NAMES: Array[String] = ["style", "skill1", "skill2", "skill3", "mobility"]
const BUFFER_TIME: float = 0.15   # busy үед дарсан товчийг хэдэн секунд хадгалах
const MAX_KNOCKBACK: float = 900.0
const STUN_STATUSES: Array[StringName] = [&"stun", &"shock"]   # үйлдэл хийлгэхгүй статусууд

@onready var slots := {
	"style": $style,
	"skill1": $skill1,
	"skill2": $skill2,
	"skill3": $skill3,
	"mobility": $mobility,
}

var health: float = 0.0
var mana: float = 0.0
var alive: bool = true
var fighting: bool = false   # true үед л хөдөлнө, skill хийнэ, damage авна
var last_direction: Vector2 = Vector2.RIGHT
var move_input: Vector2 = Vector2.ZERO   # одоогийн хөдөлгөөний stick/товч (skill-үүд уншина)
var state: State = State.IDLE
var current_skill: BaseSkill = null
var statuses: Dictionary = {}   # {статус: дуусах цаг}

var _controller: FighterController
var _buffered_slot: String = ""
var _buffer_until: float = 0.0
var _move_velocity: Vector2 = Vector2.ZERO   # өөрийн хөдөлгөөн / lunge
var _knock: Vector2 = Vector2.ZERO           # цохилтоос авсан түлхэлт
var _burn_timer: float = 0.0
var _ready_at: Dictionary = {}               # {slot: cooldown дуусах цаг}

# Анимац нь заавал биш: node байхгүй эсвэл animation нь байхгүй бол алгасна
@onready var _anim_player: AnimationPlayer = get_node_or_null("AnimationPlayer")
@onready var _anim_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")
@onready var aim_indicator: AimIndicator = $AimIndicator
@onready var _body_visual: Node2D = $MeshInstance2D   # үсрэлтийн өндөрт дээш өргөгдөнө


func _ready() -> void:
	health = max_health
	mana = max_mana
	set_collision_mask_value(Elements.LAYER_WALL, true)   # чулуун хана биеийг хаана
	set_controller(_find_or_create_controller())


# ---------------- Controller ----------------

func _find_or_create_controller() -> FighterController:
	for child in get_children():
		if child is FighterController:
			return child
	var controller := PlayerController.new()
	controller.name = "PlayerController"
	return controller


# Input-ийн эх сурвалжийг сольж болно (PlayerController, NetworkController, AI...)
func set_controller(new_controller: FighterController) -> void:
	if _controller and _controller != new_controller:
		_controller.slot_pressed.disconnect(try_cast)
		_controller.slot_released.disconnect(_on_slot_released)
		if _controller.get_parent() == self:   # зөвхөн өөрийнхөө үүсгэснийг устгана
			_controller.queue_free()

	_controller = new_controller
	if not _controller.is_inside_tree():
		add_child(_controller)
	if _controller is PlayerController:
		(_controller as PlayerController).setup(player_id)

	if not _controller.slot_pressed.is_connected(try_cast):
		_controller.slot_pressed.connect(try_cast)
		_controller.slot_released.connect(_on_slot_released)


# ---------------- Loadout ----------------

# loadout: {"style": "res://...tscn", "skill1": "res://...tscn", ...}
func equip_loadout(loadout: Dictionary) -> void:
	for slot_name in loadout:
		equip(slot_name, load(loadout[slot_name]))


func equip(slot_name: String, scene: PackedScene) -> void:
	var slot: Node2D = slots[slot_name]
	for old in slot.get_children():
		old.queue_free()

	var skill := scene.instantiate()
	skill.caster = self
	slot.add_child(skill)


func get_skill(slot_name: String) -> BaseSkill:
	var slot: Node2D = slots[slot_name]
	if slot.get_child_count() == 0:
		return null
	return slot.get_child(0) as BaseSkill


# ---------------- Aim ----------------

# Шид явж байх үед чиглэл удирдахад (Water Cannon, Lightning Bolt, Surf...):
# aim joystick -> хөдөлгөөний чиглэл -> сүүлийн чиглэл
func aim_direction() -> Vector2:
	var steer := steer_input()
	return steer if steer != Vector2.ZERO else last_direction


# Шид явж байх үед чиглэл тохируулах оролт: aim joystick, үгүй бол хөдөлгөөний stick.
# Оролт байхгүй бол ZERO (skill өөрийн чиглэлээ хадгална).
func steer_input() -> Vector2:
	var aim := _controller.get_aim()
	if aim.length() > 0.1:
		return aim.normalized()
	return move_input.normalized()


# ---------------- Cast ----------------

# Controller-оос slot_pressed ирэхэд дуудагдана.
# Шалгалт: тулаан явж байна уу -> state чөлөөтэй юу -> cooldown -> mana
func try_cast(slot_name: String) -> void:
	if not fighting or not alive:
		return
	if state == State.STUNNED:
		return
	var skill := get_skill(slot_name)
	if skill == null:
		return

	# Өөр шид ажиллаж байгаа үед: Fighter зөвхөн шалгана, ажиллагааг skill өөрөө шийднэ
	if state == State.CASTING:
		var running := current_skill
		if not is_instance_valid(running):
			_set_state(State.IDLE)
		elif skill == running:
			# Ажиллаж буй шидийн товчийг дахин дарвал цуцлагдана (Water Cannon, Water Surf)
			if running.repress_cancels:
				_end_current_skill()
			return
		elif running.interruptible:
			# Өөр шид орж ирвэл таслана. Шинэ шид хийгдэх боломжгүй бол таслахгүй.
			if cooldown_left(slot_name) > 0.0 or mana < skill.mana_spend \
					or not skill.can_use(aim_direction()):
				return
			_end_current_skill()
		else:
			_buffer(slot_name)
			return

	if cooldown_left(slot_name) > 0.0:
		return
	var direction := aim_direction()
	if not skill.can_use(direction):   # skill-ийн өөрийн нөхцөл: хийгдэхгүй бол mana хасагдахгүй
		return
	if not spend_mana(skill.mana_spend):
		not_enough_mana.emit(slot_name)
		return

	_ready_at[slot_name] = _now() + skill.cooldown
	current_skill = skill
	var anim: StringName = skill.anim_name
	_play_anim(anim if anim != &"" else StringName("cast_" + slot_name))

	skill.holding = true
	skill.use(direction)   # skill өөрийн кодоо өөрөө ажиллуулна

	# Шууд дууссан skill (жишээ нь fireball) CASTING болохгүй
	if not skill.busy:
		current_skill = null
		return

	_set_state(State.CASTING)
	await skill.finished
	if current_skill != skill:   # тасалдсан (stun, үхсэн) эсвэл reset хийгдсэн
		return
	current_skill = null
	_set_state(State.IDLE)
	_run_buffer()


# Slot-ийн cooldown-д хэдэн секунд үлдсэн (0 = бэлэн). HUD-д ч ашиглаж болно.
func cooldown_left(slot_name: String) -> float:
	return maxf(_ready_at.get(slot_name, 0.0) - _now(), 0.0)


func _on_slot_released(slot_name: String) -> void:
	var skill := get_skill(slot_name)
	if skill:
		skill.holding = false
		if skill.busy:
			skill.release(aim_direction())


# Ажиллаж байгаа skill-ийг цуцлаад Fighter-ийг чөлөөлнө (дахин дарах, өөр шид орж ирэх үед)
func _end_current_skill() -> void:
	_interrupt_skill()
	_set_state(State.IDLE)


# Явж байгаа skill-ийг тасалж, buffer-ийг цэвэрлэнэ
func _interrupt_skill() -> void:
	var skill := current_skill
	current_skill = null
	_buffered_slot = ""
	if skill and is_instance_valid(skill):
		skill.holding = false
		skill.cancel()


func _buffer(slot_name: String) -> void:
	if state == State.CASTING:
		_buffered_slot = slot_name
		_buffer_until = _now() + BUFFER_TIME


func _run_buffer() -> void:
	if _buffered_slot.is_empty():
		return
	var slot := _buffered_slot
	_buffered_slot = ""
	if _now() <= _buffer_until:
		try_cast(slot)


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


# ---------------- Hit / HP / MP ----------------

# Бүх цохилт эндээр орно: damage, түлхэлт, статус, элементийн урвал.
#   body.take_hit(20.0, &"fire", caster, 0.0, {&"burning": 2.0})
# knockback = түлхэх хүч. Чиглэл: knockback_dir өгсөн бол тэр, үгүй бол source-оос холдох.
# incoming = {статус: хугацаа}
func take_hit(damage: float, element: StringName = &"", source: Node2D = null,
		knockback: float = 0.0, incoming: Dictionary = {},
		knockback_dir: Vector2 = Vector2.ZERO) -> void:
	if not alive or not fighting:
		return

	var effects := incoming.duplicate()

	# Элемент ба статусын урвал
	if element == &"lightning" and has_status(&"wet"):
		damage *= wet_lightning_multiplier   # ус цахилгаан дамжуулна
		effects[&"shock"] = maxf(effects.get(&"shock", 0.0), shock_time)
	elif element == &"fire" and has_status(&"wet"):
		_remove_status(&"wet")               # гал унтарч, ус ууршина
		effects.erase(&"burning")

	if knockback > 0.0:
		var push := knockback_dir.normalized()
		if push == Vector2.ZERO and is_instance_valid(source):
			push = (global_position - source.global_position).normalized()
		_knock = (_knock + push * knockback).limit_length(MAX_KNOCKBACK)

	if damage > 0.0:
		_apply_damage(damage)
	if not alive:
		return

	for status in effects:
		apply_status(status, effects[status])


# Хуучин код болон энгийн damage-д зориулсан товч хэлбэр
func take_damage(amount: float) -> void:
	take_hit(amount)


func _apply_damage(amount: float) -> void:
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_die()


# Mana хангалттай бол хасаад true, дутуу бол юу ч хийхгүй false буцаана
func spend_mana(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if mana < amount:
		return false
	mana -= amount
	mana_changed.emit(mana, max_mana)
	return true


func restore_mana(amount: float) -> void:
	mana = minf(mana + amount, max_mana)
	mana_changed.emit(mana, max_mana)


# ---------------- Статус ----------------

func has_status(status: StringName) -> bool:
	return statuses.has(status)


# Дахин хэрэглэвэл хугацаа нь сунгагдана (урт нь ялна)
func apply_status(status: StringName, duration: float) -> void:
	if not alive or duration <= 0.0:
		return

	if status == &"wet":
		_remove_status(&"burning")   # чийгтэй болбол гал унтарна

	var was_active := has_status(status)
	statuses[status] = maxf(statuses.get(status, 0.0), _now() + duration)
	if not was_active:
		status_changed.emit(status, true)
		if status == &"burning":
			_burn_timer = burn_tick

	if status in STUN_STATUSES:
		_enter_stun()


func _remove_status(status: StringName) -> void:
	if statuses.erase(status):
		status_changed.emit(status, false)


func _clear_statuses() -> void:
	for status in statuses.keys():
		_remove_status(status)


func _is_stunned() -> bool:
	for status in STUN_STATUSES:
		if has_status(status):
			return true
	return false


func _enter_stun() -> void:
	_interrupt_skill()
	_set_state(State.STUNNED)
	_play_anim(&"stun")


func _update_statuses(delta: float) -> void:
	if statuses.is_empty():
		return

	var now := _now()
	for status in statuses.keys():
		if now >= statuses[status]:
			_remove_status(status)

	if has_status(&"burning"):
		_burn_timer -= delta
		if _burn_timer <= 0.0:
			_burn_timer = burn_tick
			_apply_damage(burn_damage)
			if not alive:
				return

	if state == State.STUNNED and not _is_stunned():
		_set_state(State.IDLE)


# ---------------- Mobility туслахууд ----------------

# Агшин зуурын шилжилт (Lightning Shift). Хурд, түлхэлтийг тэглэнэ.
func teleport_to(pos: Vector2) -> void:
	global_position = pos
	velocity = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	_knock = Vector2.ZERO


# Үсрэлтийн өндөр (px). Зөвхөн дүрслэл: биеийн visual дээш гарна, collision газарт үлдэнэ.
func set_air_height(height: float) -> void:
	_body_visual.position.y = -height / scale.y


# ---------------- Үхэх / Reset ----------------

func _die() -> void:
	alive = false
	fighting = false
	velocity = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	_knock = Vector2.ZERO
	move_input = Vector2.ZERO
	modulate.a = 0.35

	_interrupt_skill()
	_clear_statuses()
	_set_state(State.IDLE)
	set_air_height(0.0)

	_play_anim(&"die")
	died.emit(player_id)


func reset_for_match(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	velocity = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	_knock = Vector2.ZERO
	move_input = Vector2.ZERO
	health = max_health
	mana = max_mana
	alive = true
	fighting = false
	modulate.a = 1.0
	last_direction = Vector2.RIGHT if player_id == 1 else Vector2.LEFT
	current_skill = null
	_buffered_slot = ""
	_ready_at.clear()
	_clear_statuses()
	_set_state(State.IDLE)
	set_air_height(0.0)
	for slot_name in slots:
		var skill := get_skill(slot_name)
		if skill:
			skill.reset_state()
	_play_anim(&"idle")
	health_changed.emit(health, max_health)
	mana_changed.emit(mana, max_mana)


# ---------------- Movement ----------------

func _physics_process(delta: float) -> void:
	update_aim()
	move_input = _controller.get_move() if (fighting and alive) else Vector2.ZERO

	if not fighting:
		_knock = Vector2.ZERO
		_move_velocity = Vector2.ZERO
		velocity = Vector2.ZERO
		move_and_slide()
		return

	_knock = _knock.move_toward(Vector2.ZERO, knockback_decay * delta)

	_update_statuses(delta)
	if not fighting:   # шатаж үхсэн бол
		return

	# Товч барьж байх үед skill-д кадр бүр мэдэгдэнэ (channel, charge)
	if state == State.CASTING and is_instance_valid(current_skill) and current_skill.holding:
		current_skill.hold(delta)

	if state == State.STUNNED:
		_move_velocity = _move_velocity.move_toward(Vector2.ZERO, friction * delta)
	elif state == State.CASTING and is_instance_valid(current_skill) and current_skill.locks_movement:
		_move_velocity = current_skill.lunge_velocity   # cast хийж байхдаа skill-ийн lunge
	else:
		if move_input != Vector2.ZERO:
			last_direction = move_input.normalized()
			_move_velocity = _move_velocity.move_toward(move_input * speed, acceleration * delta)
		else:
			_move_velocity = _move_velocity.move_toward(Vector2.ZERO, friction * delta)

		if state == State.IDLE:
			_play_anim(&"run" if move_input != Vector2.ZERO else &"idle")

	velocity = _move_velocity + _knock
	move_and_slide()


# ---------------- Helpers ----------------

func _play_anim(anim: StringName) -> void:
	if _anim_player and _anim_player.has_animation(anim):
		if _anim_player.current_animation != anim or not _anim_player.is_playing():
			_anim_player.play(anim)
	elif _anim_sprite and _anim_sprite.sprite_frames \
			and _anim_sprite.sprite_frames.has_animation(anim):
		if _anim_sprite.animation != anim or not _anim_sprite.is_playing():
			_anim_sprite.play(anim)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func update_aim() -> void:
	if not fighting or not alive:
		aim_indicator.hide_aim()
		return

	if state == State.STUNNED:
		aim_indicator.hide_aim()
		return

	if not is_instance_valid(_controller):
		aim_indicator.hide_aim()
		return

	aim_indicator.show_aim(_controller.get_aim())
