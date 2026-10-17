class_name AdvancedPlayerController
extends CharacterBody3D
## ============================================================================
## ADVANCED PLAYER CONTROLLER — Twin-Stick Slasher (FSM + Input Buffer)
## STATES: IDLE / MOVE / ATTACK / DASH / STUN / DEAD
## ============================================================================
## • Mathematical Aiming: луч из камеры пересекает Plane(Vector3.UP, y игрока) —
##   корпус поворачивается за курсором без дрожания на хитбоксах.
## • Deterministic Input Buffer: очередь команд с TTL 0.2 c, приоритет DASH > ATTACK.
## • Fluid Dash: рывок по кривой интерполяции с I-Frames (безопасные коллизии).
##
## Буфер ввода вынесен в компонент scripts/player/input_buffer.gd (RefCounted).

const InputBuffer := preload("res://scripts/player/input_buffer.gd")
const PlayerCombatController := preload("res://scripts/player/player_combat_controller.gd")
const PlayerStateMachine := preload("res://scripts/player/player_state_machine.gd")
const PlayerMovementController := preload("res://scripts/player/player_movement_controller.gd")
const PlayerAnimationController := preload("res://scripts/player_animation_controller.gd")

signal rhythm_event(state: String, combo_step: int)
signal attacked(enemy: Node)
signal dash_started(direction: Vector3)
signal camera_impulse(direction: Vector3, strength: float)

# --- Рывок (Fluid Dash).
const DASH_DURATION := 0.22
const DASH_COOLDOWN := 0.5
const DASH_IFRAMES := 0.35
const ENEMY_COLLISION_LAYER := 2
# Короткая неуязвимость после получения урона: защита от цепного стана
# (нельзя запереть игрока в бесконечном цикле STUN под градом ударов).
const POST_HIT_IFRAMES := 0.5

# Dash trail particles
var _dash_trail: GPUParticles3D = null

# --- Mouse-Look (управление как в шутере).
const AIM_LERP := 14.0

const MOUSE_SENSITIVITY := 0.0022              # чувствительность поворота камеры
const CAMERA_PITCH_DOWN_LIMIT := deg_to_rad(-70.0)  # как низко можно смотреть вниз
const CAMERA_PITCH_UP_LIMIT := deg_to_rad(25.0)     # как высоко можно поднять взгляд

const MAX_HP := 150.0

## GLB-модель главного героя (резервный путь; по умолчанию — процедурная сборка).
const PLAYER_MODEL_PATH := "res://assets/models/player/player.glb"

## true — использовать GLB из PLAYER_MODEL_PATH (если файл на месте);
## false — процедурная low-poly модель (по умолчанию).
@export var use_glb_model: bool = false

var hp := MAX_HP
var alive := true
var dash_cd := 0.0

var _mesh_root: Node3D = null
var _sword: Node3D = null
var _sword_tween_ref: Tween = null
var _rig: Node3D = null
## Заполняется, если в сцене есть PlayerAnimationController (необязательно).
var _anim: Node = null
var _cam: Camera3D = null
var _moving: bool = false
var _move_log_timer: float = 4.0

var _dash_dir := Vector3.ZERO
var _dash_timer := 0.0
var _stun_timer := 0.0
var _invulnerable := false
var _invuln_timer := 0.0
var _hurt_flash := 0.0
## Детерминированный буфер команд (вынесен в компонент).
var _input_buffer: InputBuffer
## Боевой контроллер (combo/фазы/hit detection) — компонент.
var _combat: PlayerCombatController
## FSM — хранит состояние и переходы (компонент).
var _fsm: PlayerStateMachine
## Контроллер движения — расчёт направления и скорости (компонент).
var _movement: PlayerMovementController


func _ready() -> void:
	add_to_group("player")
	# Шутер-режим: курсор скрыт и захвачен, обзор — мышью.
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_input_buffer = InputBuffer.new()
	_fsm = PlayerStateMachine.new()
	_fsm.state_changed.connect(_on_fsm_state_changed)
	_movement = PlayerMovementController.new()
	_build_body()
	_build_camera()
	# Анимационный контроллер — после построения модели (нужен _mesh_root).
	_anim = PlayerAnimationController.new()
	add_child(_anim)
	_anim.setup(_mesh_root)
	# Боевой контроллер — после построения модели (нужны _mesh_root/_sword).
	_combat = PlayerCombatController.new()
	add_child(_combat)
	_combat.initialize(self)
	BugTracker.step("AdvancedPlayerController ready. FSM states: IDLE/MOVE/ATTACK/DASH/STUN/DEAD.")
	EventBus.player_hp_changed.emit(hp, MAX_HP)


# ------------------------------------------------------------------ безопасный публичный API игрока
## (используется внешними системами и компонентами; приватные поля не раскрываются)

func get_player_position() -> Vector3:
	return global_position


func get_player_hp() -> float:
	return hp


func get_player_max_hp() -> float:
	return MAX_HP


## Направление корпуса игрока (forward, x/z нормализованный) — используется
## комбат-контроллером для расчёта конуса урона.
func get_facing_direction() -> Vector3:
	var f := -_mesh_root.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func get_combo_step() -> int:
	return _combat.get_combo_step() if _combat != null else 0


func get_attack_phase() -> String:
	return _combat.get_attack_phase() if _combat != null else ""


## Поворот корпуса (Strike Magnetism) — обёртка над private-полем _mesh_root.
func apply_facing_yaw(yaw: float) -> void:
	_mesh_root.rotation.y = yaw


## Твин меча — обёртка над private-полем _sword.
func animate_sword(target_z: float) -> void:
	_sword_tween(target_z)


## Эмиссия сигнала attacked (используется комбат-контроллером).
func emit_attacked(enemy: Node) -> void:
	attacked.emit(enemy)


# ------------------------------------------------------------------ построение модели

func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.height = 1.85
	cap.radius = 0.38
	shape.shape = cap
	shape.position.y = 0.92
	add_child(shape)

	_mesh_root = Node3D.new()
	# Имя критично: AdvancedCamera3D, minimap_radar и PlayerAnimationController
	# ищут меш через get_node_or_null("_mesh_root") для расчёта Auto-Yaw,
	# разворота корпуса и покачивания.
	_mesh_root.name = "_mesh_root"
	add_child(_mesh_root)

	# Модель: процедурная low-poly сборка (по умолчанию) или GLB-ассет.
	if use_glb_model and ResourceLoader.exists(PLAYER_MODEL_PATH):
		_build_glb_model()
	else:
		_build_player_model()

	var aura := OmniLight3D.new()
	aura.light_color = Color(0.65, 0.75, 0.95)
	aura.light_energy = 1.1
	aura.omni_range = 6.5
	aura.omni_attenuation = 1.8
	aura.position.y = 1.7
	add_child(aura)


## Опциональная GLB-модель: корень поднимается так, чтобы ступни стояли на
## земле (AABB ног GLB уходит на -0.952 относительно корня), лицо — в -Z.
func _build_glb_model() -> void:
	var model: Node3D = load(PLAYER_MODEL_PATH).instantiate() as Node3D
	if model == null:
		_build_player_model()
		return
	model.name = "PlayerModel"
	model.position.y = 0.952
	_mesh_root.add_child(model)


## Процедурная low-poly модель ГГ: ведьмак 90-х — тёмный плащ, белые волосы,
## кошачьи глаза, медальон и меч в правой руке. Ноль внешних ассетов.
## Ступни на y = 0, лицо смотрит в -Z (forward корпуса и камеры).
func _build_player_model() -> void:
	var model := Node3D.new()
	model.name = "PlayerModel"
	_mesh_root.add_child(model)

	var coat := _make_material(Color(0.16, 0.17, 0.21), 0.8)
	var leather := _make_material(Color(0.27, 0.19, 0.12), 0.9)
	var skin := _make_material(Color(0.82, 0.66, 0.55), 0.95)
	var hair := _make_material(Color(0.88, 0.89, 0.92), 0.7)
	var steel := _make_material(Color(0.72, 0.76, 0.82), 0.25, 0.9)
	var gold := _make_material(Color(0.9, 0.68, 0.25), 0.35, 0.8, Color(1.0, 0.72, 0.25), 1.6)
	var eyes := _make_material(Color(1.0, 0.78, 0.3), 0.4, 0.0, Color(1.0, 0.72, 0.2), 2.5)

	# Обувь и ноги.
	for side in [-1.0, 1.0]:
		_add_part(model, "Boot", Vector3(0.17, 0.22, 0.3), Vector3(0.13 * side, 0.11, -0.02), leather)
		_add_part(model, "Leg", Vector3(0.16, 0.62, 0.2), Vector3(0.13 * side, 0.52, 0.0), coat)
	# Плащ: юбка, торс, пояс.
	_add_part(model, "CoatSkirt", Vector3(0.5, 0.36, 0.32), Vector3(0.0, 0.84, 0.0), coat)
	_add_part(model, "Torso", Vector3(0.46, 0.55, 0.28), Vector3(0.0, 1.12, 0.0), coat)
	_add_part(model, "Belt", Vector3(0.5, 0.09, 0.33), Vector3(0.0, 0.9, 0.0), leather)
	# Руки и перчатки.
	for side in [-1.0, 1.0]:
		_add_part(model, "Arm", Vector3(0.15, 0.5, 0.17), Vector3(0.31 * side, 1.13, 0.0), coat)
		_add_part(model, "Glove", Vector3(0.15, 0.13, 0.17), Vector3(0.31 * side, 0.85, 0.0), leather)
	# Голова: лицо, волосы с хвостом, кошачьи глаза.
	_add_part(model, "Head", Vector3(0.24, 0.26, 0.24), Vector3(0.0, 1.52, 0.0), skin)
	_add_part(model, "Hair", Vector3(0.26, 0.12, 0.26), Vector3(0.0, 1.68, 0.01), hair)
	_add_part(model, "HairTail", Vector3(0.08, 0.28, 0.08), Vector3(0.0, 1.46, 0.15), hair)
	_add_part(model, "Eyes", Vector3(0.16, 0.035, 0.02), Vector3(0.0, 1.54, -0.125), eyes)
	# Медальон волка.
	_add_part(model, "Medallion", Vector3(0.08, 0.09, 0.02), Vector3(0.0, 1.03, -0.155), gold)

	# Меч: пивот в правой кисти; animate_sword() крутит именно его.
	var sword := Node3D.new()
	sword.name = "Sword"
	sword.position = Vector3(0.31, 0.86, -0.04)
	sword.rotation.z = -0.45
	model.add_child(sword)
	_add_part(sword, "Blade", Vector3(0.055, 1.0, 0.018), Vector3(0.0, 0.52, 0.0), steel)
	_add_part(sword, "Guard", Vector3(0.22, 0.045, 0.05), Vector3(0.0, 0.0, 0.0), steel)
	_add_part(sword, "Hilt", Vector3(0.06, 0.16, 0.06), Vector3(0.0, -0.1, 0.0), leather)
	_add_part(sword, "Pommel", Vector3(0.08, 0.08, 0.08), Vector3(0.0, -0.2, 0.0), gold)
	_sword = sword


## Общая фабрика материала модели: albedo + roughness + металл/эмиссия.
func _make_material(color: Color, roughness: float, metallic: float = 0.0,
		emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


## Часть модели: коробка с общим материалом внутри родителя.
func _add_part(parent: Node3D, part_name: String, size: Vector3, at: Vector3, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	inst.name = part_name
	var box := BoxMesh.new()
	box.size = size
	inst.mesh = box
	inst.material_override = mat
	inst.position = at
	parent.add_child(inst)


func _build_camera() -> void:
	_rig = Node3D.new()
	_rig.name = "CameraRig"
	add_child(_rig)

	# Интеллектуальная автономная камера (zero-input): AdvancedCamera3D сама
	# считает Velocity/Mouse Lead, Auto-Yaw и Hit-Shake. Ручное управление убрано.
	var cam := AdvancedCamera3D.new()
	cam.name = "Camera3D"
	cam.target_player = self
	cam.current = true
	_rig.add_child(cam)
	_cam = cam


# ------------------------------------------------------------------ циклы

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_update_timers(delta)

	# Интерполируем вращение строго в физическом шаге (60 Гц): коллизии и
	# хитбоксы атак (PlayerCombatController.resolve_hits) детерминированны.
	if GameStateManager.is_gameplay_active() and _fsm.get_state() != PlayerStateMachine.State.DEAD:
		# Mouse-Look: корпус героя следует за взглядом камеры (rig.rotation.y),
		# который вращает мышь. Камера всегда остаётся за спиной.
		_mesh_root.rotation.y = lerp_angle(_mesh_root.rotation.y, _rig.rotation.y, delta * AIM_LERP)

	_update_state(delta)
	_update_movement(delta)
	_update_animation()


## Передаёт состояние в PlayerAnimationController, если он подключён.
## hasattr-guard: скрипт анимаций необязателен, контроллер должен работать и без него.
func _update_animation() -> void:
	if _anim == null or not _anim.has_method(&"update_animation"):
		return
	var attacking: bool = _fsm.get_state() == PlayerStateMachine.State.ATTACK
	_anim.update_animation(velocity, attacking, _rig.rotation.y)


func _process(delta: float) -> void:
	if not alive:
		return
	_hurt_flash = maxf(0.0, _hurt_flash - delta * 4.0)

	if _moving:
		_move_log_timer -= delta
		if _move_log_timer <= 0.0:
			_move_log_timer = 4.0
			BugTracker.step("Player moving. Position: (%.1f, %.1f)." % [global_position.x, global_position.z])


func _update_timers(delta: float) -> void:
	_combat.tick(delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	if _invulnerable:
		_invuln_timer -= delta
		if _invuln_timer <= 0.0:
			_invulnerable = false
	_input_buffer.purge_stale_commands()


# ------------------------------------------------------------------ Mouse-Look (управление как в шутере)

## Мышь вращает взгляд: rig.rotation.y — горизонталь (yaw), камера.rotation.x —
## вертикаль (pitch). Курсор скрыт (MOUSE_MODE_CAPTURED), движение бесконечное.
func _handle_mouse_look(event: InputEvent) -> void:
	if event is not InputEventMouseMotion:
		return
	var mouse_event := event as InputEventMouseMotion
	_rig.rotation.y -= mouse_event.relative.x * MOUSE_SENSITIVITY
	if is_instance_valid(_cam):
		_cam.rotation.x = clampf(
			_cam.rotation.x - mouse_event.relative.y * MOUSE_SENSITIVITY,
			CAMERA_PITCH_DOWN_LIMIT,
			CAMERA_PITCH_UP_LIMIT
		)


func _unhandled_input(event: InputEvent) -> void:
	if not alive or not GameStateManager.is_gameplay_active():
		return
	if event is InputEventMouseMotion:
		_handle_mouse_look(event)
		return
	if event.is_action_pressed("attack"):
		_input_buffer.push(InputBuffer.COMMAND_ATTACK)
	if event.is_action_pressed("dash"):
		_input_buffer.push(InputBuffer.COMMAND_DASH)


# ------------------------------------------------------------------ FSM

func _update_state(delta: float) -> void:
	match _fsm.get_state():
		PlayerStateMachine.State.IDLE, PlayerStateMachine.State.MOVE:
			var cmd := _input_buffer.consume_command()
			if cmd == InputBuffer.COMMAND_DASH and dash_cd <= 0.0:
				_start_dash()
			elif cmd == InputBuffer.COMMAND_ATTACK and _combat.can_attack():
				_start_attack()
		PlayerStateMachine.State.ATTACK:
			var cmd := _input_buffer.consume_command()
			_combat.decrement_attack_timer(delta)
			match _combat.get_attack_phase():
				"anticipation":
					if cmd == InputBuffer.COMMAND_DASH and dash_cd <= 0.0:
						# Рывок — высший приоритет, отменяет замах.
						_combat.reset_combo()
						_start_dash()
					elif cmd == InputBuffer.COMMAND_ATTACK:
						# Клик в замахе просто игнорируется (без штрафа).
						pass
					elif _combat.get_attack_timer() <= 0.0:
						_enter_active_phase()
				"active":
					if cmd == InputBuffer.COMMAND_DASH and dash_cd <= 0.0:
						_combat.reset_combo()
						_start_dash()
					elif _combat.get_attack_timer() <= 0.0:
						_enter_recovery_phase()
				"recovery":
					if cmd == InputBuffer.COMMAND_DASH and dash_cd <= 0.0:
						_combat.reset_combo()
						_start_dash()
					elif cmd == InputBuffer.COMMAND_ATTACK:
						# Простой клик = следующий удар комбо (до 3 ступеней).
						_combat.advance_combo()
						_start_attack()
					elif _combat.get_attack_timer() <= 0.0:
						# Recovery завершился без клика — серия сбрасывается.
						_combat.reset_combo()
						_fsm.set_state(PlayerStateMachine.State.IDLE)
						rhythm_event.emit("idle", 0)
						EventBus.player_rhythm_triggered.emit("idle", 0)
		PlayerStateMachine.State.DASH:
			_dash_timer -= delta
			if _dash_timer <= 0.0:
				collision_mask = 1 | ENEMY_COLLISION_LAYER
				_fsm.set_state(PlayerStateMachine.State.IDLE)
		PlayerStateMachine.State.STUN:
			_stun_timer -= delta
			if _stun_timer <= 0.0:
				_fsm.set_state(PlayerStateMachine.State.IDLE)
		PlayerStateMachine.State.DEAD:
			pass


## Логирование переходов FSM (подключено к _fsm.state_changed в _ready).
func _on_fsm_state_changed(from_state: PlayerStateMachine.State, to_state: PlayerStateMachine.State) -> void:
	BugTracker.step("Player FSM: %s -> %s." % [PlayerStateMachine.State.keys()[from_state], PlayerStateMachine.State.keys()[to_state]])


# ------------------------------------------------------------------ атака (ритм-комбо, фазы)

func _start_attack() -> void:
	_combat.start_attack()
	_fsm.set_state(PlayerStateMachine.State.ATTACK)
	rhythm_event.emit("windup", _combat.get_combo_step())
	EventBus.player_rhythm_triggered.emit("windup", _combat.get_combo_step())
	BugTracker.step("Player launched attack. Combo step: %d." % _combat.get_combo_step())


func _enter_active_phase() -> void:
	_combat.enter_active_phase()
	rhythm_event.emit("attack", _combat.get_combo_step())
	EventBus.player_rhythm_triggered.emit("attack", _combat.get_combo_step())


func _enter_recovery_phase() -> void:
	_combat.enter_recovery_phase()


# ------------------------------------------------------------------ рывок (Dash + I-Frames)

func _start_dash() -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	# Twin-Stick: направление рывка относительно МИРОВОЙ камеры (только yaw,
	# без тангажа) — движение «от экрана», как в коммерческих слэшерах.
	var cam := get_viewport().get_camera_3d()
	var cam_basis := cam.global_transform.basis if cam != null else global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()
	var wish := (right * input_dir.x + forward * -input_dir.y)
	# Без ввода — рывок к курсору (прицеливание).
	if wish.length_squared() < 0.01:
		wish = -_mesh_root.global_transform.basis.z
	wish = wish.normalized()

	_fsm.set_state(PlayerStateMachine.State.DASH)
	_dash_dir = wish
	_dash_timer = DASH_DURATION
	dash_cd = DASH_COOLDOWN
	# I-Frames: урон игнорируется + проход сквозь врагов (безопасная маска коллизий).
	_invulnerable = true
	_invuln_timer = DASH_IFRAMES
	collision_mask = 1
	dash_started.emit(wish)
	# Шина: аудио-триггер, комбат-эффекты, логирование.
	if is_instance_valid(EventBus):
		EventBus.player_dash_started.emit(wish)
	BugTracker.step("Player DASH initiated. Direction: (%.2f, %.2f). I-Frames active for %.0f ms." % [wish.x, wish.z, DASH_IFRAMES * 1000.0])
	# Spawn dash trail particles
	_spawn_dash_trail()


# ------------------------------------------------------------------ dash trail particles

func _spawn_dash_trail() -> void:
	# Remove old trail if exists
	if is_instance_valid(_dash_trail):
		_dash_trail.emitting = false
		_dash_trail.queue_free()

	# Create new GPUParticles3D for dash trail
	_dash_trail = GPUParticles3D.new()
	_dash_trail.name = "DashTrail"
	_dash_trail.position = Vector3(0, 0.5, 0)
	_dash_trail.one_shot = false
	_dash_trail.lifetime = 0.3
	_dash_trail.amount = 16
	_dash_trail.local_coords = true

	# Параметры эмиссии живут в ParticleProcessMaterial, а не на GPUParticles3D.
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -0.5, 0)
	pm.spread = 0.8
	pm.gravity = Vector3(0, -2.0, 0)
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.scale_min = 0.3
	pm.scale_max = 0.6
	pm.damping_min = 2.0
	pm.damping_max = 2.0
	_dash_trail.process_material = pm

	# Particle material with glow effect
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.6, 1.0, 0.5)  # Blue-ish glow
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.8, 1.0)
	mat.emission_energy_multiplier = 2.0
	mat.metallic = 0.0
	mat.roughness = 0.5
	mat.vertex_color_use_as_albedo = true

	# Simple sphere draw pass
	var sphere := SphereMesh.new()
	sphere.radius = 0.1
	sphere.height = 0.2
	# Материал — на САМ меш частицы: у GPUParticles3D нет метода
	# set_surface_override_material (это MeshInstance3D), из-за него сыпались
	# SCRIPT ERROR при каждом рывке.
	sphere.surface_set_material(0, mat)
	_dash_trail.draw_pass_1 = sphere

	add_child(_dash_trail)
	_dash_trail.emitting = true

	# Auto-remove after dash completes
	get_tree().create_timer(DASH_DURATION + 0.5).timeout.connect(func() -> void:
		if is_instance_valid(_dash_trail):
			_dash_trail.emitting = false
			_dash_trail.queue_free()
			_dash_trail = null
	)


# ------------------------------------------------------------------ движение

func _update_movement(delta: float) -> void:
	_moving = false
	var input_dir := _movement.get_input_dir()

	match _fsm.get_state():
		PlayerStateMachine.State.IDLE:
			if input_dir != Vector2.ZERO:
				_fsm.set_state(PlayerStateMachine.State.MOVE)
		PlayerStateMachine.State.MOVE:
			if input_dir == Vector2.ZERO:
				_fsm.set_state(PlayerStateMachine.State.IDLE)

	# Twin-Stick: WASD относительно МИРОВОЙ камеры (только yaw, без тангажа).
	var cam := get_viewport().get_camera_3d()
	var cam_basis := cam.global_transform.basis if cam != null else global_transform.basis
	var wish := _movement.compute_wish(input_dir, cam_basis)

	velocity = _movement.apply_state_velocity(
		delta,
		_fsm.get_state(),
		velocity,
		wish,
		input_dir,
		_combat.get_attack_phase(),
		_dash_dir
	)

	# _moving=true только при фактическом шаге (IDLE/MOVE + ввод) — как раньше.
	if input_dir != Vector2.ZERO \
		and (_fsm.get_state() == PlayerStateMachine.State.IDLE or _fsm.get_state() == PlayerStateMachine.State.MOVE):
		_moving = true

	velocity.y -= _movement.get_gravity() * delta
	move_and_slide()

	# Wall Slide: после столкновения гасим нормальную компоненту скорости и
	# оставляем тангенциальное скольжение вдоль стены (соскальзывание, а не
	# залипание). Нормаль проецируется на XZ — вертикаль не затрагивается.
	if get_slide_collision_count() > 0:
		var wall_normal: Vector3 = get_slide_collision(0).get_normal()
		wall_normal.y = 0.0
		wall_normal = wall_normal.normalized()
		if wall_normal.length() > 0.01:
			velocity = (velocity - wall_normal * velocity.dot(wall_normal)) * _movement.get_wall_slide_factor()


# ------------------------------------------------------------------ урон и смерть

func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO) -> void:
	if not alive or _invulnerable:
		return
	hp -= amount
	_hurt_flash = 1.0
	# Post-hit I-Frames: после удара робот не может тут же добить повторным
	# хитом — игрок получает окно на ответный удар или рывок.
	_invulnerable = true
	_invuln_timer = POST_HIT_IFRAMES
	EventBus.player_hp_changed.emit(maxf(hp, 0.0), MAX_HP)
	BugTracker.step("Player took damage (%.0f). HP left: %.0f. I-Frames active: %s." % [amount, maxf(hp, 0.0), str(_invulnerable)])
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_fsm.set_state(PlayerStateMachine.State.DEAD)
		var tw := create_tween()
		tw.tween_property(_mesh_root, "rotation:x", PI / 2.0, 0.5)
		tw.parallel().tween_property(_mesh_root, "position:y", -0.4, 0.5)
		BugTracker.step("Player DESTROYED. Final position: (%.1f, %.1f)." % [global_position.x, global_position.z])
		EventBus.player_died.emit()
	else:
		# STUN: короткий откат (0.18 c), не дающий врагу запереть игрока.
		_fsm.set_state(PlayerStateMachine.State.STUN)
		_stun_timer = 0.18


## Лечение игрока (публичный API для внешних систем, напр. loot_system).
## Единственный источник оповещения об изменении HP — как и take_damage().
func heal(amount: float) -> void:
	if not alive or amount <= 0.0:
		return
	hp = clampf(hp + amount, 0.0, MAX_HP)
	EventBus.player_hp_changed.emit(hp, MAX_HP)
	BugTracker.step("Player healed (%.0f). HP: %.0f/%.0f." % [amount, hp, MAX_HP])


func _sword_tween(target_z: float) -> void:
	# Меч — пивот в правой кисти процедурной модели (или узел внутри GLB).
	# Предыдущий твин убиваем: фазы атаки идут вплотную, и два твина на одном
	# свойстве дали бы дрожание.
	if _sword == null:
		return
	if _sword_tween_ref != null and _sword_tween_ref.is_valid():
		_sword_tween_ref.kill()
	_sword_tween_ref = create_tween()
	_sword_tween_ref.tween_property(_sword, "rotation:z", target_z, 0.12) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
