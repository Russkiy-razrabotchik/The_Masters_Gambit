extends Node

signal event_started(event_title: String, is_positive: bool)
signal event_finished(event_id: String)

@export_group("Частота событий")
@export_range(1, 8, 1) var rounds_between_events: int = 4
@export_range(0.5, 8.0, 0.1) var popup_duration: float = 3.2

@export_group("Землетрясение")
@export_range(1.0, 30.0, 1.0) var camera_shake_strength: float = 10.0
@export_range(1, 3, 1) var earthquake_min_walls: int = 1
@export_range(1, 3, 1) var earthquake_max_walls: int = 3

const Catalog = preload("res://Скрипты/События/EventCatalog.gd")
@export_file("*.json") var catalog_path := "res://events.json"
var popup := preload("res://Скрипты/События/EventPopup.gd").new()
var events: Dictionary

var game: Node
var last_event_round: int = -1
var last_event_id: String = ""

# Изменение ОД ждёт начала хода каждого участника.
var pending_action_delta: Array[int] = [0, 0]


# Подключение к игре

func setup(game_ref: Node) -> void:
	game = game_ref
	events = Catalog.read(catalog_path)
	if popup.get_parent() == null:
		add_child(popup)


# Выбор и запуск события

func try_trigger_round_event(game_ref: Node) -> bool:
	game = game_ref

	if game == null:
		return false

	if rounds_between_events <= 0:
		return false

	if game.completed_rounds <= 0:
		return false

	if game.completed_rounds % rounds_between_events != 0:
		return false

	if last_event_round == game.completed_rounds:
		return false

	var choices: Array[String] = []
	for id in events:
		if events[id].effect != "earthquake" or not game.board.walls.is_empty():
			choices.append(id)
	if choices.is_empty():
		return false

	if choices.size() > 1 and not last_event_id.is_empty():
		choices.erase(last_event_id)

	var selected: String = choices.pick_random()
	last_event_round = game.completed_rounds
	last_event_id = selected

	var event_data: Dictionary = events[selected]
	var audio: Node = game.audio_manager
	var positive: bool = bool(event_data["positive"])
	var event_name: String = str(event_data["title"]).to_lower()
	var is_tavern_event := "таверн" in event_name or "пир" in event_name
	if is_instance_valid(audio):
		audio.play_event_sound("open")
		audio.play_event_sound("positive" if positive else "negative")
		if is_tavern_event:
			audio.start_tavern_event()

	event_started.emit(
		str(event_data["title"]),
		bool(event_data["positive"])
	)

	await popup.show_event(
		str(event_data["title"]),
		str(event_data["description"]),
		bool(event_data["positive"]), popup_duration
	)

	if is_instance_valid(audio) and is_tavern_event:
		audio.stop_tavern_event()

	_apply_event(event_data)

	game.update_ui()
	event_finished.emit(selected)

	return true


# Применение очков действия

func apply_pending_turn_modifier(game_ref: Node, player_number: int) -> void:
	game = game_ref

	if game == null:
		return

	if player_number < 1 or player_number > 2:
		return

	var index: int = player_number - 1
	var delta: int = pending_action_delta[index]

	if delta == 0:
		return

	# Меняем ОД только на этот ход. В начале следующего хода
	# Game.gd заново выставит значения после броска кубика.
	game.action_points = maxi(0, game.action_points + delta)
	game.max_action_points = maxi(0, game.max_action_points + delta)

	pending_action_delta[index] = 0
	game.update_ui()


# Эффекты событий
func _apply_event(event: Dictionary) -> void:
	match event.effect:
		"action_delta":
			for i in range(pending_action_delta.size()):
				pending_action_delta[i] += int(event.amount)
		"wall_stock":
			for i in range(2):
				game.walls_left[i] = clampi(game.walls_left[i] + int(event.amount), 0, 12)
				game.board.update_wall_count(i + 1, game.walls_left[i])
			if is_instance_valid(game.wall_stand):
				game.wall_stand.set_wall_count(game.walls_left[0])
		"earthquake":
			if is_instance_valid(game.audio_manager):
				game.audio_manager.play_event_sound("earthquake")
			_destroy_random_walls()


func _destroy_random_walls() -> void:
	if game == null or game.board.walls.is_empty():
		return

	var min_walls: int = mini(earthquake_min_walls, earthquake_max_walls)
	var max_walls: int = maxi(earthquake_min_walls, earthquake_max_walls)
	var amount: int = randi_range(min_walls, max_walls)
	amount = mini(amount, game.board.walls.size())

	# Каждая удалённая стена сразу исчезает с анимацией.
	for i in range(amount):
		if game.board.walls.is_empty():
			break

		var wall_index: int = randi_range(0, game.board.walls.size() - 1)
		game.board.remove_wall(wall_index, true)

	# Тряска камеры проходит одновременно с исчезновением стен.
	_shake_camera()


func _shake_camera() -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()

	if camera == null:
		return

	var start_offset: Vector2 = camera.offset
	var tween: Tween = create_tween()

	for i in range(8):
		var strength: float = camera_shake_strength * (1.0 - float(i) / 8.0)
		var random_offset := Vector2(
			randf_range(-strength, strength),
			randf_range(-strength, strength)
		)

		tween.tween_property(
			camera,
			"offset",
			start_offset + random_offset,
			0.045
		)

	tween.tween_property(camera, "offset", start_offset, 0.10)
