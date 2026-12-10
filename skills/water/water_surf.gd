extends BaseSkill
# Water Surf: усан дээр гулсаж өндөр хурдтай явна. Инерцтэй: чиглэл нь нум хэлбэрээр эргэнэ,
# огцом эргэх, зогсох боломжгүй. Явсан замдаа усан талбай үлдээнэ.
# Хөдөлгөөнийг Fighter хийнэ: энэ skill зөвхөн lunge_velocity тавина.

const WATER_ZONE := preload("res://skills/water/water_zone.tscn")

@export var surf_speed: float = 520.0
@export var duration: float = 1.6
@export var turn_speed_deg: float = 140.0   # чиглэл хэр хурдан эргэх (градус/сек), бага = инерц их

@export_group("Trail")
@export var trail_spacing: float = 32.0
@export var trail_radius: float = 26.0
@export var trail_duration: float = 32.0

@onready var _visual: Node2D = $Visual
@onready var _wave: Node2D = $Visual/WaveVisual


func _init() -> void:
	cooldown = 3.5
	mana_spend = 15.0
	element = &"water"
	interruptible = true      # surf хийж байхад өөр шид орж ирж болно
	repress_cancels = true    # Surf товчийг дахин дарвал зогсоно


func _ready() -> void:
	go_dormant()   # хөдөлгөөний skill: slot-д суугаад зөвхөн use() дуудагдана


func use(dir: Vector2) -> void:
	busy = true
	var heading := dir.normalized()
	var last_pos: Vector2 = caster.global_position
	var trail := 0.0
	var t := 0.0

	show()   # Fighter-ийн доор байгаа тул хамт хөдөлнө
	_drop_zone(last_pos)

	while busy and t < duration:
		var delta := get_physics_process_delta_time()
		t += delta

		# Инерц: оролт өгсөн чиглэл рүү зөвхөн turn_speed-ээр эргэнэ. Оролтгүй бол чиглэл хэвээр.
		var want: Vector2 = caster.steer_input()
		if want != Vector2.ZERO:
			var step := deg_to_rad(turn_speed_deg) * delta
			heading = heading.rotated(clampf(angle_difference(heading.angle(), want.angle()), -step, step))

		lunge_velocity = heading * surf_speed
		_visual.rotation = heading.angle()
		_wave.scale.y = 1.0 + 0.15 * sin(t * 22.0)

		# Замдаа тодорхой зай тутам ус үлдээнэ
		var pos: Vector2 = caster.global_position
		trail += pos.distance_to(last_pos)
		last_pos = pos
		if trail >= trail_spacing:
			trail = 0.0
			_drop_zone(pos)

		if _hit_wall(heading):
			break
		await get_tree().physics_frame

	_end()
	busy = false


# Явж буй чиглэлийн эсрэг талаас мөргөлдсөн эсэх (хана, boundary, өөр биет)
func _hit_wall(heading: Vector2) -> bool:
	for i in caster.get_slide_collision_count():
		var collision: KinematicCollision2D = caster.get_slide_collision(i)
		if collision.get_normal().dot(heading) < -0.5:
			return true
	return false


func _drop_zone(pos: Vector2) -> void:
	spawn_effect(WATER_ZONE, pos, {
		"radius": trail_radius,
		"duration": trail_duration,
		"caster": caster,
	})


func _end() -> void:
	lunge_velocity = Vector2.ZERO
	hide()


func cancel() -> void:
	_end()
	super.cancel()


func reset_state() -> void:
	_end()
	super.reset_state()
