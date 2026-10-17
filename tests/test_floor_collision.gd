extends Node
## ============================================================================
## FLOOR COLLISION TEST — интеграционный тест: актёры не проваливаются сквозь
## процедурный пол. Регрессия, которую тест ловит: Enemy собирается через
## Enemy.new() и без CollisionShape3D гравитация копится бесконечно
## (наблюдалось y = -60, velocity.y = -68).
##
## Запуск (без окна, exit code 0 = pass, 1 = fail):
##   godot --headless --path . res://scenes/tests/test_floor_collision.tscn
## ============================================================================

const WORLD_SCENE := preload("res://scenes/world.tscn")
const SETTLE_SECONDS := 2.0
const FLOOR_TOLERANCE := 1.0  # м: допустимое отклонение от уровня пола (y = 0)


func _ready() -> void:
	var world: Node = WORLD_SCENE.instantiate()
	world.set("world_seed", 12345)
	add_child(world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var actors: Array[Node] = []
	actors.append_array(get_tree().get_nodes_in_group("player"))
	actors.append_array(get_tree().get_nodes_in_group("enemies"))
	if actors.is_empty():
		printerr("[floor-test] FAIL: no actors found")
		get_tree().quit(1)
		return

	var failures: int = 0
	for actor in actors:
		if not is_instance_valid(actor):
			continue
		var y: float = (actor as Node3D).global_position.y
		if absf(y) > FLOOR_TOLERANCE:
			printerr("[floor-test] FAIL: '%s' fell through the floor: y=%.2f" % [actor.name, y])
			failures += 1
			continue
		# Врагов собирает код, поэтому проверяем и фактический контакт с землёй.
		if actor.is_in_group("enemies") and not (actor as CharacterBody3D).is_on_floor():
			printerr("[floor-test] FAIL: enemy '%s' is not resting on the floor: y=%.2f" % [actor.name, y])
			failures += 1

	if failures > 0:
		printerr("[floor-test] FAILED with %d issue(s)" % failures)
		get_tree().quit(1)
		return

	print("[floor-test] PASS: %d actors resting on the floor (|y| <= %.1f m)" % [actors.size(), FLOOR_TOLERANCE])
	get_tree().quit(0)
