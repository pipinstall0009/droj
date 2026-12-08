extends Node3D

## PlayerAnimationController - контроллер анимаций игрока

# Управление анимациями персонажа
var is_dashing := false
var dash_animation_time := 0.0

func _process(delta):
    # Animation logic...
    pass

func start_dash_animation():
    is_dashing = true
    dash_animation_time = 0.5
    print("Starting dash animation")

func update_animation(delta):
    if is_dashing:
        dash_animation_time -= delta
        if dash_animation_time <= 0.0:
            is_dashing = false
            print("Dash animation finished")