extends Node2D

signal finished(loser: String)
const PLAYER = preload("res://CombatSource/player/Player.tscn")
const MASTER = preload("res://CombatSource/master/master.tscn")
const MOB = preload("res://CombatSource/mob/mob.tscn")
const GRID_STEP: float = 4.0
const NAVIGATION_CLEARANCE: float = 9.0
const SIZE := Vector2(625, 511)

const COMBAT_CELL_SIZE: float = 55.0
const COMBAT_CELL_GAP: float = 2.0
const COMBAT_CELL_STEP: float = COMBAT_CELL_SIZE + COMBAT_CELL_GAP
const HAZARD_TILE_TEXTURE: Texture2D = preload("res://Спрайты/Доска/tile6.png")
const HAZARD_BASE_COUNT: int = 6
const HAZARD_ADD_PER_DUEL: int = 4
const HAZARD_DAMAGE: int = 3
const HAZARD_TILE_COOLDOWN: float = 1.0

var hazard_cells: Dictionary = {}
var actor_last_cells: Dictionary = {}
var actor_hazard_cooldowns: Dictionary = {}

var fighters: Array[CharacterBody2D] = []
var obstacles: Array[Rect2] = []
var grid := AStarGrid2D.new()
var ended := false
var final_boss_mode := false
var final_controller: Node2D
var final_board: Node2D
var saved_wall_collisions: Array[Dictionary] = []
const FinalBossScript = preload("res://Скрипты/Бой/FinalBossController.gd")
var player: CharacterBody2D
var master: CharacterBody2D
var audio_manager: Node

var camera_shake_tween: Tween = null
var camera_shake_camera: Camera2D = null
var camera_shake_origin: Vector2 = Vector2.ZERO

func build(game: Node, duel_number: int, settings: Node, final_boss: bool = false) -> void:
	final_boss_mode = final_boss
	audio_manager = game.get("audio_manager")
	z_index = 6
	add_obstacle(Rect2(-20, -20, SIZE.x + 40, 20))
	add_obstacle(Rect2(-20, SIZE.y, SIZE.x + 40, 20))
	add_obstacle(Rect2(-20, 0, 20, SIZE.y))
	add_obstacle(Rect2(SIZE.x, 0, 20, SIZE.y))
	if final_boss_mode:
		final_board = game.board
		for wall in game.board.wall_nodes:
			if is_instance_valid(wall):
				_suspend_wall_collisions(wall)
		final_board.begin_final_layout()
	for wall in game.board.wall_nodes:
		if not is_instance_valid(wall):
			continue
		var dimensions := Vector2(wall.horizontal_length, wall.wall_thickness)
		if not is_zero_approx(wall.rotation):
			dimensions = Vector2(wall.wall_thickness, wall.vertical_length)
		add_obstacle(Rect2(wall.board_position - dimensions / 2.0, dimensions))
	grid.region = Rect2i(0, 0, ceili(SIZE.x / GRID_STEP), ceili(SIZE.y / GRID_STEP))
	grid.cell_size = Vector2.ONE * GRID_STEP
	grid.offset = Vector2.ONE * GRID_STEP / 2.0
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var id := Vector2i(x, y)
			var point := grid.get_point_position(id)
			for rect in obstacles:
				if rect.grow(NAVIGATION_CLEARANCE).has_point(point):
					grid.set_point_solid(id)
					break
	var player_start: Vector2 = Vector2(312.5, 465.0) if final_boss_mode else game.player1.position
	var master_start: Vector2 = Vector2(312.5, 195.0) if final_boss_mode else game.player2.position
	keep_connected_region(player_start)
	player = spawn(PLAYER, "player", player_start, game, settings)
	master = spawn(MASTER, "master", master_start, game, settings)
	if final_boss_mode:
		master.max_hp = maxi(150, settings.base_combat_hp)
		master.hp = master.max_hp
		master.hp_bar.max_value = master.max_hp
		master.hp_bar.value = master.hp
		master.boss_controlled = true
		master.boss_shielded = true
		final_controller = FinalBossScript.new()
		add_child(final_controller)
		final_controller.setup(self, game, settings)
		return
	var count := mini(3, 2 + maxi(0, duel_number - 1))
	var candidates: Array[Vector2] = []
	for y in range(9):
		for x in range(11):
			var point := safe_point(Vector2(x * 57 + 27.5, y * 57 + 27.5))
			if point.distance_to(player.position) > 95 and point.distance_to(master.position) > 95:
				if not path_between(player.position, point).is_empty():
					candidates.append(point)
	candidates.shuffle()
	for i in range(count):
		for point in candidates:
			var free := true
			for fighter in fighters:
				if fighter.position.distance_to(point) < 45: free = false
			if free:
				spawn(MOB, "mob", point, game, settings, duel_number)
				break

	_create_hazard_tiles(duel_number)
	_initialize_hazard_tracking()

func _create_hazard_tiles(duel_number: int) -> void:
	hazard_cells.clear()
	var candidates: Array[Vector2i] = []

	for y in range(9):
		for x in range(11):
			var cell := Vector2i(x, y)
			var tile_rect := Rect2(
				Vector2(x * COMBAT_CELL_STEP, y * COMBAT_CELL_STEP),
				Vector2(COMBAT_CELL_SIZE, COMBAT_CELL_SIZE)
			)

			var blocked := false
			for obstacle in obstacles:
				if obstacle.intersects(tile_rect):
					blocked = true
					break
			if blocked:
				continue

			var center := tile_rect.get_center()
			var too_close := false
			for actor in fighters:
				if is_instance_valid(actor) and actor.position.distance_to(center) < 70.0:
					too_close = true
					break
			if too_close:
				continue

			if not path_between(player.position, center).is_empty():
				candidates.append(cell)

	candidates.shuffle()

	var requested_count: int = HAZARD_BASE_COUNT + maxi(0, duel_number - 1) * HAZARD_ADD_PER_DUEL
	var actual_count: int = mini(requested_count, candidates.size())

	for i in range(actual_count):
		var cell: Vector2i = candidates[i]
		hazard_cells[cell] = true

		var sprite := Sprite2D.new()
		sprite.name = "DangerTile_%d_%d" % [cell.x, cell.y]
		sprite.texture = HAZARD_TILE_TEXTURE
		sprite.position = Vector2(
			cell.x * COMBAT_CELL_STEP + COMBAT_CELL_SIZE / 2.0,
			cell.y * COMBAT_CELL_STEP + COMBAT_CELL_SIZE / 2.0
		)
		sprite.scale = Vector2.ONE * (COMBAT_CELL_SIZE / 128.0)
		sprite.modulate = Color(1.0, 0.28, 0.16, 0.82)
		sprite.z_index = -1
		add_child(sprite)

		var pulse := sprite.create_tween()
		pulse.set_loops()
		pulse.tween_property(sprite, "modulate:a", 0.48, 0.55)
		pulse.tween_property(sprite, "modulate:a", 0.88, 0.55)

func _initialize_hazard_tracking() -> void:
	actor_last_cells.clear()
	actor_hazard_cooldowns.clear()
	for actor in fighters:
		if is_instance_valid(actor):
			actor_last_cells[actor.get_instance_id()] = _combat_cell(actor.position)
			actor_hazard_cooldowns[actor.get_instance_id()] = {}

func _combat_cell(point: Vector2) -> Vector2i:
	return Vector2i(
		floori(point.x / COMBAT_CELL_STEP),
		floori(point.y / COMBAT_CELL_STEP)
	)

func _process(delta: float) -> void:
	if ended or final_boss_mode:
		return

	for actor in fighters:
		if not is_instance_valid(actor) or actor.is_dead:
			continue

		var actor_id: int = actor.get_instance_id()
		var cooldowns: Dictionary = actor_hazard_cooldowns.get(actor_id, {})
		for cooldown_cell in cooldowns.keys():
			cooldowns[cooldown_cell] = maxf(
				0.0,
				float(cooldowns[cooldown_cell]) - delta
			)
		actor_hazard_cooldowns[actor_id] = cooldowns

		var current_cell := _combat_cell(actor.position)
		var previous_cell: Vector2i = actor_last_cells.get(actor_id, current_cell)
		if current_cell != previous_cell:
			actor_last_cells[actor_id] = current_cell
			if hazard_cells.has(current_cell):
				_damage_from_hazard_tile(actor, current_cell)

func _damage_from_hazard_tile(actor: CharacterBody2D, cell: Vector2i) -> void:
	if not is_instance_valid(actor) or actor.is_dead or not actor.active:
		return

	var actor_id: int = actor.get_instance_id()
	var cooldowns: Dictionary = actor_hazard_cooldowns.get(actor_id, {})
	if float(cooldowns.get(cell, 0.0)) > 0.0:
		return

	cooldowns[cell] = HAZARD_TILE_COOLDOWN
	actor_hazard_cooldowns[actor_id] = cooldowns

	actor.take_damage(HAZARD_DAMAGE, self, 0.0, false)

func spawn(scene: PackedScene, kind: String, point: Vector2, game: Node, settings: Node, duel_number: int = 1) -> CharacterBody2D:
	var actor = scene.instantiate()
	actor.arena = self
	actor.audio_manager = audio_manager
	actor.role = kind
	actor.position = safe_point(point)

	if kind == "mob":
		var round_index: int = maxi(0, duel_number - 1)
		actor.max_hp = 25 + round_index * 5
		actor.damage = 4 + round_index
		actor.speed = minf(50.0 + float(round_index) * 1.5, 72.0)
	else:
		actor.max_hp = settings.base_combat_hp
		actor.damage = settings.base_combat_damage
		actor.speed = 70.0 if kind == "player" else 60.0
	actor.hit_delay = 0.12 if kind == "player" else (0.5 if kind == "mob" else 0.35)
	actor.recovery = 0.18 if kind == "player" else (0.9 if kind == "mob" else 0.55)
	actor.knockback_force = settings.combat_knockback_force
	actor.knockback_friction = settings.combat_knockback_friction
	if kind == "player":
		actor.max_hp += game.bon_her * settings.hp_per_token
		actor.damage += game.bon_pow * settings.damage_per_token
		actor.armor = game.bon_bro * settings.armor_per_token
		actor.shield_chance = clampf(game.bon_shi * settings.shield_per_token, 0.0, 1.0)
		actor.crit_chance = clampf(game.bon_crit * settings.crit_per_token, 0.0, 1.0)
	add_child(actor)
	actor.defeated.connect(_on_defeated)
	fighters.append(actor)
	return actor

func add_obstacle(rect: Rect2) -> void:
	obstacles.append(rect)
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 2
	body.position = rect.get_center()
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = rect.size
	shape.shape = rectangle
	body.add_child(shape)
	add_child(body)

func nearest_id(point: Vector2) -> Vector2i:
	var id := Vector2i((point - grid.offset) / GRID_STEP)
	id.x = clampi(id.x, 0, grid.region.size.x - 1)
	id.y = clampi(id.y, 0, grid.region.size.y - 1)
	if not grid.is_point_solid(id): return id
	var best := Vector2i(-1, -1)
	var distance := INF
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var candidate := Vector2i(x, y)
			if grid.is_point_solid(candidate): continue
			var d := grid.get_point_position(candidate).distance_squared_to(point)
			if d < distance:
				distance = d
				best = candidate
	return best

func safe_point(point: Vector2) -> Vector2:
	return grid.get_point_position(nearest_id(point))

func path_between(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := nearest_id(from)
	var end := nearest_id(to)
	if start.x < 0 or end.x < 0:
		return PackedVector2Array()

	var raw := grid.get_point_path(start, end)
	if raw.size() <= 2:
		return raw

	var smooth := PackedVector2Array()
	var anchor := from
	var index := 0
	while index < raw.size():
		var chosen := index
		for j in range(raw.size() - 1, index - 1, -1):
			if _segment_has_clearance(anchor, raw[j]):
				chosen = j
				break
		smooth.append(raw[chosen])
		anchor = raw[chosen]
		index = chosen + 1

	return smooth

func _segment_has_clearance(from: Vector2, to: Vector2) -> bool:
	for rect in obstacles:
		if _segment_touches_rect(from, to, rect.grow(NAVIGATION_CLEARANCE)):
			return false
	return true

func _segment_touches_rect(from: Vector2, to: Vector2, rect: Rect2) -> bool:
	var offset := to - from
	var t_min: float = 0.0
	var t_max: float = 1.0
	for axis in range(2):
		var start: float = from.x if axis == 0 else from.y
		var direction: float = offset.x if axis == 0 else offset.y
		var low: float = rect.position.x if axis == 0 else rect.position.y
		var high: float = rect.end.x if axis == 0 else rect.end.y
		if absf(direction) < 0.00001:
			if start < low or start > high:
				return false
		else:
			var entry: float = (low - start) / direction
			var exit_time: float = (high - start) / direction
			if entry > exit_time:
				var swap := entry
				entry = exit_time
				exit_time = swap
			t_min = maxf(t_min, entry)
			t_max = minf(t_max, exit_time)
			if t_min > t_max:
				return false
	return true

func clear_sight(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func pick_target(actor: CharacterBody2D) -> Node2D:
	var result: Node2D
	var best := INF
	for other in fighters:
		if other == actor or other.is_dead: continue
		if actor.role in ["mob", "master"] and other.role != "player": continue
		var distance: float = actor.position.distance_to(other.position)
		if distance >= best: continue
		if path_between(actor.position, other.position).is_empty(): continue
		best = distance
		result = other
	return result

func start() -> void:
	for fighter in fighters: fighter.active = true
	if is_instance_valid(final_controller):
		final_controller.start()

func _on_defeated(fighter: CharacterBody2D) -> void:
	if ended or fighter.role == "mob": return
	ended = true
	if is_instance_valid(final_controller):
		final_controller.stop()
	for actor in fighters:
		actor.active = false
		actor.velocity = Vector2.ZERO
	finished.emit(fighter.role)

func keep_connected_region(origin: Vector2) -> void:
	var first := nearest_id(origin)
	var open: Array[Vector2i] = [first]
	var visited: Dictionary = {first: true}
	var cursor := 0
	while cursor < open.size():
		var current := open[cursor]
		cursor += 1
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = current + direction
			if not grid.region.has_point(next) or visited.has(next): continue
			if grid.is_point_solid(next): continue
			visited[next] = true
			open.append(next)
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var id := Vector2i(x, y)
			if not visited.has(id): grid.set_point_solid(id)

func can_travel_straight(from: Vector2, to: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, SIZE).grow(-NAVIGATION_CLEARANCE).has_point(to):
		return false
	return _segment_has_clearance(from, to)

func is_hazard_point(point: Vector2) -> bool:
	return hazard_cells.has(_combat_cell(point))

func shake_camera(strength: float = 6.0, duration: float = 0.22) -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if not is_instance_valid(camera):
		return

	if camera_shake_camera != camera:
		camera_shake_camera = camera
		camera_shake_origin = camera.offset
	elif camera_shake_tween != null and camera_shake_tween.is_valid():
		camera_shake_tween.kill()
		camera.offset = camera_shake_origin
	else:
		camera_shake_origin = camera.offset

	camera_shake_tween = create_tween()
	var step_duration: float = maxf(0.01, duration / 8.0)

	for i in range(4):
		var random_offset := Vector2(
			randf_range(-strength, strength),
			randf_range(-strength, strength)
		)
		camera_shake_tween.tween_property(
			camera,
			"offset",
			camera_shake_origin + random_offset,
			step_duration
		)
		camera_shake_tween.tween_property(
			camera,
			"offset",
			camera_shake_origin,
			step_duration
		)

func _suspend_wall_collisions(node: Node) -> void:
	if node is CollisionObject2D:
		saved_wall_collisions.append({"node": node, "layer": node.collision_layer, "mask": node.collision_mask})
		node.collision_layer = 0
		node.collision_mask = 0
	for child in node.get_children():
		_suspend_wall_collisions(child)
 
func _exit_tree() -> void:
	if is_instance_valid(final_board):
		final_board.end_final_layout()
	for saved in saved_wall_collisions:
		if is_instance_valid(saved.node):
			saved.node.collision_layer = saved.layer
			saved.node.collision_mask = saved.mask
	if camera_shake_tween != null and camera_shake_tween.is_valid():
		camera_shake_tween.kill()
	if is_instance_valid(camera_shake_camera):
		camera_shake_camera.offset = camera_shake_origin
