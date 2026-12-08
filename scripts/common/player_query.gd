extends RefCounted
## ============================================================================
## PLAYER QUERY — единая точка поиска игрока и врагов по группам.
##
## До рефакторинга одно и то же перебирание группы было размазано по HUD,
## миникарте, луту и врагам — с разными проверками типов и молчаливыми null.
## Здесь один контракт: найти первого живого игрока / собрать врагов.
## ============================================================================

const PlayerController := preload("res://scripts/twin_stick_player_controller.gd")


## Первый игрок в группе "player" или null.
static func find_player(tree: SceneTree) -> AdvancedPlayerController:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("player"):
		if node is PlayerController:
			return node as AdvancedPlayerController
	return null


## Враги в группе "enemies" (только валидные Node3D).
static func collect_enemies(tree: SceneTree) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if tree == null:
		return result
	for node in tree.get_nodes_in_group("enemies"):
		if is_instance_valid(node) and node is Node3D:
			result.append(node as Node3D)
	return result
