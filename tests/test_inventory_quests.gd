extends Node
## ============================================================================
## ТЕСТ: InventoryManager и QuestManager.
## Проверяет стеки, вес, перенос, сохранение/загрузку и прогресс заданий.
## ============================================================================

var _passed: int = 0
var _failed: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_test_inventory()
	_test_inventory_save()
	_test_quests()
	_test_quests_save()
	print("=== INVENTORY/QUESTS: passed %d, failed %d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)

func _test_inventory() -> void:
	InventoryManager.clear()
	_check(InventoryManager.total_weight() == 0.0, "инвентарь пуст после clear")

	var leftover: int = InventoryManager.add_item(&"health_potion", 3)
	_check(leftover == 0, "зелья добавились целиком")
	_check(InventoryManager.count_of(&"health_potion") == 3, "счётчик зелий = 3")

	var slot: Dictionary = InventoryManager.get_slot(0)
	_check(not slot.is_empty() and int(slot["count"]) == 3, "первый слот содержит 3 зелья")
	_check(str(slot["name"]) == "Зелье лечения", "имя предмета из каталога")

	# Стек ограничен max_stack = 10: 12 зелий займут два слота.
	InventoryManager.add_item(&"health_potion", 9)
	_check(InventoryManager.count_of(&"health_potion") == 12, "всего 12 зелий")
	_check(not InventoryManager.get_slot(1).is_empty(), "переполнение ушло во второй слот")

	# Вес: 12 * 0.4 = 4.8
	_check(absf(InventoryManager.total_weight() - 4.8) < 0.01, "вес 12 зелий = 4.8")

	# Перенос между слотами.
	var before: int = int(InventoryManager.get_slot(0)["count"])
	InventoryManager.move_item(0, 5)
	_check(InventoryManager.get_slot(0).is_empty(), "слот 0 опустел после переноса")
	_check(int(InventoryManager.get_slot(5)["count"]) == before, "слот 5 получил содержимое")

	# Удаление.
	InventoryManager.remove_item(&"health_potion", 2)
	_check(InventoryManager.count_of(&"health_potion") == 10, "после удаления осталось 10")

	# Неизвестный предмет не добавляется.
	var unknown: int = InventoryManager.add_item(&"nonexistent", 1)
	_check(unknown == 1, "неизвестный предмет отклонён")

func _test_inventory_save() -> void:
	InventoryManager.clear()
	InventoryManager.add_item(&"coin", 25)
	InventoryManager.add_item(&"gem", 2)
	var data: Array = InventoryManager.get_save_data()
	_check(data.size() == 2, "в сейв попали два непустых слота")

	InventoryManager.clear()
	_check(InventoryManager.count_of(&"coin") == 0, "инвентарь очищен перед загрузкой")

	InventoryManager.apply_save_data(data)
	_check(InventoryManager.count_of(&"coin") == 25, "монеты восстановлены")
	_check(InventoryManager.count_of(&"gem") == 2, "самоцветы восстановлены")

func _test_quests() -> void:
	QuestManager.start_quest(&"winter_clear")
	var quests: Array[Dictionary] = QuestManager.get_quests()
	_check(quests.size() == 1, "одно активное задание")
	_check(str(quests[0]["title"]) == "Пережить метель", "название задания")
	_check((quests[0]["stages"] as Array).size() == 2, "два этапа")

	_check(not QuestManager.is_completed(&"winter_clear"), "задание не завершено в начале")

	QuestManager.complete_stage(&"winter_clear", 0)
	_check(not QuestManager.is_completed(&"winter_clear"), "после первого этапа ещё не завершено")

	QuestManager.complete_stage(&"winter_clear", 1)
	_check(QuestManager.is_completed(&"winter_clear"), "после всех этапов завершено")
	_check(QuestManager.get_quests().is_empty(), "завершённое задание не показывается в HUD")

func _test_quests_save() -> void:
	QuestManager.start_quest(&"winter_clear")
	QuestManager.complete_stage(&"winter_clear", 0)
	var data: Dictionary = QuestManager.get_save_data()
	_check(data.has("winter_clear"), "задание попало в сейв")

	QuestManager.start_quest(&"winter_clear")
	_check(not QuestManager.is_completed(&"winter_clear"), "задание перезапущено")

	QuestManager.apply_save_data(data)
	var quests: Array[Dictionary] = QuestManager.get_quests()
	_check(quests.size() == 1, "задание активно после загрузки")
	_check(bool((quests[0]["stages"] as Array)[0]["done"]), "первый этап восстановлен как выполненный")
	_check(not bool((quests[0]["stages"] as Array)[1]["done"]), "второй этап не выполнен")
