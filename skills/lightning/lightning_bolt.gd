extends BaseSkill
# Lightning Bolt: цахилгаан хуримтлуулаад (charge) маш хурдан харвана.
# Projectile биш: туулсан замыг physics query-ээр шууд шалгана (хурдан тул Area2D алгасах эрсдэлтэй).
#
# ЧИГЛЭЛ: use()-д ирсэн чиглэл буюу aim stick-ээр ЗААСАН чиглэл. Fighter-ийн харж буй
# чиглэл, хөдөлгөөний чиглэл бэлтгэх үед нөлөөлөхгүй, харвах чиглэл түгжигдсэн.
#
# Шалгалтууд:
#   - хана, boundary хүртэлх зай (тоглогчдыг алгасаж)
#   - замд байгаа эхний тоглогч -> өндөр damage
#   - замд байгаа усан талбай -> цахилгаанжуулна (электрифай залгаа усанд дамжина)
#   - тоглогч оноогүй, төгсгөл нь хуурай газар бол гал үүсгэнэ

const FIRE_ZONE := preload("res://skills/fire/fire_zone.tscn")

@export_group("Charge")
@export var charge_time: float = 0.45
@export var recovery_time: float = 0.2     # харвасны дараах богино саатал

@export_group("Bolt")
@export var max_range: float = 520.0
@export var beam_width: float = 10.0       # damage шалгах нарийн хүрээ
@export var damage: float = 35.0
@export var knockback: float = 120.0

@export_group("Impact")
@export var fire_radius: float = 20.0      # хуурай газарт үлдэх гал
@export var fire_duration: float = 2.5

@export_group("Visual")
@export var segments: int = 12
@export var jitter: float = 9.0            # зөвхөн дүрслэлд. Damage-д нөлөөлөхгүй
@export var bolt_fade: float = 0.18
@export var branch_count: int = 2

@onready var _charge_visual: Node2D = $ChargeVisual


func _init() -> void:
	cooldown = 3.5
	mana_spend = 25.0
	element = &"lightning"


func _ready() -> void:
	go_dormant()   # slot-д суугаад зөвхөн use() дуудагдана


func use(dir: Vector2) -> void:
	busy = true
	dir = dir.normalized()   # заасан чиглэл түгжигдэнэ

	# Бэлтгэх: Fighter-ийн урд цахилгаан хуримтлагдана
	show()
	_charge_visual.position = dir * 14.0
	_charge_visual.rotation = dir.angle()
	var t := 0.0
	while busy and t < charge_time:
		t += get_physics_process_delta_time()
		var f := clampf(t / charge_time, 0.0, 1.0)
		_charge_visual.scale = Vector2.ONE * lerpf(0.4, 1.3, f) * (1.0 + 0.15 * sin(t * 60.0))
		await get_tree().physics_frame
	hide()

	if busy:   # цуцлагдаагүй бол харвана
		_discharge(dir)
		await wait(recovery_time)
	busy = false


func cancel() -> void:
	hide()
	super.cancel()


func reset_state() -> void:
	hide()
	super.reset_state()


# ---------------- Харвалт ----------------

func _discharge(dir: Vector2) -> void:
	var start: Vector2 = caster.global_position + dir * 16.0
	var space := get_world_2d().direct_space_state

	# 1) Хана, boundary хүртэлх зай. Тоглогчдыг алгасна (тэднийг доор тусад нь шалгана)
	var fighter_rids: Array[RID] = []
	for node in caster.get_parent().get_children():
		if node is CollisionObject2D:
			fighter_rids.append(node.get_rid())

	var wall_mask := 1 | (1 << (Elements.LAYER_WALL - 1))
	var ray := PhysicsRayQueryParameters2D.create(start, start + dir * max_range, wall_mask)
	ray.exclude = fighter_rids
	var hit := space.intersect_ray(ray)
	var length := max_range
	if not hit.is_empty():
		length = start.distance_to(hit["position"])

	# 2) Нарийн тэгш өнцөгт замын дагуу: эхний тоглогч, усан талбайнууд
	var box := RectangleShape2D.new()
	box.size = Vector2(maxf(length, 1.0), beam_width)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = box
	query.transform = Transform2D(dir.angle(), start + dir * length / 2.0)
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.exclude = [(caster as CollisionObject2D).get_rid()]

	var target: Fighter = null
	var reach := length
	var zones: Array[Node] = []
	for result in space.intersect_shape(query, 16):
		var collider: Node = result["collider"]
		if collider is Fighter:
			var along :float= (collider.global_position - start).dot(dir)
			if along < reach:
				reach = maxf(along, 0.0)
				target = collider
		elif collider is Area2D and "element" in collider:
			zones.append(collider)

	# 3) Замд байгаа усан талбайг цахилгаанжуулна (Elements хүснэгт: lightning + water = conduct)
	for zone in zones:
		var radius := float(zone.get("radius")) if "radius" in zone else 0.0
		if (zone.global_position - start).dot(dir) - radius <= reach:
			Elements.react(self, zone)

	# 4) Тоглогч оносон бол damage, үгүй бол хуурай газарт гал
	var end := start + dir * reach
	if target:
		target.take_hit(damage, &"lightning", caster, knockback, {}, dir)
	elif not Elements.in_water(get_tree(), end):
		spawn_effect(FIRE_ZONE, end, {
			"radius": fire_radius,
			"duration": fire_duration,
			"caster": caster,
		})

	_draw_bolt(start, end)
	burst(end, dir, 34.0, 0.2, Color(0.8, 0.9, 1.0, 0.95), &"ActiveSkills")


# ---------------- Дүрслэл (Line2D + Tween) ----------------

# Хугархай шугам: random offset нь зөвхөн дүрслэлд
func _draw_bolt(start: Vector2, end: Vector2) -> void:
	var length := start.distance_to(end)
	if length < 1.0:
		return
	var dir := (end - start) / length
	var perp := dir.orthogonal()

	var points := PackedVector2Array([start])
	for i in range(1, segments):
		var f := float(i) / segments
		points.append(start + dir * length * f + perp * randf_range(-jitter, jitter))
	points.append(end)

	_make_line(points, 10.0, Color(0.45, 0.65, 1.0, 0.6))   # гадна гэрэл
	_make_line(points, 4.0, Color(1.0, 1.0, 1.0, 1.0))      # дотор цагаан

	# Жижиг салаа
	for b in branch_count:
		var idx := randi_range(2, maxi(points.size() - 3, 2))
		var origin := points[idx]
		var angle := dir.angle() + deg_to_rad(randf_range(25.0, 50.0)) * (1.0 if randf() < 0.5 else -1.0)
		var tip := origin + Vector2.from_angle(angle) * randf_range(35.0, 70.0)
		_make_line(PackedVector2Array([origin, tip]), 3.0, Color(0.8, 0.9, 1.0, 0.9))


func _make_line(points: PackedVector2Array, width: float, color: Color) -> void:
	var line := Line2D.new()
	line.points = points
	line.width = width
	line.default_color = color
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	container(&"ActiveSkills").add_child(line)
	line.global_position = Vector2.ZERO

	var tween := line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, bolt_fade)
	tween.tween_callback(line.queue_free)
