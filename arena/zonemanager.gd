
class_name ZoneManager
extends Node2D

@onready var fire_visuals: CanvasGroup = $FireVisuals
@onready var water_visuals: CanvasGroup = $WaterVisuals

var _zones: Dictionary = {}


func _ready() -> void:
	add_to_group("zone_manager")

	fire_visuals.self_modulate = Color(1, 1, 1, 0.40)
	water_visuals.self_modulate = Color(1, 1, 1, 0.38)

	z_index = -1


func register_zone(zone: Node2D) -> void:
	if not is_instance_valid(zone):
		return

	if _zones.has(zone):
		return

	var ground := zone.get_node_or_null(
        "GroundVisual"
	) as Polygon2D

	if ground == null:
		return

	var visual := Polygon2D.new()

	visual.polygon = ground.polygon

	if zone.get("element") == &"fire":
		visual.color = Color("#D53118")
		fire_visuals.add_child(visual)

	elif zone.get("element") == &"water":
		visual.color = Color("#3380E6")
		water_visuals.add_child(visual)

	else:
		visual.free()
		return

	ground.hide()

	_zones[zone] = visual

	visual.global_transform = ground.global_transform


func unregister_zone(zone: Node2D) -> void:
	if not _zones.has(zone):
		return

	var visual = _zones[zone]

	if is_instance_valid(visual):
		visual.queue_free()

	_zones.erase(zone)


func _process(_delta: float) -> void:
	for zone in _zones.keys():

		var visual = _zones[zone]

		if not is_instance_valid(zone):
			if is_instance_valid(visual):
				visual.queue_free()

			_zones.erase(zone)
			continue

		if not is_instance_valid(visual):
			_zones.erase(zone)
			continue

		var ground := zone.get_node_or_null(
            "GroundVisual"
		) as Polygon2D

		if ground == null:
			unregister_zone(zone)
			continue

		visual.global_transform = ground.global_transform
		visual.polygon = ground.polygon
