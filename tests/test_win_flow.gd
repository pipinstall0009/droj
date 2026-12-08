extends Node
## ============================================================================
## WIN FLOW TEST — что происходит, когда зачищены все 8 врагов.
## Регрессии, которые тест ловит:
##   • взрывы не инициализировались (set_surface_override_material на BoxMesh
##     ронял _ensure_explosion_resources — SCRIPT ERROR на каждый килл);
##   • hit-stop на последнем ударе замедлял время перед GAME_OVER — выглядело
##     как зависание игры;
##   • главный цикл встаёт после победы.
## Запуск: godot --headless --path . res://scenes/tests/test_win_flow.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const WORLD_SCENE := preload("res://scenes/world.tscn")
const SEED: int = 4242
const SETTLE_SECONDS: float = 1.5
const KILL_GAP_SECONDS: float = 0.15
const RECOVER_SECONDS: float = 2.5
const GUARD_WAIT_SECONDS: float = 0.3

var _frames: int = 0
var _world: Node = null


func _process(_delta: float) -> void:
	_frames += 1


func _ready() -> void:
	# Кадры должны считаться и на паузе конца игры (проверка живости цикла).
	process_mode = Node.PROCESS_MODE_ALWAYS
	var failures: int = 0
	_world = WORLD_SCENE.instantiate()
	_world.set("world_seed", SEED)
	add_child(_world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	# Убиваем всех по одному, с паузами — как реальный бой.
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			(enemy as Enemy).take_damage(99999.0, (enemy as Node3D).global_position + Vector3(0, 1, 0), 1.0)
		await get_tree().create_timer(KILL_GAP_SECONDS).timeout

	# Взрывы: ресурсы обязаны быть собраны с первого же убийства.
	if _world.get("_explosion_process_material") == null:
		printerr("[win-test] FAIL: ресурсы взрыва не инициализированы")
		failures += 1

	# Даём добить hit-stop'ам прошлых убийств и GAME_OVER-аудиту.
	await get_tree().create_timer(RECOVER_SECONDS).timeout

	if GameStateManager.state != GameStateManager.GameState.GAME_OVER:
		printerr("[win-test] FAIL: состояние %s, ожидалось GAME_OVER" % int(GameStateManager.state))
		failures += 1

	# Экран победы: мир на паузе, кнопки «Заново» и «В главное меню».
	if not get_tree().paused:
		printerr("[win-test] FAIL: мир не поставлен на паузу на экране победы")
		failures += 1
	var ui := _world.get_node_or_null("UI")
	if ui == null or not bool(ui.call("is_end_screen_shown")):
		printerr("[win-test] FAIL: экран победы не показан")
		failures += 1
	else:
		var end_screen: Node = ui.get("_end_screen")
		var restart_btn := end_screen.get("_btn_restart") as Button
		var menu_btn := end_screen.get("_btn_menu") as Button
		if restart_btn == null or not restart_btn.visible:
			printerr("[win-test] FAIL: на экране победы нет кнопки Заново")
			failures += 1
		if menu_btn == null or not menu_btn.visible:
			printerr("[win-test] FAIL: на экране победы нет кнопки В главное меню")
			failures += 1

	if Engine.time_scale < 0.99:
		printerr("[win-test] FAIL: time_scale застрял на %.3f" % Engine.time_scale)
		failures += 1

	var left: int = get_tree().get_nodes_in_group("enemies").size()
	if left != 0:
		printerr("[win-test] FAIL: живых врагов осталось %d" % left)
		failures += 1

	# После GAME_OVER hit-stop не должен включаться снова (иначе экран победы
	# замирает в замедленном времени — тот самый «фриз»).
	EventBus.player_strike_landed.emit(_world, 50.0)
	await get_tree().create_timer(GUARD_WAIT_SECONDS).timeout
	if Engine.time_scale < 0.99:
		printerr("[win-test] FAIL: hit-stop включился после GAME_OVER (time_scale=%.3f)" % Engine.time_scale)
		failures += 1

	# Жив ли главный цикл.
	var before: int = _frames
	await get_tree().create_timer(1.0).timeout
	var frames_per_second: int = _frames - before
	if frames_per_second < 20:
		printerr("[win-test] FAIL: за 1 c прошло %d кадров — главный цикл стоит" % frames_per_second)
		failures += 1

	if failures == 0:
		print("[win-test] PASS: GAME_OVER, time_scale=%.2f, %d кадров/c — цикл жив" % [
			Engine.time_scale, frames_per_second,
		])
		get_tree().quit(0)
	else:
		get_tree().quit(1)
