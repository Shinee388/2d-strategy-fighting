class_name FighterController
extends Node

signal slot_pressed(slot: String)
signal slot_released(slot: String)


func get_move() -> Vector2:
	return Vector2.ZERO


func get_aim() -> Vector2:
	return Vector2.ZERO
