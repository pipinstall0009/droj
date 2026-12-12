class_name Enemy
extends CharacterBody3D
const PlayerQuery := preload("res://scripts/common/player_query.gd")

# --- Constants (CONSPECT 6.2 / 13.3 / 6.9) ---
const SPEED: float = 2.6
const CHASE_RANGE: float = 22.0
const ATTACK_RANGE: float = 1.9
const ATTACK_COOLDOWN: float = 1.8
const DAMAGE: float = 5.0
const STAGGER_DURATION_MS: float = 400.0
const KNOCKBACK: float = 4.5
const MAX_HP: float = 110.0

const NAV_ARRIVE_DISTANCE: float = 1.5
const NAV_AGENT_RADIUS: float = 0.45
const NAV_PATH_DESIRED_DISTANCE: float = 0.5

const GRAVITY: float = 9.8
const MESH_TURN_RATE: float = 8.0
const PLAYER_RECHECK_INTERVAL: float = 0.25

const COLLISION_LAYER_ENEMY: int = 2
const COLLISION_MASK_WORLD: int = 1

const EMISSIVE_PARTS: Array[String] = ["Eye_L", "Eye_R", "ChestStrip"]

# --- Robot placeholder visuals (пока нет GLB-модели) ---
const ROBOT_BODY_COLOR: Color = Color(0.35, 0.4, 0.5)
const ROBOT_EYE_COLOR: Color = Color(1.0, 0.2, 0.15)


# --- Signals (CONSPECT 6.8) ---
# Локальные сигналы HP/смерти удалены: все слушатели идут через EventBus.


# --- Exports ---
@export var max_hp: float = MAX_HP
@export var speed: float = SPEED
@export var damage: float = DAMAGE
@export var mesh_root_path: NodePath = NodePath("MeshRoot")
## "procedural" — встроенная заглушка, "glb" — модель из glb_path.
@export var mesh_mode: StringName = &"procedural"
@export var glb_path: String = "res://assets/models/enemy_robot.glb"


# --- Runtime state ---
var alive: bool = true
var current_hp: float = MAX_HP
var attack_ready: float = 0.0


# --- Cached node refs ---
var _mesh_root: Node3D = null
var _nav_agent: NavigationAgent3D = null
var _state_machine: EnemyStateMachine = null
var _emissive_nodes: Array[Node3D] = []
var _glb_animation: AnimationPlayer = null
## Активные твины визуала: убиваем при смерти/повторном stagger, чтобы не
## накапливались (каждый вызов play_stagger_visual / play_death_visual
## создаёт новый tween — без kill() при повторном ударе старый не завершается).
var _active_tweens: Array[Tween] = []
## Сообщения о сборке визуала печатаются один раз за запуск: иначе каждый
## враг писал отдельный критический дамп про отсутствующий MeshRoot.
static var _reported_visual_issues: Dictionary = {}


# --- Player cache (zero allocations in _physics_process) ---
var _player: Node3D = null
var _player_check_cooldown: float = 0.0


# --- Movement intent (set by states) ---
var _movement_intent: Vector3 = Vector3.ZERO
var _use_navmesh: bool = true


func _ready() -> void:
	add_to_group("enemies")
	current_hp = max_hp
	collision_layer = COLLISION_LAYER_ENEMY
	collision_mask = COLLISION_MASK_WORLD
	_setup_collision()

	_setup_visual()

	_setup_navigation_agent()

	_state_machine = EnemyStateMachine.new(self)
	_state_machine.start()

	EventBus.enemy_spawned.emit(self)


## Форма тела врага: ActorSpawner собирает врага через Enemy.new(), поэтому
## CollisionShape3D создаётся кодом. Без неё тело не сталкивается с полом.
func _setup_collision() -> void:
	var col := CollisionShape3D.new()
	col.name = "Collision"
	var cap := CapsuleShape3D.new()
	# Радиус совпадает с радиусом NavigationAgent3D — тело вписывается в навмеш.
	cap.radius = NAV_AGENT_RADIUS
	cap.height = 1.8
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)


## Визуал врага. ActorSpawner собирает врага кодом (Enemy.new()), поэтому
## MeshRoot создаётся здесь, а способ наполнения выбирается через mesh_mode —
## позже подмена заглушки на GLB не затрагивает остальной код Enemy.
func _setup_visual() -> void:
	_mesh_root = get_node_or_null(mesh_root_path)
	if _mesh_root == null:
		_report_once("mesh_root", "Enemy: MeshRoot отсутствует — собираю процедурного робота.")
		_mesh_root = Node3D.new()
		_mesh_root.name = "MeshRoot"
		add_child(_mesh_root)

	# Пересборка визуала должна освобождать старые части сразу: queue_free()
	# оставил бы старые имена занятыми до конца кадра, и новые Eye_L/Eye_R
	# получили бы автоматические имена — EMISSIVE_PARTS их не нашёл бы.
	for child in _mesh_root.get_children():
		_mesh_root.remove_child(child)
		child.free()

	_emissive_nodes.clear()
	match mesh_mode:
		&"glb":
			_spawn_glb_model(_mesh_root)
		_:
			if mesh_mode != &"procedural":
				_report_once("mesh_mode", "Enemy: неизвестный mesh_mode '%s' — беру процедурного робота." % mesh_mode)
			_spawn_procedural_robot(_mesh_root)

	for part_name in EMISSIVE_PARTS:
		var part: Node3D = _mesh_root.get_node_or_null(part_name)
		if part != null:
			_emissive_nodes.push_back(part)


## Заглушка-робот: важна не красота, а читаемый силуэт — видно, куда враг
## смотрит (голова и глаза сдвинуты по -Z, как и forward корпуса).
func _spawn_procedural_robot(parent: Node) -> void:
	_add_robot_part(parent, "Body", Vector3(0.6, 0.9, 0.4), Vector3(0.0, 0.9, 0.0), ROBOT_BODY_COLOR)
	_add_robot_part(parent, "ChestStrip", Vector3(0.34, 0.08, 0.02), Vector3(0.0, 1.05, -0.21), ROBOT_EYE_COLOR, true)
	_add_robot_part(parent, "Head", Vector3(0.35, 0.35, 0.35), Vector3(0.0, 1.55, -0.05), ROBOT_BODY_COLOR.lightened(0.15))
	_add_robot_part(parent, "Eye_L", Vector3(0.05, 0.05, 0.02), Vector3(-0.08, 1.57, -0.235), ROBOT_EYE_COLOR, true)
	_add_robot_part(parent, "Eye_R", Vector3(0.05, 0.05, 0.02), Vector3(0.08, 1.57, -0.235), ROBOT_EYE_COLOR, true)
	_add_robot_part(parent, "Arm", Vector3(0.12, 0.5, 0.12), Vector3(0.25, 1.0, -0.25), ROBOT_BODY_COLOR.darkened(0.2))


## Модель из glb_path. Если файла нет или он не загрузился — процедурная
## заглушка, а не пустой враг: игра остаётся играбельной без ассетов.
func _spawn_glb_model(parent: Node) -> void:
	var packed: PackedScene = null
	if ResourceLoader.exists(glb_path):
		packed = load(glb_path) as PackedScene
	if packed == null:
		_report_once("glb_missing", "Enemy: GLB недоступен (%s) — беру процедурного робота." % glb_path)
		_spawn_procedural_robot(parent)
		return
	var model: Node = packed.instantiate()
	if model == null:
		_report_once("glb_instantiate", "Enemy: GLB не инстанцируется (%s) — беру процедурного робота." % glb_path)
		_spawn_procedural_robot(parent)
		return
	parent.add_child(model)
	_glb_animation = model.get_node_or_null("AnimationPlayer") as AnimationPlayer


func _add_robot_part(parent: Node, part_name: String, size: Vector3, at: Vector3, color: Color, emissive: bool = false) -> void:
	var box := BoxMesh.new()
	box.size = size
	var inst := MeshInstance3D.new()
	inst.name = part_name
	inst.mesh = box
	inst.position = at
	_apply_material(inst, color, emissive)
	parent.add_child(inst)


func _apply_material(inst: MeshInstance3D, color: Color, emissive: bool = false) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
	inst.material_override = mat


## Разовое сообщение на ключ: 8 врагов не должны давать 8 одинаковых строк.
func _report_once(key: String, message: String) -> void:
	if _reported_visual_issues.has(key):
		return
	_reported_visual_issues[key] = true
	BugTracker.step(message)


func _setup_navigation_agent() -> void:
	_nav_agent = NavigationAgent3D.new()
	_nav_agent.path_desired_distance = NAV_PATH_DESIRED_DISTANCE
	_nav_agent.target_desired_distance = NAV_ARRIVE_DISTANCE
	_nav_agent.radius = NAV_AGENT_RADIUS
	_nav_agent.avoidance_enabled = true
	_nav_agent.debug_enabled = false
	_nav_agent.velocity_computed.connect(_on_velocity_computed)
	add_child(_nav_agent)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	attack_ready -= delta
	_player_check_cooldown -= delta

	# State updates _movement_intent (horizontal) + _use_navmesh
	_state_machine.physics_process(delta)

	# Vertical: gravity if airborne, stick to floor if grounded
	var vy: float = 0.0
	if not is_on_floor():
		vy = velocity.y - GRAVITY * delta

	var full_intent: Vector3 = Vector3(_movement_intent.x, vy, _movement_intent.z)

	if _use_navmesh and _nav_agent != null and _nav_agent.avoidance_enabled:
		# Async avoidance: set nav velocity, move_and_slide deferred to callback
		_nav_agent.velocity = full_intent
	else:
		velocity = full_intent
		move_and_slide()


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not alive:
		return
	velocity = safe_velocity
	move_and_slide()


# --- Public API (called by PlayerCombatController / world.gd) ---
func take_damage(amount: float, from_pos: Vector3, combo_multiplier: float = 1.0) -> void:
	if not alive:
		return
	current_hp = maxf(current_hp - amount * combo_multiplier, 0.0)
	EventBus.enemy_damaged.emit(self, current_hp, max_hp)

	if current_hp <= 0.0:
		_die()
		return

	# Knockback direction: away from hit point, flattened to XZ plane
	var kb_dir: Vector3 = global_position - from_pos
	kb_dir.y = 0.0
	if kb_dir.length_squared() > 0.0001:
		kb_dir = kb_dir.normalized()
	else:
		kb_dir = -global_transform.basis.z.normalized()
	_state_machine.begin_stagger(kb_dir * KNOCKBACK, STAGGER_DURATION_MS / 1000.0)


func get_hp() -> float:
	return current_hp


func get_max_hp() -> float:
	return max_hp


func get_is_alive() -> bool:
	return alive


func get_state() -> int:
	if _state_machine == null:
		return -1
	return _state_machine.current_state


func get_nav_agent() -> NavigationAgent3D:
	return _nav_agent


func get_mesh_root() -> Node3D:
	return _mesh_root


func invalidate_player_cache() -> void:
	_player = null
	_player_check_cooldown = 0.0


# --- Player lookup (throttled, cached) ---
func get_player() -> Node3D:
	if is_instance_valid(_player):
		return _player
	if _player_check_cooldown > 0.0:
		return null
	_player_check_cooldown = PLAYER_RECHECK_INTERVAL
	_player = PlayerQuery.find_player(get_tree()) as Node3D
	return _player


# --- Helpers used by states ---

## Направление движения к цели. Опирается на путь NavigationAgent3D, но если
## навигационных данных нет (в мире нет NavigationRegion3D) или путь пуст,
## Godot возвращает позицию самого агента — тогда идём напрямую к цели,
## иначе NPC не двигается вообще.
func get_move_direction(target: Vector3) -> Vector3:
	var dir: Vector3 = target - global_position
	dir.y = 0.0
	if _nav_agent != null:
		var path_dir: Vector3 = _nav_agent.get_next_path_position() - global_position
		path_dir.y = 0.0
		if path_dir.length_squared() > 0.01:
			dir = path_dir
	if dir.length_squared() < 0.0001:
		return Vector3.ZERO
	return dir.normalized()


func face_direction(dir: Vector3, delta: float, turn_rate: float) -> void:
	if _mesh_root == null:
		return
	var len_sq: float = dir.length_squared()
	if len_sq < 0.0001:
		return
	var n: Vector3 = dir / sqrt(len_sq)
	var target_yaw: float = atan2(-n.x, -n.z)
	_mesh_root.rotation.y = lerp_angle(
		_mesh_root.rotation.y, target_yaw, clampf(delta * turn_rate, 0.0, 1.0)
	)


func set_movement_intent(intent: Vector3, use_navmesh: bool) -> void:
	_movement_intent = intent
	_use_navmesh = use_navmesh


func play_stagger_visual() -> void:
	if _mesh_root == null:
		return
	# Убиваем предыдущие твины стейгера — повторный удар не должен
	# склеиваться с ещё не завершённой анимацией (иначе scale уйдёт в 0).
	for tw in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	var t: Tween = create_tween()
	_active_tweens.append(t)
	t.tween_property(_mesh_root, "scale", Vector3(0.82, 0.7, 0.82), 0.05)
	t.tween_property(_mesh_root, "scale", Vector3(1.0, 1.0, 1.0), 0.3) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func play_death_visual() -> void:
	if _mesh_root == null:
		return
	# Убиваем все предыдущие твины — смерть должна быть единственной анимацией.
	for tw in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	var t: Tween = create_tween()
	_active_tweens.append(t)
	t.tween_property(_mesh_root, "rotation:x", PI / 2.0, 0.45) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(_mesh_root, "scale", Vector3(0.9, 0.85, 0.9), 0.5) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	set_emissive_elements_visible(false)


func set_emissive_elements_visible(is_visible: bool) -> void:
	for n in _emissive_nodes:
		if is_instance_valid(n):
			n.visible = is_visible


# --- Death ---
func _die() -> void:
	if not alive:
		return
	alive = false
	remove_from_group("enemies")
	collision_layer = 0  # CONSPECT 6.7: disable all collisions
	# Убиваем все активные твины визуала — при смерти они больше не нужны
	# и мешают корректному завершению анимации.
	for tw in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	EventBus.enemy_died.emit(self)
	_state_machine.transition_to(EnemyStateMachine.State.DEAD)


func _exit_tree() -> void:
	if _nav_agent != null and is_instance_valid(_nav_agent) \
			and _nav_agent.velocity_computed.is_connected(_on_velocity_computed):
		_nav_agent.velocity_computed.disconnect(_on_velocity_computed)
	if _state_machine != null:
		_state_machine.dispose()
		_state_machine = null
