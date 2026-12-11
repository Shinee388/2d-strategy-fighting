extends BaseSkill

enum RockState {
	SHIELD,
	PROJECTILE
}

@export_group("Shield")
@export var spawn_offset: float = 80.0
@export var stone_radius: float = 35.0
@export var duration: float = 15.0
@export var durability: float = 60.0
@export var wall_height: float = 35.0

@export_group("Push")
@export var push_range: float = 115.0
@export var push_speed: float = 550.0
@export var push_duration: float = 0.8
@export var push_cooldown: float = 5.0
@export var damage: float = 25.0
@export var knockback: float = 250.0

var active_stone: BaseSkill
var rock_state := RockState.SHIELD

var direction := Vector2.RIGHT
var health: float
var _age: float = 0.0
var _push_age: float = 0.0
var _ending: bool = false

@onready var wall: StaticBody2D = $wall

@onready var wall_shape: CollisionPolygon2D = $wall/CollisionPolygon2D

@onready var hitbox: CollisionPolygon2D = $hitbox

@onready var visual: Node2D = $Node2D



func _init() -> void:
	element = &"earth"
	kind = &"wall"

	cooldown = 0.35
	mana_spend = 20.0

	locks_movement = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	hitbox.disabled = true
	if not is_projectile:
		wall.collision_layer = 0
		wall_shape.disabled = true
		hitbox.disabled = true
		go_dormant()
		return

	health = durability

	rock_state = RockState.SHIELD

	_enable_wall(true)

	var target_scale := visual.scale
	visual.scale = Vector2.ZERO

	var tween := create_tween()
	tween.tween_property(
		visual,
		"scale",
		target_scale,
		0.18
	)


# ---------------- Casting ----------------

func has_stone() -> bool:
	return is_instance_valid(active_stone) \
		and not active_stone.get("_ending")


func can_use(dir: Vector2) -> bool:
	if dir.is_zero_approx():
		return false

	if has_stone():
		if active_stone.get("rock_state") != RockState.SHIELD:
			return false

		return caster.global_position.distance_to(
			active_stone.global_position
		) <= push_range

	var pos: Vector2 = caster.global_position \
		+ dir.normalized() * spawn_offset

	if not arena_bounds().grow(-stone_radius).has_point(pos):
		return false

	return _bodies_at(pos).is_empty()


func use(dir: Vector2) -> void:
	dir = dir.normalized()

	if has_stone():
		active_stone.call("push", dir)
		return

	active_stone = spawn_copy(dir, spawn_offset)


# Хоёр дахь cast үнэгүй
func cast_mana() -> float:
	if has_stone():
		return 0.0

	return mana_spend


func cast_cooldown() -> float:
	if has_stone():
		return push_cooldown

	return cooldown


# ---------------- Stone state ----------------

func push(dir: Vector2) -> void:
	if rock_state != RockState.SHIELD or _ending:
		return

	rock_state = RockState.PROJECTILE
	kind = &"projectile"

	direction = dir.normalized()
	_push_age = 0.0

	_enable_wall(false)


func _enable_wall(enabled: bool) -> void:
	wall.set_deferred(
		"collision_layer",
		1 << (Elements.LAYER_WALL - 1) if enabled else 0
	)

	wall_shape.set_deferred("disabled", not enabled)


func _physics_process(delta: float) -> void:
	if not is_projectile or _ending:
		return

	_age += delta

	if _age >= duration:
		destroy()
		return

	if rock_state == RockState.PROJECTILE:
		_move_projectile(delta)


func _move_projectile(delta: float) -> void:
	_push_age += delta

	var next_pos := global_position \
		+ direction * push_speed * delta

	if not arena_bounds().grow(-stone_radius).has_point(next_pos):
		destroy()
		return

	for body in _bodies_at(next_pos):
		if body == caster or body == wall:
			continue

		if body is Fighter:
			body.take_hit(
				damage,
				&"earth",
				caster,
				knockback,
				{},
				direction
			)

		destroy()
		return

	global_position = next_pos

	if _push_age >= push_duration:
		destroy()


func _bodies_at(pos: Vector2) -> Array:
	var shape := CircleShape2D.new()
	shape.radius = stone_radius

	var query := PhysicsShapeQueryParameters2D.new()

	query.shape = shape
	query.transform = Transform2D(0.0, pos)

	query.collision_mask = \
		1 | (1 << (Elements.LAYER_WALL - 1))

	query.collide_with_bodies = true
	query.collide_with_areas = false

	query.exclude = [
		caster.get_rid(),
		wall.get_rid()
	]

	var bodies: Array = []

	for hit in get_world_2d().direct_space_state \
			.intersect_shape(query, 16):

		bodies.append(hit["collider"])

	return bodies


# ---------------- Damage ----------------

func take_hit(
	amount: float,
	_element: StringName = &"",
	_source: Node2D = null,
	_knockback: float = 0.0,
	_statuses: Dictionary = {},
	_direction: Vector2 = Vector2.ZERO
) -> void:

	if _ending:
		return

	health -= amount

	if health <= 0.0:
		destroy()


func destroy() -> void:
	if _ending:
		return

	_ending = true

	_enable_wall(false)

	var tween := create_tween()

	tween.set_parallel(true)

	tween.tween_property(
		visual,
		"scale",
		Vector2.ZERO,
		0.15
	)

	tween.tween_property(
		visual,
		"modulate:a",
		0.0,
		0.15
	)

	tween.chain().tween_callback(queue_free)


func reset_state() -> void:
	if has_stone():
		active_stone.queue_free()

	active_stone = null

	super.reset_state()
