extends BaseSkill
# Lightning Bolt: tsakhilgaan khuriulj (charge), daraa ni aim chigleld shuud kharvana.
# Hitbox ni random bish (shape query). Random zuvkhun visual-d.

const FIRE_ZONE := preload("res://skills/fire/fire_zone.tscn")

enum Phase { IDLE, CHARGING, RECOVERY }

@export var damage: float = 30.0
@export var charge_time: float = 0.5
@export var recovery_time: float = 0.2
@export var max_range: float = 700.0
@export var hit_width: float = 24.0
@export var muzzle_offset: float = 20.0
@export var knockback: float = 150.0
@export var shock_time: float = 0.0   # shuud onokhod saajilakh khugatsaa (0 = saajilgakhgui)

@export_group("Ground fire")
@export var ignite_ground: bool = true   # khuukhuri gazar onokhod gal uusgene
@export var fire_zone_radius: float = 26.0
@export var fire_zone_duration: float = 28.0

@export_group("Visual")
@export var segments: int = 14
@export var jitter: float = 10.0
@export var flash_time: float = 0.18
@export var charge_offset: float = 26.0

var _phase: Phase = Phase.IDLE
var _t: float = 0.0
var _charge_visual: Node2D
var _charge_glow: Polygon2D
var _charge_sparks: Line2D


func _init() -> void:
	cooldown = 2.5
	mana_spend = 25.0
	element = &"lightning"


func _ready() -> void:
	go_dormant()   # slot-d zagvar bolj suuna, use() duudagdakhad l ajillana


func use(_dir: Vector2) -> void:
	busy = true
	lunge_velocity = Vector2.ZERO
	_t = 0.0
	_phase = Phase.CHARGING
	_make_charge_visual()
	_update_charge(_fighter().aim_direction(), 0.0)
	set_physics_process(true)


func cancel() -> void:
	_stop()
	super.cancel()


func reset_state() -> void:
	_stop()
	super.reset_state()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(caster) or not _fighter().fighting:
		cancel()   # match duussan / ustsan bol tsutsalna
		return

	_t += delta
	match _phase:
		Phase.CHARGING:
			var aim := _fighter().aim_direction()   # tsakhilgaan khuriulj bui uyd aim shinechlegdene
			_update_charge(aim, clampf(_t / charge_time, 0.0, 1.0))
			if _t >= charge_time:
				_clear_charge()
				_discharge(aim)
				_phase = Phase.RECOVERY
				_t = 0.0
		Phase.RECOVERY:
			if _t >= recovery_time:
				_phase = Phase.IDLE
				set_physics_process(false)
				busy = false


func _fighter() -> Fighter:
	return caster as Fighter


func _stop() -> void:
	_phase = Phase.IDLE
	set_physics_process(false)
	_clear_charge()


# ---------------- Kharvalt ----------------

func _discharge(dir: Vector2) -> void:
	var from := caster.global_position + dir * muzzle_offset
	var end_pos := _trace_end(from, from + dir * max_range)
	var length := from.distance_to(end_pos)

	_hit_along(from, end_pos, dir, length)

	if ignite_ground and not _water_at(end_pos):
		spawn_effect(FIRE_ZONE, end_pos - dir * 6.0, {
			"radius": fire_zone_radius,
			"duration": fire_zone_duration,
			"caster": caster,
		})

	_spawn_bolt_visual(from, dir, length)
	_impact_flash(end_pos)


# Khana (StoneWall, boundary) khurtelkh zai. Fighter-uudiig (davj gardag) algasna.
func _trace_end(from: Vector2, to: Vector2) -> Vector2:
	var space := get_world_2d().direct_space_state
	var exclude: Array[RID] = [(caster as CollisionObject2D).get_rid()]
	for i in 6:
		var query := PhysicsRayQueryParameters2D.create(from, to, _block_mask())
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return to
		if hit["collider"] is Fighter:
			exclude.append(hit["rid"])
			continue
		return hit["position"]
	return to


func _block_mask() -> int:
	return 1 | (1 << (Elements.LAYER_WALL - 1))


# Bolt-iin tuulsan zam (ortogon) dotor baigaa biet, talbaig shalgana
func _hit_along(from: Vector2, end_pos: Vector2, dir: Vector2, length: float) -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(maxf(length, 2.0), hit_width)

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(dir.angle(), (from + end_pos) * 0.5)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.exclude = [(caster as CollisionObject2D).get_rid()]

	var seen: Dictionary = {}
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 32):
		var target: Object = hit["collider"]
		if seen.has(target):
			continue
		seen[target] = true

		if target is Fighter:
			var incoming: Dictionary = {}
			if shock_time > 0.0:
				incoming[&"shock"] = shock_time
			(target as Fighter).take_hit(damage, &"lightning", caster, knockback, incoming, dir)
		elif target is Area2D and "element" in target:
			Elements.react(self, target as Area2D)   # us -> electrify(), gal/fireball -> zorj garna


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


# ---------------- Dursleliin ----------------

func _jagged_points(length: float, amount: float, count: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	for i in range(1, count):
		points.append(Vector2(length * float(i) / count, randf_range(-amount, amount)))
	points.append(Vector2(length, 0.0))
	return points


func _make_line(points: PackedVector2Array, width: float, color: Color) -> Line2D:
	var line := Line2D.new()
	line.points = points
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	return line


func _spawn_bolt_visual(from: Vector2, dir: Vector2, length: float) -> void:
	var root := Node2D.new()
	root.z_index = 10
	root.add_to_group("projectiles")   # round tugsokhod Arena tseverlene
	container(&"ArenaEffects").add_child(root)
	root.global_position = from
	root.global_rotation = dir.angle()

	var main := _jagged_points(length, jitter, maxi(segments, 2))
	root.add_child(_make_line(main, 16.0, Color(0.3, 0.5, 1.0, 0.45)))
	root.add_child(_make_line(main, 6.0, Color(0.7, 0.88, 1.0, 1.0)))
	root.add_child(_make_line(main, 2.0, Color.WHITE))

	# Salaa tsakhilgaan
	for i in 3:
		var branch := Node2D.new()
		branch.position = main[randi_range(1, main.size() - 2)]
		branch.rotation = randf_range(0.4, 0.9) * (1.0 if randf() > 0.5 else -1.0)
		branch.add_child(_make_line(
			_jagged_points(randf_range(30.0, 80.0), jitter * 0.5, 4),
			3.0, Color(0.7, 0.88, 1.0, 0.9)))
		root.add_child(branch)

	var tween := root.create_tween()
	tween.tween_property(root, "modulate:a", 0.0, flash_time)
	tween.tween_callback(root.queue_free)


func _impact_flash(pos: Vector2) -> void:
	var points := PackedVector2Array()
	var spikes := 6
	for i in spikes * 2:
		var r := 1.0 if i % 2 == 0 else 0.4
		points.append(Vector2.from_angle(PI * float(i) / spikes) * r)

	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = Color(0.8, 0.92, 1.0, 0.95)
	poly.scale = Vector2.ONE * 14.0
	poly.rotation = randf() * TAU
	poly.z_index = 10
	poly.add_to_group("projectiles")
	container(&"ArenaEffects").add_child(poly)
	poly.global_position = pos

	var tween := poly.create_tween().set_parallel(true)
	tween.tween_property(poly, "scale", Vector2.ONE * 34.0, flash_time).set_ease(Tween.EASE_OUT)
	tween.tween_property(poly, "modulate:a", 0.0, flash_time)
	tween.chain().tween_callback(poly.queue_free)


func _make_charge_visual() -> void:
	_clear_charge()
	_charge_visual = Node2D.new()
	_charge_visual.z_index = 10
	_charge_visual.add_to_group("projectiles")

	var ring := PackedVector2Array()
	for i in 16:
		ring.append(Vector2.from_angle(TAU * float(i) / 16.0) * 10.0)
	_charge_glow = Polygon2D.new()
	_charge_glow.polygon = ring
	_charge_glow.color = Color(0.55, 0.8, 1.0, 0.55)
	_charge_visual.add_child(_charge_glow)

	_charge_sparks = _make_line(PackedVector2Array(), 2.0, Color(0.85, 0.95, 1.0))
	_charge_visual.add_child(_charge_sparks)

	container(&"ArenaEffects").add_child(_charge_visual)


func _update_charge(dir: Vector2, progress: float) -> void:
	if not is_instance_valid(_charge_visual):
		return
	_charge_visual.global_position = caster.global_position + dir * charge_offset
	_charge_glow.scale = Vector2.ONE * lerpf(0.4, 1.5, progress)

	# Chichereg tsakhilgaan: kadr burt shine random tsegtei zigzag
	var reach := lerpf(10.0, 26.0, progress)
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	for i in 3:
		points.append(Vector2.from_angle(randf() * TAU) * randf_range(0.4, 1.0) * reach)
	_charge_sparks.points = points


func _clear_charge() -> void:
	if is_instance_valid(_charge_visual):
		_charge_visual.queue_free()
	_charge_visual = null
