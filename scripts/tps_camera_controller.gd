extends Node3D

## TpsCameraController - камера за плечом

# Camera behind the player node
var camera_offset := Vector3(0, 0, -5)
var smooth_speed := 5.0

func _process(delta):
    # Smooth camera following player...
    pass

func update_camera(target_position: Vector3):
    var target_pos = target_position + camera_offset
    # Apply smooth follow logic...
    print("Updating camera to: ", target_pos)