extends RefCounted

const MUSIC_BUS: String = "GameMusic"
const SFX_BUS: String = "GameSFX"
const SETTINGS_FILE: String = "user://mopi_audio_settings.cfg"


static func _ensure_bus(bus_name: String) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")
	return index


static func get_mode() -> int:
	var config := ConfigFile.new()
	if config.load(SETTINGS_FILE) != OK:
		return 0
	return clampi(int(config.get_value("audio", "mode", 0)), 0, 3)


static func apply_saved_settings() -> void:
	var mode := get_mode()
	AudioServer.set_bus_mute(_ensure_bus(MUSIC_BUS), mode == 1 or mode == 3)
	AudioServer.set_bus_mute(_ensure_bus(SFX_BUS), mode == 2 or mode == 3)


static func set_mode(mode: int) -> void:
	var normalized_mode := posmod(mode, 4)
	var config := ConfigFile.new()
	config.set_value("audio", "mode", normalized_mode)
	var error := config.save(SETTINGS_FILE)
	if error != OK:
		push_warning("Не удалось сохранить звуковые настройки: " + str(error))
	apply_saved_settings()


static func next_mode() -> int:
	var next := (get_mode() + 1) % 4
	set_mode(next)
	return next


static func get_mode_text(mode: int) -> String:
	match mode:
		0: return "НА ВСЮ"
		1: return "БЕЗ МУЗЫКИ"
		2: return "БЕЗ ЭФФЕКТОВ"
		3: return "ПОЛНАЯ ТИШИНА"
	return "ВСЁ ВКЛЮЧЕНО"
