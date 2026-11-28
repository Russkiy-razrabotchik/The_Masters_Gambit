
extends Node

# Настройки анимации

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


# Запуск

func _ready() -> void:
	if animated_object == null:
		push_warning("Не назначен AnimatedSprite2D!")
		return

	animated_object.visible = false
	_start_cycle()


# Цикл появления

func _start_cycle() -> void:
	while true:
		await get_tree().create_timer(repeat_interval).timeout

		if not is_instance_valid(animated_object):
			return

		await _play_next_animation()


# Показ объекта

func _play_next_animation() -> void:
	var positions: Array[Vector2] = [
		position_1,
		position_2,
		position_3,
		position_4
	]

	# Скрываем объект перед перемещением.
	animated_object.visible = false

	# Выбираем место появления.
	animated_object.position = positions[current_point]

	current_point = (current_point + 1) % positions.size()

	# Показываем объект.
	animated_object.visible = true

	# Запускаем анимацию.
	animated_object.play(animation_name)

	# Ждём окончания анимации.
	await animated_object.animation_finished

	# Скрываем объект.
	animated_object.visible = false


var current_point: int = 0
