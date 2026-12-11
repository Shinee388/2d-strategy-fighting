class_name BaseSkill
extends Area2D

# Skill дуусахад (busy true -> false болоход) автоматаар ялгарна.
# Fighter үүнийг хүлээж, дараагийн skill-д шилжинэ.
signal finished

# cooldown, mana_spend нь зөвхөн өгөгдөл. Тооцоолол, шалгалтыг Fighter хийнэ.
@export var cooldown: float = 0.5
@export var mana_spend: float = 0.0   # 0 = үнэгүй
@export var element: StringName = &""   # &"fire", &"water", &"earth", &"air", &"lightning"
@export var anim_name: StringName = &""   # хоосон бол Fighter "cast_<slot>" тоглуулна
@export var locks_movement: bool = true   # false бол cast хийж байхдаа хөдөлж болно
@export var interruptible: bool = false   # true бол өөр шид дарахад энэ шид таслагдана (Surf, Cannon)
@export var repress_cancels: bool = false # true бол ажиллаж байхад энэ товчийг дахин дарвал цуцлагдана

var caster: Node2D
var kind: StringName = &"projectile"   # &"projectile" (шид), &"field" (талбайн үлдэгдэл), &"wall" (хана)
var lunge_velocity: Vector2 = Vector2.ZERO
var is_projectile: bool = false  # true бол slot-ийн загвар биш, spawn хийгдсэн хуулбар
var holding: bool = false        # товч дарагдсан хэвээр байна (Fighter удирдана)

# busy-г true/false болгох бүрт setter ажиллана. `busy = false` гэж бичихэд
# finished signal автоматаар ялгарна.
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


# Fighter cast хийхээс өмнө (mana хасахаас өмнө) асууна. false бол skill хийгдэхгүй,
# mana хасагдахгүй, cooldown эхлэхгүй (жишээ нь Lightning Shift-д очих газар олдоогүй үед).
func can_use(_direction: Vector2) -> bool:
	return true


# Товч барьж байх хугацаанд кадр бүр (busy + holding үед л). Channel, charge skill-д.
func hold(_delta: float) -> void:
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


# Skill-ийн scene-ээ хуулж ActiveSkills-д spawn хийнэ. props-ийг _ready-ээс өмнө онооно.
func spawn_copy(dir: Vector2, offset: float, props: Dictionary = {}) -> BaseSkill:
	var copy: BaseSkill = (load(scene_file_path) as PackedScene).instantiate()
	copy.is_projectile = true
	copy.caster = caster
	copy.add_to_group("projectiles")
	for key in props:
		copy.set(key, props[key])
	container(&"ActiveSkills").add_child(copy)
	copy.global_position = caster.global_position + dir * offset
	return copy


# Талбайд үлдэх объект (гал, ус, хана...) ArenaEffects-д үүсгэнэ.
# props-ийг _ready-ээс өмнө онооно. Объект өөрөө "projectiles" group-д орвол
# round төгсөхөд Arena цэвэрлэнэ.
func spawn_effect(scene: PackedScene, pos: Vector2, props: Dictionary = {},
		container_name: StringName = &"ArenaEffects") -> Node2D:
	var node: Node2D = scene.instantiate()
	for key in props:
		node.set(key, props[key])
	container(container_name).add_child(node)
	node.global_position = pos
	return node


# Arena доторх ActiveSkills / ArenaEffects container. Байхгүй бол үүсгэнэ.
# ArenaEffects нь тоглогчдын доор зурагдана (газар дээрх эффект).
func container(container_name: StringName) -> Node:
	var arena := _arena()
	var node := arena.get_node_or_null(String(container_name))
	if node == null:
		node = Node2D.new()
		node.name = container_name
		arena.add_child(node)
		var players := arena.get_node_or_null("players")
		if container_name == &"ArenaEffects" and players:
			arena.move_child(node, players.get_index())
	return node


func _arena() -> Node:
	var arena: Node = get_tree().get_first_node_in_group("arena")
	if arena == null:
		arena = caster.get_parent().get_parent()   # Fighter -> players -> Arena
	return arena


# Тоглох талбайн хүрээ. Arena-д `arena_rect` export байвал түүнийг, үгүй бол mana spawn
# талбайг томсгон ашиглана. (arena.gd-д `arena_rect` нэмж, "arena" group-д оруулахыг зөвлөнө.)
func arena_bounds() -> Rect2:
	var arena := _arena()
	if arena and "arena_rect" in arena:
		return arena.get("arena_rect")
	if arena and "mana_spawn_area" in arena:
		return (arena.get("mana_spawn_area") as Rect2).grow(60.0)
	return Rect2(-100000.0, -100000.0, 200000.0, 200000.0)


# Caster-ийн бүтэн collision shape (+margin) тухайн цэгт mask-тай биетүүдтэй давхцаж буй жагсаалт
func bodies_at(pos: Vector2, mask: int, margin: float = 6.0) -> Array:
	var circle := CircleShape2D.new()
	var body_shape := caster.get_node("CollisionShape2D").shape as CircleShape2D
	circle.radius = body_shape.radius * caster.scale.x + margin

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


# Caster тухайн цэгт багтах эсэх (boundary, хана, өөр тоглогчтой давхцахгүй)
func is_free(pos: Vector2, margin: float = 6.0) -> bool:
	return bodies_at(pos, 1 | (1 << (Elements.LAYER_WALL - 1)), margin).is_empty()


# Од хэлбэртэй цацрал: томорч, бүдгэрч, устна (Polygon2D + Tween)
func burst(pos: Vector2, dir: Vector2, size: float, time: float,
		color: Color = Color(1.0, 0.55, 0.1, 0.9),
		container_name: StringName = &"ArenaEffects") -> void:
	var points := PackedVector2Array()
	var spikes := 8
	for i in spikes * 2:
		var r := 1.0 if i % 2 == 0 else 0.55
		var a := PI * float(i) / spikes
		points.append(Vector2(cos(a), sin(a)) * r)

	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = color
	poly.rotation = dir.angle()
	poly.scale = Vector2.ONE * size * 0.3
	container(container_name).add_child(poly)
	poly.global_position = pos

	var tween := poly.create_tween()
	tween.set_parallel(true)
	tween.tween_property(poly, "scale", Vector2.ONE * size, time).set_ease(Tween.EASE_OUT)
	tween.tween_property(poly, "modulate:a", 0.0, time)
	tween.chain().tween_callback(poly.queue_free)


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
	holding = false
	lunge_velocity = Vector2.ZERO
	

func cast_mana() -> float:
	return mana_spend


func cast_cooldown() -> float:
	return cooldown
