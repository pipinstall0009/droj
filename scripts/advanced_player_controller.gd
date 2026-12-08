extends Node3D

## AdvancedPlayerController - управление игроком

var speed := 5.0
var dash_cooldown := 2.0
var _dash_timer := 0.0

func _physics_process(delta):
    var input_direction = Vector3.ZERO
    if Input.is_action_pressed("move_up"):
        input_direction.z -= 1
    if Input.is_action_pressed("move_down"):
        input_direction.z += 1
    if Input.is_action_pressed("move_left"):
        input_direction.x -= 1
    if Input.is_action_pressed("move_right"):
        input_direction.x += 1
    input_direction = input_direction.normalized()
    global_position += input_direction * speed * delta

func _unhandled_input(event):
    if event.is_action_pressed("dash"):
        if _dash_timer <= 0.0:
            apply_dash()
            _dash_timer = dash_cooldown

func apply_dash():
    global_position += global_transform.basis * 10.0
    print("Dash!")

func take_damage(amount, position):
    print("Player took ", amount, "damage")