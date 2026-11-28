
extends CharacterBody2D

signal defeated(fighter)

var arena: Node2D
var role: String = "player"

# Характеристики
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

# Отбрасывание
var knockback_force: float = 220.0
var knockback_friction: float = 1000.0

# Состояние
var is_dead: bool = false
var active: bool = false
var state: String = "idle"

var timer: float = 0.0
var immunity: float = 0.0
var elapsed: float = 0.0
var attack_duration: float = 0.0
var hit_done: bool = false

var facing := Vector2.DOWN
var knockback := Vector2.ZERO
var destination := Vector2.ZERO
var route := PackedVector2Array()
var repath: float = 0.0

var target: Node2D
var sprite_origin := Vector2.ZERO

# Защита и уклонение мастера
var dodge_cooldown: float = 0.0
var dodge_velocity: Vector2 = Vector2.ZERO

var dodge_duration: float = 0.22
var dodge_speed: float = 155.0
var dodge_cooldown_time: float = 1.6
var dodge_chance: float = 0.70

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hp_bar: TextureProgressBar = $TextureProgressBar


# Запуск

func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	collision_layer = 2
	collision_mask = 3

	var body_shape := $CollisionShape2D as CollisionShape2D

	var circle := CircleShape2D.new()
	circle.radius = 7.0

	body_shape.shape = circle
	body_shape.scale = Vector2.ONE
	body_shape.position = Vector2.ZERO

	for child in get_children():
		if child is Area2D:
			child.monitoring = false
			child.monitorable = false
			child.collision_layer = 0
			child.collision_mask = 0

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


# Управление игроком

func _input(event: InputEvent) -> void:
	if role != "player" or not active or is_dead:
		return

	if event is InputEventMouseButton and event.pressed:
		if state == "idle":
			if event.button_index == MOUSE_BUTTON_LEFT:
				destination = arena.to_local(
					get_global_mouse_position()
				)

				route = arena.path_between(position, destination)

			elif event.button_index == MOUSE_BUTTON_RIGHT:
				begin_attack(
					arena.to_local(get_global_mouse_position()) - position
				)

		get_viewport().set_input_as_handled()


# Основной цикл

func _physics_process(delta: float) -> void:
	if not active or is_dead:
		return

	immunity = maxf(0.0, immunity - delta)
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)

	# Получение урона
	if state == "hurt":
		timer -= delta

		velocity = knockback
		move_and_slide()

		knockback = velocity.move_toward(
			Vector2.ZERO,
			maxf(100.0, knockback_friction) * delta
		)

		destination = position
		route.clear()

		if timer <= 0.0 and knockback.length() < 1.0:
			state = "recover"
			timer = 0.15
			velocity = Vector2.ZERO

		return

	# Уклонение Мастера
	if state == "dodge":
		timer -= delta

		velocity = dodge_velocity
		move_and_slide()

		dodge_velocity = velocity.move_toward(
			Vector2.ZERO,
			1000.0 * delta
		)

		if timer <= 0.0:
			state = "recover"
			timer = 0.18
			velocity = Vector2.ZERO

			play_pose("idle")

		return

	# Атака
	if state == "attack":
		elapsed += delta

		if not hit_done and elapsed >= hit_delay:
			hit_done = true
			strike()

		if elapsed >= attack_duration:
			state = "recover"
			timer = recovery
			play_pose("idle")

		return

	# Восстановление
	if state == "recover":
		timer -= delta

		if timer <= 0.0:
			state = "idle"

		return

	# ИИ Мастера и мобов
	if role != "player":
		repath -= delta

		if repath <= 0.0 \
		or not is_instance_valid(target) \
		or target.is_dead:

			target = arena.pick_target(self)

		if not is_instance_valid(target):
			velocity = Vector2.ZERO
			play_pose("idle")
			return

		# Мастер пытается уклониться от удара игрока.
		if role == "master" and try_master_dodge():
			return

		var offset: Vector2 = target.position - position

		facing = offset.normalized()

		if offset.length() <= get_effective_range(self, target) \
		and arena.clear_sight(global_position, target.global_position):

			begin_attack(offset)
			return

		if repath <= 0.0:
			route = arena.path_between(position, target.position)
			repath = 0.25

	# Движение по маршруту
	while not route.is_empty() and position.distance_to(route[0]) < 2.0:
		route.remove_at(0)

	if route.is_empty():
		velocity = Vector2.ZERO
		play_pose("idle")
		return
	if position.distance_to(destination) < 0:
		destination = Vector2.ZERO
		play_pose("idle")
	else:
		play_pose("walk")
	var movement_offset := destination - position

	facing = movement_offset.normalized()

	velocity = facing * minf(
		speed,
		movement_offset.length() / delta
	)
	move_and_slide()




# Умное уклонение мастера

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

		var offset: Vector2 = position - other.position

		if offset.is_zero_approx():
			continue

		var distance := offset.length()

		var danger_range := get_effective_range(other, self) + 25.0

		if distance > danger_range:
			continue

		# Проверяем, действительно ли игрок атакует в сторону Мастера.
		if other.facing.dot(offset.normalized()) < cos(deg_to_rad(60.0)):
			continue

		# Мастер не уклоняется от каждой атаки.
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
			var destination_point := global_position + direction * 38.0

			if not arena.clear_sight(
				global_position,
				destination_point
			):
				continue

			dodge_velocity = direction * dodge_speed
			facing = direction

			state = "dodge"
			timer = dodge_duration

			dodge_cooldown = dodge_cooldown_time

			velocity = dodge_velocity

			play_pose("walk")

			return true

	return false


# Расчёт дальности атаки с учётом размера


func get_effective_range(
	attacker: Node2D,
	target_actor: Node2D
) -> float:

	var base_range: float = float(attacker.get("attack_range"))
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

	return base_range * scale_factor

# Начало атаки

func begin_attack(direction: Vector2) -> void:
	if state != "idle" or is_dead:
		return

	if not direction.is_zero_approx():
		facing = direction.normalized()

	state = "attack"

	route.clear()
	velocity = Vector2.ZERO

	elapsed = 0.0
	hit_done = false

	var animation := "kick_" + direction_name()

	if role == "master":
		animation = "kick_master"

	elif role == "mob":
		animation = "attack"

	play(animation)

	attack_duration = maxf(
		duration(animation),
		hit_delay + 0.12
	)


# Нанесение урона

func strike() -> void:
	for other in arena.fighters:
		if not is_instance_valid(other):
			continue

		if other == self or other.is_dead:
			continue

		if role == "mob" and other.role == "mob":
			continue

		var offset: Vector2 = other.position - position

		# Дальность учитывает размер обоих спрайтов.
		var effective_range := get_effective_range(self, other)

		if offset.length() > effective_range:
			continue

		# Проверка направления удара.
		if not offset.is_zero_approx():
			if facing.dot(offset.normalized()) < cos(deg_to_rad(60.0)):
				continue

		# Стены блокируют удары.
		if not arena.clear_sight(
			global_position,
			other.global_position
		):
			continue

		var amount := damage

		if randf() < crit_chance:
			amount = roundi(amount * 1.5)

		other.take_damage(amount, self)

		if not active:
			break


# Получение урона

func take_damage(amount: int, source: Node2D = null) -> void:
	if is_dead or not active or immunity > 0.0 or amount <= 0:
		return

	# Проверка щита.
	if randf() < shield_chance:
		immunity = 0.15
		return

	hp = maxi(0, hp - maxi(1, amount - armor))

	hp_bar.value = hp

	# Защита от непрерывного оглушения.
	immunity = 0.5

	route.clear()
	destination = position

	if hp == 0:
		is_dead = true

		velocity = Vector2.ZERO

		collision_layer = 0
		collision_mask = 0

		hp_bar.hide()

		play("death_p" if role == "player" else "death_" + role)

		defeated.emit(self)
		return

	# Прерываем текущую атаку или уклонение.
	state = "hurt"
	timer = 0.18

	var direction := -facing

	if is_instance_valid(source):
		direction = source.global_position.direction_to(
			global_position
		)

		if direction.is_zero_approx():
			direction = -facing

	knockback = direction * knockback_force

	var animation := "hurt_" + role

	if sprite.sprite_frames.has_animation(animation):
		play(animation)
	else:
		play_pose("idle")


# Направление

func direction_name() -> String:
	if absf(facing.x) > absf(facing.y):
		return "right" if facing.x > 0 else "left"

	return "down" if facing.y > 0 else "up"


# Анимации

func play_pose(pose: String) -> void:
	if role == "mob":
		if pose == "walk" and sprite.sprite_frames.has_animation("walk"):
			play("walk")
		else:
			play("idle")
	else:
		play(pose + "_" + direction_name())


func play(animation: String) -> void:
	if sprite.sprite_frames.has_animation(animation):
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
