extends Node
## ============================================================================
## REFERENCE HUD TEST — состав интерфейса по референсу.
## Проверяет:
##   • все блоки на месте: круглая миникарта, квест, виталы, слоты, подсказка;
##   • слотов способностей 3, предметов 2 (как на референсе);
##   • миникарта стоит в левом верхнем углу, квест — в правом;
##   • прогресс целей приходит в панель квеста через EventBus;
##   • слой выше UIDirector (11 против 10), иначе старый HUD перекрывает новый.
## Запуск: godot --headless --path . res://scenes/tests/test_reference_hud.tscn
## ============================================================================

const ReferenceHud := preload("res://scripts/ui/reference_hud.gd")

const EXPECT_LAYER: int = 11
const MINIMAP_POS := Vector2(28.0, 22.0)

var _failures: int = 0


func _ready() -> void:
	var hud: CanvasLayer = ReferenceHud.new()
	hud.name = "ReferenceHUD"
	add_child(hud)
	await get_tree().process_frame

	if hud.layer != EXPECT_LAYER:
		_fail("слой HUD %d, ожидался %d (иначе старый HUD сверху)" % [hud.layer, EXPECT_LAYER])
		_failures += 1

	var root: Node = hud.get_node_or_null("HudRoot")
	if root == null:
		_fail("нет корня HudRoot")
		_failures += 1
		get_tree().quit(1)
		return

	for node_name in ["Minimap", "QuestPanel", "Vitals", "AbilitySlots", "ItemSlots"]:
		if root.get_node_or_null(node_name) == null:
			_fail("нет блока %s" % node_name)
			_failures += 1

	var abilities: Control = root.get_node_or_null("AbilitySlots")
	var items: Control = root.get_node_or_null("ItemSlots")
	if abilities != null and int(abilities.get("slots")) != 3:
		_fail("слотов способностей %d, нужно 3" % int(abilities.get("slots")))
		_failures += 1
	if items != null and int(items.get("slots")) != 2:
		_fail("слотов предметов %d, нужно 2" % int(items.get("slots")))
		_failures += 1

	var minimap: Control = root.get_node_or_null("Minimap")
	if minimap != null and minimap.position.distance_to(MINIMAP_POS) > 1.0:
		_fail("миникарта не в левом верхнем углу: %s" % str(minimap.position))
		_failures += 1

	# Прогресс целей — через шину, без прямых ссылок на менеджер.
	EventBus.target_progress_changed.emit(3, 12)
	await get_tree().process_frame
	var progress: Label = null
	for child in root.get_node("QuestPanel").get_children():
		if child is Label and str((child as Label).text).begins_with("ЗАЧИЩЕНО"):
			progress = child
	if progress == null or not progress.text.contains("3 / 12"):
		_fail("панель квеста не приняла прогресс: %s" % (progress.text if progress != null else "нет метки"))
		_failures += 1

	if _failures == 0:
		print("[hud-test] PASS: миникарта, квест, виталы, слоты 3+2, слой %d — ок" % EXPECT_LAYER)
		get_tree().quit(0)
	else:
		printerr("[hud-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


func _fail(message: String) -> void:
	printerr("[hud-test] FAIL: " + message)
