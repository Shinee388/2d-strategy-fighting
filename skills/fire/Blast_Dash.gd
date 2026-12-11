
extends BaseSkill

const FIRE_ZONE := preload("res://skills/fire/fire_zone.tscn")
const LOOKAHEAD: float = 24.0

@export_group("Movement")
@export var jump_distance: float = 260.0
@export var jump_duration: float = 0.45
@export var max_jump_height: float = 40.0

@export_group("Attack")
@export var damage: float = 15.0
@export var burn_time: float = 2.0
@export var attack_duration: float = 0.3
@export var knockback: float = 100.0

@export_group("Fire Zone")
@export var zone_radius: float = 30.0
@export var zone_duration: float = 28.0
@export var zone_spacing: float = 40.0
@export var zone_count: int = 4

var direction: Vector2 = Vector2.RIGHT
var _walls_ignored: bool = false
var _hit_targets: Dictionary = {}
var _ending: bool = false


func _init() -> void:
	cooldown = 3.0
	mana_spend = 15.0
	element = &"fire"


func _ready() -> void:
	if not is_projectile:
		$GPUParticles2D.emitting = false
		go_dormant()
		return
	global_rotation = direction.angle()
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	$GPUParticles2D.emitting = true
	$GPUParticles2D.restart()
	var tween := create_tween()
	tween.tween_interval(attack_duration)
	tween.tween_property(
		self, "modulate:a", 0.0, 0.15
	)
	tween.tween_callback(queue_free)

func use(dir: Vector2) -> void:
	if dir.is_zero_approx():
		return
	busy = true
	var attack_dir := dir.normalized()
	var dash_dir := -attack_dir
	var start: Vector2 = caster.global_position
	var landing := start + dash_dir * jump_distance
	var speed := jump_distance / jump_duration
	# Урагш чиглэсэн галын тэсрэлт
	spawn_copy(attack_dir, 18.0, {
		"direction": attack_dir
	})

	# Галын үлдэгдэл
	_spawn_fire_zones(start, attack_dir)

	# Тоглогч эсрэг чиглэлд үсэрнэ
	var t := 0.0

	while busy and t < jump_duration:
		var delta := get_physics_process_delta_time()
		t += delta

		var progress := clampf(
			t / jump_duration, 0.0, 1.0
		)

		var height := sin(progress * PI) * max_jump_height
		if not _clear_of_walls(
			dash_dir, height, landing
		):
			break
		caster.set_air_height(height)
		lunge_velocity = dash_dir * speed
		await get_tree().physics_frame
	if not busy:
		return
	_land()
	busy = false


func _spawn_fire_zones(
	start: Vector2, dir: Vector2
) -> void:
	for i in range(zone_count):
		var pos := start + dir * (
			18.0 + float(i) * zone_spacing
		)
		# Ханын цаана гал үүсгэхгүй
		var query := PhysicsRayQueryParameters2D.create(
			start,
			pos,
			1 | _wall_mask()
		)
		query.exclude = [caster.get_rid()]
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			break
		spawn_effect(FIRE_ZONE, pos, {
			"radius": zone_radius,
			"duration": zone_duration,
			"caster": caster
		})


func _on_body_entered(body: Node2D) -> void:
	if _ending or body == caster:
		return
	if "element" in body:
		Elements.react(self, body)
		return
	if _hit_targets.has(body):
		return
	if body.has_method("take_hit"):
		_hit_targets[body] = true
		body.take_hit(
			damage,
			&"fire",
			caster,
			knockback,
			{&"burning": burn_time},
			direction
		)


func _on_area_entered(area: Area2D) -> void:
	if _ending:
		return
	if area != self and "element" in area:
		Elements.react(self, area)


func extinguish() -> void:
	if _ending:
		return
	_ending = true
	set_deferred("monitoring", false)
	$GPUParticles2D.emitting = false
	hide()
	queue_free()


func _clear_of_walls(
	dir: Vector2,
	height: float,
	landing: Vector2
) -> bool:
	var walls := bodies_at(
		caster.global_position,
		_wall_mask()
	)
	walls.append_array(
		bodies_at(
			caster.global_position + dir * LOOKAHEAD,
			_wall_mask()
		)
	)
	if walls.is_empty():
		_set_walls_ignored(false)
		return true
	for wall in walls:
		var wall_height: Variant = wall.get("wall_height")
		if wall_height == null or height <= float(wall_height):
			_set_walls_ignored(false)
			return false
	if not is_free(landing):
		_set_walls_ignored(false)
		return false
	_set_walls_ignored(true)
	return true


func _set_walls_ignored(ignored: bool) -> void:
	if _walls_ignored == ignored:
		return
	_walls_ignored = ignored
	if is_instance_valid(caster):
		caster.set_collision_mask_value(
			Elements.LAYER_WALL,
			not ignored
		)


func _land() -> void:
	lunge_velocity = Vector2.ZERO
	if is_instance_valid(caster):
		caster.set_air_height(0.0)
	_set_walls_ignored(false)


func cancel() -> void:
	_land()
	super.cancel()


func reset_state() -> void:
	_land()
	super.reset_state()


func _wall_mask() -> int:
	return 1 << (Elements.LAYER_WALL - 1)
