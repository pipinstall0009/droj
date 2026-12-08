class_name SavesOverlay
extends MenuOverlay
## ============================================================================
## ОКНО СОХРАНЕНИЙ — слоты прямо поверх главного меню.
##
## Раньше «ЗАГРУЗИТЬ» уводило на отдельную сцену save_load_menu.tscn, и
## возврат из неё пересобирал меню. Теперь слоты живут в окне: клик по
## заполненному слоту загружает игру, «УДАЛИТЬ» стирает слот после
## подтверждения. Данные берутся из SaveManager, ничего не выдумывается.
## ============================================================================

## Слот, который ждёт подтверждения удаления (-1 — нет такого).
var _pending_delete: int = -1
var _hint: Label
var _slot_buttons: Array[Button] = []


func _window_title() -> String:
	return "СОХРАНЕНИЯ"


func _window_subtitle() -> String:
	return "Выберите слот, чтобы продолжить игру. Удаление освобождает слот навсегда."


func _build_content(box: VBoxContainer) -> void:
	_slot_buttons.clear()
	var slots: Array[Dictionary] = SaveManager.get_slot_list()
	var used: int = 0
	for meta in slots:
		if bool(meta.get("exists", false)):
			used += 1

	box.add_child(make_section("СЛОТЫ · ЗАНЯТО %d ИЗ %d" % [used, SaveManager.MAX_SLOTS]))

	for i in slots.size():
		var meta: Dictionary = slots[i]
		var exists: bool = bool(meta.get("exists", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)

		var load_button := make_button(_slot_caption(i, meta))
		load_button.name = "Btn_Slot%d" % i
		load_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		load_button.disabled = not exists
		load_button.pressed.connect(_on_load_pressed.bind(i))
		row.add_child(load_button)
		_slot_buttons.append(load_button)

		var delete_button := make_button("УДАЛИТЬ", true)
		delete_button.name = "Btn_Delete%d" % i
		delete_button.custom_minimum_size = Vector2(140.0, BUTTON_HEIGHT)
		delete_button.disabled = not exists
		delete_button.pressed.connect(_on_delete_pressed.bind(i))
		row.add_child(delete_button)

	# Быстрое продолжение: самый свежий слот, без выбора строки.
	var latest: int = SaveManager.most_recent_slot()
	if latest >= 0:
		var resume := make_button("ПРОДОЛЖИТЬ · СЛОТ %d" % (latest + 1))
		resume.name = "Btn_ContinueLatest"
		resume.pressed.connect(_on_load_pressed.bind(latest))
		box.add_child(resume)

	_hint = make_paragraph("", 15, true)
	box.add_child(_hint)

	if used == 0:
		box.add_child(make_paragraph(
			"Сохранений пока нет. Начните новую игру — автосейв запишется в слот 1 "
			+ "через минуту игры и при выходе в меню.", 15, true))


func _initial_focus() -> Control:
	for button in _slot_buttons:
		if is_instance_valid(button) and not button.disabled:
			return button
	return _back_button


## Подпись слота: «Слот 1 — дата · время · зачистка».
func _slot_caption(index: int, meta: Dictionary) -> String:
	if not bool(meta.get("exists", false)):
		return "Слот %d — пусто" % (index + 1)
	var stamp: int = int(meta.get("timestamp_unix", 0.0))
	var date_text: String = Time.get_datetime_string_from_unix_time(stamp)
	var cleared: int = int(meta.get("cleared_targets", 0))
	var total: int = int(meta.get("total_targets", 0))
	var progress: String = "прогресс —" if total <= 0 else "зачищено %d/%d" % [cleared, total]
	return "Слот %d — %s · %s · %s" % [
		index + 1, date_text, _format_playtime(float(meta.get("playtime", 0.0))), progress,
	]


func _on_load_pressed(slot: int) -> void:
	if GameFlow.continue_game(slot):
		close()
		return
	_show_hint("Слот %d повреждён или пуст" % (slot + 1))


## Первое нажатие спрашивает подтверждение, второе — удаляет.
func _on_delete_pressed(slot: int) -> void:
	if _pending_delete != slot:
		_pending_delete = slot
		_show_hint("Нажмите «УДАЛИТЬ» ещё раз, чтобы стереть слот %d" % (slot + 1))
		return
	_pending_delete = -1
	SaveManager.delete_slot(slot)
	rebuild_content()
	_focus_initial()


func _show_hint(text: String) -> void:
	if _hint == null:
		return
	_hint.text = text


func _format_playtime(seconds: float) -> String:
	var minutes := floori(seconds / 60.0)
	if minutes >= 60:
		return "%d ч %02d мин" % [floori(float(minutes) / 60.0), minutes % 60]
	return "%d мин" % minutes
