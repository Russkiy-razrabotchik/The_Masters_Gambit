
extends CanvasLayer

# Настройки перехода

var is_transitioning: bool = false


# Смена сцены

func change_scene(scene_path: String, duration: float = 0.8) -> void:
	if is_transitioning:
		return

	is_transitioning = true

	# Создаём затемнение поверх всех сцен.
	var cover := ColorRect.new()
	cover.name = "TransitionCover"
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.color = Color(0, 0, 0, 0)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(cover)

	var fade_out := create_tween()
	fade_out.tween_property(cover, "color:a", 1.0, duration)
	await fade_out.finished

	var error := get_tree().change_scene_to_file(scene_path)

	if error != OK:
		push_error("Не удалось загрузить сцену: " + scene_path)

		# Возвращаем изображение, если загрузка не удалась.
		var restore := create_tween()
		restore.tween_property(cover, "color:a", 0.0, duration)
		await restore.finished
		cover.queue_free()
		is_transitioning = false
		return

	# Ждём появления новой сцены.
	await get_tree().process_frame
	await get_tree().process_frame

	var fade_in := create_tween()
	fade_in.tween_property(cover, "color:a", 0.0, duration)
	await fade_in.finished

	cover.queue_free()
	is_transitioning = false
