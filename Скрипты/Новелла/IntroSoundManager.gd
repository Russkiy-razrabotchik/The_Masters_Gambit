extends Node

const SOUND_SETTINGS = preload("res://Скрипты/Эффекты/GameAudioSettings.gd")

var typing_player: AudioStreamPlayer
var door_open_player: AudioStreamPlayer
var door_close_player: AudioStreamPlayer
var continue_player: AudioStreamPlayer

var typing_sound: AudioStream
var door_open_sound: AudioStream
var door_close_sound: AudioStream
var continue_sound: AudioStream

var typing_volume_db: float = -30.0
var door_volume_db: float = -23.0
var continue_volume_db: float = -25.0

func _ready() -> void:
	SOUND_SETTINGS.apply_saved_settings()

	typing_player = _make_player("TypingPlayer")
	door_open_player = _make_player("DoorOpenPlayer")
	door_close_player = _make_player("DoorClosePlayer")
	continue_player = _make_player("ContinuePlayer")

func _make_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = SOUND_SETTINGS.SFX_BUS
	add_child(player)
	return player

func setup(
	typing_stream: AudioStream,
	door_open_stream: AudioStream,
	door_close_stream: AudioStream,
	continue_stream: AudioStream,
	typing_level_db: float = -30.0,
	door_level_db: float = -23.0,
	continue_level_db: float = -25.0
) -> void:
	typing_sound = typing_stream
	door_open_sound = door_open_stream
	door_close_sound = door_close_stream
	continue_sound = continue_stream

	typing_volume_db = typing_level_db
	door_volume_db = door_level_db
	continue_volume_db = continue_level_db

func play_typing_tick() -> void:
	if typing_sound == null or not is_instance_valid(typing_player):
		return

	if typing_player.playing:
		return

	typing_player.stream = typing_sound
	typing_player.volume_db = typing_volume_db
	typing_player.play()

func play_door_open() -> void:
	_play_on(door_open_player, door_open_sound, door_volume_db)

func play_door_close() -> void:
	_play_on(door_close_player, door_close_sound, door_volume_db)

func play_continue() -> void:
	_play_on(continue_player, continue_sound, continue_volume_db)
 
func _play_on(
	player: AudioStreamPlayer,
	stream: AudioStream,
	level_db: float
) -> void:
	if stream == null or not is_instance_valid(player):
		return

	player.stop()
	player.stream = stream
	player.volume_db = level_db
	player.play()
