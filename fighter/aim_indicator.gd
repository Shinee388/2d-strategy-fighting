class_name AimIndicator
extends Node2D

var current_skill: BaseSkill
var preview: MeshInstance2D


func show_aim(
	skill: BaseSkill,
	direction: Vector2
) -> void:

	if skill == null or skill.aim_mesh == null:
		hide_aim()
		return

	if direction.length() < 0.2:
		hide_aim()
		return

	if current_skill != skill \
	or not is_instance_valid(preview):
		create_preview(skill)

	global_rotation = direction.angle()
	show()


func create_preview(skill: BaseSkill) -> void:
	clear_preview()

	current_skill = skill

	preview = MeshInstance2D.new()

	preview.mesh = skill.aim_mesh.mesh
	preview.texture = skill.aim_mesh.texture

	preview.position = Vector2(skill.aim_offset, 0)
	preview.scale = skill.aim_mesh.scale * skill.aim_scale

	preview.self_modulate = Color(
		0.8, 0.8, 0.8,
		skill.aim_opacity
	)

	add_child(preview)


func hide_aim() -> void:
	hide()


func clear_preview() -> void:
	if is_instance_valid(preview):
		remove_child(preview)
		preview.queue_free()

	preview = null
	current_skill = null
