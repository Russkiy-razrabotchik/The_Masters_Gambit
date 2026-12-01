
extends Control

@onready var overlay: ColorRect = $DarkOverlay
@onready var dice_sprite: TextureRect = $DiceSprite

var dice_textures = [
	preload("res://Спрайты/Кубик/white_1.png"),
	preload("res://Спрайты/Кубик/white_2.png"),
	preload("res://Спрайты/Кубик/white_3.png")
]
 
var rolling = false


func _ready():
	visible = false
	overlay.modulate.a = 0.0


func roll_dice() -> int:
	if rolling:
		return 0

	rolling = true
	visible = true

	dice_sprite.modulate.a = 1.0
	overlay.modulate.a = 0.0

	var fade = create_tween()
	fade.tween_property(overlay, "modulate:a", 0.65, 0.2)

	await fade.finished

	for i in range(18):
		dice_sprite.texture = dice_textures[randi_range(0, 2)]
		await get_tree().create_timer(0.07).timeout

	var result = _get_weighted_result()
	dice_sprite.texture = dice_textures[result - 1]

	await get_tree().create_timer(0.7).timeout

	var fade_out = create_tween()
	fade_out.tween_property(overlay, "modulate:a", 0.0, 0.25)
	fade_out.parallel().tween_property(
		dice_sprite,
		"modulate:a",
		0.0,
		0.25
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
