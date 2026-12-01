extends Node

const SOUND_SETTINGS = preload("res://Скрипты/Эффекты/GameAudioSettings.gd")

@export_group("Кубик и поле")
@export var dice_sound: AudioStream = preload("res://AudioManager/Кубик.mp3")
@export var step_sound: AudioStream = preload("res://AudioManager/Бой/шаги по камню.wav")
@export var place_wall_sound: AudioStream = preload("res://AudioManager/Установить стену.mp3")
@export var rotate_wall_sound: AudioStream = preload("res://AudioManager/Поворот.mp3")
@export var destroy_wall_sound: AudioStream = preload("res://AudioManager/Ломания стены.mp3")

@export_group("Бонусы")
@export var blessing_sound: AudioStream = preload("res://AudioManager/Бонусы/Благословение.mp3")
@export var heart_restore_sound: AudioStream = preload("res://AudioManager/Бонусы/Востановление сердца.mp3")
@export var card_pick_sound: AudioStream = preload("res://AudioManager/Бонусы/Выбор карточки.wav")
@export var upgrade_cards_appear_sound: AudioStream = preload("res://AudioManager/Бонусы/Звук появления карточек прокачки.mp3")
@export var trap_sound: AudioStream = preload("res://AudioManager/Бонусы/Звуки капкана_ Резкий звук сработавшего капкана.mp3")
@export var teleport_sound: AudioStream = preload("res://AudioManager/Бонусы/Магическая телепортация.mp3")
@export var treasure_sound: AudioStream = preload("res://AudioManager/Бонусы/Открытие сокровища.mp3")
@export var token_appear_sound: AudioStream = preload("res://AudioManager/Бонусы/Появление жетона.wav")
@export var curse_sound: AudioStream = preload("res://AudioManager/Бонусы/Проклятие.mp3")
@export var heart_break_sound: AudioStream = preload("res://AudioManager/Бонусы/Разрушение сердца.mp3")

@export_group("Интерфейс")
@export var ui_hover_sound: AudioStream = preload("res://AudioManager/Интерфейс/наведение на кнопку.wav")
@export var ui_click_sound: AudioStream = preload("res://AudioManager/Интерфейс/нажатиe кнопки.mp3")
@export var ui_open_sound: AudioStream = preload("res://AudioManager/Интерфейс/открытие окна.wav")
@export var ui_close_sound: AudioStream = preload("res://AudioManager/Интерфейс/закрытие окна.mp3")
@export var pause_sound: AudioStream = preload("res://AudioManager/Интерфейс/пауза.mp3")
@export var resume_sound: AudioStream = preload("res://AudioManager/Интерфейс/продолжение игры.mp3")
@export var victory_sound: AudioStream = preload("res://AudioManager/Интерфейс/победа в партии.wav")
@export var defeat_sound: AudioStream = preload("res://AudioManager/Интерфейс/поражение в партии.wav")
@export_range(-40.0, 0.0, 1.0) var ui_volume_db: float = -13.0

@export_group("Звуки поля и бонусов — громкость")
@export_range(-40.0, 0.0, 1.0) var board_volume_db: float = -14.0

@export_group("Карты — новые звуки")
@export var card_draw_sound: AudioStream = preload("res://AudioManager/Карты/Получение новой карты.ogg")
@export var card_hover_sound: AudioStream = preload("res://AudioManager/Карты/Наведение ра карту.mp3")
@export var card_select_sound: AudioStream = preload("res://AudioManager/Карты/Выбор карты.mp3")
@export var card_cancel_sound: AudioStream = preload("res://AudioManager/Карты/Отмена выбора.mp3")
@export var card_activate_sound: AudioStream = preload("res://AudioManager/Карты/Звук активации.mp3")
@export var card_disappear_sound: AudioStream = preload("res://AudioManager/Карты/Звук исчезновения.mp3")
@export_range(-40.0, 0.0, 1.0) var card_volume_db: float = -9.0
@export_range(-40.0, 0.0, 1.0) var card_hover_volume_db: float = -14.0

@export_group("Случайные события — новые звуки")
@export var event_positive_sound: AudioStream = preload("res://AudioManager/Случайные события/А.mp3")
@export var event_negative_sound: AudioStream = preload("res://AudioManager/Случайные события/Б.mp3")
@export var event_open_sound: AudioStream = preload("res://AudioManager/Случайные события/Появление окна события.mp3")
@export var event_earthquake_sound: AudioStream = preload("res://AudioManager/Случайные события/Землятресение.mp3")
@export var event_coin_sound: AudioStream = preload("res://AudioManager/Случайные события/Игровой тон сбор монет пинг звон..mp3")
@export var event_error_sound: AudioStream = preload("res://AudioManager/Случайные события/игровой_звук_ошибка_неверный_негативный_жесткий_тон_.mp3")
@export var event_tavern_sound: AudioStream = preload("res://AudioManager/Случайные события/Пир в таверне.ogg")
@export_range(-40.0, 0.0, 1.0) var event_volume_db: float = -10.0
@export_range(-40.0, 0.0, 1.0) var event_ambience_volume_db: float = -18.0

@export_group("Музыкальное сопровождение")
@export var board_music: AudioStream = preload("res://AudioManager/Музыка/таверна(саксафон).mp3")
@export var duel_music: AudioStream = preload("res://AudioManager/Музыка/обычная дуэль.mp3")
@export var final_music: AudioStream = preload("res://AudioManager/Музыка/Финальный бой.mp3")
@export_range(-40.0, 0.0, 0.5) var music_volume_db: float = -12.0
@export_range(0.0, 3.0, 0.05) var music_crossfade_time: float = 0.9
@export_range(0.0, 24.0, 1.0) var pause_music_duck_db: float = 7.0

var _sfx_players: Dictionary = {}
var _last_sfx_msec: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_active: AudioStreamPlayer
var _music_tween: Tween
var _music_name: String = ""
var _music_paused_duck: bool = false
var _feast_player: AudioStreamPlayer
var _feast_tween: Tween


func _new_audio_player(node_name: String, music: bool = false) -> AudioStreamPlayer:
	var result := AudioStreamPlayer.new()
	result.name = node_name
	result.bus = SOUND_SETTINGS.MUSIC_BUS if music else SOUND_SETTINGS.SFX_BUS
	result.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(result)
	return result


func _ready() -> void:
	SOUND_SETTINGS.apply_saved_settings()
	add_to_group("game_audio")
	_music_a = _new_audio_player("MusicA", true)
	_music_b = _new_audio_player("MusicB", true)
	_music_active = _music_a
	_feast_player = _new_audio_player("EventTavernAmbience")
	for stream in [board_music, duel_music, final_music]:
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = true
		elif stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true


func _sfx_player(channel: String) -> AudioStreamPlayer:
	if not _sfx_players.has(channel) or not is_instance_valid(_sfx_players[channel]):
		_sfx_players[channel] = _new_audio_player("SFX_" + channel)
	return _sfx_players[channel]


func _play_sfx(channel: String, stream: AudioStream, volume: float, cooldown_ms: int = 0) -> void:
	if stream == null:
		return
	if cooldown_ms > 0:
		var now := Time.get_ticks_msec()
		if now - int(_last_sfx_msec.get(channel, -1000000)) < cooldown_ms:
			return
		_last_sfx_msec[channel] = now
	var sound_player := _sfx_player(channel)
	sound_player.stop()
	sound_player.stream = stream
	sound_player.volume_db = volume
	sound_player.pitch_scale = 1.0
	sound_player.play()


func play_step() -> void:
	_play_sfx("board_step", step_sound, board_volume_db, 130)


func play_dice() -> void:
	_play_sfx("dice", dice_sound, board_volume_db)


func play_wall_place() -> void:
	_play_sfx("wall_place", place_wall_sound, board_volume_db)


func play_wall_rotate() -> void:
	_play_sfx("wall_rotate", rotate_wall_sound, board_volume_db, 160)


func play_wall_destroy() -> void:
	_play_sfx("wall_destroy", destroy_wall_sound, board_volume_db)


func play_bonus(sound_name: String) -> void:
	var stream: AudioStream = null
	match sound_name:
		"blessing": stream = blessing_sound
		"heart_restore": stream = heart_restore_sound
		"card_pick": stream = card_pick_sound
		"upgrade_appear": stream = upgrade_cards_appear_sound
		"trap": stream = trap_sound
		"teleport": stream = teleport_sound
		"treasure": stream = treasure_sound
		"token": stream = token_appear_sound
		"curse": stream = curse_sound
		"heart_break": stream = heart_break_sound
		"hover": stream = ui_hover_sound
		"click": stream = ui_click_sound
		"open": stream = ui_open_sound
		"close": stream = ui_close_sound
		"pause": stream = pause_sound
		"resume": stream = resume_sound
		"victory": stream = victory_sound
		"defeat": stream = defeat_sound
		_:
			push_warning("Неизвестный звук AudioManager: " + sound_name)
			return
	var level := ui_volume_db if sound_name in ["hover", "click", "open", "close", "pause", "resume"] else board_volume_db
	var interval := 90 if sound_name == "hover" else 0
	_play_sfx("bonus_" + sound_name, stream, level, interval)


func play_card_sound(sound_name: String) -> void:
	var stream: AudioStream = null
	match sound_name:
		"draw": stream = card_draw_sound
		"hover": stream = card_hover_sound
		"select": stream = card_select_sound
		"cancel": stream = card_cancel_sound
		"activate": stream = card_activate_sound
		"disappear": stream = card_disappear_sound
		_:
			push_warning("Неизвестный звук карты: " + sound_name)
			return
	var level := card_hover_volume_db if sound_name == "hover" else card_volume_db
	if sound_name == "disappear":
		level -= 4.0
	elif sound_name == "select":
		level -= 5.0
	_play_sfx("card_" + sound_name, stream, level, 130 if sound_name == "hover" else 0)


func play_event_sound(sound_name: String) -> void:
	var stream: AudioStream = null
	match sound_name:
		"positive": stream = event_positive_sound
		"negative": stream = event_negative_sound
		"open": stream = event_open_sound
		"earthquake": stream = event_earthquake_sound
		"coin": stream = event_coin_sound
		"error": stream = event_error_sound
		_:
			push_warning("Неизвестный звук события: " + sound_name)
			return
	var level := event_volume_db - 4.0 if sound_name == "open" else event_volume_db
	_play_sfx("event_" + sound_name, stream, level, 320 if sound_name == "error" else 0)
	if sound_name == "earthquake":
		_fade_earthquake_later()


func _fade_earthquake_later() -> void:
	# Исходная запись длится 21 с; не даём ей заглушить всю партию.
	await get_tree().create_timer(3.0).timeout
	var quake := _sfx_player("event_earthquake")
	if quake.playing:
		var fade := create_tween()
		fade.tween_property(quake, "volume_db", -55.0, 0.7)
		fade.finished.connect(quake.stop)


func start_tavern_event() -> void:
	if event_tavern_sound == null:
		return
	if _feast_tween != null and _feast_tween.is_valid():
		_feast_tween.kill()
	_feast_player.stop()
	_feast_player.stream = event_tavern_sound
	_feast_player.volume_db = -55.0
	_feast_player.play()
	_feast_tween = create_tween()
	_feast_tween.tween_property(_feast_player, "volume_db", event_ambience_volume_db, 0.4)


func stop_tavern_event() -> void:
	if not _feast_player.playing:
		return
	if _feast_tween != null and _feast_tween.is_valid():
		_feast_tween.kill()
	_feast_tween = create_tween()
	_feast_tween.tween_property(_feast_player, "volume_db", -55.0, 0.5)
	_feast_tween.finished.connect(_feast_player.stop)


func _music_track(track_name: String) -> AudioStream:
	match track_name:
		"board": return board_music
		"duel": return duel_music
		"final": return final_music
	return null


func _music_target_db(track_name: String) -> float:
	var relative_gain := 0.0
	match track_name:
		"board": relative_gain = -1.0
		"duel": relative_gain = 0.0
		"final": relative_gain = 5.0
	return music_volume_db + relative_gain - (pause_music_duck_db if _music_paused_duck else 0.0)


func play_music(track_name: String) -> void:
	if _music_name == track_name and _music_active.playing:
		return
	var track := _music_track(track_name)
	if track == null:
		push_warning("Неизвестный музыкальный трек: " + track_name)
		return
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	var old_player := _music_active
	var next_player := _music_b if old_player == _music_a else _music_a
	next_player.stop()
	next_player.stream = track
	next_player.volume_db = -55.0
	next_player.play()
	_music_active = next_player
	_music_name = track_name
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(next_player, "volume_db", _music_target_db(track_name), music_crossfade_time)
	if old_player.playing:
		_music_tween.tween_property(old_player, "volume_db", -55.0, music_crossfade_time)
		_music_tween.finished.connect(old_player.stop)


func stop_music(fade_time: float = 0.8) -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_name = ""
	_music_tween = create_tween().set_parallel(true)
	for sound_player in [_music_a, _music_b]:
		if sound_player.playing:
			_music_tween.tween_property(sound_player, "volume_db", -55.0, fade_time)
			_music_tween.finished.connect(sound_player.stop)


func set_music_ducked(ducked: bool) -> void:
	if _music_paused_duck == ducked:
		return
	_music_paused_duck = ducked
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if _music_name.is_empty():
		return
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(_music_active, "volume_db", _music_target_db(_music_name), 0.25)
	# Если пауза нажата во время перехода между композициями,
	# старый трек тоже плавно выключается, а не зависает играть.
	var inactive := _music_b if _music_active == _music_a else _music_a
	if inactive.playing:
		_music_tween.tween_property(inactive, "volume_db", -55.0, 0.25)
		_music_tween.finished.connect(inactive.stop)


@export_group("Бой — громкость")
@export_range(-40.0, 0.0, 1.0) var combat_volume_db: float = -12.0
@export_range(-40.0, 0.0, 1.0) var combat_steps_volume_db: float = -18.0

@export_group("Бой — игрок")
@export var sword_swing_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/взмах мечом.wav"),
	preload("res://AudioManager/Бой/взмах мечом2.wav"),
	preload("res://AudioManager/Бой/взмах мечом3.wav")
]
@export var sword_hit_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/попадание мечом.wav"),
	preload("res://AudioManager/Бой/попадание мечом2.wav"),
	preload("res://AudioManager/Бой/попадание мечом3.wav")
]
@export var critical_hit_sound: AudioStream = preload("res://AudioManager/Бой/критический удар.wav")
@export var player_hurt_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/получение урона игроком.wav"),
	preload("res://AudioManager/Бой/получение урона игроком2.wav"),
	preload("res://AudioManager/Бой/получение урона игроком3.wav")
]
@export var player_step_sound: AudioStream = preload("res://AudioManager/Бой/шаги по камню.wav")
@export var dodge_sound: AudioStream = preload("res://AudioManager/Бой/уклонение.wav")

@export_group("Бой — Мастер")
@export var master_hurt_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/получение урона мастером.wav"),
	preload("res://AudioManager/Бой/получение урона мастером2.wav"),
	preload("res://AudioManager/Бой/получение урона мастером3.wav")
]
@export var master_card_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/магическая атака мастера.wav"),
	preload("res://AudioManager/Бой/магическая атака мастера2.wav"),
	preload("res://AudioManager/Бой/магическая атака мастера3.wav")
]
@export var master_shield_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/щит.wav"),
	preload("res://AudioManager/Бой/щит2.wav")
]

@export_group("Бой — слизни")
@export var slime_attack_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/атака слизня.wav"),
	preload("res://AudioManager/Бой/атака слизня2.wav")
]
@export var slime_move_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/передвижение слизня.wav"),
	preload("res://AudioManager/Бой/передвижение слизня2.wav")
]
@export var slime_death_sound: AudioStream = preload("res://AudioManager/Бой/смерть слизня.wav")

@export_group("Бой — общие")
@export var magic_hit_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/попадание магией.wav"),
	preload("res://AudioManager/Бой/попадание магией2.wav")
]
@export var armor_sounds: Array[AudioStream] = [
	preload("res://AudioManager/Бой/броня.wav"),
	preload("res://AudioManager/Бой/броня2.wav")
]
@export var duel_start_sound: AudioStream = preload("res://AudioManager/Бой/начало дуэли.wav")
@export var duel_win_sound: AudioStream = preload("res://AudioManager/Бой/победа в дуэли.wav")
@export var duel_lose_sound: AudioStream = preload("res://AudioManager/Бой/поражение в дуэли.wav")

func play_combat(event_name: String) -> void:
	var variants: Array[AudioStream] = []
	var stream: AudioStream = null
	match event_name:
		"sword_swing": variants = sword_swing_sounds
		"sword_hit": variants = sword_hit_sounds
		"player_hurt": variants = player_hurt_sounds
		"master_hurt": variants = master_hurt_sounds
		"master_card": variants = master_card_sounds
		"master_shield": variants = master_shield_sounds
		"slime_attack": variants = slime_attack_sounds
		"slime_move": variants = slime_move_sounds
		"magic_hit": variants = magic_hit_sounds
		"armor": variants = armor_sounds
		"critical": stream = critical_hit_sound
		"slime_death": stream = slime_death_sound
		"player_step": stream = player_step_sound
		"dodge": stream = dodge_sound
		"duel_start": stream = duel_start_sound
		"duel_win": stream = duel_win_sound
		"duel_lose": stream = duel_lose_sound
		_:
			push_warning("Неизвестный боевой звук: " + event_name)
			return
	if stream == null and not variants.is_empty():
		stream = variants.pick_random()
	if stream == null:
		push_warning("Не назначен боевой звук: " + event_name)
		return
	var level := combat_steps_volume_db if event_name in ["player_step", "slime_move"] else combat_volume_db
	_play_sfx("combat_" + event_name, stream, level, 130 if event_name in ["player_step", "slime_move", "master_shield"] else 0)


func play_score_tile() -> void:
	_play_sfx("score_tile", event_coin_sound, event_volume_db)
