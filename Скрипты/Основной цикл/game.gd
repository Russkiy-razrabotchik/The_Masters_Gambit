
extends Node2D

# Ссылки на объекты

@onready var board = $Board
@onready var player1 = $"Board/Игрок"
@onready var player2 = $"Board/Игрок2"
@onready var hod: Label = $"Control/Игрок"
@onready var num_hod: Label = $"Control/Номер Хода"
@onready var wall_stand = $Board/WallStand
@onready var dice = $Control/Dice
@onready var audio_manager = $AudioManager
@onready var action_label: Label = $"Control/Очки действий"
@onready var card_animation = $"Control/CardAnimation"
@onready var card = $"Control/CardAnimation/Card"
@onready var card_manager = $CardManager
@onready var bot_controller = $BotController
@onready var duel_manager = $DuelManager
@onready var tile_manager = $TileManager
@onready var event_manager = $EventManager
@onready var score_label: Label = $"Control/АвантЖизни/Очки"
@onready var tutorial_ui: Control = $"Control/DialogueUI"
@onready var tutorial_name: Label = $"Control/DialogueUI/Name"
@onready var tutorial_text: RichTextLabel = $"Control/DialogueUI/Text"
@onready var bonus_manager = $"Control/Card_bonus"
@onready var bonus_ui = $"Control/Прокачка"

@export_group("Обучение")
@export_file("*.json") var tutorial_file: String = "res://Диалоги/intro_tutorial.json"
@export_range(0.005, 0.08, 0.005) var tutorial_text_speed: float = 0.025

var tutorial_active: bool = false
var tutorial_typing: bool = false
var tutorial_skip: bool = false
var tutorial_continue: bool = false

# Настройки игры

# Основные параметры

var max_cards = 2
var action_points = 0
var max_action_points = 0

var moves_used = 0
var walls_used = 0

var current_player = 1
var turn_count = 1
var completed_rounds = 0

var game_over = false
var animating = false
var force_end_turn_after_tile: bool = false

var walls_left = [12, 12]

var score = 0


# Бонусные характеристики игрока

var bon_pow: int = 0   # Урон
var bon_her: int = 0   # Здоровье
var bon_shi: int = 0   # Защита
var bon_bro: int = 0   # Броня
var bon_crit: int = 0  # Критический шанс

const MAX_BONUS: int = 3

# Состояние выбора Bonus3
signal bonus3_choice_finished
var bonus3_choice_open: bool = false
var bonus3_options: Array[String] = []

# Настройки выдачи карт

var draw_card_before_dice = true

# Настройки карт

var card_types = [
	"teleport",
	"destroy_wall",
	"reveal",
	"curse_master",
	"duel"
]


var card_names = {
	"teleport": "Телепорт",
	"destroy_wall": "Молот",
	"reveal": "Ясновиденье",
	"curse_master": "Проклятый кубик",
	"duel": "Дуэль"
}

var card_descriptions = {
	"teleport": "Переместитесь на любую соседнюю клетку, даже через стены.",
	"destroy_wall": "Выберите и уничтожьте одну стену на игровом поле.",
	"reveal": "Откройте три скрытые клетки с бонусами.",
	"curse_master": "В следующем ходу соперник получит только 1 очко действия.",
	"duel": "Немедленно активирует дуэль против мастера!"
}

var card_textures = {
	"destroy_wall": preload("res://Спрайты/Карты/card_01.png"),
	"teleport": preload("res://Спрайты/Карты/card_02.png"),
	"reveal": preload("res://Спрайты/Карты/card_03.png"),
	"curse_master": preload("res://Спрайты/Карты/card_04.png"),
	"duel": preload("res://Спрайты/Карты/card_0.png")
}

# Карты игрока


var active_card_mode = ""
var active_card_node: Control = null

var card_used_this_turn = false

# Инициализация

func _ready():
	bot_controller.setup(self)
	tile_manager.setup(self)
	event_manager.setup(self)
	var typed_card_types: Array[String] = []
	for card_type in card_types:
		typed_card_types.append(str(card_type))

	var cards_ready: bool = card_manager.setup(
		self,
		typed_card_types,
		card_names,
		card_descriptions,
		card_textures,
		max_cards
	)

	if cards_ready:
		card_manager.card_selected.connect(play_card)
	else:
		push_error("CardManager не удалось инициализировать!")

	board.bonus1_collected.connect(_on_bonus1_collected)
	board.bonus3_collected.connect(_on_bonus3_collected)
	board.bonus4_collected.connect(_on_bonus4_collected)
	duel_manager.setup(self)

	bonus_manager.bonus_selected.connect(_on_bonus3_bonus_selected)
	bonus_manager.choice_finished.connect(_on_bonus3_choice_closed)

	board.cell_clicked.connect(on_cell_clicked)
	board.wall_clicked.connect(place_wall)
	board.wall_destroy_clicked.connect(on_wall_destroy_clicked)
	board.wall_rotated.connect(audio_manager.play_wall_rotate)
	board.wall_removed.connect(audio_manager.play_wall_destroy)
	wall_stand.stand_clicked.connect(toggle_wall_mode)

	update_ui()
	setup_tutorial_ui()


	#await play_tutorial()

	start_turn()


# Бонусные характеристики

func get_bonus_texture(stat_name: String) -> Texture2D:
	return bonus_ui.get_bonus_texture(stat_name)


func get_bonus_card_texture(stat_name: String) -> Texture2D:
	return bonus_manager.get_card_texture(stat_name)


func get_bonus_stat(stat_name: String) -> int:
	match stat_name:
		"bon_pow":
			return bon_pow
		"bon_her":
			return bon_her
		"bon_shi":
			return bon_shi
		"bon_bro":
			return bon_bro
		"bon_crit":
			return bon_crit
	return 0


func set_bonus_stat(stat_name: String, value: int) -> void:
	value = clampi(value, 0, MAX_BONUS)

	match stat_name:
		"bon_pow":
			bon_pow = value
		"bon_her":
			bon_her = value
		"bon_shi":
			bon_shi = value
		"bon_bro":
			bon_bro = value
		"bon_crit":
			bon_crit = value
		_:
			push_warning("Неизвестная характеристика: " + stat_name)
			return

	bonus_ui.set_bonus_stat(stat_name, value)


func add_bonus_stat(stat_name: String, amount: int = 1) -> void:
	set_bonus_stat(stat_name, get_bonus_stat(stat_name) + amount)


# Интерфейс


func update_ui():
	if is_instance_valid(bonus_ui):
		bonus_ui.set_bonus_stat("bon_pow", bon_pow)
		bonus_ui.set_bonus_stat("bon_her", bon_her)
		bonus_ui.set_bonus_stat("bon_shi", bon_shi)
		bonus_ui.set_bonus_stat("bon_bro", bon_bro)
		bonus_ui.set_bonus_stat("bon_crit", bon_crit)
	num_hod.text = "Ход: " + str(turn_count)
	if score == null:
		score_label.text = "000"
	else:
		score_label.text = str(score)
	if action_points <= 0:
		action_label.text = "ОД: ???"
	else:
		action_label.text = "ОД: " + str(action_points) + "/" + str(max_action_points)


func add_score(points: int):
	score += points
	score_label.text = str(score)


func toggle_wall_mode():
	if game_over or animating:
		return

	if current_player != 1:
		return

	board.wall_mode = not board.wall_mode
	board.queue_redraw()


func clear_highlight():
	var cells: Array[Vector2i] = []
	board.highlight_cells(cells, Vector2i(-1, -1))


func update_highlight():
	board.current_player = current_player

	board.update_wall_count(1, walls_left[0])
	board.update_wall_count(2, walls_left[1])

	if game_over or animating:
		clear_highlight()
		return

	var player = player1

	if current_player == 2:
		player = player2

	board.highlight_cells(
		get_available_cells(player),
		player.grid_position
	)


# Поле и перемещение


func is_inside(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= 11:
		return false

	if cell.y < 0 or cell.y >= 9:
		return false

	return true


func get_available_cells(player) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []

	var opponent = player2

	if player == player2:
		opponent = player1

	var directions = [
		Vector2i(0, -1),
		Vector2i(0, 1),
		Vector2i(-1, 0),
		Vector2i(1, 0)
	]

	for direction in directions:
		var next_cell = player.grid_position + direction

		if not is_inside(next_cell):
			continue

		if board.is_blocked(player.grid_position, next_cell):
			continue

		if next_cell == opponent.grid_position:
			var jump_cell = next_cell + direction

			if is_inside(jump_cell) and not board.is_blocked(next_cell, jump_cell):
				if jump_cell not in cells:
					cells.append(jump_cell)
			else:
				for side in directions:
					if side == direction or side == -direction:
						continue

					var diagonal = next_cell + side

					if not is_inside(diagonal):
						continue

					if board.is_blocked(next_cell, diagonal):
						continue

					if diagonal not in cells:
						cells.append(diagonal)
		else:
			if next_cell not in cells:
				cells.append(next_cell)

	return cells


func on_cell_clicked(cell: Vector2i):
	if game_over or animating:
		return

	if current_player != 1:
		return

	# Телепортация

	if active_card_mode == "teleport":
		if cell not in get_teleport_cells():
			return

		animating = true
		clear_highlight()

		await player1.move_to(cell)
		add_score(5)
		await board.activate_bonus(cell, true)
		await resolve_landing_tile(cell, 1)
		if game_over:
			return
		await wait_for_bonus3_choice()

		if player1.grid_position.y == 0:
			finish_game()
			return

		await finish_card()
		return

	if action_points <= 0:
		return

	if moves_used >= 2:
		return

	if cell not in get_available_cells(player1):
		return

	animating = true
	clear_highlight()

	audio_manager.play_step()
	await player1.move_to(cell)
	add_score(5)
	await board.activate_bonus(cell, true)
	await resolve_landing_tile(cell, 1)
	if game_over:
		return
	await wait_for_bonus3_choice()

	moves_used += 1
	action_points = maxi(0, action_points - 1)
	apply_forced_turn_end()

	update_ui()

	if player1.grid_position.y == 0:
		finish_game()
		return

	animating = false

	if action_points <= 0:
		next_turn()
	else:
		update_highlight()


# Обработка новых плиток после открытия клетки на Board.
func resolve_landing_tile(cell: Vector2i, player_number: int) -> void:
	if is_instance_valid(tile_manager):
		await tile_manager.resolve_tile(cell, player_number)


# Ловушка или проклятие завершают ход после оплаты текущего действия.
func apply_forced_turn_end() -> void:
	if force_end_turn_after_tile:
		action_points = 0
		force_end_turn_after_tile = false


# Стены


func place_wall(cell: Vector2i, horizontal: bool):
	if game_over or animating:
		return

	if current_player != 1:
		return

	if action_points <= 0:
		return

	if walls_used >= 2:
		return

	if walls_left[0] <= 0:
		return

	if not board.can_place_wall(cell, horizontal):
		return

	board.add_wall(cell, horizontal, 1)

	if not has_path(player1.grid_position, 0):
		board.remove_last_wall()
		return

	if not has_path(player2.grid_position, 8):
		board.remove_last_wall()
		return

	if has_closed_area():
		board.remove_last_wall()
		return

	audio_manager.play_wall_place()
	walls_left[0] -= 1
	walls_used += 1
	action_points -= 1
	add_score(10)

	wall_stand.set_wall_count(walls_left[0])

	update_ui()

	if walls_used >= 2:
		board.wall_mode = false

	if action_points <= 0:
		next_turn()
	else:
		update_highlight()


func has_path(start: Vector2i, target: int) -> bool:
	var cells = get_reachable_cells(start)

	for cell in cells:
		if cell.y == target:
			return true

	return false


func get_reachable_cells(start: Vector2i) -> Array[Vector2i]:
	var queue: Array[Vector2i] = [start]
	var visited: Array[Vector2i] = [start]

	var directions = [
		Vector2i(0, 1),
		Vector2i(0, -1),
		Vector2i(1, 0),
		Vector2i(-1, 0)
	]

	while not queue.is_empty():
		var current = queue.pop_front()

		for direction in directions:
			var next_cell = current + direction

			if not is_inside(next_cell):
				continue

			if next_cell in visited:
				continue

			if board.is_blocked(current, next_cell):
				continue

			visited.append(next_cell)
			queue.append(next_cell)

	return visited


func has_closed_area() -> bool:
	var cells = get_reachable_cells(Vector2i(0, 0))

	return cells.size() != 99


# Карты игрока


func get_card():
	animating = true
	clear_highlight()

	var new_card = await card_manager.draw_card()

	animating = false
	update_highlight()
	return new_card


func get_teleport_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []

	for y in range(-1, 2):
		for x in range(-1, 2):
			if x == 0 and y == 0:
				continue

			var cell = player1.grid_position + Vector2i(x, y)

			if not is_inside(cell):
				continue

			if cell == player2.grid_position:
				continue

			cells.append(cell)

	return cells


func _on_bonus4_collected():
	if game_over or duel_manager.running:
		return

	await duel_manager.play_duel()


func _on_bonus1_collected():
	if current_player == 1:
		add_score(25)
	else:
		bot_controller.bot_score += 25


# Выбор трёх улучшений bonus3

func _on_bonus3_collected() -> void:
	if current_player == 2:
		tile_manager.give_random_blessing(2)
		return

	if bonus3_choice_open:
		return

	bonus3_choice_open = true
	show_bonus3_choice()


func get_available_bonus_types() -> Array[String]:
	var result: Array[String] = []

	for stat_name in ["bon_pow", "bon_her", "bon_shi", "bon_bro", "bon_crit"]:
		if get_bonus_stat(stat_name) < MAX_BONUS:
			if get_bonus_card_texture(stat_name) != null and get_bonus_texture(stat_name) != null:
				result.append(stat_name)

	return result


func get_bonus_description(stat_name: String) -> String:
	return bonus_manager.get_description(stat_name)


func get_bonus_title(stat_name: String) -> String:
	return bonus_manager.get_title(stat_name)


func show_bonus3_choice() -> void:
	bonus3_options = get_available_bonus_types()
	bonus_manager.show_choices(bonus3_options)


func _on_bonus3_bonus_selected(stat_name: String) -> void:
	if not bonus3_choice_open:
		return

	add_bonus_stat(stat_name, 1)
	await bonus_manager.close_choice()


func _on_bonus3_choice_closed() -> void:
	bonus3_choice_open = false
	bonus3_choice_finished.emit()


func wait_for_bonus3_choice() -> void:
	if bonus3_choice_open:
		await bonus3_choice_finished

	if is_instance_valid(duel_manager) and duel_manager.running:
		await duel_manager.duel_finished


func play_card(card_node: Control):
	if game_over or animating or current_player != 1:
		return

	# Отмена выбранной карты

	if active_card_node == card_node:
		active_card_node = null
		card_manager.clear_active_card()
		active_card_mode = ""
		card_used_this_turn = false
		action_points += 1
		add_score(15)
		board.destroy_mode = false
		board.wall_mode = false
		board.teleport_mode = false

		var tween = create_tween()
		tween.tween_property(
			card_node,
			"scale",
			Vector2.ONE,
			0.15
		)

		update_ui()
		update_highlight()
		return

	if card_used_this_turn or action_points <= 0:
		return

	var card_type = card_node.get_meta("card_type", "")

	if card_type == "destroy_wall" and board.walls.is_empty():
		return

	if card_type == "teleport" and get_teleport_cells().is_empty():
		return

	if card_type == "reveal" and board.get_hidden_bonus_cells().is_empty():
		return

	action_points -= 1
	card_used_this_turn = true
	active_card_node = card_node
	card_manager.set_active_card(card_node)

	var tween = create_tween()
	tween.tween_property(
		card_node,
		"scale",
		Vector2(1.15, 1.15),
		0.15
	)

	update_ui()

	match card_type:
		"teleport":
			active_card_mode = "teleport"
			board.wall_mode = false
			board.destroy_mode = false
			board.teleport_mode = true

			board.highlight_cells(
				get_teleport_cells(),
				player1.grid_position
			)

		"destroy_wall":
			active_card_mode = "destroy_wall"
			board.wall_mode = false
			board.destroy_mode = true
			board.teleport_mode = false

			clear_highlight()

		"reveal":
			animating = true
			board.teleport_mode = false

			var cells = board.get_hidden_bonus_cells()
			cells.shuffle()

			for i in range(mini(3, cells.size())):
				await board.activate_bonus(cells[i])

			await finish_card()

		"curse_master":
			board.teleport_mode = false
			dice.force_one_action = true
			await finish_card()
		"duel":
			animating = true
			board.teleport_mode = false
			board.destroy_mode = false
			board.wall_mode = false
			await duel_manager.play_duel()
			await finish_card()


func on_wall_destroy_clicked(index: int):
	if active_card_mode != "destroy_wall" or animating:
		return

	if index < 0 or index >= board.walls.size():
		return

	board.remove_wall(index)

	await finish_card()


func finish_card():
	animating = true

	board.destroy_mode = false
	board.wall_mode = false
	board.teleport_mode = false
	active_card_mode = ""

	var used_card = active_card_node
	active_card_node = null
	card_manager.clear_active_card()

	if is_instance_valid(used_card):
		await card_manager.remove_card(used_card)

	apply_forced_turn_end()
	animating = false
	update_ui()

	if game_over:
		return

	if action_points <= 0:
		await next_turn()
	else:
		update_highlight()


# Поиск пути


func get_path_neighbors(
	cell: Vector2i,
	opponent_cell: Vector2i
) -> Array[Vector2i]:

	var cells: Array[Vector2i] = []

	var directions = [
		Vector2i(0, -1),
		Vector2i(0, 1),
		Vector2i(-1, 0),
		Vector2i(1, 0)
	]

	for direction in directions:
		var next_cell = cell + direction

		if not is_inside(next_cell):
			continue

		if board.is_blocked(cell, next_cell):
			continue

		if next_cell == opponent_cell:
			var jump_cell = next_cell + direction

			if is_inside(jump_cell) and not board.is_blocked(next_cell, jump_cell):
				if jump_cell not in cells:
					cells.append(jump_cell)
			else:
				for side in directions:
					if side == direction or side == -direction:
						continue

					var diagonal = next_cell + side

					if not is_inside(diagonal):
						continue

					if board.is_blocked(next_cell, diagonal):
						continue

					if diagonal not in cells:
						cells.append(diagonal)
		else:
			if next_cell not in cells:
				cells.append(next_cell)

	return cells


func find_shortest_path(
	start: Vector2i,
	opponent_cell: Vector2i,
	target_y: int
) -> Array[Vector2i]:

	var queue: Array[Vector2i] = [start]
	var visited: Array[Vector2i] = [start]

	var parents = {}

	parents[start] = Vector2i(-999, -999)

	var found = Vector2i(-1, -1)

	while not queue.is_empty():
		var current = queue.pop_front()

		if current.y == target_y:
			found = current
			break

		var neighbors = get_path_neighbors(
			current,
			opponent_cell
		)

		for next_cell in neighbors:
			if next_cell in visited:
				continue

			visited.append(next_cell)
			parents[next_cell] = current
			queue.append(next_cell)

	if found == Vector2i(-1, -1):
		return []

	var path: Array[Vector2i] = []
	var current = found

	while current != Vector2i(-999, -999):
		path.push_front(current)
		current = parents[current]

	return path


func get_player_path() -> Array[Vector2i]:
	return find_shortest_path(
		player1.grid_position,
		player2.grid_position,
		0
	)


func get_bot_path() -> Array[Vector2i]:
	return find_shortest_path(
		player2.grid_position,
		player1.grid_position,
		8
	)


func try_bot_place_wall(cell: Vector2i, horizontal: bool) -> bool:
	if not board.can_place_wall(cell, horizontal):
		return false

	board.add_wall(cell, horizontal, 2)

	if not has_path(player1.grid_position, 0):
		board.remove_last_wall()
		return false

	if not has_path(player2.grid_position, 8):
		board.remove_last_wall()
		return false

	if has_closed_area():
		board.remove_last_wall()
		return false

	audio_manager.play_wall_place()
	walls_left[1] -= 1
	walls_used += 1
	action_points -= 1

	board.update_wall_count(2, walls_left[1])
	update_ui()

	return true


# Игровой цикл


func start_turn():
	animating = true

	card_used_this_turn = false
	bot_controller.reset_turn()

	active_card_mode = ""
	active_card_node = null
	card_manager.clear_active_card()

	board.destroy_mode = false
	board.wall_mode = false

	action_points = 0
	moves_used = 0
	walls_used = 0
	force_end_turn_after_tile = false

	update_ui()
	clear_highlight()

	# Получение карты

	if draw_card_before_dice:
		if current_player == 1:
			await get_card()
			animating = true
		else:
			bot_controller.get_bot_card()

		await get_tree().create_timer(0.5).timeout
		draw_card_before_dice = false

	# Бросок кубика

	animating = true

	action_points = await dice.roll_dice(current_player)
	max_action_points = action_points

	# Событие запускается раз в несколько полных раундов.
	await event_manager.try_trigger_round_event(self)
	event_manager.apply_pending_turn_modifier(self, current_player)

	animating = false
	update_ui()
	update_highlight()

	# Если событие забрало последнее очко действия, участник пропускает ход.
	if action_points <= 0 and not game_over:
		await next_turn()
		return

	# Запуск бота

	if current_player == 2 and not game_over:
		await bot_controller.bot_turn()


func next_turn():
	if game_over:
		return
	animating = true

	if current_player == 2:
		completed_rounds += 1

		if completed_rounds % 2 == 0:
			draw_card_before_dice = true

	current_player = 3 - current_player

	board.wall_mode = false
	turn_count += 1

	update_ui()

	await get_tree().create_timer(0.5).timeout

	await start_turn()

# Завершение игры


func finish_game():
	game_over = true
	animating = false
	if current_player == 1:
		hod.text = "Вы победили!"
	else:
		hod.text = "Вы проиграли!"

	clear_highlight()

	board.wall_mode = false
	board.destroy_mode = false
	board.queue_redraw()

# Обучение

func setup_tutorial_ui() -> void:
	tutorial_ui.visible = false
	tutorial_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	tutorial_text.bbcode_enabled = true
	tutorial_text.scroll_active = false
	tutorial_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_text.visible_characters = -1


func is_first_game() -> bool:
	var config := ConfigFile.new()
	if config.load("user://tutorial.cfg") != OK:
		return true
	return not config.get_value("tutorial", "completed", false)


func save_tutorial_completed() -> void:
	var config := ConfigFile.new()
	config.set_value("tutorial", "completed", true)
	var result := config.save("user://tutorial.cfg")
	if result != OK:
		push_warning("Не удалось сохранить прохождение обучения.")


func load_tutorial() -> Array:
	if not FileAccess.file_exists(tutorial_file):
		push_error("Не найден файл обучения: " + tutorial_file)
		return []

	var file := FileAccess.open(tutorial_file, FileAccess.READ)
	if file == null:
		push_error("Не удалось открыть файл обучения: " + tutorial_file)
		return []

	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or not data.has("dialogue"):
		push_error("В JSON обучения должен быть массив 'dialogue'.")
		return []
	if not data["dialogue"] is Array:
		push_error("Поле 'dialogue' должно быть массивом.")
		return []

	return data["dialogue"]


func play_tutorial() -> void:
	var dialogue: Array = load_tutorial()
	if dialogue.is_empty():
		return

	tutorial_active = true
	animating = true
	tutorial_ui.visible = true

	for entry in dialogue:
		if not entry is Dictionary:
			continue

		var speaker := str(entry.get("speaker", "master"))
		var line := str(entry.get("text", ""))

		match speaker:
			"master":
				tutorial_name.text = "Мастер"
			"adventurer":
				tutorial_name.text = "Авантюрист"
			_:
				tutorial_name.text = "Ведущий"

		await show_tutorial_line(line)

	tutorial_ui.visible = false
	tutorial_active = false
	animating = false
	save_tutorial_completed()


func show_tutorial_line(line: String) -> void:
	tutorial_text.text = line
	tutorial_text.visible_characters = 0
	tutorial_typing = true
	tutorial_skip = false

	var total_characters := tutorial_text.get_total_character_count()
	for i in range(total_characters):
		if tutorial_skip:
			break
		tutorial_text.visible_characters = i + 1
		await get_tree().create_timer(tutorial_text_speed).timeout

	tutorial_text.visible_characters = -1
	tutorial_typing = false
	tutorial_continue = false

	while not tutorial_continue:
		await get_tree().process_frame


# ЛКМ ускоряет печать или переводит к следующей реплике.
func _input(event: InputEvent) -> void:
	if not tutorial_active:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if tutorial_typing:
			tutorial_skip = true
		else:
			tutorial_continue = true
		get_viewport().set_input_as_handled()
