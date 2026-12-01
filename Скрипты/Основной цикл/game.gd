extends Node2D

const SCENE_FINDER = preload("res://Скрипты/Основной цикл/ScenePathFinder.gd")
const SOUND_MANAGER_SCRIPT = preload("res://Скрипты/Новелла/IntroSoundManager.gd")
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
@onready var pause_root: CanvasItem = get_node_or_null("Pause") as CanvasItem

@export_group("Пауза")
@export_file("*.tscn") var main_menu_scene_path: String = ""

@export_group("Концовки")
@export_file("*.tscn") var tavern_intro_scene_path: String = ""
@export_file("*.json") var victory_ending_file: String = "res://Диалоги/ending_victory.json"
@export_file("*.json") var defeat_ending_file: String = "res://Диалоги/ending_defeat.json"

@export_group("Обучение")
@export_file("*.json") var tutorial_file: String = "res://Диалоги/intro_tutorial.json"
@export_file("*.json") var board_dialogues_file: String = "res://Диалоги/board_dialogues.json"
@export var tutorial_typing_sound: AudioStream
@export_range(0.005, 0.08, 0.005) var tutorial_text_speed: float = 0.025

var sound_manager: Node
var board_dialogues: Dictionary = {}
var story_state := ConfigFile.new()
var story_seen_events: Dictionary = {}
var story_seen_random: Array = []
var story_next_random_round: int = 3
var story_dialogue_active: bool = false

var tutorial_active: bool = false
var tutorial_typing: bool = false
var tutorial_skip: bool = false
var tutorial_continue: bool = false

# Настройки игры

# Основные параметры

@export_group("Правила финиша")
@export_range(0, 1000, 5) var minimum_finish_score: int = 100

var max_cards = 2
var action_points = 0
var max_action_points = 0

var moves_used = 0
var walls_used = 0

var current_player = 1
var turn_count = 1
var completed_rounds = 0

var game_over = false
var ending_active: bool = false
var animating = false
var force_end_turn_after_tile: bool = false

var walls_left = [12, 12]

var score = 0
var final_boss_started: bool = false

# Обычные дуэли: концовка после трёх побед или трёх поражений авантюриста.
var player_duel_wins: int = 0
var player_duel_losses: int = 0
var finish_hint: Label
var pause_overlay: CanvasItem
var pause_continue_button: BaseButton
var pause_exit_button: BaseButton
var pause_menu_open: bool = false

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

# Настройки выдачи карт: первая карта в начале партии, затем раз в 3 полных круга.
const CARD_DRAW_INTERVAL_ROUNDS: int = 3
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

func setup_dialogue_sound() -> void:
	if is_instance_valid(sound_manager):
		sound_manager.queue_free()

	sound_manager = SOUND_MANAGER_SCRIPT.new()
	sound_manager.name = "GameIntroSoundManager"
	add_child(sound_manager)
	sound_manager.call(
		"setup",
		tutorial_typing_sound,
		null,
		null,
		null,
		-30.0
	)

func _ready():
	setup_dialogue_sound()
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
	duel_manager.setup(self)
	if not duel_manager.duel_finished.is_connected(_on_duel_finished):
		duel_manager.duel_finished.connect(_on_duel_finished)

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
	_load_board_dialogues()
	_setup_pause_menu()
	audio_manager.play_music("board")

	start_turn()

# Тестовые дуэли доступны только в Debug-сборке.
# K — обычная дуэль, L — финальная дуэль.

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

func add_score(points: int) -> void:
	# Очки получает только игрок. Действия Мастера никогда не увеличивают счёт.
	if current_player != 1 or points <= 0:
		return
	score += points
	score_label.text = str(score)

# Оставлено для совместимости со старым BotController.
# Вызовы Мастера намеренно ничего не начисляют.
func add_bot_score(_points: int) -> void:
	pass

func get_score_for_player(player_number: int) -> int:
	return score if player_number == 1 else 0

func can_enter_finish(cell: Vector2i, player_number: int) -> bool:
	# Мастер не ограничен очками. Порог 100 действует только на игрока.
	if player_number != 1 or cell.y != 0:
		return true
	return score >= minimum_finish_score

func show_finish_requirement(cell: Vector2i) -> void:
	audio_manager.play_event_sound("error")
	if is_instance_valid(finish_hint):
		finish_hint.queue_free()
	finish_hint = Label.new()
	finish_hint.text = "НУЖНО %d ОЧКОВ! (%d/%d)" % [
		minimum_finish_score, score, minimum_finish_score
	]
	finish_hint.position = board.get_cell_origin(cell) + Vector2(-110, -42)
	finish_hint.size = Vector2(280, 38)
	finish_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finish_hint.z_index = 130
	finish_hint.add_theme_font_size_override("font_size", 19)
	finish_hint.add_theme_color_override("font_color", Color("#FFD76A"))
	finish_hint.add_theme_constant_override("outline_size", 5)
	finish_hint.add_theme_color_override("font_outline_color", Color("#231812"))
	board.add_child(finish_hint)
	var hint_tween := create_tween()
	hint_tween.tween_interval(0.9)
	hint_tween.tween_property(finish_hint, "modulate:a", 0.0, 0.45)
	hint_tween.finished.connect(finish_hint.queue_free)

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

	var player_number: int = 1 if player == player1 else 2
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
				if can_enter_finish(jump_cell, player_number) and jump_cell not in cells:
					cells.append(jump_cell)
			else:
				for side in directions:
					if side == direction or side == -direction:
						continue

					var diagonal = next_cell + side

					if not is_inside(diagonal):
						continue
					if not can_enter_finish(diagonal, player_number):
						continue

					if board.is_blocked(next_cell, diagonal):
						continue

					if diagonal not in cells:
						cells.append(diagonal)
		else:
			if can_enter_finish(next_cell, player_number) and next_cell not in cells:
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
			if cell.y == 0 and not can_enter_finish(cell, 1):
				show_finish_requirement(cell)
			return

		animating = true
		audio_manager.play_card_sound("activate")
		audio_manager.play_bonus("teleport")
		clear_highlight()

		await player1.move_to(cell)
		add_score(5)
		await _activate_player_bonus(cell)
		await resolve_landing_tile(cell, 1)
		if game_over:
			return
		await wait_for_bonus3_choice()

		if player1.grid_position.y == 0:
			await finish_game()
			return

		await finish_card()
		return

	if action_points <= 0:
		return

	if moves_used >= 2:
		return

	if cell not in get_available_cells(player1):
		if cell.y == 0 and not can_enter_finish(cell, 1):
			show_finish_requirement(cell)
		return

	animating = true
	clear_highlight()

	audio_manager.play_step()
	await player1.move_to(cell)
	add_score(5)
	await _activate_player_bonus(cell)
	await resolve_landing_tile(cell, 1)
	if game_over:
		return
	await wait_for_bonus3_choice()

	moves_used += 1
	action_points = maxi(0, action_points - 1)
	apply_forced_turn_end()

	update_ui()

	if player1.grid_position.y == 0:
		await finish_game()
		return

	animating = false

	if action_points <= 0:
		next_turn()
	else:
		update_highlight()

# Обработка новых плиток после открытия клетки на Board.
func _activate_player_bonus(cell: Vector2i) -> void:
	var bonus_type: int = int(board.bonus_cells.get(cell, -1))
	if bonus_type < 0:
		return

	await _play_board_dialogue_event("first_bonus")
	await board.activate_bonus(cell, true)

	if bonus_type == 3 and not game_over and not duel_manager.running:
		await _play_board_dialogue_event("first_duel")
		await duel_manager.play_duel()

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
	add_score(5)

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
	# В «Коридорчиках» нельзя перекрывать маршрут к цели ни одному игроку.
	# Изолированные пустые области без участников разрешены.
	return not has_path(player1.grid_position, 0) or not has_path(player2.grid_position, 8)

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
			if not can_enter_finish(cell, 1):
				continue

			cells.append(cell)

	return cells

func _on_bonus1_collected():
	if current_player == 1:
		audio_manager.play_event_sound("coin")
		add_score(15)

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
	bonus3_options.shuffle()
	if bonus3_options.size() > 3:
		bonus3_options.resize(3)

	# Если все характеристики уже прокачаны, не оставляем ход заблокированным.
	if bonus3_options.is_empty():
		bonus3_choice_open = false
		bonus3_choice_finished.emit()
		return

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
		# Отмена выбора карты не даёт очки.
		board.destroy_mode = false
		board.wall_mode = false
		board.teleport_mode = false
		audio_manager.play_card_sound("cancel")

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
		audio_manager.play_event_sound("error")
		return

	var card_type = card_node.get_meta("card_type", "")

	if card_type == "destroy_wall" and board.walls.is_empty():
		audio_manager.play_event_sound("error")
		return

	if card_type == "teleport" and get_teleport_cells().is_empty():
		audio_manager.play_event_sound("error")
		return

	if card_type == "reveal" and board.get_hidden_bonus_cells().is_empty():
		audio_manager.play_event_sound("error")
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
			audio_manager.play_card_sound("activate")
			audio_manager.play_bonus("blessing")
			animating = true
			board.teleport_mode = false

			var cells = board.get_hidden_bonus_cells()
			cells.shuffle()

			for i in range(mini(3, cells.size())):
				await board.activate_bonus(cells[i])

			await finish_card()

		"curse_master":
			audio_manager.play_card_sound("activate")
			audio_manager.play_bonus("curse")
			board.teleport_mode = false
			dice.force_one_action = true
			await finish_card()
		"duel":
			audio_manager.play_card_sound("activate")
			animating = true
			board.teleport_mode = false
			board.destroy_mode = false
			board.wall_mode = false
			await _play_board_dialogue_event("first_duel")
			await duel_manager.play_duel()
			await finish_card()

func on_wall_destroy_clicked(index: int):
	if active_card_mode != "destroy_wall" or animating:
		return

	if index < 0 or index >= board.walls.size():
		return

	audio_manager.play_card_sound("activate")
	board.remove_wall(index)

	await finish_card()

func finish_card():
	animating = true

	board.destroy_mode = false
	board.wall_mode = false
	board.teleport_mode = false
	active_card_mode = ""

	var used_card = active_card_node
	var used_card_type: String = ""
	if is_instance_valid(used_card):
		used_card_type = str(used_card.get_meta("card_type", ""))

	active_card_node = null
	card_manager.clear_active_card()

	if is_instance_valid(used_card):
		await card_manager.remove_card(used_card)

	# Если третья победа/поражение завершила партию во время дуэли,
	# не начисляем очки за карту и не продолжаем ход.
	if game_over:
		return

	# Телепорт уже начисляет 5 очков в момент перемещения.
	# Остальные завершённые карты дают 5 очков за одно действие.
	if used_card_type != "teleport":
		add_score(5)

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
	add_bot_score(5)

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
		# У Мастера нет карт — он использует только свои три особых действия.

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
		await _try_random_board_dialogue()

		if completed_rounds % CARD_DRAW_INTERVAL_ROUNDS == 0:
			draw_card_before_dice = true

	current_player = 3 - current_player

	board.wall_mode = false
	turn_count += 1

	update_ui()

	await get_tree().create_timer(0.5).timeout

	await start_turn()

# Завершение игры

func _on_duel_finished(loser: String) -> void:
	# Финальная дуэль на финише обрабатывается отдельно в finish_game().
	if final_boss_started or game_over or ending_active:
		return

	if loser == "master":
		player_duel_wins += 1
		print("Победы авантюриста в дуэлях: ", player_duel_wins, "/3")
	elif loser == "player":
		player_duel_losses += 1
		print("Поражения авантюриста в дуэлях: ", player_duel_losses, "/3")

	if player_duel_wins >= 3:
		game_over = true
		animating = true
		clear_highlight()
		board.wall_mode = false
		board.destroy_mode = false
		board.teleport_mode = false
		board.set_process_input(false)
		board.set_process(false)
		board.queue_redraw()
		hod.text = ""
		audio_manager.stop_music(0.8)
		audio_manager.play_bonus("victory")
		await _play_ending_and_return(true)
	elif player_duel_losses >= 3:
		game_over = true
		animating = true
		clear_highlight()
		board.wall_mode = false
		board.destroy_mode = false
		board.teleport_mode = false
		board.set_process_input(false)
		board.set_process(false)
		board.queue_redraw()
		hod.text = ""
		audio_manager.stop_music(0.8)
		audio_manager.play_bonus("defeat")
		await _play_ending_and_return(false)

func finish_game() -> void:
	if game_over or ending_active:
		return
	var winning_cell: Vector2i = player1.grid_position if current_player == 1 else player2.grid_position
	var target_y: int = 0 if current_player == 1 else 8
	if winning_cell.y != target_y:
		return
	if not can_enter_finish(winning_cell, current_player):
		if current_player == 1:
			show_finish_requirement(winning_cell)
		return

	# Игрок с нужным количеством очков запускает финальную битву.
	if current_player == 1:
		if final_boss_started or duel_manager.running:
			return

		final_boss_started = true
		animating = true
		board.wall_mode = false
		board.destroy_mode = false
		board.teleport_mode = false
		clear_highlight()
		board.queue_redraw()

		var loser: String = await duel_manager.play_duel(true)
		if loser.is_empty():
			final_boss_started = false
			animating = false
			return

		game_over = true
		animating = false
		var player_won := loser == "master"
		hod.text = ""
		audio_manager.play_bonus("victory" if player_won else "defeat")
		update_ui()
		await _play_ending_and_return(player_won)
		return

	# Мастер по-прежнему может прийти к финишу по своим правилам.
	game_over = true
	animating = false
	clear_highlight()
	board.wall_mode = false
	board.destroy_mode = false
	board.teleport_mode = false
	board.queue_redraw()
	hod.text = ""
	audio_manager.stop_music(0.8)
	audio_manager.play_bonus("defeat")
	await _play_ending_and_return(false)

func _play_ending_and_return(player_won: bool) -> void:
	if ending_active:
		return
	ending_active = true
	animating = true
	var dialogue_path: String = victory_ending_file if player_won else defeat_ending_file
	var lines: Array = []
	if FileAccess.file_exists(dialogue_path):
		var file := FileAccess.open(dialogue_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary and parsed.get("dialogue", null) is Array:
				lines = parsed["dialogue"]
	if lines.is_empty():
		push_error("Не загружена концовка: " + dialogue_path)
	else:
		await _play_board_dialogue(lines)

	await get_tree().create_timer(0.3).timeout
	var scene_path: String = SCENE_FINDER.find_scene(tavern_intro_scene_path, "TavernIntro.tscn")
	if scene_path.is_empty():
		push_error("Укажи путь к TavernIntro.tscn в Game / Концовки / Tavern Intro Scene Path.")
		ending_active = false
		return

	get_tree().paused = false
	var transition := get_node_or_null("/root/SceneTransition")
	if transition != null and transition.has_method("change_scene"):
		await transition.change_scene(scene_path, 0.8)
	else:
		var error := get_tree().change_scene_to_file(scene_path)
		if error != OK:
			push_error("Не удалось открыть TavernIntro: " + str(error))

# Обучение

# Диалоги настольной части
func _load_board_dialogues() -> void:
	if not FileAccess.file_exists(board_dialogues_file):
		push_warning("Файл диалогов не найден: " + board_dialogues_file)
		return

	var file := FileAccess.open(board_dialogues_file, FileAccess.READ)
	if file == null:
		push_warning("Не удалось открыть файл диалогов: " + board_dialogues_file)
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		board_dialogues = parsed
	else:
		push_warning("Некорректный JSON диалогов: " + board_dialogues_file)
		return

	if story_state.load("user://board_dialogue_state.cfg") == OK:
		story_seen_events = story_state.get_value("story", "seen_events", {})
		story_seen_random = story_state.get_value("story", "seen_random", [])
		story_next_random_round = int(story_state.get_value("story", "next_random_round", 3))

func _save_board_dialogue_state() -> void:
	story_state.set_value("story", "seen_events", story_seen_events)
	story_state.set_value("story", "seen_random", story_seen_random)
	story_state.set_value("story", "next_random_round", story_next_random_round)
	story_state.save("user://board_dialogue_state.cfg")

func _play_board_dialogue_event(event_id: String) -> void:
	if duel_manager.running or tutorial_active or story_dialogue_active:
		return
	if bool(story_seen_events.get(event_id, false)):
		return

	var events: Dictionary = board_dialogues.get("events", {})
	var lines: Array = events.get(event_id, [])
	if lines.is_empty():
		return

	story_seen_events[event_id] = true
	_save_board_dialogue_state()
	await _play_board_dialogue(lines)

func _try_random_board_dialogue() -> void:
	if duel_manager.running or game_over or tutorial_active or story_dialogue_active:
		return
	if bonus3_choice_open or completed_rounds < story_next_random_round:
		return

	var settings: Dictionary = board_dialogues.get("settings", {})
	var chance: float = float(settings.get("random_chance_per_round", 0.035))
	if randf() >= chance:
		return

	var entries: Array = board_dialogues.get("random_dialogues", [])
	var available: Array = []
	for entry in entries:
		if entry is Dictionary:
			var entry_id := str(entry.get("id", ""))
			if not entry_id.is_empty() and entry_id not in story_seen_random:
				available.append(entry)

	if available.is_empty():
		story_seen_random.clear()
		available = entries.duplicate()

	if available.is_empty():
		return

	available.shuffle()
	var selected: Dictionary = available[0]
	var selected_id := str(selected.get("id", ""))
	var lines: Array = selected.get("lines", [])
	if lines.is_empty():
		return

	story_seen_random.append(selected_id)
	story_next_random_round = completed_rounds + int(settings.get("random_cooldown_rounds", 3))
	_save_board_dialogue_state()
	await _play_board_dialogue(lines)

func _play_board_dialogue(lines: Array) -> void:
	if lines.is_empty() or story_dialogue_active or duel_manager.running:
		return

	story_dialogue_active = true
	var was_animating: bool = animating
	animating = true
	tutorial_active = true
	tutorial_ui.visible = true
	tutorial_ui.pivot_offset = tutorial_ui.size * 0.5

	var settings: Dictionary = board_dialogues.get("settings", {})
	var camera: Camera2D = get_viewport().get_camera_2d()
	var panel_position: Vector2 = tutorial_ui.position
	var panel_scale: Vector2 = tutorial_ui.scale
	var panel_target_position: Vector2 = panel_position + Vector2(0.0, float(settings.get("dialogue_panel_y_offset", -22.0)))
	var panel_target_scale: Vector2 = panel_scale * float(settings.get("dialogue_panel_scale_multiplier", 0.82))
	var duration: float = float(settings.get("camera_tween_seconds", 0.35))
	var camera_zoom: Vector2

	if is_instance_valid(camera):
		camera_zoom = camera.zoom

	var enter_tween := create_tween().set_parallel(true)
	enter_tween.tween_property(tutorial_ui, "position", panel_target_position, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	enter_tween.tween_property(tutorial_ui, "scale", panel_target_scale, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(camera):
		var zoom_multiplier: float = float(settings.get("camera_zoom_multiplier", 1.12))
		enter_tween.tween_property(camera, "zoom", camera_zoom * zoom_multiplier, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await enter_tween.finished

	for line_data in lines:
		if not line_data is Dictionary:
			continue
		var speaker := str(line_data.get("speaker", "master"))
		match speaker:
			"adventurer":
				tutorial_name.text = "Авантюрист"
			"master":
				tutorial_name.text = "Мастер"
			_:
				tutorial_name.text = "Ведущий"
		await show_tutorial_line(str(line_data.get("text", "")))

	var exit_tween := create_tween().set_parallel(true)
	exit_tween.tween_property(tutorial_ui, "position", panel_position, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	exit_tween.tween_property(tutorial_ui, "scale", panel_scale, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(camera):
		exit_tween.tween_property(camera, "zoom", camera_zoom, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await exit_tween.finished

	tutorial_ui.visible = false
	tutorial_active = false
	story_dialogue_active = false
	animating = was_animating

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
	var sound_character_count := 0
	for i in range(total_characters):
		if tutorial_skip:
			break
		tutorial_text.visible_characters = i + 1

		var current_character := line.substr(i, 1)
		if _is_dialogue_sound_character(current_character):
			sound_character_count += 1
			if sound_character_count % 3 == 0 and is_instance_valid(sound_manager):
				sound_manager.call("play_typing_tick")

		await get_tree().create_timer(tutorial_text_speed).timeout

	tutorial_text.visible_characters = -1
	tutorial_typing = false
	tutorial_continue = false

	while not tutorial_continue:
		await get_tree().process_frame

func _is_dialogue_sound_character(character_text: String) -> bool:
	if character_text.strip_edges().is_empty():
		return false
	return character_text not in [".", ",", "!", "?", ":", ";", "—", "…"]

func _input(event: InputEvent) -> void:
	if not tutorial_active:
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if tutorial_typing:
			tutorial_skip = true
		else:
			if is_instance_valid(sound_manager):
				sound_manager.call("play_typing_tick")
			tutorial_continue = true
		get_viewport().set_input_as_handled()

func _setup_pause_menu() -> void:
	# Используются уже существующие узлы из game.tscn:
	# Pause/DarkOverlay, Pause/Label, Pause/ExitButton, Pause/ContinueButton.
	if not is_instance_valid(pause_root):
		pause_root = get_node_or_null("Control/Pause") as CanvasItem
	if not is_instance_valid(pause_root):
		push_error("Не найден узел Pause. Ожидается Pause/DarkOverlay, Label, ExitButton и ContinueButton.")
		return

	pause_root.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_root.visible = false

	pause_overlay = pause_root.get_node_or_null("DarkOverlay") as CanvasItem
	pause_continue_button = pause_root.get_node_or_null("ContinButton") as BaseButton
	pause_exit_button = pause_root.get_node_or_null("ExitButton") as BaseButton

	var pause_label := pause_root.get_node_or_null("Label") as Label
	if pause_label != null:
		pause_label.text = "ПАУЗА"

	if pause_overlay != null:
		pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_continue_button != null:
		pause_continue_button.process_mode = Node.PROCESS_MODE_ALWAYS
		if not pause_continue_button.pressed.is_connected(_resume_game):
			pause_continue_button.pressed.connect(_resume_game)
		if not pause_continue_button.mouse_entered.is_connected(_play_ui_hover):
			pause_continue_button.mouse_entered.connect(_play_ui_hover)
	else:
		push_error("Не найден Pause/ContinButton.")

	if pause_exit_button != null:
		pause_exit_button.process_mode = Node.PROCESS_MODE_ALWAYS
		if not pause_exit_button.pressed.is_connected(_go_to_main_menu):
			pause_exit_button.pressed.connect(_go_to_main_menu)
		if not pause_exit_button.mouse_entered.is_connected(_play_ui_hover):
			pause_exit_button.mouse_entered.connect(_play_ui_hover)
	else:
		push_error("Не найден Pause/ExitButton.")

	var open_button := get_node_or_null("Control/PauseButton") as BaseButton
	if open_button == null:
		open_button = get_node_or_null("PauseButton") as BaseButton
	if open_button != null:
		open_button.process_mode = Node.PROCESS_MODE_ALWAYS
		if not open_button.pressed.is_connected(_open_pause_menu):
			open_button.pressed.connect(_open_pause_menu)
		if not open_button.mouse_entered.is_connected(_play_ui_hover):
			open_button.mouse_entered.connect(_play_ui_hover)

func _play_ui_hover() -> void:
	if is_instance_valid(audio_manager):
		audio_manager.play_bonus("hover")

func _open_pause_menu() -> void:
	if pause_menu_open or game_over or duel_manager.running or tutorial_active or bonus3_choice_open:
		return
	if not is_instance_valid(pause_root):
		return
	pause_menu_open = true
	pause_root.visible = true
	audio_manager.play_bonus("pause")
	audio_manager.set_music_ducked(true)
	get_tree().paused = true

func _resume_game() -> void:
	if not pause_menu_open:
		return
	audio_manager.play_bonus("click")
	get_tree().paused = false
	pause_menu_open = false
	if is_instance_valid(pause_root):
		pause_root.visible = false
	audio_manager.play_bonus("resume")
	audio_manager.set_music_ducked(false)
 
func _go_to_main_menu() -> void:
	var target: String = SCENE_FINDER.find_scene(main_menu_scene_path, "MainMenu.tscn")
	if target.is_empty():
		push_warning("Главное меню! Отсутсвует сцена!")
		return
	audio_manager.play_bonus("click")
	get_tree().paused = false
	pause_menu_open = false
	audio_manager.stop_music(0.35)
	await get_tree().create_timer(0.36).timeout
	get_tree().change_scene_to_file(target)
