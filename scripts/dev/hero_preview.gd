extends Node3D
## ============================================================================
## ВИТРИНА ГЕРОЯ — вращающаяся модель ГГ под нейтральным светом.
## Модель собирается напрямую модулем HeroModel: без FSM, физики и камеры
## контроллера, чтобы на экране был только меш.
## Запуск: godot --path . res://scenes/dev/hero_preview.tscn
## ============================================================================

const HeroModel := preload("res://scripts/player/hero_model.gd")

var _turn: Node3D
var _camera: Camera3D


func _ready() -> void:
	_setup_environment()
	_setup_platform()

	_turn = Node3D.new()
	_turn.name = "HeroPreview"
	add_child(_turn)
	var model := Node3D.new()
	model.name = "PlayerModel"
	_turn.add_child(model)
	HeroModel.build(model)
	# Модель развёрнута к камере (смотрит в сторону -Z).
	_turn.rotation.y = PI

	_setup_camera()
	BugTracker.step("HeroPreview: модель ГГ на витрине.")


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.08, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	key.light_energy = 1.35
	key.light_color = Color(0.86, 0.9, 1.0)
	key.shadow_enabled = true
	add_child(key)

	var rim := DirectionalLight3D.new()
	rim.name = "Rim"
	rim.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.55, 0.72, 1.0)
	add_child(rim)


func _setup_platform() -> void:
	var platform := MeshInstance3D.new()
	platform.name = "Platform"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.1
	mesh.height = 0.16
	mesh.radial_segments = 24
	platform.mesh = mesh
	platform.position = Vector3(0.0, -0.08, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.22, 0.26)
	mat.roughness = 0.9
	platform.material_override = mat
	add_child(platform)


func _setup_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(0.0, 1.15, 3.4)
	camera.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	camera.fov = 40.0
	camera.current = true
	add_child(camera)
	_camera = camera


func _process(delta: float) -> void:
	if _turn != null:
		# Медленный разворот: видно и лицо, и плащ со спины.
		_turn.rotation.y += delta * 0.45
