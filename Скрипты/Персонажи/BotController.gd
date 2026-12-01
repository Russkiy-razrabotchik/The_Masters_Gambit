extends Node

@export_group("Основные настройки")
@export_range(0.05, 3.0, 0.05) var bot_delay: float = 0.45
@export var bot_can_place_walls: bool = true

@export_group("Тактика установки стен")
@export_range(0.0, 1.0, 0.05) var wall_chance_when_ahead: float = 0.35
@export_range(0.0, 1.0, 0.05) var wall_chance_when_equal: float = 0.50
@export_range(0.0, 1.0, 0.05) var wall_chance_when_behind: float = 0.65
@export_range(0, 3, 1) var max_walls_per_turn: int = 3
@export_range(0, 2, 1) var max_moves_per_turn: int = 2

@export_group("Движение")
# Небольшое разнообразие среди одинаково хороших маршрутов.
@export_range(0.0, 1.0, 0.05) var random_move_chance: float = 0.05

@export_group("Толчок игрока")
@export_range(1, 4, 1) var push_radius: int = 2

var push_used_this_turn: bool = false
var game: Node
var _best_wall_score: float = -9999.0
var _last_bot_cell: Vector2i = Vector2i(-1, -1)

func setup(game_ref: Node) -> void:
	game = game_ref

func reset_turn() -> void:
	push_used_this_turn = false

func get_push_target() -> Vector2i:
	var bot_cell: Vector2i = game.player2.grid_position
	var player_cell: Vector2i = game.player1.grid_position
	var difference: Vector2i = player_cell - bot_cell
	var distance: int = absi(difference.x) + absi(difference.y)

	if distance == 0 or distance > push_radius:
		return Vector2i(-1, -1)

	var original_path: Array[Vector2i] = game.get_player_path()
	if original_path.is_empty():
		return Vector2i(-1, -1)

	var original_distance: int = original_path.size() - 1
	var best_gain: int = 0
	var best_target: Vector2i = Vector2i(-1, -1)
	var directions: Array[Vector2i] = [
		Vector2i(0, 1), Vector2i(1, 0),
		Vector2i(-1, 0), Vector2i(0, -1)
	]

	for direction in directions:
		if direction.x * difference.x + direction.y * difference.y <= 0:
			continue

		var target: Vector2i = player_cell + direction
		if not game.is_inside(target):
			continue
		if target == bot_cell or target.y == 0:
			continue
		if game.board.is_blocked(player_cell, target):
			continue

		var new_path: Array[Vector2i] = game.find_shortest_path(target, bot_cell, 0)
		if new_path.is_empty():
			continue

		var gain: int = new_path.size() - 1 - original_distance
		if gain > best_gain:
			best_gain = gain
			best_target = target

	return best_target

func push_player_back() -> bool:
	if push_used_this_turn or game.action_points != 3:
		return false

	var target: Vector2i = get_push_target()
	if target == Vector2i(-1, -1):
		return false

	game.audio_manager.play_step()
	await game.player1.move_to(target)
	push_used_this_turn = true
	game.action_points = 0
	game.update_ui()
	return true

# Главный цикл хода: сперва оцениваем победу и полезные действия,
# затем выбираем между перемещением, толчком и стеной.
func bot_turn() -> void:
	if game.game_over or game.current_player != 2:
		return

	game.animating = true
	game.clear_highlight()
	await get_tree().create_timer(bot_delay).timeout

	# Особое действие выбирается только в начале хода с тремя ОД.
	if game.action_points == 3 and game.moves_used == 0 and game.walls_used == 0:
		await _try_special_action()

	while game.action_points > 0 and not game.game_over:
		if game.current_player != 2 or game.moves_used >= mini(2, max_moves_per_turn):
			break
		if not await _move_one_step():
			break
		if game.game_over:
			return
		if game.action_points > 0:
			await get_tree().create_timer(bot_delay).timeout

	if game.game_over:
		return
	game.animating = false
	game.update_ui()
	if game.current_player == 2:
		game.next_turn()

func _try_special_action() -> void:
	var bot_path: Array[Vector2i] = game.get_bot_path()
	var player_path: Array[Vector2i] = game.get_player_path()
	if bot_path.is_empty() or player_path.is_empty():
		return
	var bot_distance: int = bot_path.size() - 1
	var player_distance: int = player_path.size() - 1
	if bot_distance <= mini(2, max_moves_per_turn):
		return

	# Три стены — одно специальное действие, без смешивания с движением.
	if bot_can_place_walls and game.walls_left[1] >= 3 and max_walls_per_turn >= 3:
		var plan: Array = []
		for i in range(3):
			var wall: Array = find_best_wall_for_bot()
			if wall.is_empty():
				break
			plan.append(wall)
			game.board.walls.append([wall[0], wall[1], 2])
		var gain: int = game.get_player_path().size() - 1 - player_distance
		var own_delay: int = game.get_bot_path().size() - 1 - bot_distance
		for i in range(plan.size()):
			game.board.walls.pop_back()
		if plan.size() == 3 and gain - own_delay >= 3:
			if _should_build_wall(player_distance, bot_distance, true, player_distance <= 3):
				for wall in plan:
					if not game.try_bot_place_wall(wall[0], wall[1]):
						break
					if game.action_points > 0:
						await get_tree().create_timer(bot_delay).timeout
				if game.walls_used > 0:
					game.action_points = 0
					game.update_ui()
					return

	# Толчок только если он действительно ухудшает маршрут игрока.
	var target: Vector2i = get_push_target()
	if target != Vector2i(-1, -1):
		var displaced: Array[Vector2i] = game.find_shortest_path(target, game.player2.grid_position, 0)
		if not displaced.is_empty():
			var push_gain: int = displaced.size() - 1 - player_distance
			if push_gain >= 3 or (player_distance <= 3 and bot_distance > player_distance and push_gain >= 1):
				if await push_player_back():
					return

	var upgrades: int = game.bon_pow + game.bon_her + game.bon_bro + game.bon_shi + game.bon_crit
	if bot_distance > player_distance and upgrades <= 2 and not game.duel_manager.running:
		if randf() < 0.20:
			game.action_points = 0
			game.update_ui()
			await game.duel_manager.play_duel()

func _move_one_step() -> bool:
	var next_cell: Vector2i = _choose_move_cell()
	if next_cell == Vector2i(-1, -1):
		return false

	_last_bot_cell = game.player2.grid_position
	game.audio_manager.play_step()
	await game.player2.move_to(next_cell)
	await game.board.activate_bonus(next_cell, true)
	await game.resolve_landing_tile(next_cell, 2)

	if game.game_over:
		return true

	await game.wait_for_bonus3_choice()
	if game.game_over:
		return true

	game.moves_used += 1
	game.action_points = maxi(0, game.action_points - 1)
	game.apply_forced_turn_end()
	game.update_ui()

	if game.player2.grid_position.y == 8:
		game.finish_game()

	return true

# Выбираем ЛЕГАЛЬНЫЙ ход с минимальным оставшимся путём.
# При равной длине учитываем количество выходов и избегаем хождения туда-сюда.
func _choose_move_cell() -> Vector2i:
	var available: Array[Vector2i] = game.get_available_cells(game.player2)
	if available.is_empty():
		return Vector2i(-1, -1)

	var current: Vector2i = game.player2.grid_position
	var opponent: Vector2i = game.player1.grid_position
	var best_score: float = -999999.0
	var best_cells: Array[Vector2i] = []

	for candidate in available:
		var path: Array[Vector2i] = game.find_shortest_path(candidate, opponent, 8)
		if path.is_empty():
			continue

		var distance: int = path.size() - 1
		var score: float = -float(distance) * 12.0
		var neighbors: Array[Vector2i] = game.get_path_neighbors(candidate, opponent)
		score += float(mini(neighbors.size(), 3)) * 0.35
		score += float(candidate.y - current.y) * 0.20

		if candidate == _last_bot_cell:
			score -= 1.5

		# Только УЖЕ открытые ловушки влияют на решение.
		# Скрытое содержимое клеток Мастер не подсматривает.
		if game.board.bonus_opened.get(candidate, false) and not game.board.bonus_collected.get(candidate, false):
			var bonus_type: int = int(game.board.bonus_cells.get(candidate, -1))
			if bonus_type == 4 or bonus_type == 7:
				score -= 2.0

		if candidate.y == 8:
			score += 10000.0

		if score > best_score + 0.001:
			best_score = score
			best_cells.clear()
			best_cells.append(candidate)
		elif absf(score - best_score) <= 0.001:
			best_cells.append(candidate)

	if best_cells.is_empty():
		return Vector2i(-1, -1)

	# Случайность допускается лишь между равноценными ходами.
	if best_cells.size() > 1 and randf() < random_move_chance:
		return best_cells.pick_random()

	return best_cells[0]

func _should_build_wall(
	player_distance: int,
	bot_distance: int,
	can_move: bool,
	emergency: bool
) -> bool:
	# Бессмысленные стены не строим даже при большом запасе стен.
	if _best_wall_score < 5.0:
		return false

	if not can_move:
		return true

	var chance: float = wall_chance_when_ahead
	if bot_distance == player_distance:
		chance = wall_chance_when_equal
	elif bot_distance > player_distance:
		chance = wall_chance_when_behind

	if emergency:
		chance = maxf(chance, 0.85)
	if _best_wall_score >= 12.0:
		chance = maxf(chance, 0.85)
	if game.walls_used >= 1:
		chance *= 0.75
	if game.walls_left[1] <= 2 and not emergency:
		chance *= 0.6

	return randf() < chance

# Проверяем все допустимые стены, временно добавляя их ТОЛЬКО
# в массив логики. Настоящая установка выполняется через game.gd.
func find_best_wall_for_bot() -> Array:
	_best_wall_score = -9999.0

	var player_path: Array[Vector2i] = game.get_player_path()
	var bot_path: Array[Vector2i] = game.get_bot_path()
	if player_path.is_empty() or bot_path.is_empty():
		return []

	var player_distance: int = player_path.size() - 1
	var bot_distance: int = bot_path.size() - 1
	var old_player_exits: int = game.get_available_cells(game.player1).size()
	var old_bot_exits: int = game.get_available_cells(game.player2).size()
	var best_walls: Array = []

	for y in range(8):
		for x in range(10):
			var cell: Vector2i = Vector2i(x, y)
			for horizontal in [true, false]:
				if not game.board.can_place_wall(cell, horizontal):
					continue

				game.board.walls.append([cell, horizontal, 2])

				var new_player_path: Array[Vector2i] = game.get_player_path()
				var new_bot_path: Array[Vector2i] = game.get_bot_path()
				var score: float = -9999.0

				if not new_player_path.is_empty() and not new_bot_path.is_empty():
					var player_delay: int = new_player_path.size() - 1 - player_distance
					var own_delay: int = new_bot_path.size() - 1 - bot_distance

					# Стена должна удлинять маршрут игрока и не мешать Мастеру сильнее.
					if player_delay > 0 and own_delay <= player_delay:
						# Те же ограничения, что и при реальной установке.
						if (
							game.has_path(game.player1.grid_position, 0)
							and game.has_path(game.player2.grid_position, 8)
						):
							var player_exits: int = game.get_available_cells(game.player1).size()
							var bot_exits: int = game.get_available_cells(game.player2).size()
							score = float(player_delay) * 6.0 - float(own_delay) * 7.0
							score += float(maxi(0, old_player_exits - player_exits)) * 1.5
							score -= float(maxi(0, old_bot_exits - bot_exits)) * 1.0

							if player_distance <= 2:
								score += float(player_delay) * 3.0
							if player_distance < bot_distance:
								score += float(player_delay) * 2.0
							if bot_distance <= 2:
								score -= 5.0
							if game.walls_used > 0:
								score -= 1.5

							# При равной пользе предпочитаем стену около пути игрока.
							if player_path.size() > 1:
								var next_player_cell: Vector2i = player_path[1]
								var proximity: int = (
									absi(cell.x - next_player_cell.x)
									+ absi(cell.y - next_player_cell.y)
								)
								score += maxf(0.0, 1.5 - float(proximity) * 0.35)

				game.board.walls.pop_back()

				if score > _best_wall_score + 0.001:
					_best_wall_score = score
					best_walls.clear()
					best_walls.append([cell, horizontal])
				elif absf(score - _best_wall_score) <= 0.001 and score >= 5.0:
					best_walls.append([cell, horizontal])

	if _best_wall_score < 5.0 or best_walls.is_empty():
		return []

	return best_walls.pick_random()
