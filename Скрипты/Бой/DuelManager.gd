extends Node

signal duel_finished(loser: String)

const ArenaScript = preload("res://Скрипты/Бой/DuelArena.gd")
@export_group("Боевые характеристики")
@export var base_combat_hp: int = 100
@export var base_combat_damage: int = 10
@export var hp_per_token: int = 10
@export var damage_per_token: int = 5
@export var armor_per_token: int = 2
@export var shield_per_token: float = 0.05
@export var crit_per_token: float = 0.05
@export var combat_knockback_force: float = 220.0
@export var combat_knockback_friction: float = 1000.0
var duel_number: int = 0
var arena: Node2D


# Дуэль: отвечает за камеру, надписи и результат Bonus4.
@export_group("Ссылки на сцену")
@export_node_path("Camera2D") var camera_path: NodePath
@export_node_path("Node2D") var player_character_path: NodePath = ^"../Board/Игрок"
@export_node_path("Node2D") var master_character_path: NodePath = ^"../Board/Игрок2"
@export_node_path("Control") var player_hearts_path: NodePath = ^"../Control/АвантЖизни"
@export_node_path("Control") var master_hearts_path: NodePath = ^"../Control/МастерЖизни"

@export_group("Камера Bonus4")
@export var camera_start_position := Vector2(960, 540)
@export var camera_duel_position := Vector2(960, 625)
@export var camera_start_zoom := Vector2.ONE
@export var camera_duel_zoom := Vector2(1.7, 1.7)
@export var camera_move_time := 0.65

@export_group("Темп сцены")
@export var intro_pause := 0.25
@export var ready_duration := 0.65
@export var fight_duration := 0.55
@export var result_pause := 0.35
@export var return_time := 0.55

@export_group("Текст дуэли")
@export var ready_font_size: int = 76
@export var fight_font_size: int = 100
@export var word_fade_in_time: float = 0.24
@export var word_fade_out_time: float = 0.22
@export var word_scale_time: float = 0.42
@export var pause_between_words: float = 0.12

var game: Node
var camera: Camera2D
var player_character: Node2D
var master_character: Node2D
var player_hearts: Control
var master_hearts: Control
var running := false
var fight_layer: CanvasLayer
var fight_label: Label


# Подключение к сцене

func setup(game_node: Node) -> void:
	game = game_node
	camera = get_node_or_null(camera_path) as Camera2D
	player_character = get_node_or_null(player_character_path) as Node2D
	master_character = get_node_or_null(master_character_path) as Node2D
	player_hearts = get_node_or_null(player_hearts_path) as Control
	master_hearts = get_node_or_null(master_hearts_path) as Control

	_create_fight_text()

	if camera == null:
		push_warning("DuelManager: назначь Camera2D в camera_path Inspector.")
	if player_hearts == null:
		push_warning("DuelManager: не найден контейнер сердец игрока.")
	if master_hearts == null:
		push_warning("DuelManager: не найден контейнер сердец мастера.")


# Окно дуэли

func _create_fight_text() -> void:
	fight_layer = CanvasLayer.new()
	fight_layer.name = "Bonus4FightText"
	fight_layer.layer = 100
	add_child(fight_layer)

	fight_label = Label.new()
	fight_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fight_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fight_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fight_label.add_theme_font_size_override("font_size", ready_font_size)
	fight_label.add_theme_color_override("font_color", Color("#FFF0C9"))
	fight_label.add_theme_color_override("font_shadow_color", Color("#5A160F"))
	fight_label.add_theme_constant_override("shadow_offset_x", 5)
	fight_label.add_theme_constant_override("shadow_offset_y", 6)
	fight_label.add_theme_constant_override("outline_size", 8)
	fight_label.add_theme_color_override("font_outline_color", Color("#6F2018"))
	fight_label.modulate.a = 0.0
	fight_label.scale = Vector2(0.65, 0.65)
	fight_label.pivot_offset = Vector2(960, 540)
	fight_layer.add_child(fight_label)


func play_duel() -> void:
	if running or game == null:
		return
	running = true
	duel_number += 1
	var previous_animating: bool = game.animating
	game.animating = true
	var board: Node2D = game.board
	var ui := game.get_node("Control") as Control
	var ui_visible := ui.visible
	var ui_mode := ui.process_mode
	var old_player_visible := player_character.visible
	var old_master_visible := master_character.visible
	var board_input := board.is_processing_input()
	var board_process := board.is_processing()
	var old_wall_mode: bool = board.wall_mode
	var old_cells: Array[Vector2i] = board.available_cells.duplicate()
	var old_camera_position := camera.position if camera != null else camera_start_position
	var old_camera_zoom := camera.zoom if camera != null else camera_start_zoom
	board.set_process_input(false)
	board.set_process(false)
	board.wall_mode = false
	board.available_cells.clear()
	board.queue_redraw()
	ui.hide()
	ui.process_mode = Node.PROCESS_MODE_DISABLED
	await _jerk_character(player_character)
	await _jerk_character(master_character)
	if camera != null:
		var camera_tween := create_tween().set_parallel(true)
		var arena_center: Vector2 = board.to_global(Vector2(312.5, 255.5))
		var viewport_size := get_viewport().get_visible_rect().size
		var fit_zoom := minf(camera_duel_zoom.x, minf(viewport_size.x / 685.0, viewport_size.y / 571.0))
		camera_tween.tween_property(camera, "position", arena_center, camera_move_time)
		camera_tween.tween_property(camera, "zoom", Vector2.ONE * fit_zoom, camera_move_time)
		await camera_tween.finished
	arena = ArenaScript.new()
	board.add_child(arena)
	arena.build(game, duel_number, self)
	player_character.hide()
	master_character.hide()
	await get_tree().physics_frame
	await _show_word("ГОТОВЫ?", ready_duration, ready_font_size)
	await _show_word("БОЙ!", fight_duration, fight_font_size)
	arena.start()
	var loser: String = await arena.finished
	await get_tree().create_timer(0.9).timeout
	arena.queue_free()
	arena = null
	player_character.visible = old_player_visible
	master_character.visible = old_master_visible
	if camera != null:
		var return_tween := create_tween().set_parallel(true)
		return_tween.tween_property(camera, "position", old_camera_position, return_time)
		return_tween.tween_property(camera, "zoom", old_camera_zoom, return_time)
		await return_tween.finished
	ui.visible = ui_visible
	await _remove_one_heart(player_hearts if loser == "player" else master_hearts)
	ui.process_mode = ui_mode
	board.set_process_input(board_input)
	board.set_process(board_process)
	board.wall_mode = old_wall_mode
	board.available_cells = old_cells
	board.queue_redraw()
	running = false
	game.animating = previous_animating
	duel_finished.emit(loser)


# Анимации дуэли

func _jerk_character(character: Node2D) -> void:
	if not is_instance_valid(character):
		return

	var original := character.position
	var tween := create_tween()
	tween.tween_property(character, "position", original + Vector2(-5, 0), 0.045)
	tween.tween_property(character, "position", original + Vector2(6, -2), 0.045)
	tween.tween_property(character, "position", original + Vector2(-3, 1), 0.045)
	tween.tween_property(character, "position", original, 0.06)
	await tween.finished


func _show_word(word: String, duration: float, font_size: int) -> void:
	fight_label.text = word
	fight_label.add_theme_font_size_override("font_size", font_size)
	fight_label.modulate.a = 0.0
	fight_label.scale = Vector2(0.72, 0.72)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		fight_label,
		"modulate:a",
		1.0,
		word_fade_in_time
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tween.tween_property(
		fight_label,
		"scale",
		Vector2.ONE,
		word_scale_time
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	await tween.finished

	var hold_time: float = maxf(
		0.0,
		duration - maxf(word_fade_in_time, word_scale_time) - word_fade_out_time
	)
	if hold_time > 0.0:
		await get_tree().create_timer(hold_time).timeout

	var fade := create_tween()
	fade.tween_property(
		fight_label,
		"modulate:a",
		0.0,
		word_fade_out_time
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await fade.finished

func _damage_animation(character: Node2D) -> void:
	if not is_instance_valid(character):
		return

	var original_position := character.position
	var original_modulate := character.modulate

	var tween := create_tween()
	tween.tween_property(character, "position", original_position + Vector2(-8, 0), 0.04)
	tween.tween_property(character, "position", original_position + Vector2(9, -3), 0.04)
	tween.tween_property(character, "position", original_position + Vector2(-6, 2), 0.04)
	tween.tween_property(character, "position", original_position, 0.07)
	tween.parallel().tween_property(character, "modulate", Color(1.0, 0.35, 0.35), 0.10)
	tween.tween_property(character, "modulate", original_modulate, 0.18)
	await tween.finished


# Убирает последнее видимое сердечко, не затрагивая текст очков.
func _remove_one_heart(container: Control) -> void:
	if not is_instance_valid(container):
		return

	for i in range(container.get_child_count() - 1, -1, -1):
		var heart := container.get_child(i) as Control
		if heart == null or not str(heart.name).begins_with("Жизнь"):
			continue

		if heart.visible:
			if not heart.has_meta("heart_original_scale"):
				heart.set_meta("heart_original_scale", heart.scale)
				heart.set_meta("heart_original_modulate", heart.modulate)

			var tween := create_tween()
			tween.tween_property(heart, "scale", heart.scale * 0.1, 0.18)
			tween.parallel().tween_property(heart, "modulate:a", 0.0, 0.18)
			await tween.finished
			heart.visible = false
			return


# Восстановление здоровья

func restore_one_heart(player_number: int) -> bool:
	var container: Control = player_hearts if player_number == 1 else master_hearts
	if not is_instance_valid(container):
		return false

	for i in range(container.get_child_count()):
		var heart := container.get_child(i) as Control
		if heart == null or not str(heart.name).begins_with("Жизнь"):
			continue

		if not heart.visible:
			var original_scale: Vector2 = heart.get_meta("heart_original_scale", Vector2.ONE)
			var original_modulate: Color = heart.get_meta("heart_original_modulate", Color.WHITE)

			heart.visible = true
			heart.scale = original_scale * 0.1
			heart.modulate = original_modulate
			heart.modulate.a = 0.0

			var tween := create_tween()
			tween.set_parallel(true)
			tween.tween_property(heart, "scale", original_scale, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(heart, "modulate", original_modulate, 0.22)
			await tween.finished
			return true

	return false
