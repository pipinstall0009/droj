extends Node3D

## InputSetup - настройка ввода

# Инициализация действий ввода
func ensure_actions():
    Input.add_action_map("Player", {
        "move_up": "W",
        "move_down": "S",
        "move_left": "A",
        "move_right": "D",
        "attack": "MB1",
        "dash": "Space",
        "restart": "R",
        "hud_map": "M",
        "hud_quests": "J",
        "hud_inventory": "I",
        "hud_next_panel": "PgUp",
        "hud_prev_panel": "PgDown",
        "hud_close": "Esc",
    })
    Input.action_attach_meta("Player", "deadzone", 0.5)
    print("Player input map initialized")

func get_input_direction() -> Vector3:
    var dir = Vector3.ZERO
    if Input.is_action_pressed("move_up"): dir.z -= 1
    if Input.is_action_pressed("move_down"): dir.z += 1
    if Input.is_action_pressed("move_left"): dir.x -= 1
    if Input.is_action_pressed("move_right"): dir.x += 1
    return dir.normalized()