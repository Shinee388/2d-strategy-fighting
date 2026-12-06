extends BaseSkill
# Lightning Shift: dash bish, shuud teleport. Zamd uldegdel, damage uldeekhgui.
# Khana, tosgon, biet davj gardag. Zuvkhun buukh gazar chuluutei baikh yostoi.

@export var teleport_distance: float = 320.0
@export var min_distance: float = 60.0      # ene khurtel khoishluulj uzeed ch bolokhgui bol tsutsalna
@export var search_step: float = 16.0       # buukh gazar olokhgui bol zaigaa buuruulakh alkham
@export var body_margin: float = 6.0
@export var limit_to_viewport: bool = true  # arena (dalgtsiin) dotor baikh
@export var viewport_margin: float = 24.0
@export var water_shock_time: float = 1.2   # usan deer buukhad ooriiguu shock
@export var flash_time: float = 0.25


func _init() -> void:
	cooldown = 4.0
	mana_spend = 20.0
	element = &"lightning"


func _ready() -> void:
	go_dormant()


func use(dir: Vector2) -> void:
	dir = dir.normalized()
	var fighter := caster as Fighter
	var start := caster.global_position

	var target: Variant = _find_landing(start, dir)
	if target == null:
		fighter.restore_mana(mana_spend)   # teleport tsutslagdav: mana butsaana
		return

	var landing: Vector2 = target
	_flash(start)
	fighter.teleport_to(landing)
	_flash(landing)

	# Usan deer buusan bol self shock + tur saajilt
	if _water_at(landing):
		fighter.apply_status(&"shock", water_shock_time)


# Zorisun tsegees ekhlen, khoishoo khamgiin oirkhon ayulgui gazriig khaina
func _find_landing(start: Vector2, dir: Vector2) -> Variant:
	var dist := teleport_distance
	while dist >= min_distance:
		var pos := start + dir * dist
		if _is_valid(pos):
			return pos
		dist -= search_step
	return null


func _is_valid(pos: Vector2) -> bool:
	if limit_to_viewport and not get_viewport_rect().grow(-viewport_margin).has_point(pos):
		return false
	return _bodies_at(pos, 1 | (1 << (Elements.LAYER_WALL - 1))).is_empty()


# Fighter-iin buten collision shape tukhain tsegt bagtakh esekh (khana, biet, 2 dakh toglogch)
func _bodies_at(pos: Vector2, mask: int) -> Array:
	var circle := CircleShape2D.new()
	var body_shape := caster.get_node("CollisionShape2D").shape as CircleShape2D
	circle.radius = body_shape.radius * caster.scale.x + body_margin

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


func _water_at(pos: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collide_with_bodies = false
	query.collide_with_areas = true
	for hit in get_world_2d().direct_space_state.intersect_point(query, 8):
		var c: Object = hit["collider"]
		if "element" in c and c.get("element") == &"water":
			return true
	return false


# Ekhlel, tugsgul deer gaigaa flash + tsakhilgaan
func _flash(pos: Vector2) -> void:
	var root := Node2D.new()
	root.z_index = 10
	root.add_to_group("projectiles")
	container(&"ArenaEffects").add_child(root)
	root.global_position = pos

	var points := PackedVector2Array()
	for i in 12:
		var r := 1.0 if i % 2 == 0 else 0.4
		points.append(Vector2.from_angle(TAU * float(i) / 12.0) * r)
	var star := Polygon2D.new()
	star.polygon = points
	star.color = Color(0.8, 0.92, 1.0, 0.95)
	star.scale = Vector2.ONE * 12.0
	root.add_child(star)

	for i in 5:
		var a := randf() * TAU
		var spark := Line2D.new()
		spark.width = 2.5
		spark.default_color = Color(0.7, 0.88, 1.0)
		spark.points = PackedVector2Array([
			Vector2.ZERO,
			Vector2.from_angle(a) * 18.0 + Vector2(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0)),
			Vector2.from_angle(a + randf_range(-0.4, 0.4)) * 40.0,
		])
		root.add_child(spark)

	var tween := root.create_tween().set_parallel(true)
	tween.tween_property(star, "scale", Vector2.ONE * 30.0, flash_time).set_ease(Tween.EASE_OUT)
	tween.tween_property(root, "modulate:a", 0.0, flash_time)
	tween.chain().tween_callback(root.queue_free)
