extends Node3D

## ActorSceneSpawner - сценарий спавна актёров

# Управление спавом актёров в мире
var spawn_radius := 100.0
var max_simultaneous_actors := 50
var actor_pool := []

func _ready():
    print("ActorSceneSpawner initialized")
    print("Max simultaneous actors: ", max_simultaneous_actors)

func spawn_actor(position: Vector3, actor_type: String):
    if actor_pool.size() < max_simultaneous_actors:
        print("Spawning ", actor_type, " at ", position)
        actor_pool.append({"position": position, "type": actor_type})
    else:
        print("Actor limit reached!")

func get_spawn_stats() -> Dictionary:
    return {"spawned": actor_pool.size(), "max": max_simultaneous_actors}