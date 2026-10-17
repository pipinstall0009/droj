extends GPUParticles3D
## ============================================================================
## СНЕГОПАД — GPU-частицы с куб-эмиттером, следует за целью БЕЗ отставания.
## Частицы мировые (local_coords = false): при каждом шаге эмиттер просто
## переставляется на игрока, а уже выпущенные снежинки остаются в мире —
## никаких «шлейфов» и дёрганья.
## ============================================================================

const FLAKE_SIZE: float = 0.05
const FOLLOW_OFFSET := Vector3(0.0, 14.0, 0.0)

var _target: Node3D = null


## Привязать снег к игроку (вызывается сценой один раз).
func attach_to(target: Node3D) -> void:
	_target = target
	if is_instance_valid(_target):
		global_position = _target.global_position + FOLLOW_OFFSET


func _ready() -> void:
	# Снег живёт и на паузе: атмосфера не должна замирать вместе с геймплеем.
	process_mode = Node.PROCESS_MODE_ALWAYS
	amount = 900
	lifetime = 7.0
	preprocess = 2.0
	local_coords = false
	visibility_aabb = AABB(Vector3(-45.0, -20.0, -45.0), Vector3(90.0, 40.0, 90.0))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(34.0, 14.0, 34.0)
	# Ветер: снежинки летят чуть вбок, а не строго вниз.
	pm.direction = Vector3(0.35, -1.0, 0.12).normalized()
	pm.spread = 12.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, -2.0, 0.4)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	pm.color = Color(0.95, 0.97, 1.0, 0.9)
	# Турбулентность: снег вихрится, а не падает линейно.
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.turbulence_noise_scale = 2.5
	pm.turbulence_noise_speed = Vector3(0.25, 0.25, 0.25)
	pm.turbulence_influence_min = 0.15
	pm.turbulence_influence_max = 0.5
	process_material = pm

	# Квад 0.05 м, unshaded, billboard — снежинка-точка с мягким краем.
	var flake := QuadMesh.new()
	flake.size = Vector2(FLAKE_SIZE, FLAKE_SIZE)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	flake.material = mat
	draw_pass_1 = flake


func _process(_delta: float) -> void:
	if is_instance_valid(_target):
		global_position = _target.global_position + FOLLOW_OFFSET
