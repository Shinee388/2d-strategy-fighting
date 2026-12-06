extends BaseSkill
# Blast Dash: тэсрэлтийн хүчээр чиглэл рүүгээ үсэрнэ. Чиглэл үсрэлтийн явцад өөрчлөгдөхгүй.
# Хөдөлгөөнийг Fighter хийнэ: энэ skill зөвхөн lunge_velocity тавина.

const FIRE_ZONE := preload("res://skills/fire/fire_zone.tscn")
const LOOKAHEAD: float = 24.0   # урд талын ханыг хэдэн px-ээс мэдрэх
const WALL_MARGIN: float = 6.0

@export var jump_distance: float = 260.0
@export var jump_duration: float = 0.45
@export var max_jump_height: float = 40.0    # харагдах өндөр (px), ханыг давах өндөр
@export var zone_radius: float = 30.0        # эхэлсэн газарт үлдэх галын хэмжээ
@export var zone_duration: float = 28.0
@export var burst_size: float = 42.0         # ар талын тэсрэлтийн хэмжээ

var _walls_ignored: bool = false


func _init() -> void:
	cooldown = 3.0
	mana_spend = 15.0
	element = &"fire"


func _ready() -> void:
	go_dormant()   # хөдөлгөөний skill: slot-д суугаад зөвхөн use() дуудагдана


func use(dir: Vector2) -> void:
	busy = true
	dir = dir.normalized()
	var start := caster.global_position
	var landing := start + dir * jump_distance
	var speed := jump_distance / jump_duration

	# Эхэлсэн газарт гал, ар тийшээ тэсрэлт
	spawn_effect(FIRE_ZONE, start, {
		"radius": zone_radius,
		"duration": zone_duration,
		"caster": caster,
	})
	_burst(start - dir * 14.0, dir, burst_size, 0.3)

	var t := 0.0
	while busy and t < jump_duration:
		t += get_physics_process_delta_time()
		var height := sin(clampf(t / jump_duration, 0.0, 1.0) * PI) * max_jump_height
		caster.set_air_height(height)
		lunge_velocity = dir * speed

		if not _clear_of_walls(dir, height, landing):
			break   # давж чадахгүй: ханын наад талд буух
		await get_tree().physics_frame

	var end_pos: Vector2 = caster.global_position
	_land()
	_burst(end_pos, dir, burst_size * 0.6, 0.25)
	busy = false


# Тулгарсан ханыг давах уу. false бол үсрэлт зогсоно.
#  - өндөр нь ханын wall_height-аас их, мөн
#  - цаад талд (буух цэг) чөлөөтэй бол давна (хана биетийг түр хаахгүй).
func _clear_of_walls(dir: Vector2, height: float, landing: Vector2) -> bool:
	var walls := _bodies_at(caster.global_position, _wall_mask())
	walls.append_array(_bodies_at(caster.global_position + dir * LOOKAHEAD, _wall_mask()))

	if walls.is_empty():
		_set_walls_ignored(false)
		return true

	for wall in walls:
		var wall_height: Variant = wall.get("wall_height")
		if wall_height == null or height <= float(wall_height):
			_set_walls_ignored(false)
			return false

	if not _is_free(landing):
		_set_walls_ignored(false)
		return false

	_set_walls_ignored(true)
	return true


# Үсэрч байх үед ханын collision-ийг түр унтраана. Arena boundary (layer 1) үргэлж хэвээр.
func _set_walls_ignored(ignored: bool) -> void:
	if _walls_ignored == ignored:
		return
	_walls_ignored = ignored
	caster.set_collision_mask_value(Elements.LAYER_WALL, not ignored)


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


# ---------------- Physics query ----------------

func _wall_mask() -> int:
	return 1 << (Elements.LAYER_WALL - 1)


# Fighter-ийн бүтэн collision shape тухайн цэгт багтах эсэх (хана, boundary, өөр биет)
func _is_free(pos: Vector2) -> bool:
	return _bodies_at(pos, 1 | _wall_mask()).is_empty()


func _bodies_at(pos: Vector2, mask: int) -> Array:
	var circle := CircleShape2D.new()
	var body_shape := caster.get_node("CollisionShape2D").shape as CircleShape2D
	circle.radius = body_shape.radius * caster.scale.x + WALL_MARGIN

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, pos)
	query.collision_mask = mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = [(caster as CollisionObject2D).get_rid()]

	var found: Array = []
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		found.append(hit["collider"])
	return found


# ---------------- Дүрслэл (Polygon2D + Tween) ----------------

# Од хэлбэртэй дөл цацрал: томорч, бүдгэрч, устна
func _burst(pos: Vector2, dir: Vector2, size: float, time: float) -> void:
	var points := PackedVector2Array()
	var spikes := 8
	for i in spikes * 2:
		var r := 1.0 if i % 2 == 0 else 0.55
		var a := PI * float(i) / spikes
		points.append(Vector2(cos(a), sin(a)) * r)

	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = Color(1.0, 0.55, 0.1, 0.9)
	poly.rotation = dir.angle()
	poly.scale = Vector2.ONE * size * 0.3
	container(&"ArenaEffects").add_child(poly)
	poly.global_position = pos

	var tween := poly.create_tween()
	tween.set_parallel(true)
	tween.tween_property(poly, "scale", Vector2.ONE * size, time) \
		.set_ease(Tween.EASE_OUT)
	tween.tween_property(poly, "modulate:a", 0.0, time)
	tween.chain().tween_callback(poly.queue_free)
