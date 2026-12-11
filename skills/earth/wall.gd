extends StaticBody2D

var element: StringName = &"earth"
var kind: StringName = &"wall"

var wall_height: float:
	get:
		return get_parent().get("wall_height")


func take_hit(
	damage: float,
	hit_element: StringName = &"",
	source: Node2D = null,
	knockback: float = 0.0,
	statuses: Dictionary = {},
	direction: Vector2 = Vector2.ZERO
) -> void:

	get_parent().take_hit(
		damage,
		hit_element,
		source,
		knockback,
		statuses,
		direction
	)
