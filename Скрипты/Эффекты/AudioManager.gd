
extends Node

# Звуки игры

@export_group("Кубик")
@export var dice_sound: AudioStream

@export_group("Шаги")
@export var step_sound: AudioStream

@export_group("Стены")
@export var place_wall_sound: AudioStream
@export var rotate_wall_sound: AudioStream
@export var destroy_wall_sound: AudioStream

var player: AudioStreamPlayer

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.name = "SoundPlayer"
	add_child(player)


# Воспроизведение

func _play(sound: AudioStream) -> void:
	if sound == null:
		return

	player.stop()
	player.stream = sound
	player.play()


func play_step() -> void:
	_play(step_sound)


func play_dice() -> void:
	_play(dice_sound)


func play_wall_place() -> void:
	_play(place_wall_sound)


func play_wall_rotate() -> void:
	_play(rotate_wall_sound)


func play_wall_destroy() -> void:
	_play(destroy_wall_sound)
