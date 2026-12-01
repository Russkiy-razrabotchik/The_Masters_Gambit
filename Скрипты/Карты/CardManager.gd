extends Node

signal card_selected(card_node: Control)

@export_group("Сцена карт")
@export var card_container_path: NodePath = ^"../Control/CardAnimation"
@export var card_template_path: NodePath = ^"../Control/CardAnimation/Card"

@export_group("Расположение руки")
@export var hand_start_position: Vector2 = Vector2(1362, 832)
@export var hand_spacing: float = 65.0
@export var hand_y_offset: float = -8.0
@export var hand_start_rotation: float = -10.0
@export var hand_rotation_step: float = 20.0

@export_group("Анимация")
@export var draw_duration: float = 0.45
@export var hover_scale: float = 1.15
@export var hover_duration: float = 0.15

@export_group("Вероятности карт")
@export_range(0.0, 1.0, 0.01) var duel_card_chance: float = 0.05

var game: Node
var card_container: Control
var card_template: Control

var card_types: Array[String] = []
var card_names: Dictionary = {}
var card_descriptions: Dictionary = {}
var card_textures: Dictionary = {}
var max_cards: int = 2

var player_cards: Array[Control] = []
var active_card_node: Control

func setup(
	game_ref: Node,
	types: Array[String],
	names: Dictionary,
	descriptions: Dictionary,
	textures: Dictionary,
	card_limit: int
) -> bool:
	game = game_ref
	card_container = get_node_or_null(card_container_path) as Control
	card_template = get_node_or_null(card_template_path) as Control

	if card_container == null:
		push_error("CardManager: не найден контейнер карт: " + str(card_container_path))
		return false

	if card_template == null:
		push_error("CardManager: не найден шаблон карты: " + str(card_template_path))
		return false

	card_types = types.duplicate()
	card_names = names.duplicate(true)
	card_descriptions = descriptions.duplicate(true)
	card_textures = textures.duplicate(true)
	max_cards = maxi(1, card_limit)

	card_template.visible = false
	return true

func _pick_card_type() -> String:
	var regular_cards: Array[String] = []

	for card_type in card_types:
		if card_type != "duel":
			regular_cards.append(card_type)

	var has_duel_card: bool = card_types.has("duel")

	if has_duel_card and randf() < clampf(duel_card_chance, 0.0, 1.0):
		return "duel"

	if not regular_cards.is_empty():
		return regular_cards.pick_random()

	if has_duel_card:
		return "duel"

	return ""

func draw_card() -> Control:
	if card_container == null or card_template == null:
		push_warning("Сначала вызови setup().")
		return null

	if card_types.is_empty():
		push_warning("Список card_types пуст.")
		return null

	while player_cards.size() >= max_cards:
		var old_card: Control = player_cards.pop_front()
		if is_instance_valid(old_card):
			old_card.queue_free()

	var card_type: String = _pick_card_type()
	if card_type.is_empty():
		push_warning("Не удалось выбрать карту.")
		return null

	if not card_textures.has(card_type):
		push_warning("Нет текстуры для карты " + card_type)
		return null

	var new_card := card_template.duplicate() as Control
	if new_card == null:
		push_error("Не удалось создать копию шаблона карты.")
		return null

	card_container.add_child(new_card)
	new_card.visible = true
	new_card.modulate.a = 1.0
	new_card.mouse_filter = Control.MOUSE_FILTER_STOP
	new_card.set_meta("card_type", card_type)

	var image := new_card.get_node_or_null("Изображение") as TextureRect
	if image == null:
		push_error("CardManager: в шаблоне карты нет TextureRect 'Изображение'.")
		new_card.queue_free()
		return null

	image.texture = card_textures[card_type]
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title := new_card.get_node_or_null("Название") as Label
	if title != null:
		title.visible = true
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.text = str(card_names.get(card_type, card_type))

	_create_tooltip(new_card, card_type)

	new_card.gui_input.connect(_on_card_gui_input.bind(new_card))
	new_card.mouse_entered.connect(_on_card_mouse_entered.bind(new_card))
	new_card.mouse_exited.connect(_on_card_mouse_exited.bind(new_card))

	player_cards.append(new_card)
	_play_card_sound("draw")
	await arrange_hand(new_card)
	return new_card

func arrange_hand(new_card: Control = null) -> void:
	if player_cards.is_empty():
		return

	var tween := create_tween().set_parallel()

	for i in range(player_cards.size()):
		var current_card: Control = player_cards[i]
		if not is_instance_valid(current_card):
			continue

		var target_position := Vector2(
			hand_start_position.x + i * hand_spacing,
			hand_start_position.y + i * hand_y_offset
		)
		var target_rotation := hand_start_rotation + i * hand_rotation_step

		if current_card == new_card:
			current_card.position = target_position + Vector2(0, 100)
			current_card.scale = Vector2(0.7, 0.7)
			current_card.modulate.a = 0.0

		current_card.z_index = i

		tween.tween_property(
			current_card, "position", target_position, draw_duration
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		tween.tween_property(
			current_card, "rotation_degrees", target_rotation, draw_duration
		)

		if current_card == new_card:
			tween.tween_property(
				current_card, "scale", Vector2.ONE, draw_duration
			)
			tween.tween_property(
				current_card, "modulate:a", 1.0, draw_duration
			)

	await tween.finished

func remove_card(card_node: Control) -> void:
	if not is_instance_valid(card_node):
		return

	player_cards.erase(card_node)
	if active_card_node == card_node:
		active_card_node = null

	_play_card_sound("disappear")
	var tween := create_tween().set_parallel()
	tween.tween_property(
		card_node, "position", card_node.position + Vector2(0, 100), draw_duration
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(card_node, "scale", Vector2(0.7, 0.7), draw_duration)
	tween.tween_property(card_node, "modulate:a", 0.0, 0.35)
	await tween.finished

	if is_instance_valid(card_node):
		card_node.queue_free()

	await arrange_hand()

func set_active_card(card_node: Control) -> void:
	active_card_node = card_node

func clear_active_card() -> void:
	active_card_node = null

func get_cards() -> Array[Control]:
	return player_cards.duplicate()

func get_card_count() -> int:
	return player_cards.size()

func _create_tooltip(card_node: Control, card_type: String) -> void:
	var tooltip := PanelContainer.new()
	tooltip.name = "CardTooltip"
	tooltip.position = Vector2(-55, -115)
	tooltip.custom_minimum_size = Vector2(230, 100)
	tooltip.size = Vector2(230, 100)
	tooltip.visible = false
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.z_index = 100

	var style := StyleBoxFlat.new()
	style.bg_color = Color("#FBE2B9")
	style.border_color = Color("#331A0D")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	tooltip.add_theme_stylebox_override("panel", style)

	var label := Label.new()
	label.text = str(card_names.get(card_type, card_type)) + "\n\n" + str(card_descriptions.get(card_type, ""))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#55331F"))
	label.add_theme_font_size_override("font_size", 15)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	tooltip.add_child(label)
	card_node.add_child(tooltip)

func _show_tooltip(card_node: Control, shown: bool) -> void:
	var tooltip := card_node.get_node_or_null("CardTooltip")
	if tooltip != null:
		tooltip.visible = shown

func _on_card_gui_input(event: InputEvent, card_node: Control) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		card_node.accept_event()
		_play_card_sound("select")
		card_selected.emit(card_node)

func _on_card_mouse_entered(card_node: Control) -> void:
	_play_card_sound("hover")
	_show_tooltip(card_node, true)
	_animate_hover_scale(card_node, Vector2(hover_scale, hover_scale))

func _on_card_mouse_exited(card_node: Control) -> void:
	_show_tooltip(card_node, false)

	var target_scale := Vector2.ONE
	if active_card_node == card_node:
		target_scale = Vector2(hover_scale, hover_scale)

	_animate_hover_scale(card_node, target_scale)
 
func _animate_hover_scale(card_node: Control, target_scale: Vector2) -> void:
	create_tween().tween_property(
		card_node, "scale", target_scale, hover_duration
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _play_card_sound(sound_name: String) -> void:
	if is_instance_valid(game) and is_instance_valid(game.audio_manager):
		game.audio_manager.play_card_sound(sound_name)
