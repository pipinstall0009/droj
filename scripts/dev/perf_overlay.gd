extends CanvasLayer

## PerfOverlay -Performance overlay

# Отладочный overlay для показа FPS и производительности
var show_fps := true
var show_primitives := false
var show_memory := false

func _process(delta):
    # Обновление отладочной информации...
    pass

func update_fps_display(fps: int):
    print("FPS: ", fps)

func toggle_fps():
    show_fps = !show_fps
    print("FPS display ", show_fps ? "enabled" : "disabled")