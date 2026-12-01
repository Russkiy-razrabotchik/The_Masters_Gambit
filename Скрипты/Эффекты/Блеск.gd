
extends Node

@export_group("Объект")
@export var animated_object: AnimatedSprite2D

@export_group("Анимация")
@export var animation_name: String = "Блеск"

@export_group("Четыре места появления")
@export var position_1: Vector2
@export var position_2: Vector2
@export var position_3: Vector2
@export var position_4: Vector2

@export_group("Время")
@export_range(1, 300, 1) var repeat_interval: float = 45.0
func _ready() -> void:
	if animated_object == null:
		push_warning("Не назначен AnimatedSprite2D!")
		return

	animated_object.visible = false
	_start_cycle()

func _start_cycle() -> void:
	while true:
		await get_tree().create_timer(repeat_interval).timeout

		if not is_instance_valid(animated_object):
			return

		await _play_next_animation()

func _play_next_animation() -> void:
	var positions: Array[Vector2] = [
		position_1,
		position_2,
		position_3,
		position_4
	]
	animated_object.visible = false
	animated_object.position = positions[current_point]

	current_point = (current_point + 1) % positions.size()
	animated_object.visible = true
	animated_object.play(animation_name)
	await animated_object.animation_finished
	animated_object.visible = false

var current_point: int = 0
