extends Control

signal bonus_selected(stat_name: String)
signal choice_finished

@export_group("Карточки улучшений")
@export var bonus_card_pow: Texture2D
@export var bonus_card_her: Texture2D
@export var bonus_card_shi: Texture2D
@export var bonus_card_bro: Texture2D
@export var bonus_card_crit: Texture2D

@export_group("Описания при наведении")
@export_multiline var desc_pow = "+2 к урону"
@export_multiline var desc_her = "+10 к HP"
@export_multiline var desc_shi = "+5% к защите"
@export_multiline var desc_bro = "−1 входящего урона"
@export_multiline var desc_crit = "+5% к криту"

@onready var overlay: Control = $DarkOverlay
@onready var cards: Array[TextureRect] = [
	$Card as TextureRect,
	$Card2 as TextureRect,
	$Card3 as TextureRect
]
@onready var description_label: Label = $Label

var options: Array[String] = []
var default_label := "Выбери БОНУС"
var is_open := false

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	for i in range(cards.size()):
		cards[i].mouse_filter = Control.MOUSE_FILTER_STOP
		cards[i].gui_input.connect(_on_card_input.bind(i))
		cards[i].mouse_entered.connect(_on_card_hover.bind(i, true))
		cards[i].mouse_exited.connect(_on_card_hover.bind(i, false))

	default_label = description_label.text

func get_card_texture(stat_name: String) -> Texture2D:
	match stat_name:
		"bon_pow":
			return bonus_card_pow
		"bon_her":
			return bonus_card_her
		"bon_shi":
			return bonus_card_shi
		"bon_bro":
			return bonus_card_bro
		"bon_crit":
			return bonus_card_crit
	return null

func get_description(stat_name: String) -> String:
	match stat_name:
		"bon_pow":
			return desc_pow
		"bon_her":
			return desc_her
		"bon_shi":
			return desc_shi
		"bon_bro":
			return desc_bro
		"bon_crit":
			return desc_crit
	return ""

func get_title(stat_name: String) -> String:
	match stat_name:
		"bon_pow":
			return "УРОН"
		"bon_her":
			return "ЗДОРОВЬЕ"
		"bon_shi":
			return "ЗАЩИТА"
		"bon_bro":
			return "БРОНЯ"
		"bon_crit":
			return "КРИТИЧЕСКИЙ ШАНС"
	return "УЛУЧШЕНИЕ"

func _play_ui_sound(sound_name: String) -> void:
	var game_node := get_tree().current_scene
	if game_node != null:
		var manager = game_node.get("audio_manager")
		if is_instance_valid(manager):
			manager.play_bonus(sound_name)

func show_choices(new_options: Array[String]) -> void:
	if is_open:
		return

	options = new_options.duplicate()
	is_open = true
	_play_ui_sound("upgrade_appear")
	_play_ui_sound("open")

	visible = true
	modulate.a = 1.0

	if options.is_empty():
		description_label.text = "Все характеристики улучшены!"
		await get_tree().create_timer(1.2).timeout
		close_choice()
		return

	description_label.text = default_label

	for i in range(cards.size()):
		var card := cards[i]
		if i >= options.size():
			card.hide()
			continue

		var stat := options[i]
		card.texture = get_card_texture(stat)
		card.show()
		card.set_meta("bonus_stat", stat)
		card.modulate.a = 0.0
		card.scale = Vector2(0.65, 0.65)

		var tween := create_tween()
		tween.tween_interval(i * 0.1)
		tween.tween_property(card, "modulate:a", 1.0, 0.25)
		tween.parallel().tween_property(
			card, "scale", Vector2.ONE, 0.35
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_card_hover(index: int, hovered: bool) -> void:
	if not is_open or index >= options.size():
		return

	var card = cards[index]

	var target_scale = Vector2(1.08, 1.08) if hovered else Vector2.ONE

	var tween := create_tween()
	tween.tween_property(
		card,
		"scale",
		target_scale,
		0.12
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if hovered:
		_play_ui_sound("hover")
		var stat = options[index]
		description_label.text = get_title(stat) + "\n" + get_description(stat)
	else:
		description_label.text = default_label

func _on_card_input(event: InputEvent, index: int) -> void:
	if not is_open or index >= options.size():
		return

	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			cards[index].accept_event()
			_play_ui_sound("card_pick")
			bonus_selected.emit(options[index])

func close_choice() -> void:
	if not is_open:
		return

	is_open = false
	_play_ui_sound("close")
	var tween := create_tween().set_parallel()

	tween.tween_property(self, "modulate:a", 0.0, 0.2)

	for card in cards:
		tween.tween_property(
			card,
			"scale",
			Vector2(0.75, 0.75),
			0.2
		)
  
	await tween.finished

	visible = false
	modulate.a = 1.0

	choice_finished.emit()
