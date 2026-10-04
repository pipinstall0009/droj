class_name AdvancedCamera3D
extends Camera3D
## ============================================================================
## TPS AUTO-CAMERA ENGINE (Third-Person View, Over-the-Shoulder)
## CLASS: AdvancedCamera3D (Child of CameraRig Node)
## ENGINE VERSION: Godot 4.x (GDScript 2.0 Strong Typing)
## ============================================================================
## Классический RPG-вид от 3-го лица: камера сидит за плечом героя, yaw-угол
## ей задаёт CameraRig (вращается вслед за прицелом игрока). Здесь — только
## высота/дистанция, мягкие lead-смещения (velocity + over-the-shoulder мышь)
## и Hit-Shake. Ноль ручного ввода.

@export var target_player: CharacterBody3D
@export var follow_speed: float = 7.0
@export var default_offset: Vector3 = Vector3(0, 2.6, 5.0)   # высота/позади героя

@export_group("Dynamic Offsets")
@export var velocity_lead_factor: float = 1.4                 # забегание по ходу бега

var _shake_intensity: float = 0.0
var _shake_decay: float = 7.5


func _ready() -> void:
	# Камера работает даже при паузе (Hit-Stop не выключает обзор).
	process_mode = PROCESS_MODE_ALWAYS
	# Классический TPS-наклон: сзади-сверху, персонаж в нижней трети кадра.
	rotation.x = deg_to_rad(-14.0)
	position = default_offset


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target_player):
		return

	var lead := Vector3.ZERO

	# Velocity Lead: небольшое смещение вперёд по ходу бега (локальная -Z).
	# Mouse Lead убран: курсор скрыт (шутер-режим), обзор ведёт мышь через rig.
	var speed: float = target_player.velocity.length()
	lead.z = -clampf(speed / 8.0, 0.0, 1.0) * velocity_lead_factor * 0.35

	# Плавная интерполяция локальной позиции (rig несёт базовую точку за игроком).
	var target_local := default_offset + lead
	position = position.lerp(target_local, follow_speed * delta)

	# Hit-Shake.
	_process_shake_buffer(delta)


## Внешний импульс содрогания (вызывается шиной camera_impulse_requested).
func apply_impulse_shake(intensity: float) -> void:
	_shake_intensity = intensity


func _process_shake_buffer(delta: float) -> void:
	if _shake_intensity > 0.0:
		_shake_intensity = maxf(0.0, _shake_intensity - _shake_decay * delta)
		position += Vector3(
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity, _shake_intensity)
		)