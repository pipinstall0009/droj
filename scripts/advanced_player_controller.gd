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

signal died
signal hp_changed(current: float, max_value: float)
signal rhythm_event(state: String, combo_step: int)
signal attacked(enemy: Node)
signal dash_started(direction: Vector3)
signal camera_impulse(direction: Vector3, strength: float)

# --- Движение.
const MOVE_SPEED := 6.5
const GRAVITY := 22.0
# Wall Slide + Snappy Friction: плавное ускорение, жёсткое торможение и
# тангенциальное скольжение вдоль стен вместо залипания.
const ACCELERATION_GROUND: float = 14.0
const FRICTION_GROUND: float = 16.0
const WALL_SLIDE_FACTOR: float = 0.92

# --- Рывок (Fluid Dash).
const DASH_SPEED := 14.0
const DASH_DURATION := 0.22
const DASH_COOLDOWN := 0.5
const DASH_IFRAMES := 0.35
const ENEMY_COLLISION_LAYER := 2
# Короткая неуязвимость после получения урона: защита от цепного стана
# (нельзя запереть игрока в бесконечном цикле STUN под градом ударов).
const POST_HIT_IFRAMES := 0.5

# --- Mouse-Look (управление как в шутере).
const AIM_LERP := 14.0

const MOUSE_SENSITIVITY := 0.0022              # чувствительность поворота камеры
const CAMERA_PITCH_DOWN_LIMIT := deg_to_rad(-70.0)  # как низко можно смотреть вниз
const CAMERA_PITCH_UP_LIMIT := deg_to_rad(25.0)     # как высоко можно поднять взгляд

const MAX_HP := 150.0

var hp := MAX_HP
var alive := true
var dash_cd := 0.0

var _mesh_root: Node3D = null
var _sword: MeshInstance3D = null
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


func _ready() -> void:
	add_to_group("player")
	# Шутер-режим: курсор скрыт и захвачен, обзор — мышью.
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_input_buffer = InputBuffer.new()
	_fsm = PlayerStateMachine.new()
	_fsm.state_changed.connect(_on_fsm_state_changed)
	_build_body()
	_build_camera()
	# Боевой контроллер — после построения модели (нужны _mesh_root/_sword).
	_combat = PlayerCombatController.new()
	add_child(_combat)
	_combat.initialize(self)
	BugTracker.step("AdvancedPlayerController ready. FSM states: IDLE/MOVE/ATTACK/DASH/STUN/DEAD.")
	hp_changed.emit(hp, MAX_HP)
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
	# Имя критично: AdvancedCamera3D ищет меш через get_node_or_null("_mesh_root")
	# для расчёта Auto-Yaw (разворот камеры вслед за корпусом игрока).
	_mesh_root.name = "_mesh_root"
	add_child(_mesh_root)

	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color(0.24, 0.19, 0.15)
	coat.roughness = 0.85
	var pants := StandardMaterial3D.new()
	pants.albedo_color = Color(0.16, 0.16, 0.18)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.78, 0.62, 0.5)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.65, 0.67, 0.72)
	steel.metallic = 0.85
	steel.roughness = 0.3

	var torso := _box(Vector3(0.5, 0.6, 0.3), coat)
	torso.name = "torso"
	torso.position.y = 1.05
	_mesh_root.add_child(torso)
	var head := _box(Vector3(0.3, 0.3, 0.3), skin)
	head.name = "head"
	head.position.y = 1.55
	_mesh_root.add_child(head)
	# Конечности создаём через пивоты: вращение вокруг плеча/бедра,
	# а не вокруг центра бокса — иначе шаг выглядит как «кувырок».
	# Имена нужны PlayerAnimationController.
	for i in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var leg_pivot := Node3D.new()
		leg_pivot.name = "leg_l" if i == 0 else "leg_r"
		leg_pivot.position = Vector3(0.13 * side, 0.6, 0.0)
		_mesh_root.add_child(leg_pivot)
		var leg := _box(Vector3(0.16, 0.6, 0.18), pants)
		leg.name = "leg_mesh"
		leg.position.y = -0.3
		leg_pivot.add_child(leg)
	for i in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var arm_pivot := Node3D.new()
		arm_pivot.name = "arm_l" if i == 0 else "arm_r"
		arm_pivot.position = Vector3(0.34 * side, 1.42, 0.0)
		_mesh_root.add_child(arm_pivot)
		var arm := _box(Vector3(0.13, 0.55, 0.15), coat)
		arm.name = "arm_mesh"
		arm.position.y = -0.27
		arm_pivot.add_child(arm)

	_sword = _box(Vector3(0.07, 1.15, 0.04), steel)
	_sword.position = Vector3(0.4, 1.25, 0.0)
	_sword.rotation.z = 0.55
	_mesh_root.add_child(_sword)

	var grip_glow := StandardMaterial3D.new()
	grip_glow.albedo_color = Color(1.0, 0.62, 0.2)
	grip_glow.emission_enabled = true
	grip_glow.emission = Color(1.0, 0.55, 0.15)
	grip_glow.emission_energy_multiplier = 3.0
	var grip := _box(Vector3(0.08, 0.16, 0.08), grip_glow)
	grip.position = Vector3(0.4, 0.62, 0.0)
	grip.rotation.z = 0.55
	_mesh_root.add_child(grip)

	var aura := OmniLight3D.new()
	aura.light_color = Color(0.65, 0.75, 0.95)
	aura.light_energy = 1.1
	aura.omni_range = 6.5
	aura.omni_attenuation = 1.8
	aura.position.y = 1.7
	add_child(aura)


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
	# хитбоксы атак (_resolve_hits) рассчитываются детерминированно.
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


## Совместимая обёртка перехода состояния — делегирует в FSM.
func _set_state(new_state: PlayerStateMachine.State) -> void:
	_fsm.set_state(new_state)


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


## Магнитный доводчик разворота (Strike Magnetism) — делегирует в комбат-контроллер.
func _execute_strike_magnetism() -> void:
	_combat.execute_strike_magnetism()


func _enter_active_phase() -> void:
	_combat.enter_active_phase()
	rhythm_event.emit("attack", _combat.get_combo_step())
	EventBus.player_rhythm_triggered.emit("attack", _combat.get_combo_step())


func _enter_recovery_phase() -> void:
	_combat.enter_recovery_phase()


## Физический расчёт урона в конусе перед игроком (Active phase) — делегирует.
func _resolve_hits() -> void:
	_combat.resolve_hits()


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
	BugTracker.step("Player DASH initiated. Direction: (%.2f, %.2f). I-Frames active for %.0f ms." % [wish.x, wish.z, DASH_IFRAMES * 1000.0])


# ------------------------------------------------------------------ движение

func _update_movement(delta: float) -> void:
	_moving = false
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")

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
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()

	match _fsm.get_state():
		PlayerStateMachine.State.IDLE, PlayerStateMachine.State.MOVE:
			# Snappy Friction: плавное ускорение move_toward + жёсткий стоп
			# при отпускании клавиш (детерминированная физика, без инерции).
			if input_dir != Vector2.ZERO:
				_moving = true
				# -input_dir.y: в Godot y=-1 это "вверх" (W) — инвертируем в "вперёд".
				var wish := (right * input_dir.x + forward * -input_dir.y).normalized()
				velocity.x = move_toward(velocity.x, wish.x * MOVE_SPEED, ACCELERATION_GROUND * delta)
				velocity.z = move_toward(velocity.z, wish.z * MOVE_SPEED, ACCELERATION_GROUND * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, FRICTION_GROUND * delta)
				velocity.z = move_toward(velocity.z, 0.0, FRICTION_GROUND * delta)
		PlayerStateMachine.State.ATTACK:
			# Anticipation: движение сильно замедлено (инерция замаха); Active/Recovery — стоя.
			var factor := 0.35 if _combat.get_attack_phase() == "anticipation" else 0.0
			if input_dir != Vector2.ZERO:
				var wish := (right * input_dir.x + forward * -input_dir.y).normalized()
				velocity.x = move_toward(velocity.x, wish.x * MOVE_SPEED * factor, ACCELERATION_GROUND * delta)
				velocity.z = move_toward(velocity.z, wish.z * MOVE_SPEED * factor, ACCELERATION_GROUND * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, FRICTION_GROUND * 2.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, FRICTION_GROUND * 2.0 * delta)
		PlayerStateMachine.State.DASH:
			velocity.x = _dash_dir.x * DASH_SPEED
			velocity.z = _dash_dir.z * DASH_SPEED
		PlayerStateMachine.State.STUN:
			velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, MOVE_SPEED * 10.0 * delta)
		PlayerStateMachine.State.DEAD:
			velocity.x = 0.0
			velocity.z = 0.0

	velocity.y -= GRAVITY * delta
	move_and_slide()

	# Wall Slide: после столкновения гасим нормальную компоненту скорости и
	# оставляем тангенциальное скольжение вдоль стены (соскальзывание, а не
	# залипание). Нормаль проецируется на XZ — вертикаль не затрагивается.
	if get_slide_collision_count() > 0:
		var wall_normal: Vector3 = get_slide_collision(0).get_normal()
		wall_normal.y = 0.0
		wall_normal = wall_normal.normalized()
		if wall_normal.length() > 0.01:
			velocity = (velocity - wall_normal * velocity.dot(wall_normal)) * WALL_SLIDE_FACTOR


# ------------------------------------------------------------------ урон и смерть

func take_damage(amount: float) -> void:
	if not alive or _invulnerable:
		return
	hp -= amount
	_hurt_flash = 1.0
	# Post-hit I-Frames: после удара робот не может тут же добить повторным
	# хитом — игрок получает окно на ответный удар или рывок.
	_invulnerable = true
	_invuln_timer = POST_HIT_IFRAMES
	hp_changed.emit(maxf(hp, 0.0), MAX_HP)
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
		died.emit()
		EventBus.player_died.emit()
	else:
		# STUN: короткий откат (0.18 c), не дающий врагу запереть игрока.
		_fsm.set_state(PlayerStateMachine.State.STUN)
		_stun_timer = 0.18


func _sword_tween(target_z: float) -> void:
	var tw := create_tween()
	tw.tween_property(_sword, "rotation:z", target_z, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	return m