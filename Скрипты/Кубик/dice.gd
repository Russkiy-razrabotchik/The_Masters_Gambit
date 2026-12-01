
extends Control

@onready var overlay: ColorRect = $DarkOverlay
@onready var dice_sprite: TextureRect = $DiceSprite


var white_dice_textures = [
	preload("res://Спрайты/Кубик/white_1.png"),
	preload("res://Спрайты/Кубик/white_2.png"),
	preload("res://Спрайты/Кубик/white_3.png")
]

var black_dice_textures = [
	preload("res://Спрайты/Кубик/black_1.png"),
	preload("res://Спрайты/Кубик/black_2.png"),
	preload("res://Спрайты/Кубик/black_3.png")
]

var rolling = false
var force_one_action = false


# Инициализация

func _ready():
	visible = false
	overlay.modulate.a = 0.0


# Бросок кубика

func roll_dice(player_number: int) -> int:
	if rolling:
		return 0

	rolling = true
	visible = true
 
	var audio_manager = get_tree().get_first_node_in_group("game_audio")
	if audio_manager != null:
		audio_manager.play_dice()

	var dice_textures = black_dice_textures if player_number == 2 else white_dice_textures

	dice_sprite.texture = dice_textures[randi_range(0, 2)]
	dice_sprite.modulate.a = 1.0
	overlay.modulate.a = 0.0

	var fade = create_tween()
	fade.tween_property(overlay, "modulate:a", 0.65, 0.15)

	await fade.finished
	for i in range(24):
		dice_sprite.texture = dice_textures[randi_range(0, 2)]

		var delay = 0.025 + (float(i) / 23.0) * 0.1167

		await get_tree().create_timer(delay).timeout

	var result = _get_weighted_result()

	if force_one_action:
		result = 1
		force_one_action = false

	dice_sprite.texture = dice_textures[result - 1]

	await get_tree().create_timer(0.35).timeout

	# Плавное исчезновение.
	var fade_out = create_tween()

	fade_out.tween_property(
		overlay,
		"modulate:a",
		0.0,
		0.2
	)

	fade_out.parallel().tween_property(
		dice_sprite,
		"modulate:a",
		0.0,
		0.2
	)

	await fade_out.finished

	visible = false
	rolling = false

	return result


func _get_weighted_result() -> int:
	var roll := randf()
	if roll < 0.4:
		return 1
	if roll < 0.8:
		return 2
	return 3
