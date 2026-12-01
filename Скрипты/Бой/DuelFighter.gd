extends CharacterBody2D

signal defeated(fighter)

@export var master_card_projectile_scene: PackedScene

@export_group("Зоны попаданий слизня")
@export_range(22.0, 65.0, 1.0) var slime_attack_reach: float = 38.0
@export_range(28.0, 90.0, 1.0) var slime_hurt_reach: float = 52.0
@export_range(3.0, 12.0, 0.5) var slime_body_radius: float = 5.0

const MASTER_PUSH_RANGE: float = 120.0
const MASTER_CARD_MIN_RANGE: float = 95.0
const MASTER_CARD_RANGE: float = 300.0

var arena: Node2D
var audio_manager: Node
var movement_sound_timer: float = 0.0
const MOVEMENT_SOUND_INTERVAL: float = 0.38
var role: String = "player"

var max_hp: int = 100
var hp: int = 100
var damage: int = 10
var armor: int = 0
var shield_chance: float = 0.0
var crit_chance: float = 0.0

var speed: float = 70.0
var attack_range: float =80.0
var hit_delay: float = 0.35
var recovery: float = 0.55

var knockback_force: float = 220.0
var knockback_friction: float = 1000.0

var is_dead: bool = false
var active: bool = false
var boss_controlled: bool = false
var boss_shielded: bool = false
var poison_left: float = 0.0
var poison_tick: float = 1.0
var state: String = "idle"

var timer: float = 0.0
var immunity: float = 0.0
var elapsed: float = 0.0
var attack_duration: float = 0.0
var hit_done: bool = false

var facing := Vector2.DOWN
var last_direction_name: String = "down"
var knockback := Vector2.ZERO
var destination := Vector2.ZERO
var player_destination_active: bool = false
var player_repath_cooldown: float = 0.0
var route := PackedVector2Array()
var repath: float = 0.0

var target: Node2D
var sprite_origin := Vector2.ZERO

var dodge_cooldown: float = 0.0
var dodge_velocity: Vector2 = Vector2.ZERO

var dodge_duration: float = 0.22
var dodge_speed: float = 180.0
var dodge_cooldown_time: float = 3.2
var dodge_chance: float = 0.25

var master_attack_kind: String = ""
var master_push_animation: String = "kick_master"
var master_push_windup_pending: bool = false
var master_push_is_strong: bool = false
var master_push_cooldown: float = 0.0
var master_card_cooldown: float = 0.0
var master_card_pattern: String = "triple"
var master_special_lockout: float = 0.0
var master_card_knockback: float = 30.0
var pressure_hits: int = 0
var pressure_timer: float = 0.0
var counter_cooldown: float = 0.0
var counter_active: bool = false
var retreat_timer: float = 0.0
var attack_serial: int = 0
var observed_attack_serial: int = -1
var pose_tween: Tween

@export_group("Рывок игрока")
@export var dash_speed: float = 420.0
@export var dash_duration: float = 0.18
@export var dash_cooldown_time: float = 1.2
var dash_cooldown: float = 0.0
var dash_direction: Vector2 = Vector2.DOWN

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hp_bar: TextureProgressBar = $TextureProgressBar

func play_sfx(event_name: String) -> void:
	if is_instance_valid(audio_manager) and audio_manager.has_method("play_combat"):
		audio_manager.play_combat(event_name)

func play_movement_sfx() -> void:
	if movement_sound_timer > 0.0:
		return
	if role == "player":
		play_sfx("player_step")
	elif role == "mob":
		play_sfx("slime_move")
	else:
		return
	movement_sound_timer = MOVEMENT_SOUND_INTERVAL

func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	collision_layer = 2
	collision_mask = 3

	var body_shape := $CollisionShape2D as CollisionShape2D

	var circle := CircleShape2D.new()
	circle.radius = slime_body_radius if role == "mob" else 7.0

	body_shape.shape = circle
	body_shape.scale = Vector2(
		1.0 / maxf(absf(global_scale.x), 0.01),
		1.0 / maxf(absf(global_scale.y), 0.01)
	)
	body_shape.position = Vector2.ZERO

	sprite.sprite_frames = sprite.sprite_frames.duplicate()

	for animation in sprite.sprite_frames.get_animation_names():
		if animation.begins_with("kick") \
		or animation.begins_with("hurt") \
		or animation.begins_with("death") \
		or animation == "attack":
			sprite.sprite_frames.set_animation_loop(animation, false)

	sprite_origin = sprite.position

	hp = max_hp

	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	destination = position

	play_pose("idle")

func _input(event: InputEvent) -> void:
	if role != "player" or not active or is_dead:
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			destination = arena.safe_point(arena.to_local(get_global_mouse_position()))
			player_destination_active = true
			player_repath_cooldown = 0.0
			route.clear()
			get_viewport().set_input_as_handled()
		elif state == "idle" and event.button_index == MOUSE_BUTTON_RIGHT:
			begin_attack(arena.to_local(get_global_mouse_position()) - position)
			get_viewport().set_input_as_handled()
		elif state == "idle" and event.button_index == MOUSE_BUTTON_MIDDLE:
			begin_dash()
			get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if not active or is_dead:
		return

	movement_sound_timer = maxf(0.0, movement_sound_timer - delta)

	if poison_left > 0.0:
		var poison_delta := minf(delta, poison_left)
		poison_left = maxf(0.0, poison_left - delta)
		poison_tick -= poison_delta
		if poison_tick <= 0.0:
			poison_tick += 1.0
			take_damage(1, arena, 0.0, false)
			if is_dead or not active:
				return
	immunity = maxf(0.0, immunity - delta)
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	if role == "player":
		dash_cooldown = maxf(0.0, dash_cooldown - delta)
	if role == "master":
		master_push_cooldown = maxf(0.0, master_push_cooldown - delta)
		master_card_cooldown = maxf(0.0, master_card_cooldown - delta)
		master_special_lockout = maxf(0.0, master_special_lockout - delta)
		counter_cooldown = maxf(0.0, counter_cooldown - delta)
		retreat_timer = maxf(0.0, retreat_timer - delta)
		pressure_timer = maxf(0.0, pressure_timer - delta)
		if pressure_timer <= 0.0:
			pressure_hits = 0

	if state == "hurt":
		timer -= delta

		velocity = knockback
		move_and_slide()

		knockback = velocity.move_toward(
			Vector2.ZERO,
			maxf(100.0, knockback_friction) * delta
		)
		if role == "player":
			player_repath_cooldown = 0.0
		route.clear()

		if timer <= 0.0 and knockback.length() < 1.0:
			state = "recover"
			timer = 0.15
			velocity = Vector2.ZERO

		return

	if state == "dash":
		timer -= delta
		facing = dash_direction
		velocity = dash_direction * dash_speed
		move_and_slide()
		play_pose("walk")
		if timer <= 0.0 or get_slide_collision_count() > 0:
			state = "recover"
			timer = 0.12
			velocity = Vector2.ZERO
			play_pose("idle")
		return

	if state == "dodge":
		timer -= delta

		velocity = dodge_velocity
		move_and_slide()

		if timer <= 0.0:
			state = "recover"
			timer = 0.12
			velocity = Vector2.ZERO

			play_pose("idle")

		return

	if state == "attack":
		elapsed += delta

		if role == "master" and master_attack_kind == "push" \
		and master_push_windup_pending and elapsed >= 0.12:
			master_push_windup_pending = false
			play(master_push_animation)

		if not hit_done and elapsed >= hit_delay:
			hit_done = true
			if role == "master":
				match master_attack_kind:
					"push":
						master_push_strike()
					"cards":
						throw_master_cards()
					_:
						strike()
			else:
				strike()

		if elapsed >= attack_duration:
			state = "recover"
			timer = recovery
			master_attack_kind = ""
			master_push_windup_pending = false
			counter_active = false
			_reset_attack_pose()
			play_pose("idle")

		return

	if state == "recover":
		timer -= delta

		if timer <= 0.0:
			state = "idle"

		return

	if boss_controlled:
		velocity = Vector2.ZERO
		route.clear()
		play_pose("idle")
		return

	if role == "player":
		if not player_destination_active:
			velocity = Vector2.ZERO
			play_pose("idle")
			return
		if position.distance_to(destination) <= 5.0:
			player_destination_active = false
			route.clear()
			velocity = Vector2.ZERO
			play_pose("idle")
			return

		player_repath_cooldown = maxf(0.0, player_repath_cooldown - delta)
		if route.is_empty() and player_repath_cooldown <= 0.0:
			route = arena.path_between(position, destination)
			player_repath_cooldown = 0.18

		while not route.is_empty() and position.distance_to(route[0]) < 4.0:
			route.remove_at(0)

		if route.is_empty():
			velocity = Vector2.ZERO
			play_pose("idle")
			return

		var movement_offset: Vector2 = route[0] - position
		var remaining: float = movement_offset.length()
		if remaining < 0.01:
			route.remove_at(0)
			return

		var move_speed: float = speed * (0.8 if poison_left > 0.0 else 1.0)
		var requested_motion: float = minf(move_speed * delta, remaining)
		velocity = movement_offset.normalized() * minf(move_speed, remaining / maxf(delta, 0.0001))
		var previous_position: Vector2 = position
		move_and_slide()
		var actual_motion: Vector2 = position - previous_position

		if actual_motion.length_squared() > 0.0025:
			facing = actual_motion.normalized()
			play_pose("walk")
		else:
			velocity = Vector2.ZERO
			play_pose("idle")
		if get_slide_collision_count() > 0 and actual_motion.length() < requested_motion * 0.6:
			route.clear()
			player_repath_cooldown = 0.18
		elif actual_motion.length_squared() < 0.0025:
			route.clear()
			player_repath_cooldown = 0.18

		return

	if role != "player":
		repath -= delta

		if role == "master":
			if is_instance_valid(arena.player) and not arena.player.is_dead:
				target = arena.player
		else:
			if repath <= 0.0 \
			or not is_instance_valid(target) \
			or target.is_dead:
				target = arena.pick_target(self)

		if not is_instance_valid(target):
			velocity = Vector2.ZERO
			play_pose("idle")
			return

		if role == "master" and try_master_dodge():
			return

		var offset: Vector2 = target.position - position
		var target_distance := offset.length()
		var has_clear_sight: bool = arena.clear_sight(global_position, target.global_position)

		if role == "master":
			if target_distance <= MASTER_PUSH_RANGE \
			and retreat_timer <= 0.0 \
			and master_push_cooldown <= 0.0 \
			and master_special_lockout <= 0.0:
				begin_master_push(offset)
				return

			if target_distance >= MASTER_CARD_MIN_RANGE \
			and target_distance <= MASTER_CARD_RANGE \
			and (retreat_timer <= 0.0 or target_distance >= 175.0) \
			and master_card_cooldown <= 0.0 \
			and master_special_lockout <= 0.0 \
			and has_clear_sight:
				begin_master_card_attack(offset)
				return

		else:
			if target_distance <= get_effective_range(self, target) and has_clear_sight:
				begin_attack(offset)
				return

		if repath <= 0.0:
			if role == "master":
				_update_master_route()
			else:
				route = arena.path_between(position, target.position)
			repath = 0.25

	while not route.is_empty() and position.distance_to(route[0]) < 2.0:
		route.remove_at(0)

	if route.is_empty():
		velocity = Vector2.ZERO
		play_pose("idle")
		return

	var movement_offset := route[0] - position
	if movement_offset.is_zero_approx():
		velocity = Vector2.ZERO
		return

	var movement_speed := speed
	velocity = movement_offset.normalized() * minf(
		movement_speed,
		movement_offset.length() / maxf(delta, 0.0001)
	)

	var previous_position := position
	move_and_slide()
	var actual_motion := position - previous_position

	if actual_motion.length_squared() > 0.0025:
		facing = actual_motion.normalized()
		play_pose("walk")
	else:
		play_pose("idle")
		if role != "player":
			repath = 0.0

func try_master_dodge() -> bool:
	if dodge_cooldown > 0.0:
		return false

	for other in arena.fighters:
		if not is_instance_valid(other):
			continue

		if other.role != "player":
			continue

		if other.state != "attack" or other.hit_done:
			continue
		if observed_attack_serial == other.attack_serial:
			continue
		observed_attack_serial = other.attack_serial

		var offset: Vector2 = position - other.position

		if offset.is_zero_approx():
			continue

		var distance := offset.length()

		var danger_range := get_effective_range(other, self) + 25.0

		if distance > danger_range:
			continue

		if other.facing.dot(offset.normalized()) < cos(deg_to_rad(60.0)):
			continue

		if randf() > dodge_chance:
			continue

		var away := offset.normalized()

		var perpendicular := Vector2(
			-away.y,
			away.x
		)

		var candidates: Array[Vector2] = [
			perpendicular,
			-perpendicular,
			away
		]

		candidates.shuffle()

		for direction in candidates:
			var destination_point := position + direction * dodge_speed * dodge_duration
			if not arena.can_travel_straight(position, destination_point):
				continue

			dodge_velocity = direction * dodge_speed
			facing = direction

			state = "dodge"
			timer = dodge_duration

			dodge_cooldown = dodge_cooldown_time

			velocity = dodge_velocity
			play_sfx("dodge")

			play_pose("walk")

			return true

	return false

func get_effective_range(
	attacker: Node2D,
	target_actor: Node2D
) -> float:

	var base_range: float = float(attacker.get("attack_range"))
	if attacker.get("role") == "mob":
		return slime_attack_reach
	if target_actor.get("role") == "mob":
		return minf(base_range, slime_hurt_reach)
	var scale_factor: float = 1.0

	var attacker_sprite := attacker.get_node_or_null(
		"AnimatedSprite2D"
	) as AnimatedSprite2D

	var target_sprite := target_actor.get_node_or_null(
		"AnimatedSprite2D"
	) as AnimatedSprite2D

	if is_instance_valid(attacker_sprite):
		scale_factor = maxf(
			scale_factor,
			absf(attacker_sprite.global_scale.x)
		)

		scale_factor = maxf(
			scale_factor,
			absf(attacker_sprite.global_scale.y)
		)

	if is_instance_valid(target_sprite):
		scale_factor = maxf(
			scale_factor,
			absf(target_sprite.global_scale.x)
		)

		scale_factor = maxf(
			scale_factor,
			absf(target_sprite.global_scale.y)
		)

	return minf(base_range * scale_factor, 120.0)

func begin_dash() -> void:
	if role != "player" or state != "idle" or is_dead or dash_cooldown > 0.0:
		return

	dash_direction = facing.normalized()
	if dash_direction.is_zero_approx():
		dash_direction = Vector2.DOWN
	facing = dash_direction
	last_direction_name = _attack_direction_name(dash_direction)
	dash_cooldown = dash_cooldown_time
	state = "dash"
	timer = dash_duration
	route.clear()
	velocity = dash_direction * dash_speed
	play_sfx("dodge")
	play_pose("walk")

func _attack_direction_name(direction: Vector2) -> String:
	if direction.is_zero_approx():
		return last_direction_name
	if absf(direction.x) > absf(direction.y):
		return "right" if direction.x > 0.0 else "left"
	return "down" if direction.y > 0.0 else "up"

func begin_attack(direction: Vector2) -> void:
	if state != "idle" or is_dead:
		return

	if not direction.is_zero_approx():
		facing = direction.normalized()

	state = "attack"
	attack_serial += 1

	route.clear()
	velocity = Vector2.ZERO

	elapsed = 0.0
	hit_done = false

	var animation := "kick_" + _attack_direction_name(facing)
	last_direction_name = _attack_direction_name(facing)

	if role == "master":
		animation = get_master_melee_animation(facing)

	elif role == "mob":
		animation = "attack"

	elif not sprite.sprite_frames.has_animation(animation):
		animation = "attack" if sprite.sprite_frames.has_animation("attack") else "kick_down"

	play(animation)
	if role == "player":
		play_sfx("sword_swing")
	elif role == "mob":
		play_sfx("slime_attack")

	attack_duration = maxf(duration(animation), hit_delay + 0.12)

func begin_master_push(direction: Vector2, counter: bool = false) -> void:
	if state != "idle" or is_dead:
		return
	_reset_attack_pose()
	if not direction.is_zero_approx():
		facing = direction.normalized()
	master_attack_kind = "push"
	counter_active = counter
	master_push_is_strong = counter or randf() < 0.25
	master_push_cooldown = 4.0 if master_push_is_strong else 2.7
	master_special_lockout = 0.35
	state = "attack"
	route.clear()
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	elapsed = 0.0
	hit_done = false
	hit_delay = 0.50 if counter else 0.45
	recovery = 0.85
	master_push_animation = get_master_melee_animation(facing)
	master_push_windup_pending = true
	last_direction_name = _attack_direction_name(facing)
	play_pose("idle")
	pose_tween = create_tween()
	pose_tween.tween_property(sprite, "position", sprite_origin - facing * 6.0, 0.12)
	pose_tween.tween_property(sprite, "position", sprite_origin, 0.16)
	attack_duration = hit_delay + 0.14

func get_master_melee_animation(direction: Vector2) -> String:
	var suffix := _attack_direction_name(direction)
	var directional_animation := "kick_master_" + suffix
	if sprite.sprite_frames.has_animation(directional_animation):
		return directional_animation
	return "kick_master"

func master_push_strike() -> void:
	for other in arena.fighters:
		if not is_instance_valid(other) or other.is_dead or other.role != "player":
			continue

		var offset: Vector2 = other.global_position - global_position
		if offset.length() > MASTER_PUSH_RANGE:
			continue
		if offset.is_zero_approx():
			continue
		if facing.dot(offset.normalized()) < cos(deg_to_rad(68.0)):
			continue
		if not arena.clear_sight(global_position, other.global_position):
			continue

		var hit_damage := maxi(3, roundi(float(damage) * (1.25 if master_push_is_strong else 0.45)))
		var force := 420.0 if master_push_is_strong else 160.0
		other.take_damage(hit_damage, self, force)
		retreat_timer = 0.65
		repath = 0.0
		return

func begin_master_card_attack(direction: Vector2) -> void:
	if state != "idle" or is_dead:
		return

	if not direction.is_zero_approx():
		facing = direction.normalized()

	master_attack_kind = "cards"
	master_card_pattern = "single" if randf() < 0.35 else "triple"
	master_card_cooldown = 2.6
	master_special_lockout = 0.3
	state = "attack"
	route.clear()
	velocity = Vector2.ZERO
	elapsed = 0.0
	hit_done = false
	hit_delay = 0.55
	recovery = 0.65
	attack_duration = 0.75

	play_pose("idle")
	_play_master_throw_pose()

func _play_master_throw_pose() -> void:
	_reset_attack_pose()
	var push_offset := facing.normalized() * 7.0
	pose_tween = create_tween()
	pose_tween.tween_property(sprite, "position", sprite_origin - push_offset, 0.15)
	pose_tween.tween_property(sprite, "position", sprite_origin + push_offset, 0.20)
	pose_tween.tween_property(sprite, "position", sprite_origin, 0.12)

func throw_master_cards() -> void:
	if not is_instance_valid(target) or target.is_dead:
		target = arena.player
	if not is_instance_valid(target) or target.is_dead:
		return

	var direction := facing if boss_controlled else target.global_position - global_position
	if direction.is_zero_approx():
		direction = facing
	direction = direction.normalized()

	if master_card_projectile_scene == null:
		push_warning("Сцена с картой отсутсвует!")
		return

	play_sfx("master_card")

	var spread_angles: Array[float]
	var card_damage: int
	var card_size: float
	var card_speed: float
	var card_knockback: float

	if master_card_pattern == "single":
		spread_angles = [0.0]
		card_damage = maxi(5, roundi(float(damage) * 1.40))
		card_size = 68.0
		card_speed = 255.0
		card_knockback = maxf(master_card_knockback, 115.0)
	else:
		spread_angles = [-0.34, 0.0, 0.34]
		card_damage = maxi(1, roundi(float(damage) * 0.25))
		card_size = 38.0
		card_speed = 315.0
		card_knockback = master_card_knockback

	for spread in spread_angles:
		var card_direction := direction.rotated(spread)
		var spawn_position := global_position + card_direction * 34.0
		if not arena.clear_sight(global_position, spawn_position):
			continue
		var projectile := master_card_projectile_scene.instantiate()
		if projectile == null:
			continue
		arena.add_child(projectile)
		if projectile.has_method("setup"):
			projectile.call(
				"setup",
				self,
				spawn_position,
				card_direction,
				card_damage,
				card_knockback,
				card_size,
				card_speed
			)
		else:
			projectile.queue_free()

func strike() -> void:
	for other in arena.fighters:
		if not is_instance_valid(other):
			continue

		if other == self or other.is_dead:
			continue

		if role in ["mob", "master"] and other.role != "player":
			continue

		var offset: Vector2 = other.position - position

		var effective_range := get_effective_range(self, other)

		if offset.length() > effective_range:
			continue

		if not offset.is_zero_approx():
			if facing.dot(offset.normalized()) < cos(deg_to_rad(60.0)):
				continue

		if not arena.clear_sight(
			global_position,
			other.global_position
		):
			continue

		var amount := damage
		var critical := randf() < crit_chance
		if critical:
			amount = roundi(amount * 1.5)
		var landed: bool = other.take_damage(amount, self)
		if role == "player" and landed:
			play_sfx("sword_hit")
			if critical:
				play_sfx("critical")

		if not active:
			break

func take_damage(
	amount: int,
	source: Node2D = null,
	knockback_override: float = -1.0,
	stagger: bool = true,
	ignore_immunity: bool = false
) -> bool:
	if is_dead or not active or (stagger and immunity > 0.0 and not ignore_immunity) or amount <= 0:
		return false
	if boss_shielded:
		play_sfx("master_shield")
		if is_instance_valid(arena.final_controller):
			arena.final_controller.shield_hit()
		return false
	if role in ["mob", "master"] and is_instance_valid(source):
		if source.get("role") in ["mob", "master"]:
			return false
	if randf() < shield_chance:
		if role == "master":
			play_sfx("master_shield")
		if stagger:
			immunity = 0.15
		return false
	var applied_damage: int = maxi(1, amount - armor)
	if armor > 0 and applied_damage < amount:
		play_sfx("armor")
	if role == "player":
		play_sfx("player_hurt")
	elif role == "master":
		play_sfx("master_hurt")
	hp = maxi(0, hp - applied_damage)

	hp_bar.value = hp

	if role == "player" and is_instance_valid(arena) and arena.has_method("shake_camera"):
		var shake_strength: float = clampf(float(applied_damage) * 0.45, 3.0, 10.0)
		arena.call("shake_camera", shake_strength, 0.22)

	if stagger:
		immunity = 0.5

	if hp == 0:
		is_dead = true
		counter_active = false
		_reset_attack_pose()

		velocity = Vector2.ZERO

		collision_layer = 0
		collision_mask = 0

		hp_bar.hide()

		play("death_p" if role == "player" else "death_" + role)
		if role == "mob":
			play_sfx("slime_death")
			_remove_after_death()

		if role == "mob" and is_instance_valid(source):
			if source.get("role") == "player" and source.has_method("heal"):
				source.heal(10)
		defeated.emit(self)
		return true
	if not stagger or boss_controlled:
		return true
	if role == "master":
		if counter_active and state == "attack":
			return true
		if is_instance_valid(source) and source.get("role") == "player":
			pressure_hits += 1
			pressure_timer = 3.5
			if pressure_hits >= 3 and counter_cooldown <= 0.0:
				pressure_hits = 0
				counter_cooldown = 4.5
				state = "idle"
				begin_master_push(source.position - position, true)
				return true
		if state == "attack" and not hit_done:
			if master_attack_kind == "push":
				master_push_cooldown = minf(master_push_cooldown, 0.45)
			elif master_attack_kind == "cards":
				master_card_cooldown = minf(master_card_cooldown, 0.45)
			master_special_lockout = minf(master_special_lockout, 0.2)
		retreat_timer = 0.4
		counter_active = false
	_reset_attack_pose()
	master_attack_kind = ""
	master_push_windup_pending = false
	route.clear()
	if role != "player":
		destination = position
	else:
		player_repath_cooldown = 0.0
	repath = 0.0
	state = "hurt"
	timer = 0.18
 
	var direction := -facing

	if is_instance_valid(source):
		direction = source.global_position.direction_to(
			global_position
		)

		if direction.is_zero_approx():
			direction = -facing

	var applied_knockback := knockback_force
	if knockback_override >= 0.0:
		applied_knockback = knockback_override
	knockback = direction * applied_knockback

	var animation := "hurt_" + role

	if sprite.sprite_frames.has_animation(animation):
		play(animation)
	else:
		play_pose("idle")
	return true

func _remove_after_death() -> void:
	await sprite.animation_finished
	if is_instance_valid(self):
		queue_free()

func direction_name() -> String:
	if facing.is_zero_approx():
		return last_direction_name

	var ax := absf(facing.x)
	var ay := absf(facing.y)
	if absf(ax - ay) < 0.17:
		return last_direction_name

	if ax > ay:
		last_direction_name = "right" if facing.x > 0.0 else "left"
	else:
		last_direction_name = "down" if facing.y > 0.0 else "up"
	return last_direction_name

func play_pose(pose: String) -> void:
	if pose == "walk":
		play_movement_sfx()
	if role == "mob":
		if pose == "walk" and sprite.sprite_frames.has_animation("walk"):
			play("walk")
		else:
			play("idle")
	else:
		play(pose + "_" + direction_name())

func play(animation: String) -> void:
	if not sprite.sprite_frames.has_animation(animation):
		return
	if sprite.animation == animation and sprite.is_playing():
		return
	sprite.play(animation)

func duration(animation: String) -> float:
	var frames := sprite.sprite_frames

	if not frames.has_animation(animation):
		return 0.5

	var total := 0.0

	for i in range(frames.get_frame_count(animation)):
		total += frames.get_frame_duration(animation, i)

	return total / maxf(
		1.0,
		frames.get_animation_speed(animation) * absf(sprite.speed_scale)
	)

func _reset_attack_pose() -> void:
	if pose_tween != null and pose_tween.is_valid():
		pose_tween.kill()
	sprite.position = sprite_origin

func _update_master_route() -> void:
	var away: Vector2 = position - target.position
	var distance := away.length()
	if away.is_zero_approx():
		away = -facing
	away = away.normalized()
	if distance > 240.0 or (distance >= 175.0 and not arena.clear_sight(global_position, target.global_position)):
		route = arena.path_between(position, target.position)
		return
	var retreat := retreat_timer > 0.0
	if distance < 175.0 and not retreat:
		route.clear()
		return
	var best_score := -INF
	var best_route := PackedVector2Array()
	for angle in [0.0, -0.6, 0.6, -1.2, 1.2, -1.57, 1.57]:
		var direction: Vector2 = away.rotated(angle)
		var point: Vector2 = arena.safe_point(position + direction * (45.0 if retreat else 25.0))
		var candidate_route: PackedVector2Array = arena.path_between(position, point)
		if candidate_route.is_empty() or position.distance_to(point) < 16.0:
			continue
		var clearance := point.distance_to(target.position)
		if retreat and clearance < distance + 8.0:
			continue
		var score := -absf(clearance - 165.0)
		if arena.is_hazard_point(point):
			score -= 150.0
		if not arena.clear_sight(arena.to_global(point), target.global_position):
			score -= 40.0
		if not arena.can_travel_straight(position, point):
			score -= 60.0
		if score > best_score:
			best_score = score
			best_route = candidate_route
	route = best_route

func heal(amount: int) -> void:
	if is_dead or not active or amount <= 0:
		return
	hp = mini(max_hp, hp + amount)
	hp_bar.value = hp

func apply_poison(seconds: float = 3.0) -> void:
	if is_dead or not active:
		return
	if poison_left <= 0.0:
		poison_tick = 1.0
	poison_left = maxf(poison_left, seconds)

func clear_poison() -> void:
	poison_left = 0.0
	poison_tick = 1.0
