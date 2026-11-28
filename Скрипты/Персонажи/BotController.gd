extends Node
@export_group("Основные настройки")
@export_range(0.05, 3.0, 0.05) var bot_delay: float = 0.45
@export var bot_can_place_walls: bool = true

@export_group("Тактика установки стен")
@export_range(0.0, 1.0, 0.05) var wall_chance_when_ahead: float = 0.30
@export_range(0.0, 1.0, 0.05) var wall_chance_when_equal: float = 0.50
@export_range(0.0, 1.0, 0.05) var wall_chance_when_behind: float = 0.80
@export_range(0, 3, 1) var max_walls_per_turn: int = 3
@export_range(0, 3, 1) var max_moves_per_turn: int = 3
@export_range(0, 3, 1) var moves_before_wall: int = 0

@export_group("Движение")
@export_range(0.0, 1.0, 0.05) var random_move_chance: float = 0.15

@export_group("Толчок игрока")
@export_range(1, 4, 1) var push_radius: int = 2

var push_used_this_turn: bool = false
var bot_score: int = 0
var game: Node


# Подключение к игре

func setup(game_ref: Node) -> void:
	game = game_ref


func reset_turn() -> void:
	push_used_this_turn = false


# Особые действия мастера

func get_push_target() -> Vector2i:
	var bot_cell: Vector2i = game.player2.grid_position
	var player_cell: Vector2i = game.player1.grid_position
	var difference: Vector2i = player_cell - bot_cell
	var distance: int = absi(difference.x) + absi(difference.y)

	if distance == 0 or distance > push_radius:
		return Vector2i(-1, -1)

	var direction := Vector2i.ZERO
	if absi(difference.x) > absi(difference.y):
		direction = Vector2i(signi(difference.x), 0)
	else:
		direction = Vector2i(0, signi(difference.y))

	var target: Vector2i = player_cell + direction
	if not game.is_inside(target):
		return Vector2i(-1, -1)
	if target.y == 0:
		return Vector2i(-1, -1)
	if target == bot_cell:
		return Vector2i(-1, -1)
	if game.board.is_blocked(player_cell, target):
		return Vector2i(-1, -1)

	return target


func push_player_back() -> bool:
	if push_used_this_turn or game.action_points <= 0:
		return false

	var target: Vector2i = get_push_target()
	if target == Vector2i(-1, -1):
		return false

	game.audio_manager.play_step()
	await game.player1.move_to(target)
	push_used_this_turn = true
	game.action_points = maxi(0, game.action_points - 1)
	game.update_ui()
	return true


# Ход мастера

# Использует до трёх действий: толчок, установка стен или перемещение.
func bot_turn() -> void:
	if game.game_over or game.current_player != 2:
		return

	game.animating = true
	game.clear_highlight()

	await get_tree().create_timer(bot_delay).timeout

	while game.action_points > 0 and not game.game_over:
		if game.current_player != 2:
			break

		var action_done := false

		# Если игрок подошёл близко, мастер может один раз оттолкнуть его.
		if not push_used_this_turn and get_push_target() != Vector2i(-1, -1):
			action_done = await push_player_back()

		# Сначала оцениваем, выгодно ли поставить стену.
		var path_now: Array[Vector2i] = game.get_bot_path()
		var player_path: Array[Vector2i] = game.get_player_path()
		var can_move: bool = game.moves_used < max_moves_per_turn and path_now.size() >= 2
		var can_place_wall: bool = (
			bot_can_place_walls
			and game.walls_left[1] > 0
			and game.walls_used < max_walls_per_turn
		)

		var wall_chance: float = wall_chance_when_ahead
		if path_now.size() == player_path.size():
			wall_chance = wall_chance_when_equal
		elif path_now.size() > player_path.size():
			wall_chance = wall_chance_when_behind

		if not action_done and can_place_wall:
			var should_place_wall: bool = not can_move
			if can_move and game.moves_used >= moves_before_wall:
				should_place_wall = randf() < wall_chance

			if should_place_wall:
				var wall: Array = find_best_wall_for_bot()
				if not wall.is_empty():
					action_done = game.try_bot_place_wall(wall[0], wall[1])

		# Если стену поставить не получилось, мастер пробует пройти вперёд.
		if not action_done:
			if not can_move:
				break

			var path: Array[Vector2i] = game.get_bot_path()
			if path.size() < 2:
				break

			var next_cell: Vector2i = path[1]
			var available: Array[Vector2i] = game.get_available_cells(game.player2)

			if available.size() > 1 and randf() < random_move_chance:
				next_cell = available.pick_random()

			game.audio_manager.play_step()
			await game.player2.move_to(next_cell)
			await game.board.activate_bonus(next_cell, true)
			await game.resolve_landing_tile(next_cell, 2)
			await game.wait_for_bonus3_choice()

			game.moves_used += 1
			game.action_points = maxi(0, game.action_points - 1)
			game.apply_forced_turn_end()

			if game.game_over:
				return

			game.update_ui()

			if game.player2.grid_position.y == 8:
				game.finish_game()
				return

		if game.game_over:
			return

		if game.action_points > 0:
			await get_tree().create_timer(bot_delay).timeout

	game.animating = false
	game.update_ui()
	game.next_turn()


# Выбор стены

func find_best_wall_for_bot() -> Array:
	var player_path = game.get_player_path()
	var bot_path = game.get_bot_path()

	if player_path.is_empty() or bot_path.is_empty():
		return []

	var player_distance = player_path.size() - 1
	var bot_distance = bot_path.size() - 1

	var old_escape_routes = game.get_available_cells(game.player1).size()
	var best_score = -999
	var best_walls = []

	for y in range(8):
		for x in range(10):
			var cell = Vector2i(x, y)

			for horizontal in [true, false]:
				if not game.board.can_place_wall(cell, horizontal):
					continue

				var wall_cells = [
					cell,
					cell + Vector2i(1, 0),
					cell + Vector2i(0, 1),
					cell + Vector2i(1, 1)
				]

				if game.player2.grid_position in wall_cells:
					continue

				game.board.walls.append([cell, horizontal, 2])

				var new_player_path = game.get_player_path()
				var new_bot_path = game.get_bot_path()

				var valid = (
					not new_player_path.is_empty()
					and not new_bot_path.is_empty()
					and game.has_path(game.player1.grid_position, 0)
					and game.has_path(game.player2.grid_position, 8)
					and not game.has_closed_area()
				)

				var score = -999

				if valid:
					var new_player_distance = new_player_path.size() - 1
					var new_bot_distance = new_bot_path.size() - 1

					var player_delay = new_player_distance - player_distance
					var own_delay = new_bot_distance - bot_distance

					var new_escape_routes = game.get_available_cells(game.player1).size()
					var trap_score = maxi(0, old_escape_routes - new_escape_routes)
					score = player_delay * 5 - own_delay * 4 + trap_score * 3
					if new_escape_routes == 1 and trap_score > 0:
						score += 5
					if player_delay >= 3:
						score += 4

					if game.player1.grid_position.y <= 2:
						score += player_delay * 3

					if player_distance < bot_distance:
						score += player_delay * 2

				game.board.walls.pop_back()

				if score > best_score:
					best_score = score
					best_walls.clear()
					best_walls.append([cell, horizontal])

				elif score == best_score and score > 0:
					best_walls.append([cell, horizontal])

	if best_score <= 0 or best_walls.is_empty():
		return []

	return best_walls.pick_random()
