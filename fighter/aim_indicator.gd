class_name AimIndicator
extends Node2D

@export var arrow_length: float = 40.0
@export var arrow_offset: float = 15.0
@export var arrow_head_size: float = 8.0
@export var arrow_width: float = 2.0
@export var arrow_color := Color(1, 1, 1, 0.6)
@export var deadzone: float = 0.2


func _ready() -> void:
	hide()


func show_aim(direction: Vector2) -> void:
	if direction.length() < deadzone:
		hide_aim()
		return

	global_rotation = direction.angle()
	show()


func hide_aim() -> void:
	hide()


func _draw() -> void:
	var start := Vector2(arrow_offset, 0)
	var end := start + Vector2(arrow_length, 0)

	draw_line(
		start, end,
		arrow_color, arrow_width, true
	)

	draw_line(
		end,
		end + Vector2(-arrow_head_size, -arrow_head_size),
		arrow_color, arrow_width, true
	)

	draw_line(
		end,
		end + Vector2(-arrow_head_size, arrow_head_size),
		arrow_color, arrow_width, true
	)
