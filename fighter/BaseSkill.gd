class_name BaseSkill
extends Area2D

# Skill дуусахад (busy true -> false болоход) автоматаар ялгарна.
# Fighter үүнийг хүлээж, дараагийн skill-д шилжинэ.
signal finished

# cooldown, mana_spend нь зөвхөн өгөгдөл. Тооцоолол, шалгалтыг Fighter хийнэ.
@export var cooldown: float = 0.5
@export var mana_spend: float = 0.0   # 0 = үнэгүй
@export var anim_name: StringName = &""   # хоосон бол Fighter "cast_<slot>" тоглуулна
@export var locks_movement: bool = true   # false бол cast хийж байхдаа хөдөлж болно

var caster: Node2D
var lunge_velocity: Vector2 = Vector2.ZERO
var is_projectile: bool = false  # true бол slot-ийн загвар биш, spawn хийгдсэн хуулбар

# busy-г true/false болгох бүрт setter ажиллана. Одоо байгаа skill-үүд
# `busy = false` гэж бичсэн хэвээрээ finished signal-ийг өөрөө ялгарна.
var busy: bool = false:
	set(value):
		var was_busy := busy
		busy = value
		if was_busy and not value:
			finished.emit()


# Товч дарах үед. Дарааллаар хийгддэг skill бол энд `busy = true` болгоод
# await ашиглаж болно.
func use(_direction: Vector2) -> void:
	pass


# Товч суллах үед (hold/release skill-д). Busy үед л дуудагдана.
func release(_direction: Vector2) -> void:
	pass


# Fighter үхэх, stun болох зэргээр skill-ийг тасалж байгаа үед.
func cancel() -> void:
	lunge_velocity = Vector2.ZERO
	busy = false


# Slot-д суусан загвар: харагдахгүй, юунд ч нөлөөлөхгүй
func go_dormant() -> void:
	hide()
	monitoring = false
	monitorable = false
	set_physics_process(false)


# Skill-ийн scene-ээ хуулж Arena-д spawn хийнэ. props-ийг _ready-ээс өмнө онооно.
func spawn_copy(dir: Vector2, offset: float, props: Dictionary = {}) -> BaseSkill:
	var copy: BaseSkill = (load(scene_file_path) as PackedScene).instantiate()
	copy.is_projectile = true
	copy.caster = caster
	copy.add_to_group("projectiles")
	for key in props:
		copy.set(key, props[key])
	caster.get_parent().add_child(copy)
	copy.global_position = caster.global_position + dir * offset
	return copy


# Skill устахад timer нь хамт устдаг
func wait(seconds: float) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	add_child(timer)
	timer.start(seconds)
	await timer.timeout
	timer.queue_free()


func reset_state() -> void:
	busy = false
	lunge_velocity = Vector2.ZERO
