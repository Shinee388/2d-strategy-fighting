class_name Fighter
extends CharacterBody2D

signal health_changed(current: float, max_hp: float)
signal mana_changed(current: float, max_mp: float)
signal not_enough_mana(slot_name: String)
signal died(player_id: int)
signal state_changed(new_state: int)

enum State { IDLE, CASTING }   # дараа нь STUNNED гэх мэт нэмнэ

@export var player_id: int = 1
@export var speed: float = 300.0
@export var acceleration: float = 500.0
@export var friction: float = 1000.0
@export var max_health: float = 100.0
@export var max_mana: float = 100.0

const SLOT_NAMES: Array[String] = ["style", "skill1", "skill2", "skill3", "mobility"]
const BUFFER_TIME: float = 0.15   # busy үед дарсан товчийг хэдэн секунд хадгалах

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
var state: State = State.IDLE
var current_skill: BaseSkill = null

var _controller: FighterController
var _buffered_slot: String = ""
var _buffer_until: float = 0.0

# Анимац нь заавал биш: node байхгүй эсвэл animation нь байхгүй бол алгасна
@onready var _anim_player: AnimationPlayer = get_node_or_null("AnimationPlayer")
@onready var _anim_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")


func _ready() -> void:
	health = max_health
	mana = max_mana
	set_controller(_find_or_create_controller())


# ---------------- Controller ----------------

func _find_or_create_controller() -> FighterController:
	for child in get_children():
		if child is FighterController:
			return child
	var controller := PlayerController.new()
	controller.name = "PlayerController"
	return controller


# Input-ийн эх сурвалжийг сольж болно (PlayerController, AIController...)
func set_controller(new_controller: FighterController) -> void:
	if _controller and _controller != new_controller:
		_controller.slot_pressed.disconnect(try_cast)
		_controller.slot_released.disconnect(_on_slot_released)
		_controller.queue_free()

	_controller = new_controller
	if _controller.get_parent() != self:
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


# ---------------- Cast ----------------

# Controller-оос slot_pressed ирэхэд дуудагдана.
# Шалгалт: тулаан явж байна уу -> state чөлөөтэй юу -> cooldown -> mana
func try_cast(slot_name: String) -> void:
	if not fighting or not alive:
		return
	if state != State.IDLE:
		_buffer(slot_name)
		return

	var skill := get_skill(slot_name)
	if skill == null or not skill.can_use():
		return
	if not spend_mana(skill.mana_spend):
		not_enough_mana.emit(slot_name)
		return

	current_skill = skill
	var anim: StringName = skill.anim_name
	_play_anim(anim if anim != &"" else StringName("cast_" + slot_name))

	skill.use(last_direction)   # skill өөрийн кодоо өөрөө ажиллуулна

	# Шууд дууссан skill (жишээ нь fireball) CASTING болохгүй
	if not skill.busy:
		current_skill = null
		return

	_set_state(State.CASTING)
	await skill.finished
	if current_skill != skill:   # үхсэн эсвэл reset хийгдсэн
		return
	current_skill = null
	_set_state(State.IDLE)
	_run_buffer()


func _on_slot_released(slot_name: String) -> void:
	var skill := get_skill(slot_name)
	if skill and skill.busy:
		skill.release(last_direction)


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


# ---------------- HP / MP ----------------

func take_damage(amount: float) -> void:
	if not alive or not fighting:
		return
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


func _die() -> void:
	alive = false
	fighting = false
	velocity = Vector2.ZERO
	modulate.a = 0.35
	_buffered_slot = ""

	var skill := current_skill
	current_skill = null
	_set_state(State.IDLE)
	if skill and is_instance_valid(skill):
		skill.cancel()

	_play_anim(&"die")
	died.emit(player_id)


func reset_for_match(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	velocity = Vector2.ZERO
	health = max_health
	mana = max_mana
	alive = true
	fighting = false
	modulate.a = 1.0
	last_direction = Vector2.RIGHT if player_id == 1 else Vector2.LEFT
	current_skill = null
	_buffered_slot = ""
	_set_state(State.IDLE)
	for slot_name in slots:
		var skill := get_skill(slot_name)
		if skill:
			skill.reset_state()
	_play_anim(&"idle")
	health_changed.emit(health, max_health)
	mana_changed.emit(mana, max_mana)


# ---------------- Movement ----------------

func _physics_process(delta: float) -> void:
	if not fighting:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# Cast хийж байхдаа хөдөлгөөнийг skill-ийн lunge удирдана
	if state == State.CASTING and is_instance_valid(current_skill) and current_skill.locks_movement:
		velocity = current_skill.lunge_velocity
		move_and_slide()
		return

	var input_dir := _controller.get_move()
	if input_dir != Vector2.ZERO:
		last_direction = input_dir.normalized()
		velocity = velocity.move_toward(input_dir * speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	if state == State.IDLE:
		_play_anim(&"run" if input_dir != Vector2.ZERO else &"idle")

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
