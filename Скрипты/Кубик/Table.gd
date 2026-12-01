extends Node3D

@export var dice_path: NodePath = ^"Dice/RigidBody3D"

var dice: RigidBody3D
var result_label: Label

 
func _ready():
	dice = get_node(dice_path) as RigidBody3D
	dice.scale = Vector3(0.5, 0.5, 0.5)

	dice.roll_finished.connect(_on_roll_finished)

	create_table()
	create_interface()
	create_lighting()


func create_table():
	create_box(Vector3(0, -0.25, 0), Vector3(16, 0.5, 16), Color("#795238"))

	create_box(Vector3(0, 2, -8.2), Vector3(16.4, 4, 0.4), Color("#49301F"))
	create_box(Vector3(0, 2, 8.2), Vector3(16.4, 4, 0.4), Color("#49301F"))
	create_box(Vector3(-8.2, 2, 0), Vector3(0.4, 4, 16), Color("#49301F"))
	create_box(Vector3(8.2, 2, 0), Vector3(0.4, 4, 16), Color("#49301F"))


func create_box(pos: Vector3, box_size: Vector3, color: Color):
	var body = StaticBody3D.new()
	body.position = pos
	add_child(body)

	var mesh_instance = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = box_size
	mesh_instance.mesh = mesh

	var material = StandardMaterial3D.new()
	material.albedo_color = color
	mesh_instance.material_override = material

	body.add_child(mesh_instance)

	var collision = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = box_size
	collision.shape = shape

	body.add_child(collision)


func create_interface():
	var canvas = CanvasLayer.new()
	add_child(canvas)

	result_label = Label.new()
	canvas.add_child(result_label)

	result_label.text = "Брось кубик!"
	result_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	result_label.add_theme_font_size_override("font_size", 32)
	result_label.add_theme_color_override("font_color", Color.WHITE)


func create_lighting():
	var world = WorldEnvironment.new()
	var environment = Environment.new()

	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	environment.ambient_light_energy = 1.2

	world.environment = environment
	add_child(world)

	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	light.light_energy = 1.5
	light.shadow_enabled = true
	add_child(light)


func _on_roll_finished(value):
	result_label.text = "Выпало: %d очков!" % value
