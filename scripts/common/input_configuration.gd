extends Node3D

## InputConfiguration - конфигурация входов

# Настройка карты действий и привязок
var action_map := "Player"
var analog_deadzone := 0.5
var invert_y_axis := false

func _ready():
    print("InputConfiguration initialized")
    Input.add_action_map(action_map, {
        "move_up": "W",
        "move_down": "S",
        "move_left": "A",
        "move_right": "D",
        "attack": "MB1",
        "dash": "Space",
        "restart": "R",
    })
    Input.action_attach_meta(action_map, "deadzone", analog_deadzone)
    if invert_y_axis:
        Input.set_input_map_axis_inverted(action_map, "move_down", true)
    print("Input map configured")

func get_analog_direction() -> Vector3:
    var dir = Vector3.ZERO
    if Input.is_action_pressed("move_up"): dir.z -= 1
    if Input.is_action_pressed("move_down"): dir.z += 1
    if Input.is_action_pressed("move_left"): dir.x -= 1
    if Input.is_action_pressed("move_right"): dir.x += 1
    return dir.normalized()