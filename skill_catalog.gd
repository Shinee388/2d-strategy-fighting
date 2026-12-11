class_name SkillCatalog
# Бүх ability-ийн нэг бүртгэл (single source of truth).
# Шинэ ability нэмэхдээ зөвхөн ENTRIES-д бүртгэнэ: утсан дээрх сонголт болон компьютерийн
# хүснэгт хоёулаа автоматаар шинэчлэгдэнэ.
# Damage, mana, cooldown зэрэг ТОО энд бичигдэхгүй: бодит skill scene-ээс (@export утгаас)
# динамикаар уншина. Энд зөвхөн тоогоор илэрхийлэхийн аргагүй онцлог (effects) бичнэ.

const ELEMENTS: Array[String] = ["Fire", "Water", "Earth", "Air", "Lightning"]

const ELEMENT_COLORS := {
	"Fire": "#ED8457",
	"Water": "#72A8DB",
	"Earth": "#B9A17E",
	"Air": "#8EC7B4",
	"Lightning": "#DDC76B",
}

const TYPE_ORDER: Array[String] = ["skill", "mobility", "style"]
const TYPE_NAMES := {"skill": "Skill", "mobility": "Mobility", "style": "Style"}

const SKILL_SLOTS: Array[String] = ["skill1", "skill2", "skill3"]
const ALL_SLOTS: Array[String] = ["skill1", "skill2", "skill3", "mobility", "style"]

# Loadout validation дүрэм (өмнөхтэй адил): style заавал, дор хаяж 1 skill
const REQUIRED_SLOTS: Array[String] = ["style"]
const MIN_SKILLS: int = 1

# status property -> [icon, нэр]: skill-ийн @export утга 0-ээс их бол "Additional effects"-д автоматаар орно
const STATUS_PROPS := [
	["burn_time", "🔥", "Burning"],
	["wet_time", "💧", "Wet"],
]

const ENTRIES := [
	{
		"name": "Fireball", "element": "Fire", "type": "skill",
		"path": "res://skills/fire/FireBall/fire_ball.tscn",
		"effects": ["Grows while flying", "Leaves a fire trail"],
	},
	{
		"name": "Firestream", "element": "Fire", "type": "skill",
		"path": "res://skills/fire/firestream/firestream.tscn",
		"effects": ["Stops if you move"],
	},
	{
		"name": "Blast Dash", "element": "Fire", "type": "mobility",
		"path": "res://skills/fire/blast_dash.tscn",
		"effects": [
				"Blasts fire in the aimed direction",
				"Dashes in the opposite direction",
				"Leaves a burning area",
				"Jumps over walls"
		],
	},
	{
		"name": "Fire Style", "element": "Fire", "type": "style",
		"path": "res://style/firestyle/firestyle.tscn",
		"effects": ["3-hit combo", "Last hit knocks back"],
	},
	{
		"name": "Water Cannon", "element": "Water", "type": "skill",
		"path": "res://skills/water/water_cannon.tscn",
		"effects": ["Press again to stop", "Steerable stream", "Leaves growing water", "Puts out fire"],
	},
	{
		"name": "Water Surf", "element": "Water", "type": "mobility",
		"path": "res://skills/water/water_surf.tscn",
		"effects": ["Slides with inertia", "Leaves water trail"],
	},
	{
		"name": "Lightning Bolt", "element": "Lightning", "type": "skill",
		"path": "res://skills/lightning/lightning_bolt.tscn",
		"effects": ["Short charge", "Electrifies water", "Ignites dry ground"],
	},
	{
		"name": "Lightning Shift", "element": "Lightning", "type": "mobility",
		"path": "res://skills/lightning/lightning_shift.tscn",
		"effects": ["Teleports through walls", "Shocks you on water"],
	},
	{
	"name": "Stone Shield",
	"element": "Earth",
	"type": "skill",
	"path": "res://skills/earth/stone_shield.tscn",
	"effects": [
			"Creates a large protective stone",
			"Cast again nearby to launch it",
			"Blocks attacks and movement",
		],
	},
	{
	"name": "Stone Rider",
	"element": "Earth",
	"type": "mobility",
	"path": "res://skills/earth/stone_rider.tscn",
	"effects": [
			"Rides a stone forward",
			"Leaves a stone wall behind",
			"Press again to stop",
		],
	},
]

static var _info_cache: Dictionary = {}


# ---------------- Жагсаалт ----------------

# Бодит scene файл нь байгаа ability-үүд
static func entries() -> Array:
	var result: Array = []
	for entry in ENTRIES:
		if ResourceLoader.exists(entry["path"]):
			result.append(entry)
	return result


static func id_of(entry: Dictionary) -> String:
	return String(entry["path"]).get_file().get_basename()


static func entry_by_path(path: String) -> Dictionary:
	for entry in entries():
		if entry["path"] == path:
			return entry
	return {}


static func entry_by_id(id: String) -> Dictionary:
	for entry in entries():
		if id_of(entry) == id:
			return entry
	return {}


static func color_of(element: String) -> String:
	return ELEMENT_COLORS.get(element, "#cccccc")


static func name_of(path: String) -> String:
	var entry := entry_by_path(path)
	if entry.is_empty():
		return path.get_file().get_basename().capitalize()
	return entry["name"]


# ---------------- Slot, loadout ----------------

static func slot_accepts(slot: String, type: String) -> bool:
	if slot in SKILL_SLOTS:
		return type == "skill"
	return slot == type   # "mobility", "style"


static func rules() -> Dictionary:
	return {"required": REQUIRED_SLOTS, "min_skills": MIN_SKILLS}


# {slot: path} -> {slot: id} (утас руу)
static func to_ids(loadout: Dictionary) -> Dictionary:
	var ids := {}
	for slot in loadout:
		var entry := entry_by_path(str(loadout[slot]))
		if not entry.is_empty():
			ids[slot] = id_of(entry)
	return ids


# {slot: id} -> {slot: path} (утаснаас). Танигдаагүй id-г алгасна
static func paths_from_ids(raw: Variant) -> Dictionary:
	var paths := {}
	if not raw is Dictionary:
		return paths
	for slot in raw:
		var entry := entry_by_id(str(raw[slot]))
		if not entry.is_empty():
			paths[str(slot)] = entry["path"]
	return paths


static func calculate_swaps(old_data: Dictionary, new_data: Dictionary) -> int:
	var count := 0
	for slot in ALL_SLOTS:
		if old_data.get(slot, "") != new_data.get(slot, ""):
			count += 1
	return count


# Алдаа байвал тайлбар, зөв бол хоосон мөр
static func validate(loadout: Dictionary, previous: Dictionary,
		swap_mode: bool, max_swaps: int) -> String:
	var used := {}
	var skill_count := 0

	for slot in loadout:
		if not slot in ALL_SLOTS:
			return "Invalid slot"
		var path := str(loadout[slot])
		var entry := entry_by_path(path)
		if entry.is_empty():
			return "Unknown ability"
		if not slot_accepts(slot, entry["type"]):
			return "Wrong slot"
		if used.has(path):
			return "Duplicate ability"
		used[path] = true
		if slot in SKILL_SLOTS:
			skill_count += 1

	for slot in REQUIRED_SLOTS:
		if not loadout.has(slot):
			return "Missing " + slot
	if skill_count < MIN_SKILLS:
		return "Need a skill"

	if swap_mode and calculate_swaps(previous, loadout) > max_swaps:
		return "Swap limit reached"
	return ""


# ---------------- Утсанд илгээх ----------------

static func phone_catalog() -> Array:
	var list: Array = []
	for entry in entries():
		list.append({
			"id": id_of(entry),
			"name": entry["name"],
			"element": entry["element"],
			"type": entry["type"],
			"color": color_of(entry["element"]),
		})
	return list


# ---------------- Компьютерийн хүснэгтэд ----------------

# {damage, mana, cooldown, effects} бүгд String. Бодит skill scene-ээс уншина.
static func info(entry: Dictionary) -> Dictionary:
	var path: String = entry["path"]
	if _info_cache.has(path):
		return _info_cache[path]

	var result := {"damage": "—", "mana": "—", "cooldown": "—", "effects": []}
	var scene := load(path) as PackedScene
	if scene:
		var skill := scene.instantiate()   # tree-д оруулахгүй тул _ready ажиллахгүй
		result["damage"] = _damage_text(skill)
		result["mana"] = _number(skill.get("mana_spend"))
		var cooldown := _number(skill.get("cooldown"))
		result["cooldown"] = cooldown if cooldown == "—" else cooldown + "s"
		var effects: Array = _status_effects(skill)
		effects.append_array(entry.get("effects", []))
		result["effects"] = effects
		skill.free()

	_info_cache[path] = result
	return result


# Тасралтгүй damage "6/tick", combo "8/8/25"
static func _damage_text(skill: Object) -> String:
	if "damage_small" in skill and "damage_big" in skill:
		var small := _number(skill.get("damage_small"))
		return "%s/%s/%s" % [small, small, _number(skill.get("damage_big"))]
	if "damage_per_tick" in skill:
		return "%s/tick" % _number(skill.get("damage_per_tick"))
	if "damage" in skill:
		var text := _number(skill.get("damage"))
		if text != "—" and "tick_interval" in skill:
			text += "/tick"
		return text
	return "—"


static func _status_effects(skill: Object) -> Array:
	var effects: Array = []
	for item in STATUS_PROPS:
		if item[0] in skill:
			var seconds := float(skill.get(item[0]))
			if seconds > 0.0:
				effects.append("%s %s %ss" % [item[1], item[2], _number(seconds)])
	if ("knockback" in skill and float(skill.get("knockback")) > 0.0) \
			or ("knockback_big" in skill and float(skill.get("knockback_big")) > 0.0):
		effects.append("Knockback")
	return effects


static func _number(value: Variant) -> String:
	if value == null:
		return "—"
	var number := float(value)
	if number <= 0.0:
		return "—"
	if is_equal_approx(number, roundf(number)):
		return str(int(number))
	return "%.1f" % number
