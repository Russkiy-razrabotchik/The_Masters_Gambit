
extends Control

@export_group("Персонажи")
@export var adventurer_sprite: Texture2D
@export var master_sprite: Texture2D

@export_group("Звуки")
@export var forest_ambience: AudioStream
@export var footsteps_sound: AudioStream
@export var tavern_ambience: AudioStream

@export_group("Диалог")
@export_file("*.json") var dialogue_file: String = "res://Диалоги/intro_tavern.json"
@export var dialogue_font: Font
@export var name_font: Font
@export_range(16, 48, 1) var dialogue_font_size: int = 27
@export_range(16, 42, 1) var name_font_size: int = 23
@export_range(0.005, 0.08, 0.005) var character_delay: float = 0.025

@export_group("Анимация")
@export_range(0.1, 2.0, 0.1) var fade_duration: float = 0.8
@export_range(0.1, 2.0, 0.1) var character_fade_duration: float = 0.45

@export_group("Движение начальной сцены")
@export_range(0, 400, 10) var camera_move_distance: float = 100.0
@export_range(1, 15, 0.5) var camera_move_duration: float = 6.0

@export_group("Освещение")
@export var begin_light_color: Color = Color("#ABEAF9")
@export var tavern_light_color: Color = Color("#FFD5AC")
@export_range(0.1, 5.0, 0.1) var light_transition_duration: float = 1.5

@export_group("Переход к игре")
@export_file("*.tscn") var next_scene_path: String = ""

@onready var background: TextureRect = $Background
@onready var character: TextureRect = $Character

@onready var dialogue_ui: Control = $DialogueUI
@onready var name_label: Label = $DialogueUI/Name
@onready var text_label: Label = $DialogueUI/Text

@onready var begin: Control = $Begin
@onready var character2: TextureRect = $Begin/Character2

@onready var black: ColorRect = $Black
@onready var global_light: DirectionalLight2D = $DirectionalLight2D

var dialogue_data: Array = []
var dialogue_index: int = 0

var ambience_player: AudioStreamPlayer
var effects_player: AudioStreamPlayer

var is_typing: bool = false
var skip_typing: bool = false
var waiting_for_input: bool = false
var continue_requested: bool = false


# Запуск сцены

func _ready() -> void:
	_setup_visual_nodes()
	_setup_audio()
	_load_dialogue()

	if dialogue_data.is_empty():
		push_error("Не удалось загрузить диалог: " + dialogue_file)
		return

	# Устанавливаем холодное освещение начальной сцены.
	global_light.color = begin_light_color

	_start_ambience(forest_ambience)
	_play_sound(footsteps_sound)

	_play_camera_animation()
	_run_dialogue()


# Настройка сцены

# Подготавливает готовые узлы, сохраняя их расположение.
func _setup_visual_nodes() -> void:
	# Фон таверны пока скрыт.
	background.visible = false
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Показываем начальную сцену.
	begin.visible = true
	begin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	character2.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Настраиваем спрайт говорящего.
	character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	character.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	character.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	character.modulate.a = 0.0

	# Чёрный слой используется только во время переходов.
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color.BLACK
	black.color.a = 0.0
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.z_index = 100

	# Настраиваем текст, не меняя размеры диалогового окна.
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if dialogue_font != null:
		text_label.add_theme_font_override("font", dialogue_font)

	if name_font != null:
		name_label.add_theme_font_override("font", name_font)

	text_label.add_theme_font_size_override("font_size", dialogue_font_size)
	name_label.add_theme_font_size_override("font_size", name_font_size)


func _setup_audio() -> void:
	ambience_player = AudioStreamPlayer.new()
	ambience_player.name = "AmbiencePlayer"
	add_child(ambience_player)

	effects_player = AudioStreamPlayer.new()
	effects_player.name = "EffectsPlayer"
	add_child(effects_player)


# Движение начальной сцены

func _play_camera_animation() -> void:
	var start_top: float = begin.offset_top
	var start_bottom: float = begin.offset_bottom

	begin.offset_top = start_top + camera_move_distance
	begin.offset_bottom = start_bottom + camera_move_distance

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.set_parallel(true)

	tween.tween_property(
		begin,
		"offset_top",
		start_top,
		camera_move_duration
	)

	tween.tween_property(
		begin,
		"offset_bottom",
		start_bottom,
		camera_move_duration
	)


# Загрузка диалога

func _load_dialogue() -> void:
	if not FileAccess.file_exists(dialogue_file):
		push_error("Файл диалога не найден: " + dialogue_file)
		return

	var file := FileAccess.open(dialogue_file, FileAccess.READ)

	if file == null:
		push_error("Не удалось открыть файл диалога.")
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())

	if not parsed is Dictionary or not parsed.has("dialogue"):
		push_error("В JSON должен быть массив dialogue.")
		return

	if not parsed["dialogue"] is Array:
		push_error("Поле dialogue должно быть массивом.")
		return

	dialogue_data = parsed["dialogue"]


# Показ диалога

# Последовательно выполняет реплики и команды смены фона.
func _run_dialogue() -> void:
	while dialogue_index < dialogue_data.size():
		var entry: Variant = dialogue_data[dialogue_index]
		dialogue_index += 1

		if not entry is Dictionary:
			continue

		match str(entry.get("type", "line")):
			"transition":
				await _change_background(str(entry.get("background", "")))

			"line":
				await _show_line(entry)

	# После последней реплики открываем игровое поле.
	if not next_scene_path.is_empty():
		await _go_to_game()


func _show_line(entry: Dictionary) -> void:
	var speaker: String = str(entry.get("speaker", "narrator"))
	var speaker_name: String = str(entry.get("name", _get_speaker_name(speaker)))
	var line_text: String = str(entry.get("text", ""))

	name_label.text = speaker_name
	text_label.text = ""

	await _show_speaker(speaker)

	is_typing = true
	skip_typing = false

	for i in range(line_text.length()):
		if skip_typing:
			break

		text_label.text = line_text.substr(0, i + 1)
		await get_tree().create_timer(character_delay).timeout

	text_label.text = line_text
	is_typing = false

	waiting_for_input = true
	continue_requested = false

	while not continue_requested:
		await get_tree().process_frame

	waiting_for_input = false


func _get_speaker_name(speaker: String) -> String:
	match speaker:
		"master":
			return "Мастер"

		"adventurer":
			return "Авантюрист"

		_:
			return "Ведущий"


# Плавно скрывает старого персонажа и показывает нового.
func _show_speaker(speaker: String) -> void:
	var new_texture: Texture2D = null

	match speaker:
		"master":
			new_texture = master_sprite

		"adventurer":
			new_texture = adventurer_sprite

	# Если нужный персонаж уже показан, ничего не меняем.
	if character.texture == new_texture and is_equal_approx(character.modulate.a, 1.0):
		return

	# Скрываем предыдущий спрайт.
	var hide_tween := create_tween()
	hide_tween.tween_property(
		character,
		"modulate:a",
		0.0,
		character_fade_duration * 0.5
	)
	await hide_tween.finished

	character.texture = new_texture

	# Ведущий не имеет спрайта.
	if new_texture == null:
		return

	# Показываем нового персонажа.
	var show_tween := create_tween()
	show_tween.tween_property(
		character,
		"modulate:a",
		1.0,
		character_fade_duration
	)
	await show_tween.finished


# Переход между фонами

func _change_background(background_id: String) -> void:
	if background_id != "tavern":
		return

	# Закрываем экран.
	var fade_out := create_tween()
	fade_out.tween_property(
		black,
		"color:a",
		1.0,
		fade_duration
	)
	await fade_out.finished

	# Скрываем начальную сцену.
	begin.visible = false

	# Показываем фон таверны.
	background.visible = true

	# Меняем звуковую атмосферу.
	if tavern_ambience != null:
		await _crossfade_ambience(tavern_ambience)

	# Одновременно меняем освещение и открываем экран.
	var light_tween := create_tween()
	light_tween.set_trans(Tween.TRANS_SINE)
	light_tween.set_ease(Tween.EASE_IN_OUT)

	light_tween.tween_property(
		global_light,
		"color",
		tavern_light_color,
		light_transition_duration
	)

	var fade_in := create_tween()
	fade_in.tween_property(
		black,
		"color:a",
		0.0,
		fade_duration
	)

	await fade_in.finished
	await light_tween.finished


# Звуки

func _crossfade_ambience(new_stream: AudioStream) -> void:
	if ambience_player.playing:
		var fade_out := create_tween()

		fade_out.tween_property(
			ambience_player,
			"volume_db",
			-35.0,
			fade_duration
		)

		await fade_out.finished
		ambience_player.stop()

	ambience_player.stream = new_stream
	ambience_player.volume_db = -35.0
	ambience_player.play()

	var fade_in := create_tween()

	fade_in.tween_property(
		ambience_player,
		"volume_db",
		0.0,
		fade_duration
	)

	await fade_in.finished


func _start_ambience(stream: AudioStream) -> void:
	if stream == null:
		return

	ambience_player.stream = stream
	ambience_player.play()


func _play_sound(stream: AudioStream) -> void:
	if stream == null:
		return

	effects_player.stream = stream
	effects_player.play()


# Переход к игре

# Передаёт смену сцены постоянному менеджеру переходов.
func _go_to_game() -> void:
	if next_scene_path.is_empty():
		push_warning("Не указан путь к игровой сцене!")
		return

	var transition_manager = get_node_or_null("/root/SceneTransition")

	if transition_manager == null:
		push_error("SceneTransition не найден в Autoload!")
		return

	await transition_manager.change_scene(
		next_scene_path,
		fade_duration
	)


# Управление диалогом

# ЛКМ ускоряет печать или переключает следующую реплику.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
			return

		if is_typing:
			skip_typing = true

		elif waiting_for_input:
			continue_requested = true

		get_viewport().set_input_as_handled()
