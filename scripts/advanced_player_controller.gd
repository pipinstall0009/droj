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

signal died
signal hp_changed(current: float, max_value: float)
signal rhythm_event(state: String, combo_step: int)
signal attacked(enemy: Node)
signal dash_started(direction: Vector3)
signal camera_impulse(direction: Vector3, strength: float)

enum State { IDLE, MOVE, ATTACK, DASH, STUN, DEAD }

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

# --- Буфер ввода.
const INPUT_BUFFER_TTL_MS := 200
const COMMAND_DASH := "dash"
const COMMAND_ATTACK := "attack"

# --- Фрейм-даты комбо (Anticipation / Active / Recovery). Без ритм-окон:
#     каждый клик ЛКМ = следующий удар, комбо держится, пока кликаешь.
const ANTICIPATION := [0.16, 0.18, 0.20]      # короткий замах по 3 ступеням
const ACTIVE_DURATION := 0.10                  # окно нанесения урона
const RECOVERY := [0.26, 0.28, 0.30]           # быстрый выход из анимации
const MAX_COMBO := 3
const BASE_DAMAGE := [28.0, 42.0, 66.0]
const ATTACK_RADIUS := 2.5
const ATTACK_HALF_ANGLE := deg_to_rad(65.0)
const AIM_LERP := 14.0

# --- Mouse-Look (управление как в шутере).
const MOUSE_SENSITIVITY := 0.0022              # чувствительность поворота камеры
const CAMERA_PITCH_DOWN_LIMIT := deg_to_rad(-70.0)  # как низко можно смотреть вниз
const CAMERA_PITCH_UP_LIMIT := deg_to_rad(25.0)     # как высоко можно поднять взгляд

# --- Магнитный доводчик разворота перед ударом (Strike Magnetism).
const MAGNET_RADIUS := 4.0

const MAX_HP := 150.0

# Уникальный ID для каждой атаки (защита от двойного урона).
static var _attack_id_counter: int = 0

var hp := MAX_HP
var alive := true
var state: State = State.IDLE
var combo_step := 0
var attack_ready_cd := 0.0
var dash_cd := 0.0

var _mesh_root: Node3D = null
var _sword: MeshInstance3D = null
var _rig: Node3D = null
## Заполняется, если в сцене есть PlayerAnimationController (необязательно).
var _anim: Node = null
var _cam: Camera3D = null
var _moving: bool = false
var _move_log_timer: float = 4.0

# Подфазы ATTACK.
var _attack_phase := ""
var _attack_timer := 0.0
var _dash_dir := Vector3.ZERO
var _dash_timer := 0.0
var _stun_timer := 0.0
var _invulnerable := false
var _invuln_timer := 0.0
var _hurt_flash := 0.0
var _buffer: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("player")
	# Шутер-режим: курсор скрыт и захвачен, обзор — мышью.
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_build_body()
	_build_camera()
	BugTracker.step("AdvancedPlayerController ready. FSM states: IDLE/MOVE/ATTACK/DASH/STUN/DEAD.")
	hp_changed.emit(hp, MAX_HP)
	EventBus.player_hp_changed.emit(hp, MAX_HP)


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
	if GameStateManager.is_gameplay_active() and state != State.DEAD:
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
	var attacking: bool = state == State.ATTACK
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
	attack_ready_cd = maxf(0.0, attack_ready_cd - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	if _invulnerable:
		_invuln_timer -= delta
		if _invuln_timer <= 0.0:
			_invulnerable = false
	_purge_stale_commands()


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


# ------------------------------------------------------------------ буфер ввода (детерминированный, с приоритетами)

func _push_command(action: String) -> void:
	_buffer.append({ "action": action, "at_ms": Time.get_ticks_msec() })


func _purge_stale_commands() -> void:
	var now_ms := Time.get_ticks_msec()
	for cmd in _buffer.duplicate():
		if now_ms - int(cmd["at_ms"]) > INPUT_BUFFER_TTL_MS:
			_buffer.erase(cmd)


## Выбирает команду с наивысшим приоритетом: DASH > ATTACK.
func _consume_command() -> String:
	if _buffer.is_empty():
		return ""
	var result := ""
	for cmd in _buffer:
		var action := str(cmd["action"])
		if action == COMMAND_DASH:
			result = COMMAND_DASH
			break
		if result == "" and action == COMMAND_ATTACK:
			result = COMMAND_ATTACK
	if result != "":
		_buffer.clear()
	return result


func _unhandled_input(event: InputEvent) -> void:
	if not alive or not GameStateManager.is_gameplay_active():
		return
	if event is InputEventMouseMotion:
		_handle_mouse_look(event)
		return
	if event.is_action_pressed("attack"):
		_push_command(COMMAND_ATTACK)
	if event.is_action_pressed("dash"):
		_push_command(COMMAND_DASH)


# ------------------------------------------------------------------ FSM

func _update_state(delta: float) -> void:
	match state:
		State.IDLE, State.MOVE:
			var cmd := _consume_command()
			if cmd == COMMAND_DASH and dash_cd <= 0.0:
				_start_dash()
			elif cmd == COMMAND_ATTACK and attack_ready_cd <= 0.0:
				_start_attack()
		State.ATTACK:
			var cmd := _consume_command()
			_attack_timer -= delta
			match _attack_phase:
				"anticipation":
					if cmd == COMMAND_DASH and dash_cd <= 0.0:
						# Рывок — высший приоритет, отменяет замах.
						combo_step = 0
						_start_dash()
					elif cmd == COMMAND_ATTACK:
						# Клик в замахе просто игнорируется (без штрафа).
						pass
					elif _attack_timer <= 0.0:
						_enter_active_phase()
				"active":
					if cmd == COMMAND_DASH and dash_cd <= 0.0:
						combo_step = 0
						_start_dash()
					elif _attack_timer <= 0.0:
						_enter_recovery_phase()
				"recovery":
					if cmd == COMMAND_DASH and dash_cd <= 0.0:
						combo_step = 0
						_start_dash()
					elif cmd == COMMAND_ATTACK:
						# Простой клик = следующий удар комбо (до 3 ступеней).
						combo_step = min(combo_step + 1, MAX_COMBO)
						_start_attack()
					elif _attack_timer <= 0.0:
						# Recovery завершился без клика — серия сбрасывается.
						combo_step = 0
						_set_state(State.IDLE)
						rhythm_event.emit("idle", 0)
						EventBus.player_rhythm_triggered.emit("idle", 0)
		State.DASH:
			_dash_timer -= delta
			if _dash_timer <= 0.0:
				collision_mask = 1 | ENEMY_COLLISION_LAYER
				_set_state(State.IDLE)
		State.STUN:
			_stun_timer -= delta
			if _stun_timer <= 0.0:
				_set_state(State.IDLE)
		State.DEAD:
			pass


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	var old_name: String = State.keys()[state]
	state = new_state
	BugTracker.step("Player FSM: %s -> %s." % [old_name, State.keys()[state]])


# ------------------------------------------------------------------ атака (ритм-комбо, фазы)

func _start_attack() -> void:
	if combo_step == 0:
		combo_step = 1
	# Скрытый авто-доводчик (магнитизм) Principal-уровня перед ударом:
	# корпус мгновенно доворачивается к ближайшему живому врагу в радиусе 4 м.
	_execute_strike_magnetism()
	_set_state(State.ATTACK)
	_attack_phase = "anticipation"
	_attack_timer = ANTICIPATION[combo_step - 1]
	_sword_tween(-1.15)
	rhythm_event.emit("windup", combo_step)
	EventBus.player_rhythm_triggered.emit("windup", combo_step)
	BugTracker.step("Player launched attack. Combo step: %d." % combo_step)


## Магнитный доводчик разворота (Strike Magnetism): перед ударом цель yaw
## фиксируется на ближайшем живом враге в MAGNET_RADIUS. Позиция не меняется —
## только разворот корпуса, чтобы удар гарантированно попадал в конус.
func _execute_strike_magnetism() -> void:
	var best_enemy: Enemy = null
	var best_dist := MAGNET_RADIUS
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is not Enemy:
			continue
		var enemy := node as Enemy
		if not enemy.alive:
			continue
		var to_enemy := enemy.global_position - global_position
		to_enemy.y = 0.0
		var dist := to_enemy.length()
		if dist <= best_dist:
			best_enemy = enemy
			best_dist = dist
	if best_enemy != null:
		var dir_to_target: Vector3 = best_enemy.global_position - global_position
		dir_to_target.y = 0.0
		if dir_to_target.length_squared() > 0.01:
			# Мгновенный доворот КОРПУСА к цели (камеру не ломаем — она от мыши).
			# После удара корпус плавно вернётся к направлению взгляда (AIM_LERP).
			_mesh_root.rotation.y = atan2(dir_to_target.x, dir_to_target.z)
			BugTracker.step("Strike magnetism locked onto '%s' at %.1f m." % [best_enemy.name, best_dist])




func _enter_active_phase() -> void:
	_attack_phase = "active"
	_attack_timer = ACTIVE_DURATION
	_sword_tween(1.35)
	_resolve_hits()
	rhythm_event.emit("attack", combo_step)
	EventBus.player_rhythm_triggered.emit("attack", combo_step)


func _enter_recovery_phase() -> void:
	_attack_phase = "recovery"
	_attack_timer = RECOVERY[combo_step - 1]
	_sword_tween(-0.55)


## Физический расчёт урона в конусе перед игроком (Active phase).
func _resolve_hits() -> void:
	var forward := -_mesh_root.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var hit_any := false
	# Генерируем уникальный ID для этой атаки.
	var this_attack_id: int = _attack_id_counter
	_attack_id_counter += 1
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is not Enemy:
			continue
		var enemy := node as Enemy
		if not enemy.alive:
			continue
		var to_enemy := enemy.global_position - global_position
		to_enemy.y = 0.0
		var dist := to_enemy.length()
		if dist > ATTACK_RADIUS:
			continue
		if dist > 0.01 and forward.angle_to(to_enemy / dist) > ATTACK_HALF_ANGLE:
			continue
		enemy.take_damage(
			BASE_DAMAGE[combo_step - 1],
			global_position,
			float(combo_step),
			this_attack_id
		)
		attacked.emit(enemy)
		EventBus.camera_impulse_requested.emit(forward, 0.4)
		# Событийно-ориентированный импакт: шина сама раздаёт Hit-Stop
		# (GameManager слушает player_strike_landed и строит Priority Stack).
		EventBus.player_strike_landed.emit(enemy, 0.0)
		hit_any = true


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

	_set_state(State.DASH)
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

	match state:
		State.IDLE:
			if input_dir != Vector2.ZERO:
				_set_state(State.MOVE)
		State.MOVE:
			if input_dir == Vector2.ZERO:
				_set_state(State.IDLE)

	# Twin-Stick: WASD относительно МИРОВОЙ камеры (только yaw, без тангажа).
	var cam := get_viewport().get_camera_3d()
	var cam_basis := cam.global_transform.basis if cam != null else global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()

	match state:
		State.IDLE, State.MOVE:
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
		State.ATTACK:
			# Anticipation: движение сильно замедлено (инерция замаха); Active/Recovery — стоя.
			var factor := 0.35 if _attack_phase == "anticipation" else 0.0
			if input_dir != Vector2.ZERO:
				var wish := (right * input_dir.x + forward * -input_dir.y).normalized()
				velocity.x = move_toward(velocity.x, wish.x * MOVE_SPEED * factor, ACCELERATION_GROUND * delta)
				velocity.z = move_toward(velocity.z, wish.z * MOVE_SPEED * factor, ACCELERATION_GROUND * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, FRICTION_GROUND * 2.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, FRICTION_GROUND * 2.0 * delta)
		State.DASH:
			velocity.x = _dash_dir.x * DASH_SPEED
			velocity.z = _dash_dir.z * DASH_SPEED
		State.STUN:
			velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, MOVE_SPEED * 10.0 * delta)
		State.DEAD:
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
		_set_state(State.DEAD)
		var tw := create_tween()
		tw.tween_property(_mesh_root, "rotation:x", PI / 2.0, 0.5)
		tw.parallel().tween_property(_mesh_root, "position:y", -0.4, 0.5)
		BugTracker.step("Player DESTROYED. Final position: (%.1f, %.1f)." % [global_position.x, global_position.z])
		died.emit()
		EventBus.player_died.emit()
	else:
		# STUN: короткий откат (0.18 c), не дающий врагу запереть игрока.
		_set_state(State.STUN)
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