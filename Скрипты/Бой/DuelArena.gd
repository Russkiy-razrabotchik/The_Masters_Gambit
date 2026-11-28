extends Node2D

signal finished(loser: String)
const PLAYER = preload("res://CombatSource/player/Player.tscn")
const MASTER = preload("res://CombatSource/master/master.tscn")
const MOB = preload("res://CombatSource/mob/mob.tscn")
const GRID_STEP: float = 4.0
const SIZE := Vector2(625, 511)
var fighters: Array[CharacterBody2D] = []
var obstacles: Array[Rect2] = []
var grid := AStarGrid2D.new()
var ended := false
var player: CharacterBody2D
var master: CharacterBody2D
var hud: Label

func build(game: Node, duel_number: int, settings: Node) -> void:
	z_index = 6
	add_obstacle(Rect2(-20, -20, SIZE.x + 40, 20))
	add_obstacle(Rect2(-20, SIZE.y, SIZE.x + 40, 20))
	add_obstacle(Rect2(-20, 0, 20, SIZE.y))
	add_obstacle(Rect2(SIZE.x, 0, 20, SIZE.y))
	for wall in game.board.wall_nodes:
		if not is_instance_valid(wall): continue
		var dimensions := Vector2(wall.horizontal_length, wall.wall_thickness)
		if not is_zero_approx(wall.rotation):
			dimensions = Vector2(wall.wall_thickness, wall.vertical_length)
		add_obstacle(Rect2(wall.position - dimensions / 2.0, dimensions))
	grid.region = Rect2i(0, 0, ceili(SIZE.x / GRID_STEP), ceili(SIZE.y / GRID_STEP))
	grid.cell_size = Vector2.ONE * GRID_STEP
	grid.offset = Vector2.ONE * GRID_STEP / 2.0
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var id := Vector2i(x, y)
			var point := grid.get_point_position(id)
			for rect in obstacles:
				if rect.grow(9.0).has_point(point):
					grid.set_point_solid(id)
					break
	keep_connected_region(game.player1.position)
	player = spawn(PLAYER, "player", game.player1.position, game, settings)
	master = spawn(MASTER, "master", game.player2.position, game, settings)
	var count := mini(3, maxi(0, duel_number - 1))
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
				spawn(MOB, "mob", point, game, settings)
				break
	var layer := CanvasLayer.new()
	layer.layer = 99
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(20, 16)
	hud.add_theme_font_size_override("font_size", 22)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)

func spawn(scene: PackedScene, kind: String, point: Vector2, game: Node, settings: Node) -> CharacterBody2D:
	var actor = scene.instantiate()
	actor.arena = self
	actor.role = kind
	actor.position = safe_point(point)
	actor.max_hp = 25 if kind == "mob" else settings.base_combat_hp
	actor.damage = 10 if kind == "mob" else settings.base_combat_damage
	actor.speed = 50.0 if kind == "mob" else (70.0 if kind == "player" else 60.0)
	actor.hit_delay = 0.12 if kind == "player" else 0.35
	actor.recovery = 0.18 if kind == "player" else 0.55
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
	if start.x < 0 or end.x < 0: return PackedVector2Array()
	return grid.get_point_path(start, end)

func clear_sight(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func pick_target(actor: CharacterBody2D) -> Node2D:
	var result: Node2D
	var best := INF
	for other in fighters:
		if other == actor or other.is_dead: continue
		if actor.role == "mob" and other.role == "mob": continue
		var distance: float = actor.position.distance_to(other.position)
		if distance >= best: continue
		if path_between(actor.position, other.position).is_empty(): continue
		best = distance
		result = other
	return result

func start() -> void:
	for fighter in fighters: fighter.active = true

func _process(_delta: float) -> void:
	if is_instance_valid(hud) and is_instance_valid(player) and is_instance_valid(master):
		hud.text = "Игрок: %d/%d HP     Мастер: %d/%d HP\nЛКМ — движение    ПКМ — удар" % [player.hp, player.max_hp, master.hp, master.max_hp]

func _on_defeated(fighter: CharacterBody2D) -> void:
	if ended or fighter.role == "mob": return
	ended = true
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
