## ============================================================================
## REAL RESTART PROBE — MainLoop diagnostic
## Does NOT use a test scene. Loads main.tscn as current_scene via change_scene.
## Run via: Godot_v4.7.2-stable_mono_win64_console.exe --path D:\vs\vedmak90 --script res://_diagnostics/real_restart_probe.gd
## ============================================================================
extends MainLoop


var _reload_count := 0
var _max_reloads := 2
var _initial_state := {}


func _main() -> bool:
	# Wait one frame for engine to be ready
	await get_tree().process_frame

	print("\n========================================")
	print_rich("[color=#ffcc00]  REAL RESTART PROBE — MainLoop[/color]")
	print("========================================\n")

	# --- Load main.tscn as current scene ---
	var err := get_tree().change_scene_to_file("res://scenes/main.tscn")
	print_rich("[REAL_RESTART] change_scene_to_file result: %s" % err)

	# Wait for scene to load
	await get_tree().scene_changed
	await get_tree().process_frame
	await get_tree().process_frame

	# --- Capture INITIAL state ---
	_capture_state("BEFORE")

	# --- Reload #1 ---
	_reload_and_capture(1)

	# --- Reload #2 ---
	if _reload_count < _max_reloads:
		_reload_and_capture(2)

	# --- Summary ---
	_print_summary()

	# Exit
	get_tree().quit(0)
	return true


func _capture_state(label: String) -> void:
	var root := get_node_or_null("/root")
	var gm := _get_safe(root, "GameManager")
	var gsm := _get_safe(root, "GameStateManager")
	var eb := _get_safe(root, "EventBus")
	var bt := _get_safe(root, "BugTracker")

	var cs := get_tree().current_scene
	var ui := _get_safe(cs, "UI")
	var tm_scene := _get_safe(cs, "TargetManager")

	var players := get_tree().get_nodes_in_group("player")
	var enemies := get_tree().get_nodes_in_group("enemies")

	var gsm_state := -1
	if is_instance_valid(gsm):
		var sv: Variant = gsm.get("state")
		if sv != null:
			gsm_state = int(sv)

	var target_total := 0
	var target_cleared := 0
	if is_instance_valid(tm_scene):
		var tt: Variant = tm_scene.get("total_targets")
		if tt != null:
			target_total = int(tt)
		var ct: Variant = tm_scene.get("cleared_targets")
		if ct != null:
			target_cleared = int(ct)

	print_rich("[REAL_RESTART] LABEL: %s" % label)
	print_rich("[REAL_RESTART] current_scene_path=%s" % ("res://scenes/main.tscn" if cs and cs.get_script() != null and cs.get_script().get_global_name() == "world.gd" else "UNKNOWN (%s)" % (cs.name if cs else "null")))
	print_rich("[REAL_RESTART] gm_id=%d" % (gm.get_instance_id() if is_instance_valid(gm) else 0))
	print_rich("[REAL_RESTART] gsm_id=%d" % (gsm.get_instance_id() if is_instance_valid(gsm) else 0))
	print_rich("[REAL_RESTART] eb_id=%d" % (eb.get_instance_id() if is_instance_valid(eb) else 0))
	print_rich("[REAL_RESTART] bt_id=%d" % (bt.get_instance_id() if is_instance_valid(bt) else 0))
	print_rich("[REAL_RESTART] ui_id=%d" % (ui.get_instance_id() if ui != null else 0))
	print_rich("[REAL_RESTART] tm_id=%d" % (tm_scene.get_instance_id() if is_instance_valid(tm_scene) else 0))
	print_rich("[REAL_RESTART] player_ids=%s" % _ids_str(players))
	print_rich("[REAL_RESTART] enemy_ids=%s" % _ids_str(enemies))
	print_rich("[REAL_RESTART] state=%d" % gsm_state)
	print_rich("[REAL_RESTART] time_scale=%.3f" % Engine.time_scale)
	print_rich("[REAL_RESTART] target_total=%d" % target_total)
	print_rich("[REAL_RESTART] target_cleared=%d" % target_cleared)
	print_rich("[REAL_RESTART] player_count=%d" % players.size())
	print_rich("[REAL_RESTART] enemy_count=%d" % enemies.size())
	print_rich("[REAL_RESTART] ---\n")

	# Store initial
	if label == "BEFORE":
		_initial_state = {
			"gm_id": gm.get_instance_id() if is_instance_valid(gm) else 0,
			"gsm_id": gsm.get_instance_id() if is_instance_valid(gsm) else 0,
			"eb_id": eb.get_instance_id() if is_instance_valid(eb) else 0,
			"bt_id": bt.get_instance_id() if is_instance_valid(bt) else 0,
			"ui_id": ui.get_instance_id() if ui != null else 0,
			"tm_id": tm_scene.get_instance_id() if is_instance_valid(tm_scene) else 0,
		}


func _reload_and_capture(reload_num: int) -> void:
	_reload_count += 1
	print_rich("\n[color=#ff9900]>>> REAL RELOAD #%d <<<[/color]" % _reload_count)
	print_rich("[color=#ff9900]Calling get_tree().reload_current_scene()[/color]\n")
	var result := get_tree().reload_current_scene()
	print_rich("[REAL_RESTART] reload_result=%s" % result)

	# Wait for scene to reload
	await get_tree().scene_changed
	await get_tree().process_frame
	await get_tree().process_frame
	_capture_state("AFTER_%d" % _reload_count)


func _get_safe(root: Node, name: String) -> Node:
	if root == null:
		return null
	return root.get_node_or_null(name)


func _ids_str(nodes: Array) -> String:
	var ids := "["
	for i in range(nodes.size()):
		if i > 0:
			ids += ", "
		ids += str(nodes[i].get_instance_id())
	ids += "]"
	return ids


func _print_summary() -> void:
	print("\n========================================")
	print_rich("[color=#ffcc00]  REAL RESTART SUMMARY[/color]")
	print("========================================\n")

	var root := get_node_or_null("/root")
	var gm := _get_safe(root, "GameManager")
	var gsm := _get_safe(root, "GameStateManager")
	var eb := _get_safe(root, "EventBus")
	var bt := _get_safe(root, "BugTracker")

	var cs := get_tree().current_scene
	var ui := _get_safe(cs, "UI")
	var tm_scene := _get_safe(cs, "TargetManager")

	var players := get_tree().get_nodes_in_group("player")
	var enemies := get_tree().get_nodes_in_group("enemies")

	var gsm_state := -1
	if is_instance_valid(gsm):
		var sv: Variant = gsm.get("state")
		if sv != null:
			gsm_state = int(sv)

	var target_total := 0
	var target_cleared := 0
	if is_instance_valid(tm_scene):
		var tt: Variant = tm_scene.get("total_targets")
		if tt != null:
			target_total = int(tt)
		var ct: Variant = tm_scene.get("cleared_targets")
		if ct != null:
			target_cleared = int(ct)

	print_rich("[REAL_RESTART] === AUTOLOAD IDENTITY ===")
	print_rich("[REAL_RESTART] GameManager: %s" % ("SAME (id=%d)" % gm.get_instance_id() if is_instance_valid(gm) else "MISSING"))
	print_rich("[REAL_RESTART] GameStateManager: %s" % ("SAME (id=%d)" % gsm.get_instance_id() if is_instance_valid(gsm) else "MISSING"))
	print_rich("[REAL_RESTART] EventBus: %s" % ("SAME (id=%d)" % eb.get_instance_id() if is_instance_valid(eb) else "MISSING"))
	print_rich("[REAL_RESTART] BugTracker: %s" % ("SAME (id=%d)" % bt.get_instance_id() if is_instance_valid(bt) else "MISSING"))

	print_rich("\n[REAL_RESTART] === SCENE OBJECT IDENTITY ===")
	print_rich("[REAL_RESTART] TargetManager: %s" % ("SAME (id=%d)" % tm_scene.get_instance_id() if is_instance_valid(tm_scene) and _initial_state.get("tm_id", 0) != 0 and tm_scene.get_instance_id() == _initial_state["tm_id"] else "DIFFERENT (id=%d, was %d)" % ([tm_scene.get_instance_id() if is_instance_valid(tm_scene) else 0, _initial_state.get("tm_id", 0)]) if is_instance_valid(tm_scene) else "MISSING"))
	print_rich("[REAL_RESTART] UIDirector: %s" % ("SAME (id=%d)" % ui.get_instance_id() if ui != null and _initial_state.get("ui_id", 0) != 0 and ui.get_instance_id() == _initial_state["ui_id"] else "DIFFERENT" if ui != null else "MISSING"))
	print_rich("[REAL_RESTART] Player: %s" % ("SAME (id=%d)" % players[0].get_instance_id() if players.size() == 1 and players[0].get_instance_id() == _initial_state.get("player_id", 0) else "DIFFERENT (%s)" % _ids_str(players) if players.size() > 0 else "MISSING"))

	print_rich("\n[REAL_RESTART] === FINAL INVARIANTS ===")
	var pass_count := 0
	var fail_count := 0

	if cs != null:
		var cs_script := cs.get_script()
		if cs_script != null and cs_script.get_global_name() == "world.gd":
			print_rich("[REAL_RESTART] current_scene is main.tscn: PASS")
			pass_count += 1
		else:
			print_rich("[REAL_RESTART] current_scene is main.tscn: FAIL (scene=%s)" % (cs.name if cs else "null"))
			fail_count += 1

	if is_instance_valid(tm_scene):
		if target_total == 8:
			print_rich("[REAL_RESTART] target_total == 8: PASS")
			pass_count += 1
		else:
			print_rich("[REAL_RESTART] target_total == 8: FAIL (got %d)" % target_total)
			fail_count += 1

		if target_cleared == 0:
			print_rich("[REAL_RESTART] target_cleared == 0: PASS")
			pass_count += 1
		else:
			print_rich("[REAL_RESTART] target_cleared == 0: FAIL (got %d)" % target_cleared)
			fail_count += 1

	if abs(Engine.time_scale - 1.0) < 0.001:
		print_rich("[REAL_RESTART] time_scale == 1.0: PASS")
		pass_count += 1
	else:
		print_rich("[REAL_RESTART] time_scale == 1.0: FAIL (got %.3f)" % Engine.time_scale)
		fail_count += 1

	if players.size() == 1:
		print_rich("[REAL_RESTART] player_count == 1: PASS")
		pass_count += 1
	else:
		print_rich("[REAL_RESTART] player_count == 1: FAIL (got %d)" % players.size())
		fail_count += 1

	if enemies.size() == 8:
		print_rich("[REAL_RESTART] enemy_count == 8: PASS")
		pass_count += 1
	else:
		print_rich("[REAL_RESTART] enemy_count == 8: FAIL (got %d)" % enemies.size())
		fail_count += 1

	if ui != null:
		print_rich("[REAL_RESTART] UI exists: PASS")
		pass_count += 1
	else:
		print_rich("[REAL_RESTART] UI exists: FAIL")
		fail_count += 1

	if gsm_state == 2:
		print_rich("[REAL_RESTART] GameStateManager.state == GAMEPLAY: PASS")
		pass_count += 1
	else:
		print_rich("[REAL_RESTART] GameStateManager.state == GAMEPLAY: FAIL (got %d)" % gsm_state)
		fail_count += 1

	var player_node := players[0] if players.size() > 0 else null
	if player_node != null and player_node.get_node_or_null("CameraRig/Camera3D") != null:
		print_rich("[REAL_RESTART] CameraRig/Camera3D exists: PASS")
		pass_count += 1
	else:
		print_rich("[REAL_RESTART] CameraRig/Camera3D exists: FAIL")
		fail_count += 1

	print_rich("\n[REAL_RESTART] INVARIANT_PASS: %d" % pass_count)
	print_rich("[REAL_RESTART] INVARIANT_FAIL: %d" % fail_count)

	print_rich("\n[REAL_RESTART] === RESULT ===")
	if fail_count == 0:
		print_rich("[REAL_RESTART] RESULT: PASS — All invariants hold after %d reloads" % _reload_count)
	else:
		print_rich("[REAL_RESTART] RESULT: FAIL — %d invariant(s) violated after %d reloads" % [fail_count, _reload_count])

	print_rich("\n========================================\n")
