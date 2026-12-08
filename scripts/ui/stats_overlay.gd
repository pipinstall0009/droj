class_name StatsOverlay
extends MenuOverlay
## ============================================================================
## ОКНО СТАТИСТИКИ — сводка по сохранениям и текущей сессии.
##
## Данные только читаются из SaveManager, GameFlow и TargetManager: окно
## ничего не пишет и не удаляет. Если сохранений нет, честно пишет «нет
## данных», а не показывает нули как достижение.
## ============================================================================

func _window_title() -> String:
	return "СТАТИСТИКА"


func _window_subtitle() -> String:
	return "Сводка по сохранениям и текущей сессии. Данные берутся из слотов сохранения."


func _build_content(box: VBoxContainer) -> void:
	var slots: Array[Dictionary] = SaveManager.get_slot_list()
	var used: int = 0
	var total_playtime: float = 0.0
	var best_cleared: int = 0
	var best_total: int = 0
	var latest_slot: int = -1
	var latest_time: float = 0.0

	for i in slots.size():
		var meta: Dictionary = slots[i]
		if not bool(meta.get("exists", false)):
			continue
		used += 1
		total_playtime += float(meta.get("playtime", 0.0))
		var cleared: int = int(meta.get("cleared_targets", 0))
		var total: int = int(meta.get("total_targets", 0))
		# Лучшая зачистка — по доле, а не по абсолютному числу: у сцен
		# разное количество целей (12 в едином мире, 8 в деревне).
		if total > 0 and (best_total == 0
				or float(cleared) / float(total) > float(best_cleared) / float(best_total)):
			best_cleared = cleared
			best_total = total
		var stamp: float = float(meta.get("timestamp_unix", 0.0))
		if stamp > latest_time:
			latest_time = stamp
			latest_slot = i

	box.add_child(make_section("СОХРАНЕНИЯ"))
	box.add_child(make_row("Занято слотов", "%d из %d" % [used, SaveManager.MAX_SLOTS], true))
	box.add_child(make_row("Суммарное время в мире", format_playtime(total_playtime)))
	if latest_slot >= 0:
		var date_text: String = format_datetime(int(latest_time))
		box.add_child(make_row("Последнее сохранение",
			"Слот %d · %s" % [latest_slot + 1, date_text]))
	else:
		box.add_child(make_row("Последнее сохранение", "нет"))
	if best_total > 0:
		box.add_child(make_row("Лучшая зачистка",
			"%d из %d целей" % [best_cleared, best_total], true))
	else:
		box.add_child(make_row("Лучшая зачистка", "нет данных"))

	# --- По слотам: только занятые, чтобы не было пяти строк «пусто».
	if used > 0:
		box.add_child(make_divider())
		box.add_child(make_section("ПО СЛОТАМ"))
		for i in slots.size():
			var meta: Dictionary = slots[i]
			if not bool(meta.get("exists", false)):
				continue
			var cleared: int = int(meta.get("cleared_targets", 0))
			var total: int = int(meta.get("total_targets", 0))
			var progress: String = "—" if total <= 0 else "%d/%d" % [cleared, total]
			box.add_child(make_row(
				"Слот %d · %s" % [i + 1, format_playtime(float(meta.get("playtime", 0.0)))],
				"зачищено %s" % progress))

	box.add_child(make_divider())
	box.add_child(make_section("ТЕКУЩАЯ СЕССИЯ"))
	var loc: Dictionary = GameFlow.current_location()
	box.add_child(make_row("Выбранная локация", str(loc.get("title", "")), true))
	box.add_child(make_row("Описание", str(loc.get("subtitle", ""))))
	box.add_child(make_row("Время в этой сессии", format_playtime(GameFlow.playtime)))
	box.add_child(make_row("Слот текущей игры",
		"автосейв" if GameFlow.current_slot < 0 else "Слот %d" % (GameFlow.current_slot + 1)))

	# Локация: какая сцена откроется по «НОВАЯ ИГРА» и какая загружена сейчас.
	var scene_path: String = str(loc.get("scene", ""))
	box.add_child(make_row("Сцена", "единый мир" if scene_path == GameFlow.WORLD_SCENE
		else "деревня (legacy)"))

	box.add_child(make_divider())
	box.add_child(make_section("ПРОГРЕСС УРОВНЯ"))
	box.add_child(make_row("Зачищено целей", "%d из %d" % [
		TargetManager.cleared_targets, TargetManager.total_targets], true))

	# --- Задания из QuestManager: активные и их этапы.
	box.add_child(make_divider())
	box.add_child(make_section("ЗАДАНИЯ"))
	var quests: Array[Dictionary] = QuestManager.get_quests()
	if quests.is_empty():
		box.add_child(make_row("Активные задания", "нет"))
	else:
		for quest in quests:
			var stages: Array = quest.get("stages", [])
			var done: int = 0
			for stage: Dictionary in stages:
				if bool(stage.get("done", false)):
					done += 1
			box.add_child(make_row(str(quest.get("title", "")),
				"этапы %d/%d" % [done, stages.size()], true))

	# --- Инвентарь из InventoryManager: занятые слоты и вес.
	box.add_child(make_divider())
	box.add_child(make_section("ИНВЕНТАРЬ"))
	var used_slots: int = 0
	for i in InventoryManager.get_slot_count():
		if not InventoryManager.get_slot(i).is_empty():
			used_slots += 1
	box.add_child(make_row("Занято слотов", "%d из %d" % [
		used_slots, InventoryManager.get_slot_count()], true))
	box.add_child(make_row("Вес", "%.1f из %.1f кг" % [
		InventoryManager.total_weight(), InventoryManager.max_weight]))



