extends Node2D

const ATTACK_TIME := 12.0
const OPEN_TIME := 4.5
const PUSH_WARNING := 0.85
const REST_TIME := 1.5
const MAX_LIVING_SLIMES := 4

var arena: Node2D
var board: Node2D
var game: Node
var settings: Node
var running := false
var phase := "attacks"
var elapsed := 0.0
var cycle := 0
var shot_index := 0
var hazard_index := 0
var wave_goal := 0
var spawned_count := 0
var summon_retry := 0.0
var hazards: Array[Dictionary] = []
var summons: Array[Dictionary] = []
var shield_flash := 0.0
var phase_label: Label
var visual_time := 0.0
var shield_radius := 74.0

func setup(arena_node: Node2D, game_node: Node, settings_node: Node) -> void:
	arena = arena_node
	game = game_node
	board = game.board
	settings = settings_node
	z_index = 2
	var sprite: AnimatedSprite2D = arena.master.sprite
	if sprite.sprite_frames.has_animation(sprite.animation) and sprite.sprite_frames.get_frame_count(sprite.animation) > 0:
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture != null:
			var extent: Vector2 = texture.get_size() * sprite.scale.abs() * arena.master.scale.abs()
			shield_radius = clampf(maxf(extent.x, extent.y) * 0.48, 74.0, 115.0)
	phase_label = Label.new()
	phase_label.position = Vector2(15, 8)
	phase_label.size = Vector2(595, 30)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.add_theme_font_size_override("font_size", 16)
	phase_label.add_theme_constant_override("outline_size", 4)
	phase_label.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(phase_label)
	phase_label.hide()
	queue_redraw()

func start() -> void:
	running = true
	_begin_attacks()

func stop() -> void:
	running = false
	_clear_hazards()
	summons.clear()
	_clear_projectiles()
	arena.player.clear_poison()
	queue_redraw()
 
func _physics_process(delta: float) -> void:
	visual_time += delta
	shield_flash = maxf(0.0, shield_flash - delta)
	queue_redraw()
	if not running or arena.ended:
		return
	elapsed += delta
	_tick_hazards(delta)
	if not running or arena.ended:
		return
	_tick_summons(delta)
	match phase:
		"attacks":
			if elapsed >= 0.9 + shot_index * 3.4 and arena.master.state == "idle":
				arena.master.target = arena.player
				arena.master.begin_master_card_attack(arena.player.position - arena.master.position)
				arena.master.master_card_pattern = "single" if (shot_index + cycle) % 2 == 0 else "triple"
				shot_index += 1
			summon_retry -= delta
			if elapsed >= 1.5 and summon_retry <= 0.0:
				_warn_summons()
				summon_retry = 1.0
			if elapsed >= 4.0 + hazard_index * 4.5:
				_warn_hazard((cycle + hazard_index) % 2 == 0)
				hazard_index += 1
			if _can_open():
				_begin_open()
		"open":
			if elapsed >= OPEN_TIME:
				phase = "push"
				elapsed = 0.0
				arena.master.boss_shielded = true
		"push":
			if elapsed >= PUSH_WARNING:
				_release_push()
				if not running or arena.ended:
					return
				phase = "rest"
				elapsed = 0.0
		"rest":
			if elapsed >= REST_TIME:
				_begin_attacks()

func _living_slimes() -> int:
	var count := 0
	for actor in arena.fighters:
		if is_instance_valid(actor) and actor.role == "mob" and not actor.is_dead:
			count += 1
	return count

func _can_open() -> bool:
	return elapsed >= ATTACK_TIME and spawned_count >= wave_goal and summons.is_empty() and _living_slimes() == 0

func _begin_attacks() -> void:
	phase = "attacks"
	elapsed = 0.0
	cycle += 1
	wave_goal = cycle + 1
	spawned_count = 0
	shot_index = 0
	hazard_index = 0
	summon_retry = 0.0
	_reset_master()
	arena.master.boss_shielded = true

func _begin_open() -> void:
	phase = "open"
	elapsed = 0.0
	_clear_hazards()
	summons.clear()
	_clear_projectiles()
	for i in range(arena.fighters.size() - 1, -1, -1):
		var actor = arena.fighters[i]
		if is_instance_valid(actor) and actor.role == "mob" and actor.is_dead:
			actor.queue_free()
			arena.fighters.remove_at(i)
	arena.player.clear_poison()
	_reset_master()
	arena.master.boss_shielded = false

func _spawn_point_free(point: Vector2, separation: float = 65.0) -> bool:
	for actor in arena.fighters:
		if is_instance_valid(actor) and not actor.is_dead and point.distance_to(actor.position) < separation:
			return false
	for summon in summons:
		if point.distance_to(summon.point) < 45.0:
			return false
	return not arena.path_between(arena.player.position, point).is_empty()

func _warn_summons() -> void:
	var capacity := mini(wave_goal - spawned_count - summons.size(), MAX_LIVING_SLIMES - _living_slimes() - summons.size())
	if capacity <= 0:
		return
	var candidates: Array[Vector2] = []
	for cell in [Vector2i(1, 3), Vector2i(9, 3), Vector2i(2, 1), Vector2i(8, 1), Vector2i(1, 5), Vector2i(9, 5), Vector2i(4, 4), Vector2i(6, 4)]:
		candidates.append(arena.safe_point(board.get_cell_origin(cell) + Vector2.ONE * board.Cell / 2.0))
	for candidate in candidates:
		if capacity <= 0:
			break
		if _spawn_point_free(candidate, 80.0):
			summons.append({"point": candidate, "left": 1.0})
			capacity -= 1

func _tick_summons(delta: float) -> void:
	for i in range(summons.size() - 1, -1, -1):
		summons[i].left -= delta
		if summons[i].left > 0.0:
			continue
		var point: Vector2 = summons[i].point
		summons.remove_at(i)
		if not _spawn_point_free(point):
			continue
		var mob = arena.spawn(arena.MOB, "mob", point, game, settings, 1)
		mob.active = true
		spawned_count += 1

func _warn_hazard(poison: bool) -> void:
	var step: float = board.Cell + board.Gap
	var cell := Vector2i(floori(arena.player.position.x / step), floori(arena.player.position.y / step))
	cell.x = clampi(cell.x, 0, board.BoardWidth - 1)
	cell.y = clampi(cell.y, 0, board.BoardHeight - 1)
	var rect := Rect2(board.get_cell_origin(cell), Vector2.ONE * board.Cell)
	for obstacle in arena.obstacles:
		if obstacle.intersects(rect):
			return
	for hazard in hazards:
		if hazard.cell == cell:
			return
	hazards.append({"cell": cell, "rect": rect, "age": 0.0, "poison": poison, "tick": 0.0})
	board.set_combat_tile(cell, poison, true, 0.0)

func _tick_hazards(delta: float) -> void:
	for i in range(hazards.size() - 1, -1, -1):
		var hazard: Dictionary = hazards[i]
		hazard.age += delta
		hazard.tick = maxf(0.0, hazard.tick - delta)
		if hazard.age >= 4.1:
			board.clear_combat_tile(hazard.cell)
			hazards.remove_at(i)
			continue
		board.set_combat_tile(hazard.cell, hazard.poison, hazard.age < 1.1, hazard.age)
		if hazard.age < 1.1 or not hazard.rect.has_point(arena.player.position):
			continue
		if hazard.poison:
			arena.player.apply_poison(3.0)
		elif hazard.tick <= 0.0:
			hazard.tick = 1.0
			arena.player.take_damage(3, arena, 0.0, false)
			if arena.ended:
				return

func _clear_hazards() -> void:
	hazards.clear()
	if is_instance_valid(board):
		board.clear_combat_tiles()

func _draw() -> void:
	if not is_instance_valid(arena) or not is_instance_valid(arena.master):
		return
	for summon in summons:
		var progress: float = 1.0 - summon.left
		var color := Color(0.45, 0.65, 0.56, 0.65)
		draw_circle(summon.point, 17, Color(0.4, 0.65, 0.5, 0.12))
		draw_arc(summon.point, 20, -PI / 2, -PI / 2 + TAU * progress, 40, color, 3, true)
	var center: Vector2 = arena.master.position
	if arena.master.boss_shielded and not arena.ended:
		var pulse := sin(visual_time * 2.4) * 1.5
		var radius := shield_radius + pulse
		draw_circle(center, radius, Color(0.32, 0.52, 0.63, 0.13 + shield_flash))
		draw_arc(center, radius + 1.5, 0, TAU, 80, Color(0.06, 0.12, 0.15, 0.9), 5, true)
		draw_arc(center, radius, 0, TAU, 80, Color(0.56, 0.74, 0.78, 0.85), 2.5, true)
		for i in range(3):
			var angle := visual_time * 0.35 + i * TAU / 3.0
			draw_arc(center, radius - 6, angle, angle + 0.48, 12, Color(0.65, 0.81, 0.83, 0.55), 2, true)
	if phase == "push" and running:
		var progress := clampf(elapsed / PUSH_WARNING, 0, 1)
		draw_circle(center, 150, Color(0.73, 0.43, 0.16, 0.10))
		draw_arc(center, 150, 0, TAU, 80, Color(0.8, 0.57, 0.26, 0.7), 2.5, true)
		draw_arc(center, lerpf(shield_radius, 150, progress), 0, TAU, 80, Color(0.95, 0.72, 0.38, 0.8), 3, true)

func _exit_tree() -> void:
	_clear_hazards()

func _reset_master() -> void:
	arena.master._reset_attack_pose()
	arena.master.state = "idle"
	arena.master.master_attack_kind = ""
	arena.master.master_push_windup_pending = false
	arena.master.counter_active = false
	arena.master.velocity = Vector2.ZERO
	arena.master.knockback = Vector2.ZERO
	arena.master.route.clear()
	arena.master.immunity = 0.0
	arena.master.facing = Vector2.DOWN
	arena.master.play_pose("idle")

func _release_push() -> void:
	var animation: String = arena.master.get_master_melee_animation(Vector2.DOWN)
	arena.master.play(animation)
	arena.master.state = "recover"
	arena.master.timer = arena.master.duration(animation)
	var offset: Vector2 = arena.player.global_position - arena.master.global_position
	if offset.length() > 150.0 or arena.player.is_dead:
		return
	if not arena.clear_sight(arena.master.global_position, arena.player.global_position):
		return
	arena.player.take_damage(maxi(6, arena.master.damage), arena.master, 520.0)

func _clear_projectiles() -> void:
	for projectile in get_tree().get_nodes_in_group("master_projectiles"):
		if arena.is_ancestor_of(projectile):
			projectile.spent = true
			projectile.queue_free()

func shield_hit() -> void:
	shield_flash = 0.18
	queue_redraw()
