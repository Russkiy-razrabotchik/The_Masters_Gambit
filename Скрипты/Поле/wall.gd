extends Sprite2D

const Cell = 55
const Gap = 2

@export var horizontal_length: float = 135.0
@export var vertical_length: float = 167.0
@export var wall_thickness: float = 28.0
@export var animation_duration: float = 0.25

var board_position := Vector2.ZERO

func setup(cell: Vector2i, horizontal: bool, wall_texture: Texture2D):
	texture = wall_texture
	centered = true
	z_index = 5

	var step = Cell + Gap

	position = Vector2(
		cell.x * step + Cell + Gap / 2.0,
		cell.y * step + Cell + Gap / 2.0
	)

	board_position = position
	rotation = 0.0 if horizontal else PI / 2.0

	if texture != null:
		var length := horizontal_length if horizontal else vertical_length

		scale = Vector2(
			length / texture.get_width(),
			wall_thickness / texture.get_height()
		)

	play_place_animation()

func play_place_animation():
	var final_position = position
	var final_scale = scale

	position.y -= 10.0
	scale = final_scale * 1.04
	modulate.a = 0.75

	var tween = create_tween().set_parallel()

	tween.tween_property(
		self,
		"position",
		final_position,
		animation_duration
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	tween.tween_property(
		self,
		"scale",
		final_scale,
		animation_duration
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	tween.tween_property(
		self,
		"modulate:a",
		1.0,
		animation_duration
	)
