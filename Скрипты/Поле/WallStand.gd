extends Area2D

signal stand_clicked

@onready var wall_sprites = [
	$Wall1,
	$Wall2,
	$Wall3
]

@onready var wall_count_label: Label = $Label
@onready var hover_text = $HoverText
@onready var hover_label: Label = $HoverText/Label
var text_tween: Tween
var text_original_position: Vector2
var total_walls = 12

var original_position: Vector2
var original_scale: Vector2

var shake_tween: Tween
var hover_tween: Tween
var block_taken: bool = false
@export var hover_scale: float = 1.05
@export var hover_speed: float = 0.15


func _ready():
	original_position = position
	original_scale = scale
	text_original_position = hover_text.position
	hover_text.position.y -= 30
	hover_text.modulate.a = 0
	update_visual()
	update_hover_text()


func update_visual():
	var visible_count = int(ceil(total_walls / 4.0))

	for i in range(3):
		wall_sprites[i].visible = i < visible_count

	wall_count_label.text = str(total_walls)


func set_wall_count(count: int):
	total_walls = clampi(count, 0, 12)
	update_visual()

func _on_mouse_entered():
	animate_scale(original_scale * hover_scale)
	show_hover_text()


func _on_mouse_exited():
	animate_scale(original_scale)
	hide_hover_text()

func show_hover_text():
	if text_tween:
		text_tween.kill()

	text_tween = create_tween()
	text_tween.set_parallel(true)

	text_tween.tween_property(
		hover_text,
		"position",
		text_original_position,
		0.25
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	text_tween.tween_property(
		hover_text,
		"modulate:a",
		1.0,
		0.2
	)


func hide_hover_text():
	if text_tween:
		text_tween.kill()

	text_tween = create_tween()
	text_tween.set_parallel(true)

	text_tween.tween_property(
		hover_text,
		"position:y",
		text_original_position.y - 30,
		0.2
	)

	text_tween.tween_property(
		hover_text,
		"modulate:a",
		0.0,
		0.15
	)
func animate_scale(target_scale: Vector2):
	if hover_tween and hover_tween.is_running():
		hover_tween.kill()

	hover_tween = create_tween()
	hover_tween.tween_property(self, "scale", target_scale, hover_speed)


# Тряска при нажатии
func shake():
	if shake_tween and shake_tween.is_running():
		shake_tween.kill()

	position = original_position

	shake_tween = create_tween()

	shake_tween.tween_property(self, "position:x", original_position.x - 4, 0.04)
	shake_tween.tween_property(self, "position:x", original_position.x + 4, 0.06)
	shake_tween.tween_property(self, "position:x", original_position.x - 3, 0.05)
	shake_tween.tween_property(self, "position:x", original_position.x + 2, 0.05)
	shake_tween.tween_property(self, "position", original_position, 0.04)

func update_hover_text():
	if block_taken:
		hover_label.text = "Убрать блок"
	else:
		hover_label.text = "Взять блок"
		

func _input_event(_viewport, event, _shape_idx):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			shake()

			block_taken = !block_taken
			update_hover_text()

			stand_clicked.emit()
