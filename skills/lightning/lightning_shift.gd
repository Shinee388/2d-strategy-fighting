extends BaseSkill
# Lightning Shift: dash биш, агшин зуур эцсийн байрлалд шилжинэ.
# Чиглэл: use()-д ирсэн заасан (aim) чиглэл.
# Ханан дотуур өнгөрнө, харин буух цэг нь чөлөөтэй байх ёстой:
#   - arena дотор, ханан дотор биш, өөр тоглогчтой давхцахгүй, бүтэн collision shape багтана.
# Хүрэх цэг тохирохгүй бол замын дагуу ухарч хамгийн ойрын чөлөөтэй цэгийг олно.
# Олдохгүй бол can_use() false буцаана: Fighter mana хасахгүй, cooldown эхлэхгүй.
# Усан талбай дээр буувал өөрөө цахилгаанд цохиулж damage + түр саажилт авна.
# Замдаа үлдэгдэл, hitbox үлдээхгүй.

@export var teleport_distance: float = 220.0
@export var min_distance: float = 60.0      # үүнээс богино шилжилтийг зөвшөөрөхгүй
@export var search_step: float = 8.0
@export var arena_margin: float = 24.0      # arena-ийн захаас хэр хол буух

@export_group("Water")
@export var water_damage: float = 12.0
@export var water_shock_time: float = 1.2


func _init() -> void:
	cooldown = 3.0
	mana_spend = 15.0
	element = &"lightning"


func _ready() -> void:
	go_dormant()   # хөдөлгөөний skill: slot-д суугаад зөвхөн use() дуудагдана


# Fighter cast хийхээс өмнө асууна: буух цэг олдохгүй бол skill хийгдэхгүй
func can_use(dir: Vector2) -> bool:
	return _find_target(dir) != null


func use(dir: Vector2) -> void:
	var target: Variant = _find_target(dir)
	if target == null:
		return
	dir = dir.normalized()

	var from: Vector2 = caster.global_position
	var to: Vector2 = target

	burst(from, dir, 36.0, 0.25, Color(0.85, 0.92, 1.0, 0.95), &"ActiveSkills")   # StartEffect
	caster.teleport_to(to)
	burst(to, dir, 44.0, 0.3, Color(0.85, 0.92, 1.0, 0.95), &"ActiveSkills")      # EndEffect

	if Elements.in_water(get_tree(), to):
		# Self shock: damage + түр саажилт
		caster.take_hit(water_damage, &"lightning", caster, 0.0, {&"shock": water_shock_time})


# Хамгийн алс зайгаас эхлээд ухарч, анхны зөвшөөрөгдсөн цэгийг олно. Олдохгүй бол null.
func _find_target(dir: Vector2) -> Variant:
	dir = dir.normalized()
	if dir == Vector2.ZERO:
		return null

	var start: Vector2 = caster.global_position
	var bounds := arena_bounds().grow(-arena_margin)
	var distance := teleport_distance
	while distance >= min_distance:
		var pos := start + dir * distance
		if bounds.has_point(pos) and is_free(pos):
			return pos
		distance -= search_step
	return null
