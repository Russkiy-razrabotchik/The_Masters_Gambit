extends Node

const SOUND_SETTINGS = preload("res://Скрипты/Эффекты/GameAudioSettings.gd")
var first_player: AudioStreamPlayer
var second_player: AudioStreamPlayer
var active_player: AudioStreamPlayer
var music_tween: Tween
var music_volume_db: float = -20.0
 
func _ready() -> void:
	SOUND_SETTINGS.apply_saved_settings()
	first_player = AudioStreamPlayer.new()
	first_player.name = "MusicPlayerA"
	first_player.bus = SOUND_SETTINGS.MUSIC_BUS
	add_child(first_player)

	second_player = AudioStreamPlayer.new()
	second_player.name = "MusicPlayerB"
	second_player.bus = SOUND_SETTINGS.MUSIC_BUS
	add_child(second_player)

	active_player = first_player

func setup(target_volume_db: float) -> void:
	music_volume_db = target_volume_db

func play_music(stream: AudioStream, fade_duration: float = 1.5) -> Signal:
	return crossfade_to(stream, fade_duration)

func crossfade_to(stream: AudioStream, fade_duration: float = 1.5) -> Signal:
	if stream == null:
		return get_tree().process_frame

	if active_player.playing and active_player.stream == stream:
		return get_tree().process_frame

	if music_tween != null and music_tween.is_valid():
		music_tween.kill()
	var outgoing := active_player
	var incoming := second_player if active_player == first_player else first_player

	incoming.stop()
	incoming.stream = stream
	incoming.volume_db = -45.0
	incoming.play()

	var duration := maxf(0.05, fade_duration)
	var tween := create_tween()
	music_tween = tween
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)

	tween.tween_property(incoming, "volume_db", music_volume_db, duration)

	if outgoing.playing:
		tween.tween_property(outgoing, "volume_db", -45.0, duration)

	tween.finished.connect(_finish_crossfade.bind(outgoing))
	active_player = incoming
	return tween.finished

func _finish_crossfade(outgoing: AudioStreamPlayer) -> void:
	if is_instance_valid(outgoing):
		outgoing.stop()
		outgoing.volume_db = -45.0

func stop_music(fade_duration: float = 1.0) -> Signal:
	if music_tween != null and music_tween.is_valid():
		music_tween.kill()
	if not first_player.playing and not second_player.playing:
		return get_tree().process_frame
	music_tween = create_tween().set_parallel(true)
	for player in [first_player, second_player]:
		if player.playing:
			music_tween.tween_property(player, "volume_db", -45.0, maxf(0.05, fade_duration))
			music_tween.finished.connect(player.stop)
	return music_tween.finished
