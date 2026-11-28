
extends Node2D

# Настройки фоновых персонажей

@export_group("Спрайты посетителей")
@export var person_1: Texture2D
@export var person_2: Texture2D
@export var person_3: Texture2D
@export var person_4: Texture2D
@export var person_5: Texture2D
@export var person_6: Texture2D

@export_group("Появление")
@export_range(5, 180, 5) var repeat_interval: float = 60.0
@export var spawn_height: float = 650.0
@export var screen_margin: float = 200.0

@export_group("Движение")
@export_range(20, 300, 10) var walk_speed: float = 80.0
@export_range(0, 30, 1) var wave_height: float = 5.0
@export_range(0.1, 5.0, 0.1) var wave_speed: float = 1.5
@export_range(0.0, 0.2, 0.01) var tilt_amount: float = 0.025

@export_group("Внешний вид")
@export_range(0.1, 2.0, 0.05) var person_scale: float = 0.6
@export_range(0.1, 1.0, 0.05) var person_opacity: float = 0.8

var current_person: Sprite2D
var direction: float = 1.0
var animation_time: float = 0.0
var base_y: float = 0.0
var is_walking: bool = false


# Запуск

func _ready() -> void:
	randomize()
	_start_cycle()


# Цикл появления

func _start_cycle() -> void:
	while true:
		await get_tree().create_timer(repeat_interval).timeout

		if not is_inside_tree():
			return

		if not is_walking:
			_spawn_person()


# Создание персонажа

func _spawn_person() -> void:
	var textures: Array[Texture2D] = [
		person_1,
		person_2,
		person_3,
		person_4,
		person_5,
		person_6
	]

	textures = textures.filter(func(texture): return texture != null)

	if textures.is_empty():
		push_warning("Не назначены спрайты посетителей!")
		return

	# Создаём посетителя.
	current_person = Sprite2D.new()
	current_person.texture = textures.pick_random()

	# Выбираем направление.
	direction = 1.0 if randf() < 0.5 else -1.0

	var screen_width: float = get_viewport_rect().size.x

	if direction > 0:
		current_person.position.x = -screen_margin
	else:
		current_person.position.x = screen_width + screen_margin

	current_person.position.y = spawn_height

	# Разворачиваем спрайт по направлению движения.
	current_person.flip_h = direction < 0

	# Размер и прозрачность.
	current_person.scale = Vector2.ONE * person_scale
	current_person.modulate.a = person_opacity

	add_child(current_person)

	base_y = spawn_height
	animation_time = randf() * TAU
	is_walking = true


# Движение

func _process(delta: float) -> void:
	if not is_walking or not is_instance_valid(current_person):
		return

	animation_time += delta

	# Движение по горизонтали.
	current_person.position.x += direction * walk_speed * delta

	# Небольшое покачивание вверх и вниз.
	current_person.position.y = base_y + sin(
		animation_time * wave_speed * TAU
	) * wave_height

	# Лёгкий наклон тела.
	current_person.rotation = sin(
		animation_time * wave_speed * TAU
	) * tilt_amount

	# Проверяем выход за экран.
	var screen_width: float = get_viewport_rect().size.x

	if direction > 0 and current_person.position.x > screen_width + screen_margin:
		_remove_person()

	elif direction < 0 and current_person.position.x < -screen_margin:
		_remove_person()


# Удаление

func _remove_person() -> void:
	if is_instance_valid(current_person):
		current_person.queue_free()

	current_person = null
	is_walking = false
