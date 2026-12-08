extends Node3D

## HitStopManager - менеджер временных остановок

# Управление эффектами замедления времени при ударах
var slowmo_factor := 0.5
var slowmo_duration := 0.2

func start_slowmo(duration: float = -1.0):
    if duration == -1.0:
        duration = slowmo_duration
    print("Starting slowmotion for ", duration, " seconds")
    # Apply timescale effect...

func stop_slowmo():
    print("Stopping slowmotion")
    # Reset timescale