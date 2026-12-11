extends BaseSkill

@export_group("Movement")
@export var ride_speed: float = 480.0
@export var duration: float = 4.0
@export var max_height: float = 25.0
@export var turn_speed_deg: float = 720.0

@export_group("Trail")
@export var trail_spacing: float = 45.0
@export var trail_offset: float = 85.0
@export var trail_duration: float = 20.0
@export var trail_wall_height: float = 15.0
var _ride_id: int = 0

@onready var visual: Node2D = $visual
@onready var trail: StaticBody2D = $trail


func _init() -> void:
	element = &"earth"

	cooldown = 5.0
	mana_spend = 20.0

	locks_movement = true
	interruptible = true
	repress_cancels = true


func _ready() -> void:
	go_dormant()

	$hitbox.disabled = true

	trail.hide()
	trail.collision_layer = 0
	trail.collision_mask = 0

	trail.get_node(
		"CollisionPolygon2D"
	).disabled = true

func use(dir: Vector2) -> void:
	_ride_id += 1
	var ride_id := _ride_id

	busy = true

	var heading: Vector2 = caster.move_input.normalized()

	if heading.is_zero_approx():
		heading = caster.last_direction.normalized()

	var elapsed := 0.0
	var travelled := 0.0

	var last_pos: Vector2 = caster.global_position

	var pending: Array[Dictionary] = [
		{
			"pos": last_pos,
			"dir": heading
		}
	]

	global_rotation = heading.angle()

	show()
	trail.hide()

	while busy and elapsed < duration:
		if ride_id != _ride_id:
			return

		var delta := get_physics_process_delta_time()
		elapsed += delta

		# Movement joystick-оор чиглэл удирдана
		var want: Vector2 = caster.move_input.normalized()

		if not want.is_zero_approx():
			var step := deg_to_rad(turn_speed_deg) * delta

			heading = heading.rotated(
				clampf(
					angle_difference(
						heading.angle(),
						want.angle()
					),
					-step,
					step
				)
			)

		global_rotation = heading.angle()

		var progress := clampf(
			elapsed / duration,
			0.0, 1.0
		)

		var height := sin(progress * PI) * max_height

		caster.set_air_height(height)

		lunge_velocity = heading * ride_speed

		await get_tree().physics_frame

		if not busy or ride_id != _ride_id:
			return

		var pos: Vector2 = caster.global_position
		var distance := last_pos.distance_to(pos)

		# Бодитоор явсан замыг хадгална
		if distance > 0.001:
			var segment_dir := (pos - last_pos).normalized()

			travelled += distance

			while travelled >= trail_spacing:
				travelled -= trail_spacing

				pending.append({
					"pos": pos - segment_dir * travelled,
					"dir": segment_dir
				})

		last_pos = pos

		# Fighter хангалттай холдсон үед чулуу үлдээнэ
		while not pending.is_empty():
			var point: Vector2 = pending[0]["pos"]

			if point.distance_to(pos) < trail_offset:
				break

			var data: Dictionary = pending.pop_front()

			_drop_stone(
				data["pos"],
				data["dir"]
			)

		if _hit_wall(heading):
			break

	_end()
	busy = false

# ---------------- Trail ----------------

func _drop_stone(
	pos: Vector2,
	dir: Vector2
) -> void:

	if not arena_bounds().grow(-40.0).has_point(pos):
		return

	if not _position_clear(pos):
		return

	var stone := trail.duplicate() as StaticBody2D

	stone.add_to_group("projectiles")

	stone.set("wall_height", trail_wall_height)

	container(&"ArenaEffects").add_child(stone)

	stone.global_scale = Vector2.ONE
	stone.global_rotation = dir.angle()

	# Одоогийн trail polygon-ийн төвийн зөрүү
	var center := Vector2(-7, 30)

	stone.global_position = \
		pos - center.rotated(dir.angle())

	stone.show()

	stone.set_collision_layer_value(
		Elements.LAYER_WALL,
		true
	)

	stone.get_node(
		"CollisionPolygon2D"
	).set_deferred("disabled", false)

	var timer := Timer.new()

	timer.one_shot = true

	stone.add_child(timer)

	timer.timeout.connect(stone.queue_free)

	timer.start(trail_duration)


func _position_clear(pos: Vector2) -> bool:
	var shape := CircleShape2D.new()
	shape.radius = 40.0

	var query := PhysicsShapeQueryParameters2D.new()

	query.shape = shape
	query.transform = Transform2D(0.0, pos)
	query.collision_mask = 1

	query.collide_with_bodies = true
	query.collide_with_areas = false

	# Өөрийн Fighter болон өрсөлдөгч дээр
	# хана үүсгэхгүй
	return get_world_2d().direct_space_state \
		.intersect_shape(query).is_empty()


# ---------------- Movement ----------------

func _hit_wall(dir: Vector2) -> bool:
	for i in caster.get_slide_collision_count():
		var collision: KinematicCollision2D = \
			caster.get_slide_collision(i)

		if collision.get_normal().dot(dir) < -0.5:
			return true

	return false


func _end() -> void:
	lunge_velocity = Vector2.ZERO

	if is_instance_valid(caster):
		caster.set_air_height(0.0)

	hide()


func cancel() -> void:
	_ride_id += 1

	_end()

	super.cancel()


func reset_state() -> void:
	_ride_id += 1

	_end()

	super.reset_state()
