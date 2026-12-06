extends Area2D
# Талбайд үлдэх гал. Fireball, Blast Dash үүсгэнэ, дараа нь бие даан ажиллана.
# Өөрөө damage өгөхгүй, зөвхөн дотор байгаа хүнд `burning` статус өгнө.
# Fighter burn tick-ээр damage авдаг тул олон гал давхцахад damage нэмэгдэхгүй.

const BASE_RADIUS: float = 32.0   # scene дэх CollisionShape2D-ийн радиус

@export var element: StringName = &"fire"
@export var duration: float = 28.0
@export var radius: float = 28.0
@export var tick: float = 0.25
@export var burn_time: float = 1.0        # tick бүрд шинэчлэгдэх burning хугацаа
@export var owner_grace: float = 0.6      # үүссэнээс хойш эзэндээ үйлчлэхгүй хугацаа

@export_group("Spread")
@export var spread_count: int = 2         # салхи тарааход хэд хэдэн шинэ гал үүсэх
@export var spread_distance: float = 40.0

var caster: Node2D
var kind: StringName = &"field"   # талбайн үлдэгдэл: шидийг хаахгүй

var _age: float = 0.0
var _tick_left: float = 0.0
var _ending: bool = false
var _spread_done: bool = false


func _ready() -> void:
	add_to_group("projectiles")   # round төгсөхөд Arena цэвэрлэнэ
	scale = Vector2.ONE * radius / BASE_RADIUS   # shape, visual хоёул хамт томорно
	area_entered.connect(_on_area_entered)

	# Дүрслэл: Tween-ээр гарч ирж, дөл нь чичирнэ
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)

	var flame: Node2D = $Flame
	var flicker := create_tween().set_loops()
	flicker.tween_property(flame, "scale", Vector2(1.1, 0.92), 0.18)
	flicker.tween_property(flame, "scale", Vector2(0.92, 1.1), 0.18)


func _physics_process(delta: float) -> void:
	if _ending:
		return

	_age += delta
	if _age >= duration:
		extinguish()
		return

	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = tick

	for body in get_overlapping_bodies():
		if body == caster and _age < owner_grace:
			continue
		if body.has_method("take_hit"):
			body.take_hit(0.0, &"fire", caster, 0.0, {&"burning": burn_time})


func _on_area_entered(area: Area2D) -> void:
	if area != self and "element" in area:
		Elements.react(self, area)


# --- Elements.react() дуудах method-ууд ---

# Ус хүрвэл унтарна
func extinguish() -> void:
	if _ending:
		return
	_ending = true
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.25)
	tween.tween_callback(queue_free)


# Салхи тусвал тарагчийн явж буй чиглэлд шинэ гал үүснэ (нэг л удаа)
func spread(source: Node) -> void:
	if _spread_done or _ending:
		return
	_spread_done = true

	var dir := Vector2.RIGHT
	if "direction" in source:
		dir = source.get("direction")

	var scene := load(scene_file_path) as PackedScene
	for i in range(1, spread_count + 1):
		var zone: Node2D = scene.instantiate()
		zone.set("caster", caster)
		zone.set("radius", radius)
		zone.set("duration", maxf(duration - _age, 1.0))
		zone.set("_spread_done", true)   # шинэ гал дахин тархахгүй
		get_parent().add_child(zone)
		zone.global_position = global_position + dir * spread_distance * i
