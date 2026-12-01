extends Node2D

const SOUND_SETTINGS = preload("res://Скрипты/Эффекты/GameAudioSettings.gd")
const SCENE_FINDER = preload("res://Скрипты/Основной цикл/ScenePathFinder.gd")
 
@export_group("Переход")
@export_file("*.tscn") var tavern_intro_scene_path: String = ""
@export_node_path("Label") var sound_mode_label_path: NodePath

@export_group("Музыка главного меню")
@export var main_menu_music: AudioStream = preload("res://AudioManager/Музыка/главное меню.mp3")
@export_range(-40.0, 0.0, 1.0) var menu_music_volume_db: float = -15.0

@export_group("Эффекты кнопок")
@export var hover_sound: AudioStream = preload("res://AudioManager/Интерфейс/наведение на кнопку.wav")
@export var click_sound: AudioStream = preload("res://AudioManager/Интерфейс/нажатиe кнопки.mp3")
@export_range(-40.0, 0.0, 1.0) var button_volume_db: float = -13.0

@onready var start_button: BaseButton = get_node_or_null("Background/Start") as BaseButton
@onready var sound_button: BaseButton = get_node_or_null("Background/Звуки") as BaseButton
@onready var exit_button: BaseButton = get_node_or_null("Background/Выйти") as BaseButton

var music_player: AudioStreamPlayer
var hover_player: AudioStreamPlayer
var click_player: AudioStreamPlayer
var sound_mode_label: Label
var changing_scene: bool = false

func _ready() -> void:
	SOUND_SETTINGS.apply_saved_settings()
	music_player = _make_player("MainMenuMusic", SOUND_SETTINGS.MUSIC_BUS)
	hover_player = _make_player("MainMenuHover", SOUND_SETTINGS.SFX_BUS)
	click_player = _make_player("MainMenuClick", SOUND_SETTINGS.SFX_BUS)

	if main_menu_music != null:
		if main_menu_music is AudioStreamMP3:
			(main_menu_music as AudioStreamMP3).loop = true
		elif main_menu_music is AudioStreamOggVorbis:
			(main_menu_music as AudioStreamOggVorbis).loop = true
		music_player.stream = main_menu_music
		music_player.volume_db = menu_music_volume_db
		music_player.play()

	if not is_instance_valid(start_button) or not is_instance_valid(sound_button) or not is_instance_valid(exit_button):
		push_error("MainMenu: проверь Background/Start, Background/Звуки, Background/Выйти.")
		return

	start_button.pressed.connect(_on_start_pressed)
	sound_button.pressed.connect(_on_sounds_pressed)
	exit_button.pressed.connect(_on_exit_pressed)
	for button in [start_button, sound_button, exit_button]:
		button.mouse_entered.connect(_play_hover)

	_create_or_find_sound_mode_label()
	_update_sound_mode_label()

func _make_player(player_name: String, bus_name: String) -> AudioStreamPlayer:
	var result := AudioStreamPlayer.new()
	result.name = player_name
	result.bus = bus_name
	result.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(result)
	return result

func _play_hover() -> void:
	if changing_scene or hover_sound == null:
		return
	hover_player.stop()
	hover_player.stream = hover_sound
	hover_player.volume_db = button_volume_db - 4.0
	hover_player.play()

func _play_click() -> void:
	if click_sound == null:
		return
	click_player.stop()
	click_player.stream = click_sound
	click_player.volume_db = button_volume_db
	click_player.play()

func _create_or_find_sound_mode_label() -> void:
	if not sound_mode_label_path.is_empty():
		sound_mode_label = get_node_or_null(sound_mode_label_path) as Label
		if sound_mode_label != null:
			return
	sound_mode_label = sound_button.get_node_or_null("ModeLabel") as Label
	if sound_mode_label != null:
		return

	sound_mode_label = Label.new()
	sound_mode_label.name = "ModeLabel"
	sound_mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sound_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sound_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sound_mode_label.add_theme_font_size_override("font_size", 15)
	sound_mode_label.add_theme_color_override("font_color", Color("#E9DFCA"))
	sound_mode_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	sound_mode_label.add_theme_constant_override("shadow_offset_y", 2)
	sound_button.add_child(sound_mode_label)
	var width: float = maxf(sound_button.size.x, 170.0)
	sound_mode_label.position = Vector2((sound_button.size.x - width) / 2.0, sound_button.size.y + 2.0)
	sound_mode_label.size = Vector2(width, 24.0)

func _update_sound_mode_label() -> void:
	if sound_mode_label != null:
		sound_mode_label.text = SOUND_SETTINGS.get_mode_text(SOUND_SETTINGS.get_mode())

func _on_sounds_pressed() -> void:
	if changing_scene:
		return
	SOUND_SETTINGS.next_mode()
	_update_sound_mode_label()
	_play_click()

func _on_start_pressed() -> void:
	if changing_scene:
		return
	changing_scene = true
	_play_click()
	await get_tree().create_timer(0.12).timeout
	var target: String = SCENE_FINDER.find_scene(tavern_intro_scene_path, "TavernIntro.tscn")
	if target.is_empty():
		push_error("MainMenu: укажи сцену TavernIntro.tscn в поле Tavern Intro Scene Path.")
		changing_scene = false
		return
	var scene_transition := get_node_or_null("/root/SceneTransition")
	if scene_transition != null and scene_transition.has_method("change_scene"):
		await scene_transition.change_scene(target, 0.7)
	else:
		var error := get_tree().change_scene_to_file(target)
		if error != OK:
			push_error("Не удалось открыть TavernIntro: " + str(error))
			changing_scene = false

func _on_exit_pressed() -> void:
	if changing_scene:
		return
	changing_scene = true
	_play_click()
	await get_tree().create_timer(0.16).timeout
	get_tree().quit()
