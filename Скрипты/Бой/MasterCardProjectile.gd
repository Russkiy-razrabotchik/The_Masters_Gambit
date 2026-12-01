extends Area2D

@export var card_textures: Array[Texture2D] = [
	preload("res://Спрайты/Карты/card_0.png"),
	preload("res://Спрайты/Карты/card_01.png"),
	preload("res://Спрайты/Карты/card_02.png"),
	preload("res://Спрайты/Карты/card_03.png"),
	preload("res://Спрайты/Карты/card_04.png"),
	preload("res://Спрайты/Карты/card_heart.png"),
	preload("res://Спрайты/Карты/card_shield.png"),
	preload("res://Спрайты/Карты/card_sword.png"),
	preload("res://Спрайты/Карты/card_target.png"),
	preload("res://Спрайты/Карты/card_tunic.png")
]
@export_range(16.0, 100.0, 1.0) var card_long_side := 34.0
@export_range(50.0, 900.0, 5.0) var projectile_speed := 235.0
@export_range(0.5, 8.0, 0.1) var lifetime := 3.2
@export_range(0.0, 20.0, 0.5) var spin_speed := 6.0

var owner_fighter: Node2D
var travel_direction := Vector2.RIGHT
var projectile_damage := 5
var projectile_knockback := 85.0
var remaining_lifetime := 3.2
var spent := false
var hit_shape := CircleShape2D.new()
@onready var card_sprite: Sprite2D = $CardSprite

func _ready() -> void:
	add_to_group("master_projectiles")
	z_index = 12
	collision_layer = 0
	collision_mask = 3
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)

func setup(source: Node2D, spawn_position: Vector2, direction: Vector2,
		hit_damage: int, hit_knockback: float, size_override: float = -1.0,
		speed_override: float = -1.0) -> void:
	owner_fighter = source
	global_position = spawn_position
	travel_direction = direction.normalized() if not direction.is_zero_approx() else Vector2.DOWN
	projectile_damage = hit_damage
	projectile_knockback = hit_knockback
	if size_override > 0.0:
		card_long_side = size_override
	if speed_override > 0.0:
		projectile_speed = speed_override
	remaining_lifetime = lifetime
	hit_shape.radius = 10.0 if card_long_side >= 60.0 else 6.0
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.shape = hit_shape
	_apply_random_texture()
	card_sprite.rotation = travel_direction.angle() + PI * 0.5

func _apply_random_texture() -> void:
	var available: Array[Texture2D] = []
	for texture in card_textures:
		if texture != null:
			available.append(texture)
	if available.is_empty():
		push_warning("Текстуры карт!")
		return
	card_sprite.texture = available.pick_random()
	var longest := float(maxi(card_sprite.texture.get_width(), card_sprite.texture.get_height()))
	card_sprite.scale = Vector2.ONE * card_long_side / maxf(1.0, longest)

func _physics_process(delta: float) -> void:
	if spent:
		return
	if not is_instance_valid(owner_fighter) or owner_fighter.is_dead or not owner_fighter.active:
		_disappear()
		return
	remaining_lifetime -= delta
	if remaining_lifetime <= 0.0:
		_disappear()
		return
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = hit_shape
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 3
	var excluded: Array[RID] = [get_rid()]
	for actor in owner_fighter.arena.fighters:
		if is_instance_valid(actor) and actor.role != "player":
			excluded.append(actor.get_rid())
	query.exclude = excluded
	var space := get_world_2d().direct_space_state
	var overlaps := space.intersect_shape(query, 8)
	if not overlaps.is_empty():
		_on_body_entered(overlaps[0].collider)
		return
	var motion := travel_direction * projectile_speed * delta
	query.motion = motion
	var fractions := space.cast_motion(query)
	if fractions[0] < 1.0:
		query.transform.origin = global_position + motion * minf(1.0, fractions[1] + 0.001)
		query.motion = Vector2.ZERO
		var hits := space.intersect_shape(query, 8)
		global_position += motion * fractions[0]
		for hit in hits:
			if hit.collider is StaticBody2D:
				_disappear()
				return
		for hit in hits:
			_on_body_entered(hit.collider)
			if spent:
				return
		_disappear()
		return
	global_position += motion
	card_sprite.rotation += spin_speed * delta

func _on_body_entered(body: Node2D) -> void:
	if spent or body == owner_fighter:
		return
	if body is StaticBody2D:
		_disappear()
	elif body is CharacterBody2D and body.get("role") == "player":
		if body.has_method("take_damage"):
			if is_instance_valid(owner_fighter) and owner_fighter.has_method("play_sfx"):
				owner_fighter.play_sfx("magic_hit")
			body.take_damage(projectile_damage, owner_fighter, projectile_knockback)
		_disappear()
 
func _disappear() -> void:
	if spent:
		return
	spent = true
	set_deferred("monitoring", false)
	queue_free()
