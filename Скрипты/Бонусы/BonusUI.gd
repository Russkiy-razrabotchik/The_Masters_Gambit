extends TextureRect

const MAX_BONUS := 3
const PANEL_SIZE := Vector2(644.0, 340.0)
const TOKEN_SIZE := Vector2(50.0, 50.0)
const TOKEN_X := [304.0, 363.0, 416.0]
const ROW_Y := {
	"bon_her": 101.0,
	"bon_pow": 145.0,
	"bon_bro": 190.0,
	"bon_shi": 234.0,
	"bon_crit": 278.0,
}

var stats: Dictionary = {
	"bon_pow": 0,
	"bon_her": 0,
	"bon_shi": 0,
	"bon_bro": 0,
	"bon_crit": 0
}

signal stat_changed(stat_name: String, value: int)

@export_group("Спрайты жетонов")
@export var token_pow: Texture2D
@export var token_her: Texture2D
@export var token_shi: Texture2D
@export var token_bro: Texture2D
@export var token_crit: Texture2D

var token_overlay: Control
var token_sprites: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_tokens.call_deferred()

func setup_tokens() -> void:
	if size.x <= 0 or size.y <= 0:
		await resized

	if is_instance_valid(token_overlay):
		token_overlay.queue_free()

	token_overlay = Control.new()
	token_overlay.name = "BonusTokenOverlay"
	token_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)
	token_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	token_overlay.z_index = 50

	add_child(token_overlay)

	token_sprites.clear()
	for stat_name in ROW_Y:
		var sprites: Array[TextureRect] = []
		for i in range(MAX_BONUS):
			var sprite := TextureRect.new()
			sprite.name = "%s_%d" % [stat_name, i + 1]
			sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sprite.hide()
			token_overlay.add_child(sprite)
			sprites.append(sprite)
		token_sprites[stat_name] = sprites

	if not resized.is_connected(update_tokens):
		resized.connect(update_tokens)

	update_tokens()

func get_bonus_texture(stat_name: String) -> Texture2D:
	match stat_name:
		"bon_pow":
			return token_pow

		"bon_her":
			return token_her

		"bon_shi":
			return token_shi

		"bon_bro":
			return token_bro

		"bon_crit":
			return token_crit

	return null

func get_token_y(stat_name: String) -> float:
	return ROW_Y.get(stat_name, 0.0)

func get_bonus_stat(stat_name: String) -> int:
	if not stats.has(stat_name):
		push_warning("Неизвестная характеристика: " + stat_name)
		return 0

	return int(stats[stat_name])

func set_bonus_stat(stat_name: String, value: int) -> void:
	if not stats.has(stat_name):
		push_warning("Неизвестная характеристика: " + stat_name)
		return

	var old_value: int = int(stats[stat_name])
	var new_value: int = clampi(value, 0, MAX_BONUS)

	if old_value == new_value:
		return

	stats[stat_name] = new_value

	update_tokens()
	stat_changed.emit(stat_name, new_value)

func add_bonus_stat(stat_name: String, amount: int = 1) -> void:
	if not stats.has(stat_name):
		push_warning("Неизвестная характеристика: " + stat_name)
		return

	set_bonus_stat(stat_name, int(stats[stat_name]) + amount)

func update_tokens() -> void:
	if not is_instance_valid(token_overlay) or size.x <= 0 or size.y <= 0:
		return

	var panel_scale := size / PANEL_SIZE
	var token_size := TOKEN_SIZE * panel_scale

	for stat_name in token_sprites:
		var value := get_bonus_stat(stat_name)
		var token_texture := get_bonus_texture(stat_name)
		var y_center := get_token_y(stat_name)
		var sprites: Array[TextureRect] = token_sprites[stat_name]

		for i in range(sprites.size()):
			var sprite := sprites[i]
			sprite.texture = token_texture
			sprite.size = token_size
			sprite.pivot_offset = token_size / 2.0
			sprite.position = Vector2(TOKEN_X[i], y_center) * panel_scale - sprite.pivot_offset

			if i >= value or token_texture == null:
				sprite.hide()
			elif not sprite.visible:
				_show_token(sprite)

func _show_token(sprite: TextureRect) -> void:
	var audio := get_node_or_null("../../AudioManager")
	if is_instance_valid(audio) and audio.has_method("play_bonus"):
		audio.call("play_bonus", "token")
	sprite.show()
	sprite.scale = Vector2(0.25, 0.25)
	sprite.modulate.a = 0.0

	var tween := sprite.create_tween().set_parallel()
	tween.tween_property(sprite, "scale", Vector2.ONE, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 1.0, 0.22)

func can_upgrade(stat_name: String) -> bool:
	if not stats.has(stat_name):
		return false
 
	return get_bonus_stat(stat_name) < MAX_BONUS

func get_all_stats() -> Dictionary:
	return stats.duplicate()
