extends Node2D

@export var grid_position: Vector2i = Vector2i(5, 8)
@export var side_texture: Texture2D
@export var front_texture: Texture2D
@export var sprite_offset: Vector2 = Vector2(0, -17)
@export var sprite_scale: Vector2 = Vector2(0.7, 0.7)

const Cell = 55
const Gap = 2
const MoveTime = 0.75

var moving = false
var sprite: Sprite2D

func _ready():
	sprite = Sprite2D.new()
	add_child(sprite)

	sprite.texture = front_texture
	sprite.centered = true
	sprite.scale = sprite_scale
	sprite.position = sprite_offset

	update_position()


func update_position():
	var step = Cell + Gap

	position = Vector2(
		grid_position.x * step + Cell / 2.0,
		grid_position.y * step + Cell / 2.0
	)


func move_to(new_cell: Vector2i):
	if moving:
		return

	moving = true

	var direction = new_cell - grid_position
	var vertical = direction.y != 0
	var original_z = z_index
	var long_jump = abs(direction.x) == 2 or abs(direction.y) == 2

	if long_jump:
		z_index = 3
	sprite.texture = front_texture if direction.x == 0 else side_texture
	sprite.flip_h = direction.x < 0

	var step = Cell + Gap

	var target = Vector2(
		new_cell.x * step + Cell / 2.0,
		new_cell.y * step + Cell / 2.0
	)

	grid_position = new_cell

	var jump_height = 22.0

	if vertical:
		jump_height = 24.0
	if long_jump:
		jump_height = 34.0

	var move_tween = create_tween()

	move_tween.tween_property(
		self,
		"position",
		target,
		MoveTime
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var jump_tween = create_tween()

	jump_tween.tween_property(
		sprite,
		"position:y",
		sprite_offset.y - jump_height,
		0.3
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	jump_tween.tween_property(
		sprite,
		"position:y",
		sprite_offset.y,
		0.45
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	var scale_tween = create_tween()

	scale_tween.tween_property(
		sprite,
		"scale",
		sprite_scale * 1.05,
		0.3
	).set_trans(Tween.TRANS_SINE)

	scale_tween.tween_property(
		sprite,
		"scale",
		sprite_scale * 0.97,
		0.3
	).set_trans(Tween.TRANS_SINE)

	scale_tween.tween_property(
		sprite,
		"scale",
		sprite_scale,
		0.15
	).set_trans(Tween.TRANS_SINE)

	await move_tween.finished

	sprite.position = sprite_offset
	sprite.scale = sprite_scale
	moving = false
	z_index = original_z
