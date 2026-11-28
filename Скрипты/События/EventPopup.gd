extends Node

func show_event(
	title_text: String,
	description_text: String,
	positive: bool,
	popup_duration: float
) -> void:
	var layer := CanvasLayer.new()
	layer.name = "RoundEventPopup"
	layer.layer = 120
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.01, 0.01, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -330
	panel.offset_top = -112
	panel.offset_right = 330
	panel.offset_bottom = 112
	panel.pivot_offset = Vector2(330, 112)
	panel.scale = Vector2(0.82, 0.82)
	panel.modulate.a = 0.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color("#2B1B17")
	style.border_color = Color("#D7A85C") if positive else Color("#A65C60")
	style.set_border_width_all(4)
	style.set_corner_radius_all(16)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override(
		"font_color",
		Color("#F4CF83") if positive else Color("#F19A91")
	)
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	column.add_child(title)

	var description := Label.new()
	description.text = description_text
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 19)
	description.add_theme_color_override("font_color", Color("#F4E6D0"))
	column.add_child(description)

	var show_tween := create_tween().set_parallel()
	show_tween.tween_property(dim, "color:a", 0.58, 0.28)
	show_tween.tween_property(panel, "modulate:a", 1.0, 0.30)
	show_tween.tween_property(
		panel,
		"scale",
		Vector2.ONE,
		0.42
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	await show_tween.finished
	await get_tree().create_timer(popup_duration).timeout

	var hide_tween := create_tween().set_parallel()
	hide_tween.tween_property(dim, "color:a", 0.0, 0.25)
	hide_tween.tween_property(panel, "modulate:a", 0.0, 0.25)
	await hide_tween.finished

	layer.queue_free()
