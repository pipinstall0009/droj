extends Node
## ============================================================================
## PLAYER COMBAT CONTROLLER — отвечает ТОЛЬКО за боевую логику игрока:
##   старт атаки, combo_step, combo timer, hit detection, вызов
##   take_damage, завершение атаки (фазы).
## НЕ изменяет velocity, не управляет камерой, не создаёт модель, не управляет
## UI напрямую, не создаёт врагов. Глобальное состояние меняется только через
## EventBus. К private-полям игрока НЕ обращается — только через публичные
## методы/геттеры AdvancedPlayerController.
## ============================================================================

# --- Фрейм-даты комбо (Anticipation / Active / Recovery). Без ритм-окон:
#     каждый клик ЛКМ = следующий удар, комбо держится, пока кликаешь.
const ANTICIPATION := [0.16, 0.18, 0.20]      # короткий замах по 3 ступеням
const ACTIVE_DURATION := 0.10                  # окно нанесения урона
const RECOVERY := [0.26, 0.28, 0.30]           # быстрый выход из анимации
const MAX_COMBO := 3
const BASE_DAMAGE := [28.0, 42.0, 66.0]
const ATTACK_RADIUS := 2.5
const ATTACK_HALF_ANGLE := deg_to_rad(65.0)
# Магнитный доводчик разворота перед ударом (Strike Magnetism).
const MAGNET_RADIUS := 4.0

# --- Combat Juice ---
# Hit-Stop: единственный источник — автослушатель GameManager на шине
# (EventBus.player_strike_landed -> apply_hitstop(0.08, 0.08) за каждое
# попадание). Прямой вызов отсюда убран: он дублировал слушателя, и фриз
# задавался дважды (Priority Stack склеивал, но код врал о единственности).

var combo_step := 0
var attack_ready_cd := 0.0

# Подфазы ATTACK.
var _attack_phase := ""
var _attack_timer := 0.0

var _player: AdvancedPlayerController


func initialize(player: AdvancedPlayerController) -> void:
	_player = player


func can_attack() -> bool:
	return attack_ready_cd <= 0.0


func get_combo_step() -> int:
	return combo_step


func get_attack_phase() -> String:
	return _attack_phase


func get_attack_timer() -> float:
	return _attack_timer


## Уменьшает cooldown между атаками (вызывается каждый физический кадр).
func tick(delta: float) -> void:
	attack_ready_cd = maxf(0.0, attack_ready_cd - delta)


func decrement_attack_timer(delta: float) -> void:
	_attack_timer -= delta


func reset_combo() -> void:
	combo_step = 0


func advance_combo() -> void:
	combo_step = min(combo_step + 1, MAX_COMBO)


## Старт атаки: доводим корпус до цели, входим в фазу anticipation.
## Ритм-события (windup) эмитит сам игрок в делегирующей обёртке.
func start_attack() -> void:
	if combo_step == 0:
		combo_step = 1
	# Скрытый авто-доводчик (магнитизм) Principal-уровня перед ударом:
	# корпус мгновенно доворачивается к ближайшему живому врагу в радиусе 4 м.
	execute_strike_magnetism()
	_attack_phase = "anticipation"
	_attack_timer = ANTICIPATION[combo_step - 1]
	_player.animate_sword(-1.15)


func enter_active_phase() -> void:
	_attack_phase = "active"
	_attack_timer = ACTIVE_DURATION
	_player.animate_sword(1.35)
	resolve_hits()


func enter_recovery_phase() -> void:
	_attack_phase = "recovery"
	_attack_timer = RECOVERY[combo_step - 1]
	_player.animate_sword(-0.55)


## Физический расчёт урона в конусе перед игроком (Active phase).
func resolve_hits() -> void:
	var forward := _player.get_facing_direction()
	var origin := _player.get_player_position()
	var hit_any := false
	for node in _player.get_tree().get_nodes_in_group("enemies"):
		if node is not Enemy:
			continue
		var enemy := node as Enemy
		if not enemy.alive:
			continue
		var to_enemy := enemy.global_position - origin
		to_enemy.y = 0.0
		var dist := to_enemy.length()
		if dist > ATTACK_RADIUS:
			continue
		if dist > 0.01 and forward.angle_to(to_enemy / dist) > ATTACK_HALF_ANGLE:
			continue
		var damage: float = BASE_DAMAGE[combo_step - 1]
		enemy.take_damage(
			damage,
			origin,
			float(combo_step)
		)
		_player.emit_attacked(enemy)
		EventBus.camera_impulse_requested.emit(forward, 0.4)
		# Событийно-ориентированный импакт: шина сама раздаёт Hit-Stop
		# (GameManager слушает player_strike_landed и строит Priority Stack).
		# Передаём реальный урон для вариативного hitstop.
		EventBus.player_strike_landed.emit(enemy, damage)
		hit_any = true
	
	# Camera impulse / combat feedback after all hits
	if hit_any:
		_apply_combat_juice()


## Магнитный доводчик разворота (Strike Magnetism): перед ударом цель yaw
## фиксируется на ближайшем живом враге в MAGNET_RADIUS. Позиция не меняется —
## только разворот корпуса, чтобы удар гарантированно попадал в конус.
func execute_strike_magnetism() -> void:
	var best_enemy: Enemy = null
	var best_dist := MAGNET_RADIUS
	var origin := _player.get_player_position()
	for node in _player.get_tree().get_nodes_in_group("enemies"):
		if node is not Enemy:
			continue
		var enemy := node as Enemy
		if not enemy.alive:
			continue
		var to_enemy := enemy.global_position - origin
		to_enemy.y = 0.0
		var dist := to_enemy.length()
		if dist <= best_dist:
			best_enemy = enemy
			best_dist = dist
	if best_enemy != null:
		var dir_to_target: Vector3 = best_enemy.global_position - origin
		dir_to_target.y = 0.0
		if dir_to_target.length_squared() > 0.01:
			# Мгновенный доворот КОРПУСА к цели (камеру не ломаем — она от мыши).
			# После удара корпус плавно вернётся к направлению взгляда (AIM_LERP).
			# Forward корпуса = -basis.z, поэтому знаки инвертируются — та же
			# конвенция, что в Enemy.face_direction().
			_player.apply_facing_yaw(atan2(-dir_to_target.x, -dir_to_target.z))
		BugTracker.step("Strike magnetism locked onto '%s' at %.1f m." % [best_enemy.name, best_dist])

## Применяет «сочность» боя: визуальная обратная связь (camera impulse).
## Hit-Stop сюда не входит: единственный источник фриза — автослушатель
## GameManager на EventBus.player_strike_landed (см. комментарий у констант).
func _apply_combat_juice() -> void:
	# Camera impulse scales with combo
	if is_instance_valid(EventBus):
		var impulse_strength: float = 0.3 + (combo_step * 0.15)
		EventBus.camera_impulse_requested.emit(Vector3.ZERO, impulse_strength)
