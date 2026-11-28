extends Node


# Бонусные плитки: обрабатывает награды и штрафы при наступлении.
## Обрабатывает новые плитки: сокровище, ловушку, портал, благословение,
## проклятие и восстановление здоровья.

@export_group("Портал")
@export_range(1, 5, 1) var portal_radius: int = 3

@export_group("Ресурсы")
@export_range(1, 30, 1) var max_wall_stock: int = 12

var game: Node
var resolved_cells: Dictionary = {}


# Подключение к игре

func setup(game_ref: Node) -> void:
	game = game_ref


# Обработка бонусных плиток

func resolve_tile(cell: Vector2i, player_number: int) -> void:
	if game == null or not game.board.bonus_cells.has(cell):
		return

	if not game.board.bonus_collected.get(cell, false):
		return

	# Board.activate_bonus может быть вызван повторно при возвращении на уже открытую клетку.
	# Каждая новая плитка срабатывает только один раз за партию.
	if resolved_cells.get(cell, false):
		return

	var bonus_type: int = int(game.board.bonus_cells[cell])
	if bonus_type not in [1, 4, 5, 6, 7, 8]:
		return

	resolved_cells[cell] = true
	match bonus_type:
		1:
			await _treasure(player_number, cell)
		4:
			_trap(cell)
		5:
			await _portal(cell, player_number)
		6:
			_random_blessing(player_number, cell)
		7:
			await _curse(player_number, cell)
		8:
			await _heal(player_number, cell)


# Эффекты плиток

func _treasure(player_number: int, cell: Vector2i) -> void:
	if player_number == 1:
		if game.card_manager.get_card_count() < game.max_cards:
			await game.card_manager.draw_card()
			_show_feedback(cell, "НОВАЯ КАРТА!", Color("#FFD76A"))
		else:
			_give_extra_action()
			_show_feedback(cell, "+1 ОД", Color("#FFD76A"))
	else:
		_give_extra_action()
		_show_feedback(cell, "+1 ОД МАСТЕРУ", Color("#FFD76A"))


# Ловушка: после оплаты текущего перемещения ход сразу заканчивается.

func _trap(cell: Vector2i) -> void:
	game.force_end_turn_after_tile = true
	_show_feedback(cell, "ЛОВУШКА! ХОД ЗАКОНЧЕН", Color("#FF7770"))


# Портал: телепортирует в случайную свободную клетку на расстоянии до N шагов.
# Стены не учитываются, а бонус на точке назначения не активируется повторно.

func _portal(origin: Vector2i, player_number: int) -> void:
	var candidates: Array[Vector2i] = _get_portal_candidates(origin, player_number)
	if candidates.is_empty():
		_give_extra_action()
		_show_feedback(origin, "ПОРТАЛ НЕ СРАБОТАЛ: +1 ОД", Color("#BFA6FF"))
		return

	var target: Vector2i = candidates.pick_random()
	var actor = game.player1 if player_number == 1 else game.player2
	await actor.move_to(target)
	await game.board.activate_bonus(target, false)
	_show_feedback(target, "ТЕЛЕПОРТАЦИЯ!", Color("#BFA6FF"))

	if player_number == 1 and game.player1.grid_position.y == 0:
		game.finish_game()
	elif player_number == 2 and game.player2.grid_position.y == 8:
		game.finish_game()


func _get_portal_candidates(origin: Vector2i, player_number: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var opponent: Vector2i = game.player2.grid_position if player_number == 1 else game.player1.grid_position
	var actor_cell: Vector2i = game.player1.grid_position if player_number == 1 else game.player2.grid_position

	for y in range(-portal_radius, portal_radius + 1):
		for x in range(-portal_radius, portal_radius + 1):
			if absi(x) + absi(y) > portal_radius:
				continue

			var candidate := origin + Vector2i(x, y)
			if candidate == origin or candidate == actor_cell or candidate == opponent:
				continue
			if not game.is_inside(candidate):
				continue
			result.append(candidate)

	return result


# Благословение: игроку — случайная характеристика, мастеру — случайный ресурсный бафф.

func _random_blessing(player_number: int, cell: Vector2i) -> void:
	if player_number == 1:
		var available: Array[String] = []
		for stat_name in ["bon_pow", "bon_her", "bon_shi", "bon_bro", "bon_crit"]:
			if game.get_bonus_stat(stat_name) < 3:
				available.append(stat_name)

		if available.is_empty():
			_give_extra_action()
			_show_feedback(cell, "+1 ОД", Color("#9DFFAE"))
			return

		var selected: String = available.pick_random()
		game.add_bonus_stat(selected, 1)
		_show_feedback(cell, "+1 " + _stat_title(selected), Color("#9DFFAE"))
	else:
		var choices: Array[String] = ["action"]
		if game.walls_left[1] < max_wall_stock:
			choices.append("wall")
		var reward: String = choices.pick_random()
		if reward == "wall":
			_change_wall_stock(2, 1)
			_show_feedback(cell, "+1 СТЕНА МАСТЕРУ", Color("#9DFFAE"))
		else:
			_give_extra_action()
			_show_feedback(cell, "+1 ОД МАСТЕРУ", Color("#9DFFAE"))


# Выдаёт случайное улучшение, в том числе когда Bonus3 открывает бот.
func give_random_blessing(player_number: int) -> void:
	# Используется, если бот открывает старую плитку Bonus3.
	_random_blessing(player_number, game.player2.grid_position if player_number == 2 else game.player1.grid_position)


# Восстанавливает сердце, а при полном здоровье возвращает очко действия.
func _heal(player_number: int, cell: Vector2i) -> void:
	var restored: bool = false
	if is_instance_valid(game.duel_manager):
		restored = await game.duel_manager.restore_one_heart(player_number)
	if restored:
		_show_feedback(cell, "+1 СЕРДЦЕ", Color("#FF8B9B"))
	else:
		# При обычном перемещении возвращаем ОД, которое спишется после эффекта.
		# Телепорт-карта уже оплатила действие до активации плитки.
		if game.active_card_mode != "teleport":
			game.action_points += 1
		game.update_ui()
		_show_feedback(cell, "+1 ОД", Color("#FF8B9B"))


# Проклятие: случайная потеря карты, действия или уровня прокачки.

func _curse(player_number: int, cell: Vector2i) -> void:
	var penalties: Array[String] = []

	if player_number == 1:
		var available_cards: Array[Control] = game.card_manager.get_cards()
		# Нельзя случайно удалить карту, которая прямо сейчас используется для телепорта.
		if is_instance_valid(game.active_card_node):
			available_cards.erase(game.active_card_node)
		if not available_cards.is_empty():
			penalties.append("card")
		if game.action_points > 1:
			penalties.append("action")
		for stat_name in ["bon_pow", "bon_her", "bon_shi", "bon_bro", "bon_crit"]:
			if game.get_bonus_stat(stat_name) > 0:
				penalties.append("upgrade:" + stat_name)
	else:
		if game.action_points > 1:
			penalties.append("action")
		if game.walls_left[1] > 0:
			penalties.append("wall")

	if penalties.is_empty():
		game.force_end_turn_after_tile = true
		_show_feedback(cell, "ПРОКЛЯТИЕ!", Color("#D89AFF"))
		return

	var penalty: String = penalties.pick_random()
	if penalty == "card":
		var cards: Array[Control] = game.card_manager.get_cards()
		if is_instance_valid(game.active_card_node):
			cards.erase(game.active_card_node)
		if not cards.is_empty():
			await game.card_manager.remove_card(cards.pick_random())
		_show_feedback(cell, "ПОТЕРЯ КАРТЫ!", Color("#D89AFF"))
	elif penalty == "action":
		_lose_action_point()
		_show_feedback(cell, "−1 ОЧКО ДЕЙСТВИЯ", Color("#D89AFF"))
	elif penalty == "wall":
		_change_wall_stock(2, -1)
		_show_feedback(cell, "МАСТЕР ПОТЕРЯЛ СТЕНУ", Color("#D89AFF"))
	elif penalty.begins_with("upgrade:"):
		var stat_name := penalty.trim_prefix("upgrade:")
		game.set_bonus_stat(stat_name, game.get_bonus_stat(stat_name) - 1)
		_show_feedback(cell, "−1 " + _stat_title(stat_name), Color("#D89AFF"))


# Вспомогательные функции

func _lose_action_point() -> void:
	if game.action_points <= 1:
		game.force_end_turn_after_tile = true
	else:
		game.action_points = maxi(1, game.action_points - 1)
		game.max_action_points = maxi(game.action_points, game.max_action_points - 1)
	game.update_ui()


func _give_extra_action() -> void:
	game.action_points += 1
	game.max_action_points += 1
	game.update_ui()


func _change_wall_stock(player_number: int, delta: int) -> void:
	var index := player_number - 1
	game.walls_left[index] = clampi(game.walls_left[index] + delta, 0, max_wall_stock)
	game.board.update_wall_count(player_number, game.walls_left[index])
	if player_number == 1 and is_instance_valid(game.wall_stand):
		game.wall_stand.set_wall_count(game.walls_left[0])


func _stat_title(stat_name: String) -> String:
	match stat_name:
		"bon_pow": return "МЕЧ"
		"bon_her": return "СЕРДЦЕ"
		"bon_shi": return "ЩИТ"
		"bon_bro": return "БРОНЯ"
		"bon_crit": return "КРИТ"
	return "БОНУС"


func _show_feedback(cell: Vector2i, message: String, color: Color) -> void:
	if game == null or game.board == null:
		return

	var label := Label.new()
	label.text = message

	label.position = game.board.get_cell_origin(cell) + Vector2(-42, -30)
	label.size = Vector2(150, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.z_index = 120

	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color("#241710"))

	if game.board.bonus_feedback_font != null:
		label.add_theme_font_override(
			"font",
			game.board.bonus_feedback_font
		)

	game.board.add_child(label)

	# Ждём и плавно скрываем надпись.
	var duration: float = game.board.bonus_feedback_duration
	var fade_time: float = minf(
		game.board.bonus_feedback_fade_time,
		duration
	)

	var tween := create_tween()
	tween.tween_interval(maxf(0.0, duration - fade_time))
	tween.tween_property(
		label,
		"modulate:a",
		0.0,
		fade_time
	)
	tween.finished.connect(label.queue_free)
