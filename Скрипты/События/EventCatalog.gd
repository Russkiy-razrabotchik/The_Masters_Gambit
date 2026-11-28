extends RefCounted

static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Не удалось открыть " + path)
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Array:
		push_warning("Ожидался массив событий в " + path)
		return {}
	var events := {}
	for entry in json.data:
		if not valid(entry) or events.has(entry.id):
			push_warning("Пропущена неверная или повторная запись в " + path)
			continue
		events[entry.id] = entry
	return events


static func valid(entry: Variant) -> bool:
	if not entry is Dictionary:
		return false
	for key in ["id", "title", "description", "effect"]:
		if not entry.get(key) is String or entry[key].strip_edges().is_empty():
			return false
	if not entry.get("positive") is bool:
		return false
	if entry.effect == "earthquake":
		return true
	if entry.effect not in ["action_delta", "wall_stock"]:
		return false
	var amount = entry.get("amount")
	if typeof(amount) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	return absf(amount) <= 12 and amount != 0 and amount == floor(amount)
