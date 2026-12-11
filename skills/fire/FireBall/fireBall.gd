extends BaseSkill

const FIRE_ZONE := preload("res://skills/fire/fire_zone.tscn")
const BASE_RADIUS: float = 10.0   # CircleShape2D-ийн радиус (scale = 1 үед)

@export var speed: float = 450.0
@export var lifetime: float = 3.0
@export var damage: float = 20.0
@export var burn_time: float = 2.0   # цохиулсан хүн хэдэн секунд шатах
@export var spawn_offset: float = 24.0

@export_group("Growth")
@export var start_scale: float = 0.5
@export var end_scale: float = 5.0
@export var grow_time: float = 2.5

@export_group("Trail")
@export var trail_spacing: float = 16.0
@export var trail_zone_ratio: float = 0.8
@export var min_zone_radius: float = 10.0
@export var trail_duration: float = 28.0       # галын мөр хэдэн секунд шатах

var direction: Vector2 = Vector2.RIGHT
var _age: float = 0.0
var _base_scale: Vector2
var _trail_distance: float = 0.0
var _amplified: bool = false
var _ending: bool = false


func _init() -> void:
	cooldown = 0.8
	mana_spend = 20.0
	element = &"fire"


func _ready() -> void:
	if not is_projectile:
		$GPUParticles2D.emitting = false
		go_dormant()
		return
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_base_scale = scale
	scale = _base_scale * start_scale
	rotation = direction.angle()


func use(dir: Vector2) -> void:
	spawn_copy(dir, spawn_offset, {"direction": dir})


func _physics_process(delta: float) -> void:
	if _ending:
		return

	var from := global_position
	global_position += direction * speed * delta
	_age += delta

	# Явсаар томордог (root-ийн scale тул visual, collision хоёулаа томорно)
	var t := clampf(_age / grow_time, 0.0, 1.0)
	scale = _base_scale * lerpf(start_scale, end_scale, t)

	# Галын мөр: кадр бүр биш, зай тутамд. Хурдан явсан кадрт завсар үлдэхгүй
	# байхын тулд өнгөрсөн замыг хэсэглэн байрлуулна.
	_trail_distance += from.distance_to(global_position)
	while _trail_distance >= trail_spacing:
		_trail_distance -= trail_spacing
		_drop_fire_zone(global_position - direction * _trail_distance)

	if _age >= lifetime:
		queue_free()


func _drop_fire_zone(pos: Vector2) -> void:
	var radius := maxf(
		min_zone_radius,
		BASE_RADIUS * scale.x * trail_zone_ratio
	)
	spawn_effect(FIRE_ZONE, pos, {
		"radius": radius,
		"duration": trail_duration,
		"caster": caster,
	})

func _on_body_entered(body: Node2D) -> void:
	if body == caster:
		return
	if "element" in body:
		if body.get("kind") == &"wall":
			if body.has_method("take_hit"):
				body.take_hit(
					damage,
					&"fire",
					caster
				)
		Elements.react(self, body)
		return
	if body.has_method("take_hit"):
		body.take_hit(damage, &"fire", caster, 0.0, {&"burning": burn_time})
	queue_free()


func _on_area_entered(area: Area2D) -> void:
	if "element" in area:
		Elements.react(self, area)


# --- Elements.react() дуудах method-ууд ---

func extinguish() -> void:
	if _ending:
		return
	_ending = true
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.15)
	tween.tween_callback(queue_free)


# Салхи тусвал хүч нэмэгдэнэ (нэг л удаа)
func amplify(multiplier: float) -> void:
	if _amplified:
		return
	_amplified = true
	damage *= multiplier
	speed *= multiplier
