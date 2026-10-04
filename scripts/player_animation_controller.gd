extends Node3D
class_name PlayerAnimationController
## Процедурная анимация игрока (Godot 4).
##
## Модель собирается кодом в AdvancedPlayerController, поэтому готовых
## Animation-ресурсов нет — позы считаются вручную синусоидами.
## Если позже появится импортированная модель (GLB), этот скрипт можно
## заменить на AnimationPlayer + AnimationTree с состояниями
## idle / walk / run / attack / hit / death.
##
## Узлы, которые нужны (создаются в AdvancedPlayerController):
##   _mesh_root/leg_l, leg_r  — бёдра (вращение вокруг Y-оси шага)
##   _mesh_root/arm_l, arm_r  — плечи
##   _mesh_root/head          — голова (смотрит по направлению взгляда)
##   _mesh_root/*sword*       — меч

@export var walk_cycle_speed: float = 8.0
@export var run_cycle_speed: float = 12.0
@export var max_step_angle: float = 0.85
@export var arm_swing_factor: float = 0.6
## Длительность замаха в секундах (анимация атаки задаётся снаружи).
@export var attack_duration: float = 0.35

var _mesh_root: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _head: Node3D

var _player: Node3D
var _phase: float = 0.0
var _attack_t: float = -1.0
## Плавная (сглаженная) скорость, чтобы поза не «дёргалась» при смене ввода.
var _smooth_speed: float = 0.0
var _bob: float = 0.0


## player может быть передан явно (world.gd делает именно так).
## Если аргумент не задан, берём родителя — тогда скрипт можно вешать
## прямо на CharacterBody3D игрока.
func _init(player: Node3D = null) -> void:
	_player = player


func _ready() -> void:
	var parent := get_parent()
	if _player == null and parent is Node3D:
		_player = parent as Node3D
	if _player == null:
		return
	_mesh_root = _player.get_node_or_null(^"_mesh_root") as Node3D
	if _mesh_root == null:
		return
	_leg_l = _mesh_root.get_node_or_null(^"leg_l") as Node3D
	_leg_r = _mesh_root.get_node_or_null(^"leg_r") as Node3D
	_arm_l = _mesh_root.get_node_or_null(^"arm_l") as Node3D
	_arm_r = _mesh_root.get_node_or_null(^"arm_r") as Node3D
	_head = _mesh_root.get_node_or_null(^"head") as Node3D


## Вызывается контроллером игрока каждый кадр.
## Godot 4: у Vector3 нет нормализованной скорости из CharacterBody3D,
## поэтому скорость передаётся явно, а не берётся из velocity.
func update_animation(velocity: Vector3, is_attacking: bool, aim_yaw: float) -> void:
	if _mesh_root == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	_smooth_speed = lerpf(_smooth_speed, speed, 0.25)

	if is_attacking and _attack_t < 0.0:
		_attack_t = 0.0

	if _attack_t >= 0.0:
		_play_attack_pose()
		return

	_play_locomotion(velocity, aim_yaw)


func _play_locomotion(velocity: Vector3, aim_yaw: float) -> void:
	var speed := _smooth_speed
	# Бег — быстрее и с бо́льшим наклоном корпуса.
	var cycle_speed := lerpf(walk_cycle_speed, run_cycle_speed, clampf(speed / 8.0, 0.0, 1.0))
	_phase += cycle_speed * get_process_delta_time() * (speed / 3.0)
	if speed < 0.05:
		_phase = lerpf(_phase, roundf(_phase / TAU) * TAU, 0.2)

	var swing := sin(_phase) * max_step_angle * clampf(speed / 6.0, 0.0, 1.0)

	if _leg_l != null:
		_leg_l.rotation.x = swing
	if _leg_r != null:
		_leg_r.rotation.x = -swing

	# Руки: левая — в противофазе с левой ногой, правая держит меч.
	if _arm_l != null:
		_arm_l.rotation.x = -swing * arm_swing_factor
	if _arm_r != null:
		_arm_r.rotation.x = swing * arm_swing_factor * 0.5

	# Лёгкое покачивание корпуса при ходьбе — оживляет позу.
	_bob = sin(_phase * 2.0) * 0.03 * clampf(speed / 6.0, 0.0, 1.0)
	_mesh_root.position.y = _bob
	_mesh_root.rotation.x = clampf(speed / 12.0, 0.0, 1.0) * 0.12

	if _head != null:
		# Голова доворачивается по направлению взгляда (aim_yaw — мировый угол).
		_head.rotation.y = wrapf(aim_yaw, -PI, PI)


func _play_attack_pose() -> void:
	_attack_t += get_process_delta_time()
	var t := clampf(_attack_t / attack_duration, 0.0, 1.0)

	# Замах назад (0..0.4) → удар вперёд (0.4..1.0).
	var swing_curve: float
	if t < 0.4:
		swing_curve = lerpf(0.0, -1.0, t / 0.4)
	else:
		swing_curve = lerpf(-1.0, 1.6, (t - 0.4) / 0.6)

	if _arm_r != null:
		_arm_r.rotation.x = swing_curve
		_arm_r.rotation.z = lerpf(0.0, -0.9, maxf(swing_curve, 0.0))
	if _arm_l != null:
		_arm_l.rotation.x = -0.5 - swing_curve * 0.3
	if _leg_l != null:
		_leg_l.rotation.x = -0.25
	if _leg_r != null:
		_leg_r.rotation.x = 0.3
	if _mesh_root != null:
		_mesh_root.rotation.x = swing_curve * 0.15
		_mesh_root.position.y = 0.0

	if t >= 1.0:
		_attack_t = -1.0
