extends RefCounted

static func find_scene(configured_path: String, scene_filename: String) -> String:
	if not configured_path.is_empty():
		if ResourceLoader.exists(configured_path):
			return configured_path
		push_warning("Не найдена выбранная сцена: " + configured_path)

	var queue: Array[String] = ["res://"]
	var current_index := 0
	while current_index < queue.size():
		var directory_path: String = queue[current_index]
		current_index += 1
		var directory := DirAccess.open(directory_path)
		if directory == null:
			continue
		if directory.list_dir_begin() != OK:
			continue

		var name := directory.get_next()
		while not name.is_empty():
			if directory.current_is_dir():
				if not name.begins_with(".") and name != "addons":
					queue.append(directory_path.path_join(name))
			elif name.to_lower() == scene_filename.to_lower():
				var scene_path := directory_path.path_join(name)
				directory.list_dir_end()
				return scene_path
			name = directory.get_next()
		directory.list_dir_end()
	return ""
