extends Area2D
# Талбайд үлдэх усан талбай. Water Cannon, Water Surf үүсгэнэ.
# Өөрөө damage өгөхгүй. Үүрэг: гал унтраах, цахилгаан дамжуулах, чийгтэй болгох.
# Цахилгаанжвал (electrify) дотор байгаа хүнд shock өгнө, залгаа усан талбайд дамжина.

const BASE_RADIUS: float = 32.0   # scene дэх CollisionShape2D-ийн радиус

@export var element: StringName = &"water"
@export var duration: float = 32.0
@export var radius: float = 40.0
@export var tick: float = 0.3
@export var wet_time: float = 3.0      # дотор байгаа хүнд өгөх wet статус (0 = өгөхгүй)

@export_group("Electric")
@export var electric_duration: float = 2.5
@export var electric_damage: float = 5.0
@export var shock_time: float = 0.8
@export var shock_cooldown: float = 1.0   # нэг хүнд дахин дахин shock өгөхгүй байх

var caster: Node2D
var kind: StringName = &"field"   # талбайн үлдэгдэл: шидийг хаахгүй
var _age: float = 0.0
var _tick_left: float = 0.0
var _electric_left: float = 0.0
var _shock_next: Dictionary = {}   # {body: дахин shock өгч болох цаг}
var _spark_tween: Tween


func _ready() -> void:
	add_to_group("projectiles")   # round төгсөхөд Arena цэвэрлэнэ
	add_to_group("water_zones")
	scale = Vector2.ONE * radius / BASE_RADIUS
	area_entered.connect(_on_area_entered)

	# Дүрслэл: Tween-ээр гарч ирж, долгио нь тэлж бүдгэрнэ
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)

	var ripple: Node2D = $Ripple
	var wave := create_tween().set_loops()
	wave.set_parallel(true)
	wave.tween_property(ripple, "scale", Vector2(1.25, 1.25), 1.2).from(Vector2(0.6, 0.6))
	wave.tween_property(ripple, "modulate:a", 0.0, 1.2).from(1.0)
	var manager = get_tree().get_first_node_in_group(
		"zone_manager"
	)
	if manager:
		manager.call_deferred("register_zone", self)

func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		_fade_and_free()
		set_physics_process(false)
		return

	if _electric_left > 0.0:
		_electric_left -= delta
		if _electric_left <= 0.0:
			_set_spark(false)

	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = tick

	var now := Time.get_ticks_msec() / 1000.0
	for body in get_overlapping_bodies():
		if not body.has_method("take_hit"):
			continue
		if wet_time > 0.0:
			body.take_hit(0.0, &"water", caster, 0.0, {&"wet": wet_time})
		# Цахилгаанжсан усан дээр байвал (эзэмшигч ч гэсэн) shock авна
		if _electric_left > 0.0 and now >= _shock_next.get(body, 0.0):
			_shock_next[body] = now + shock_cooldown
			body.take_hit(electric_damage, &"lightning", caster, 0.0, {&"shock": shock_time})


func _on_area_entered(area: Area2D) -> void:
	if area != self and "element" in area:
		Elements.react(self, area)


# Байгаа ус дээр дахин цацвал хугацаа нь сунгагдаж, ус цугларч томорно
func refresh(new_duration: float) -> void:
	_age = 0.0
	duration = new_duration


func grow(amount: float, max_radius: float) -> void:
	radius = minf(radius + amount, max_radius)
	create_tween().tween_property(self, "scale", Vector2.ONE * radius / BASE_RADIUS, 0.2)


# --- Elements.react() болон Lightning дуудах method ---

# Цахилгаанжна. Залгаа усан талбайнуудад нэг л удаа дамжина.
func electrify(time: float = -1.0) -> void:
	var length := electric_duration if time < 0.0 else time
	if _electric_left > 0.0:
		return   # аль хэдийн цахилгаантай (дамжуулалт эргэж ирэхээс сэргийлнэ)
	_electric_left = length
	_set_spark(true)
	for area in get_overlapping_areas():
		if area != self and area.has_method("electrify"):
			area.electrify(length)


func _set_spark(on: bool) -> void:
	var spark: Node2D = $Spark
	spark.visible = on
	if _spark_tween:
		_spark_tween.kill()
	if on:
		_spark_tween = create_tween().set_loops()
		_spark_tween.tween_property(spark, "rotation", 0.5, 0.06)
		_spark_tween.tween_property(spark, "rotation", -0.5, 0.06)


func _fade_and_free() -> void:
	remove_from_group("water_zones")
	set_deferred("monitoring", false)
	var manager = get_tree().get_first_node_in_group(
		"zone_manager"
	)
	if manager:
		manager.unregister_zone(self)
	var tween := create_tween()
	tween.tween_property(
		self, "modulate:a", 0.0, 0.4
	)
	tween.tween_callback(queue_free)
