extends BaseSkill
# Water Cannon: channel skill.
#   - Дарж чиглүүлээд тавихад ус цацаж эхэлнэ. Товч суллагдсаны дараа ч үргэлжилнэ.
#   - Урсгалын урт аажмаар нэмэгдэнэ.
#   - Хөдөлгөөний stick (эсвэл aim stick)-ээр чиглэлийг удирдана. Caster байрандаа зогсоно.
#   - Товчийг ДАХИН дарвал цуцлагдана (Fighter repress_cancels-ээр шийднэ). Өөр шид
#     дарвал ч таслагдана (interruptible). max_duration дуусахад өөрөө зогсоно.
#   - Урсгалын төгсгөл газар ус үлдээнэ. Усгүй газарт шинэ ус, байгаа ус дээр бол ус цугларч томорно.
# Нэг scene хоёр үүрэгтэй:
#   - slot дахь загвар (controller): use() дотор урсгал үүсгэж, чиглэлийг шинэчилнэ
#   - spawn хийгдсэн урсгал (is_projectile): дүрслэл, hitbox, damage, ус үлдээх

const WATER_ZONE := preload("res://skills/water/water_zone.tscn")

@export_group("Stream")
@export var max_range: float = 1000.0
@export var start_reach: float = 200.0       # эхлэх үеийн урт
@export var reach_speed: float = 160.0      # урт секундэд хэдэн px-ээр нэмэгдэх
@export var stream_width: float = 22.0
@export var max_duration: float = 4.0       # дахин дарахгүй бол өөрөө зогсох хугацаа
@export var turn_speed_deg: float = 160.0   # чиглэл хэр хурдан эргэх (градус/сек)
@export var hold_to_fire: bool = false      # true бол товч барьж байх хугацаанд л цацна
@export var min_duration: float = 0.5       # (hold_to_fire үед) шууд суллавал ч цацах хугацаа

@export_group("Hit")
@export var damage_per_tick: float = 3.0
@export var tick: float = 0.15
@export var knockback: float = 200.0        # урсгалын чиглэлд түлхэнэ
@export var wet_time: float = 3.0

@export_group("Puddle")
@export var puddle_interval: float = 0.3
@export var puddle_radius: float = 22.0     # шинэ усан талбайн эхний хэмжээ
@export var puddle_grow: float = 6.0        # байгаа ус дээр цацах бүрт томрох хэмжээ
@export var puddle_max_radius: float = 80.0
@export var puddle_duration: float = 32.0

# --- controller төлөв ---
var _stream: Node2D
var _dir: Vector2 = Vector2.RIGHT

# --- урсгалын төлөв ---
var _ending: bool = false
var _reach: float = 0.0
var _length: float = 0.0
var _time: float = 0.0
var _hit_left: float = 0.0
var _puddle_left: float = 0.0

@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _ray: RayCast2D = $WallRayCast
@onready var _outer: Line2D = $StreamOuter
@onready var _inner: Line2D = $StreamInner
@onready var _splash: Polygon2D = $Splash


func _init() -> void:
	cooldown = 4.0
	mana_spend = 25.0

	element = &"water"
	kind = &"channel"

	interruptible = true
	repress_cancels = true

func _ready() -> void:
	if not is_projectile:
		go_dormant()
		return

	_reach = start_reach
	area_entered.connect(_on_area_entered)
	_outer.width = stream_width
	_inner.width = stream_width * 0.5
	# Урсгал зөвхөн хана, boundary-д зогсоно. Тоглогчдыг ray алгасна.
	_ray.add_exception(caster)
	for sibling in caster.get_parent().get_children():
		if sibling is CollisionObject2D:
			_ray.add_exception(sibling)

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.1)


# ---------------- Controller (slot дахь загвар) ----------------
func use(dir: Vector2) -> void:
	busy = true
	_dir = dir.normalized()

	_stream = spawn_copy(_dir, 0.0)

	var current_stream := _stream
	var t := 0.0

	while busy and t < max_duration and (
		not hold_to_fire or holding or t < min_duration
	):
		if not is_instance_valid(current_stream):
			break

		if current_stream.is_queued_for_deletion():
			break

		if current_stream.get("_ending"):
			break

		var delta := get_physics_process_delta_time()

		t += delta

		_steer(delta)

		current_stream.follow(
			caster.global_position,
			_dir
		)

		await get_tree().physics_frame

		# Хуучин coroutine шинэ урсгалыг устгахгүй
		if _stream != current_stream:
			return

	_stop_stream()
	busy = false

# Чиглэлийг удирдана: оролт байхгүй бол чиглэлээ хадгална
func _steer(delta: float) -> void:
	var want: Vector2 = caster.steer_input()
	if want == Vector2.ZERO:
		return
	var step := deg_to_rad(turn_speed_deg) * delta
	_dir = _dir.rotated(clampf(angle_difference(_dir.angle(), want.angle()), -step, step))


func _stop_stream() -> void:
	if is_instance_valid(_stream):
		_stream.stop()
	_stream = null


func cancel() -> void:
	_stop_stream()
	super.cancel()


func reset_state() -> void:
	_stop_stream()
	super.reset_state()


# ---------------- Урсгал (spawn хийгдсэн хуулбар) ----------------

func follow(pos: Vector2, dir: Vector2) -> void:
	global_position = pos
	global_rotation = dir.angle()


func stop() -> void:
	if _ending:
		return
	_ending = true
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.15)
	tween.tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	if not is_projectile or _ending:
		return

	_time += delta
	_reach = minf(_reach + reach_speed * delta, max_range)   # урт аажмаар нэмэгдэнэ
	_update_length()
	_update_visual()

	_hit_left -= delta
	if _hit_left <= 0.0:
		_hit_left = tick
		_hit_targets()

	_puddle_left -= delta
	if _puddle_left <= 0.0:
		_puddle_left = puddle_interval
		_drop_puddle()


# Урт нь одоогийн reach. Урд хана байвал хананд хүрэх зай хүртэл богиноно
func _update_length() -> void:
	_ray.target_position = Vector2(_reach, 0.0)
	_ray.force_raycast_update()
	_length = _reach
	if _ray.is_colliding():
		_length = global_position.distance_to(_ray.get_collision_point())

	var rect := _shape.shape as RectangleShape2D   # local_to_scene тул хуулбар бүр өөрийнхтэй
	rect.size = Vector2(maxf(_length, 1.0), stream_width)
	_shape.position = Vector2(_length / 2.0, 0.0)


# Visual болон hitbox ижил урттай. Урсгал бага зэрэг долгионтой
func _update_visual() -> void:
	var segments := maxi(int(_length / 16.0), 2)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in segments + 1:
		var f := float(i) / segments
		var wobble := sin(_time * 18.0 + f * _length * 0.06) * 2.5 * f
		outer.append(Vector2(_length * f, wobble))
		inner.append(Vector2(_length * f, wobble * 0.6))
	_outer.points = outer
	_inner.points = inner

	_splash.position = Vector2(_length, 0.0)
	_splash.scale = Vector2.ONE * (1.0 + 0.2 * sin(_time * 20.0))
	_splash.rotation = _time * 3.0


func _hit_targets() -> void:
	var dir := Vector2.from_angle(global_rotation)
	for body in get_overlapping_bodies():
		if body == caster or not body.has_method("take_hit"):
			continue
		body.take_hit(damage_per_tick, &"water", caster, knockback, {&"wet": wet_time}, dir)

	for area in get_overlapping_areas():
		if area != self and "element" in area:
			Elements.react(self, area)   # галын талбайг унтраана


func _on_area_entered(area: Area2D) -> void:
	if area != self and "element" in area:
		Elements.react(self, area)


# Төгсгөлд нь ус үлдээнэ. Усгүй газарт шинэ ус, байгаа ус дээр бол цугларч томорно.
# Урсгалын төгсгөл чиглэл өөрчлөгдөх, урт нэмэгдэх тусам хөдөлдөг тул замдаа ус үлдэнэ.
func _drop_puddle() -> void:
	var pos := global_position + Vector2.from_angle(global_rotation) * _length
	for zone in get_tree().get_nodes_in_group("water_zones"):
		if zone.global_position.distance_to(pos) < zone.radius:
			zone.refresh(puddle_duration)
			zone.grow(puddle_grow, puddle_max_radius)
			return
	spawn_effect(WATER_ZONE, pos, {
		"radius": puddle_radius,
		"duration": puddle_duration,
		"caster": caster,
	})
