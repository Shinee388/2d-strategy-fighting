class_name Elements

const LAYER_WALL: int = 7       # StoneWall-ийн physics layer (Fighter үүнийг mask-даа авна)
const BOOST_MULTIPLIER: float = 1.3

# "миний элемент>нөгөө" -> надад юу болох
const CLASH := {
	"fire>water": &"die",   "water>fire": &"pass",
	"fire>earth": &"die",   "earth>fire": &"pass",
	"fire>air": &"boost",   "air>fire": &"spread",
	"fire>lightning": &"pass", "lightning>fire": &"pass",
	"water>earth": &"die",  "earth>water": &"pass",
	"water>air": &"pass",   "air>water": &"pass",
	"water>lightning": &"conduct", "lightning>water": &"conduct",
	"earth>air": &"pass",   "air>earth": &"die",
	"earth>lightning": &"pass", "lightning>earth": &"die",
	"air>lightning": &"pass", "lightning>air": &"pass",
}


static func clash(mine: StringName, other: StringName) -> StringName:
	return CLASH.get("%s>%s" % [mine, other], &"pass")


# Хоёр объект (Area2D, StaticBody2D...) мөргөлдөхөд хоёр талдаа дуудна.
# Объект бүр `element` property-тэй байх ёстой. Дараах method-уудаас байгааг нь дуудна:
#   extinguish()       - унтрах/устах
#   amplify(multiplier) - хүч нэмэгдэх
#   spread(source)     - (гал) тархах, source = тарааж буй объект
#   electrify()        - (ус) цахилгаанжих
static func react(a: Node, b: Node) -> void:
	_apply(a, b)
	_apply(b, a)


static func _apply(me: Node, other: Node) -> void:
	if not is_instance_valid(me) or not is_instance_valid(other):
		return
	if not ("element" in me and "element" in other):
		return

	var my_element: StringName = me.get("element")
	var other_element: StringName = other.get("element")
	var result := clash(my_element, other_element)

	# Талбайн үлдэгдэл (гал, ус) шидийг хаахгүй. Зөвхөн хана (Earth) хаана.
	var my_kind := _kind(me)
	var other_kind := _kind(other)
	# Channel skill хананд тулсан ч устахгүй.
# Урсгалын уртыг тухайн skill өөрөө удирдана.
	if my_kind == &"channel" and other_kind == &"wall":
		return
	if my_kind == &"channel":
		my_kind = &"projectile"
	if other_kind == &"channel":
		other_kind = &"projectile"
	if my_kind == &"projectile" and other_kind == &"field":
		# шид талбайг зөвхөн тарааж (салхи+гал), цахилгаанжуулж (цахилгаан+ус) болно
		if result != &"spread" and result != &"conduct":
			return
	elif my_kind == &"field" and other_kind == &"projectile":
		# галын талбай зөвхөн усан шидэнд унтарна
		if not (result == &"die" and other_element == &"water"):
			return
	if result == &"die":
		if me.has_method("extinguish"):
			me.extinguish()
		else:
			me.queue_free()
	elif result == &"boost":
		if me.has_method("amplify"):
			me.amplify(BOOST_MULTIPLIER)
	elif result == &"spread":
		if other.has_method("spread"):
			other.spread(me)
	elif result == &"conduct":
		if other.has_method("electrify"):
			other.electrify()


static func _kind(node: Node) -> StringName:
	if "kind" in node:
		return node.get("kind")
	return &"projectile"


# Тухайн цэг усан талбай дотор байгаа эсэх
static func in_water(tree: SceneTree, pos: Vector2) -> bool:
	for zone in tree.get_nodes_in_group("water_zones"):
		if zone.global_position.distance_to(pos) < zone.radius:
			return true
	return false
