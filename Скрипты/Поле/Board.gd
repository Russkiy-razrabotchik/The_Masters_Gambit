extends Node2D

signal cell_clicked(cell: Vector2i)
signal wall_clicked(cell: Vector2i, horizontal: bool)
signal wall_destroy_clicked(index: int)
signal wall_rotated
signal wall_removed
signal bonus1_collected
signal bonus3_collected

const BoardWidth = 11
const BoardHeight = 9
const Cell = 55
const Gap = 2

const HorizontalWallLength = 135.0
const VerticalWallLength = 167.0
const WallThickness = 28.0

var tiles = [
	preload("res://Спрайты/Доска/tile1.png"),
	preload("res://Спрайты/Доска/tile2.png"),
	preload("res://Спрайты/Доска/tile3.png"),
	preload("res://Спрайты/Доска/tile4.png"),
	preload("res://Спрайты/Доска/tile5.png"),
	preload("res://Спрайты/Доска/tile6.png")
]

var green = preload("res://Спрайты/Доска/green.png")
var blue = preload("res://Спрайты/Доска/blue.png")
var arrow = preload("res://Спрайты/Доска/arrow.png")
var tp_arrow = preload("res://Спрайты/Доска/tp.png")

var wall1 = preload("res://Спрайты/Доска/wall1.png")
var wall2 = preload("res://Спрайты/Доска/wall2.png")

var wall_scene = preload("res://wall.tscn")

# Все текстуры бонусных клеток можно менять в Inspector.
@export_group("Спрайты бонусов")
@export var score_bonus_texture: Texture2D = preload("res://Спрайты/Доска/bonus1.png")
@export var treasure_texture: Texture2D = preload("res://Спрайты/Доска/bonus2.png")
@export var bonus3_texture: Texture2D = preload("res://Спрайты/Доска/bonus3.png")
@export var bonus4_texture: Texture2D = preload("res://Спрайты/Доска/bonus4.png")
@export var trap_texture: Texture2D
@export var portal_texture: Texture2D
@export var blessing_texture: Texture2D
@export var curse_texture: Texture2D
@export var healing_texture: Texture2D

@export_group("Текст бонусов")
@export var bonus_feedback_font: Font
@export_range(0.5, 5.0, 0.1) var bonus_feedback_duration: float = 2.3
@export_range(0.1, 2.0, 0.1) var bonus_feedback_fade_time: float = 0.7

@export_group("Количество бонусных клеток")
@export_range(0, 20, 1) var count_score: int = 7
@export_range(0, 20, 1) var count_treasure: int = 4
@export_range(0, 20, 1) var count_bonus3: int = 5
@export_range(0, 20, 1) var count_bonus4: int = 3
@export_range(0, 20, 1) var count_trap: int = 3
@export_range(0, 20, 1) var count_portal: int = 3
@export_range(0, 20, 1) var count_blessing: int = 4
@export_range(0, 20, 1) var count_curse: int = 3
@export_range(0, 20, 1) var count_healing: int = 3

var bonus_cells = {}
var bonus_opened = {}
var bonus_collected = {}
var bonus_animating = {}
var bonus_flip_scale = {}

@export_group("Плитки боя")
@export var magma_texture: Texture2D = preload("res://Спрайты/Доска/final_magma.png")
@export var poison_texture: Texture2D = preload("res://Спрайты/Доска/tile6.png")
var combat_tiles: Dictionary = {}
var final_layout_active := false
var saved_final_walls: Array = []
var saved_final_wall_nodes: Array[Sprite2D] = []
var saved_final_visibility: Dictionary = {}

var tile_map = []
var available_cells: Array[Vector2i] = []
var player_cell = Vector2i(5, 8)

var walls = []
var wall_nodes: Array[Sprite2D] = []

var preview = Vector2i(-1, -1)
var horizontal = true
var wall_mode = false
var destroy_mode = false
var teleport_mode = false
var current_player = 1
var walls_left = [10, 10]

# Создание и отрисовка доски

func _ready():
	for y in range(BoardHeight):
		var row = []

		for x in range(BoardWidth):
			row.append(randi_range(0, 5))

		tile_map.append(row)

	generate_bonuses()
	queue_redraw()

func _process(_delta):
	var pos = get_local_mouse_position()
	var step = Cell + Gap

	var cell = Vector2i(
		floori(pos.x / step),
		floori(pos.y / step)
	)

	if cell != preview:
		preview = cell
		queue_redraw()

func _draw():
	var step = Cell + Gap

	var size = Vector2(
		BoardWidth * Cell + (BoardWidth - 1) * Gap,
		BoardHeight * Cell + (BoardHeight - 1) * Gap
	)

	draw_rect(
		Rect2(Vector2(-8, -8), size + Vector2(16, 16)),
		Color("#242424")
	)

	for y in range(BoardHeight):
		for x in range(BoardWidth):
			var pos = Vector2(x * step, y * step)
			var rect = Rect2(pos, Vector2(Cell, Cell))
			var number = tile_map[y][x]
			var cell = Vector2i(x, y)

			var texture = tiles[number]
			var bonus_tint := Color.WHITE

			if y == 0:
				texture = green
			elif y == BoardHeight - 1:
				texture = blue
			elif bonus_cells.has(cell) and bonus_opened.get(cell, false):
				var bonus_type: int = int(bonus_cells[cell])
				var custom_bonus_texture: Texture2D = get_bonus_texture(bonus_type)
				if custom_bonus_texture != null:
					texture = custom_bonus_texture
				else:
					bonus_tint = get_bonus_fallback_tint(bonus_type)

			if combat_tiles.has(cell):
				var effect: Dictionary = combat_tiles[cell]
				if effect.warning:
					texture = tiles[number]
					var warning_color := Color("b3c77b") if effect.poison else Color("e4a577")
					bonus_tint = Color.WHITE.lerp(warning_color, 0.35 + 0.2 * sin(effect.age * 14.0))
				else:
					texture = poison_texture if effect.poison else magma_texture
					if texture == null:
						texture = tiles[tiles.size() - 1]
					bonus_tint = Color("8eb463") if effect.poison else Color.WHITE

			var scale_x = bonus_flip_scale.get(cell, 1.0)
			var width = Cell * scale_x

			var bonus_rect = Rect2(
				pos.x + (Cell - width) / 2.0,
				pos.y,
				width,
				Cell
			)

			draw_texture_rect(texture, bonus_rect, false, bonus_tint)

			if current_player == 1:
				if cell in available_cells and cell == preview:
					draw_arrow(cell, pos)

	var can_preview = current_player == 1 and wall_mode

	if can_preview and preview.x >= 0 and preview.x < BoardWidth - 1:
		if preview.y >= 0 and preview.y < BoardHeight - 1:
			if walls_left[current_player - 1] > 0:
				if can_place_wall(preview, horizontal):
					draw_wall_preview(preview, horizontal)

# Бонусные клетки

func get_bonus_texture(bonus_type: int) -> Texture2D:
	match bonus_type:
		0:
			return score_bonus_texture # +15 очков
		1:
			return treasure_texture # Сокровище
		2:
			return bonus3_texture # Выбор прокачки
		3:
			return bonus4_texture # Дуэль
		4:
			return trap_texture # Ловушка
		5:
			return portal_texture # Портал
		6:
			return blessing_texture # Благословение
		7:
			return curse_texture # Проклятие
		8:
			return healing_texture # Восстановление сердца
	return null

func get_bonus_fallback_tint(bonus_type: int) -> Color:
	match bonus_type:
		4:
			return Color(1.0, 0.48, 0.42) # Ловушка
		5:
			return Color(0.62, 0.52, 1.0) # Портал
		6:
			return Color(0.55, 1.0, 0.62) # Благословение
		7:
			return Color(0.72, 0.42, 0.82) # Проклятие
		8:
			return Color(1.0, 0.35, 0.48) # Восстановление сердца
	return Color.WHITE

func get_cell_origin(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * (Cell + Gap), cell.y * (Cell + Gap))

func set_bonus_flip(value: float, cell: Vector2i):
	bonus_flip_scale[cell] = value
	queue_redraw()

func activate_bonus(cell: Vector2i, stepped_on: bool = false):
	if not bonus_cells.has(cell):
		return

	if bonus_collected.get(cell, false):
		return

	if bonus_animating.get(cell, false):
		return

	bonus_animating[cell] = true

	if stepped_on:
		if bonus_cells[cell] == 0:
			bonus1_collected.emit()
			show_bonus1_feedback(cell)
		elif bonus_cells[cell] == 2:
			bonus3_collected.emit()

		bonus_collected[cell] = true

	var tween = create_tween()

	tween.tween_method(
		set_bonus_flip.bind(cell),
		1.0,
		0.0,
		0.15
	)

	await tween.finished

	bonus_opened[cell] = true

	tween = create_tween()

	tween.tween_method(
		set_bonus_flip.bind(cell),
		0.0,
		1.0,
		0.15
	)

	await tween.finished

	bonus_animating.erase(cell)

func show_bonus1_feedback(cell: Vector2i) -> void:
	var label := Label.new()

	label.text = "+15"
	label.position = Vector2(
		cell.x * (Cell + Gap) - 42,
		cell.y * (Cell + Gap) - 30
	)
	label.size = Vector2(140, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.z_index = 100

	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color("#FFD54A"))

	if bonus_feedback_font != null:
		label.add_theme_font_override("font", bonus_feedback_font)

	add_child(label)

	# Надпись остаётся на месте и затем исчезает.
	var tween := create_tween()
	tween.tween_interval(
		maxf(0.0, bonus_feedback_duration - bonus_feedback_fade_time)
	)
	tween.tween_property(
		label,
		"modulate:a",
		0.0,
		bonus_feedback_fade_time
	)
	tween.finished.connect(label.queue_free)

func generate_bonuses():
	bonus_cells.clear()
	bonus_opened.clear()
	bonus_collected.clear()
	bonus_animating.clear()
	bonus_flip_scale.clear()

	var cells: Array[Vector2i] = []
	for y in range(1, BoardHeight - 1):
		for x in range(BoardWidth):
			cells.append(Vector2i(x, y))

	cells.shuffle()

	# 2 — Bonus3, выбор прокачки
	# 3 — Bonus4, дуэль
	# 4 — ловушка, 5 — портал, 6 — случайный бафф, 7 — проклятие, 8 — лечение
	var counts: Array[int] = [
		count_score,
		count_treasure,
		count_bonus3,
		count_bonus4,
		count_trap,
		count_portal,
		count_blessing,
		count_curse,
		count_healing
	]

	var index := 0
	for bonus_type in range(counts.size()):
		for i in range(counts[bonus_type]):
			var cell: Vector2i = cells[index]
			bonus_cells[cell] = bonus_type
			bonus_opened[cell] = false
			bonus_collected[cell] = false
			bonus_flip_scale[cell] = 1.0
			index += 1

	queue_redraw()

# Возвращает бонусы, которые игрок ещё не открывал.
func get_hidden_bonus_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []

	for cell in bonus_cells.keys():
		if not bonus_opened.get(cell, false):
			cells.append(cell)

	return cells

# Подсказки и управление

func draw_arrow(cell: Vector2i, pos: Vector2):
	var direction = cell - player_cell
	var angle = 0.0

	if direction.x > 0:
		angle = 0.0
	elif direction.x < 0:
		angle = PI
	elif direction.y > 0:
		angle = PI / 2.0
	elif direction.y < 0:
		angle = -PI / 2.0

	var center = pos + Vector2(Cell / 2.0, Cell / 2.0)
	var arrow_size = Vector2(58, 58)

	var texture = arrow

	if teleport_mode:
		texture = tp_arrow

	draw_set_transform(center, angle)

	draw_texture_rect(
		texture,
		Rect2(-arrow_size / 2.0, arrow_size),
		false
	)

	draw_set_transform(Vector2.ZERO)

func draw_wall_preview(cell: Vector2i, is_horizontal: bool):
	var texture = wall1

	if current_player == 2:
		texture = wall2

	var step = Cell + Gap

	var center = Vector2(
		cell.x * step + Cell + Gap / 2.0,
		cell.y * step + Cell + Gap / 2.0
	)

	var length = HorizontalWallLength

	if not is_horizontal:
		length = VerticalWallLength

	var wall_size = Vector2(length, WallThickness)
	var angle = 0.0

	if not is_horizontal:
		angle = PI / 2.0

	draw_set_transform(center, angle)

	draw_texture_rect(
		texture,
		Rect2(-wall_size / 2.0, wall_size),
		false,
		Color(1, 1, 1, 0.55)
	)

	draw_set_transform(Vector2.ZERO)

func _input(event):
	if not (event is InputEventMouseButton and event.pressed):
		return

	if event.button_index == MOUSE_BUTTON_MIDDLE:
		if current_player == 2:
			horizontal = not horizontal
			wall_rotated.emit()
			queue_redraw()
		return

	if current_player == 1 and wall_mode:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			horizontal = not horizontal
			wall_rotated.emit()
			queue_redraw()
			return

	var pos = get_local_mouse_position()
	var step = Cell + Gap

	if destroy_mode and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(walls.size()):
			var p: Vector2i = walls[i][0]
			var h: bool = walls[i][1]

			var center = Vector2(
				p.x * step + Cell + Gap / 2.0,
				p.y * step + Cell + Gap / 2.0
			)

			var angle = 0.0
			var length = HorizontalWallLength

			if not h:
				angle = PI / 2.0
				length = VerticalWallLength

			var local_pos = (pos - center).rotated(-angle)

			if abs(local_pos.x) <= length / 2.0 + 10:
				if abs(local_pos.y) <= WallThickness / 2.0 + 10:
					wall_destroy_clicked.emit(i)
					return

		return

	if pos.x < 0 or pos.y < 0:
		return

	var cell = Vector2i(
		floori(pos.x / step),
		floori(pos.y / step)
	)

	if cell.x >= BoardWidth or cell.y >= BoardHeight:
		return

	if event.button_index == MOUSE_BUTTON_LEFT:
		if fposmod(pos.x, step) >= Cell:
			return

		if fposmod(pos.y, step) >= Cell:
			return

		if current_player == 1 and wall_mode:
			wall_clicked.emit(cell, horizontal)
		else:
			cell_clicked.emit(cell)

	elif event.button_index == MOUSE_BUTTON_RIGHT:
		if current_player == 2:
			wall_clicked.emit(cell, horizontal)

# Работа со стенами

func can_place_wall(cell: Vector2i, h: bool) -> bool:
	if cell.x < 0 or cell.y < 0:
		return false

	if cell.x >= BoardWidth - 1 or cell.y >= BoardHeight - 1:
		return false

	for wall in walls:
		var p: Vector2i = wall[0]
		var wh: bool = wall[1]

		if p == cell:
			return false

		if wh == h:
			if h and p.y == cell.y and abs(p.x - cell.x) <= 1:
				return false

			if not h and p.x == cell.x and abs(p.y - cell.y) <= 1:
				return false

	return true

func add_wall(cell: Vector2i, h: bool, player_number: int):
	walls.append([cell, h, player_number])

	var texture = wall1

	if player_number == 2:
		texture = wall2

	var wall: Sprite2D = wall_scene.instantiate()

	add_child(wall)
	wall.setup(cell, h, texture)
	wall_nodes.append(wall)

	queue_redraw()

func remove_wall(index: int, animate: bool = true):
	if index < 0 or index >= walls.size():
		return

	walls.remove_at(index)

	if index < wall_nodes.size():
		var wall: Sprite2D = wall_nodes[index]
		wall_nodes.remove_at(index)

		if animate:
			wall_removed.emit()
			var tween := create_tween()
			tween.set_parallel(true)
			tween.tween_property(wall, "modulate:a", 0.0, 0.32)
			tween.tween_property(wall, "scale", wall.scale * 0.72, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tween.tween_property(wall, "rotation", wall.rotation + 0.12, 0.32)
			tween.finished.connect(wall.queue_free)
		else:
			wall.queue_free()

	queue_redraw()

func remove_last_wall():
	if walls.is_empty():
		return

	remove_wall(walls.size() - 1, false)

func is_blocked(a: Vector2i, b: Vector2i) -> bool:
	for wall in walls:
		var p: Vector2i = wall[0]

		if wall[1]:
			if a.x == b.x and abs(a.y - b.y) == 1:
				if min(a.y, b.y) == p.y:
					if a.x == p.x or a.x == p.x + 1:
						return true
		else:
			if a.y == b.y and abs(a.x - b.x) == 1:
				if min(a.x, b.x) == p.x:
					if a.y == p.y or a.y == p.y + 1:
						return true

	return false

func highlight_cells(cells: Array[Vector2i], current_cell: Vector2i):
	available_cells = cells
	player_cell = current_cell
	queue_redraw()

func update_wall_count(player_number: int, count: int):
	walls_left[player_number - 1] = count
	queue_redraw()

func begin_final_layout() -> void:
	if final_layout_active:
		return
	final_layout_active = true
	saved_final_walls = walls.duplicate(true)
	saved_final_wall_nodes = wall_nodes.duplicate()
	saved_final_visibility.clear()
	for wall in wall_nodes:
		if is_instance_valid(wall):
			saved_final_visibility[wall] = wall.visible
			wall.hide()
	walls.clear()
	wall_nodes.clear()
	for cell in [Vector2i(1, 7), Vector2i(3, 6), Vector2i(6, 6), Vector2i(8, 7)]:
		add_wall(cell, true, 2)
	queue_redraw()

func end_final_layout() -> void:
	if not final_layout_active:
		return
	for wall in wall_nodes:
		if is_instance_valid(wall):
			wall.queue_free()
	walls = saved_final_walls.duplicate(true)
	wall_nodes = saved_final_wall_nodes.duplicate()
	for wall in wall_nodes:
		if is_instance_valid(wall):
			wall.visible = saved_final_visibility.get(wall, true)
	saved_final_walls.clear()
	saved_final_wall_nodes.clear()
	saved_final_visibility.clear()
	final_layout_active = false
	clear_combat_tiles()

func set_combat_tile(cell: Vector2i, poison: bool, warning: bool, age: float) -> void:
	if cell.x < 0 or cell.x >= BoardWidth or cell.y < 0 or cell.y >= BoardHeight:
		return
	combat_tiles[cell] = {"poison": poison, "warning": warning, "age": age}
	queue_redraw()

func clear_combat_tile(cell: Vector2i) -> void:
	combat_tiles.erase(cell)
	queue_redraw()

func clear_combat_tiles() -> void:
	combat_tiles.clear()
	queue_redraw()
