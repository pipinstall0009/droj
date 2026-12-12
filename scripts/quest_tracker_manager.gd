extends Node
## ============================================================================
## QUEST MANAGER — автолоад "QuestManager".
## Хранит задания и их этапы, двигает прогресс, отдаёт снимок для HUD.
## Не знает про UI: HUD подписан на quests_changed и читает get_quests().
##
## Формат задания для HUD (см. ui/hud/hud_quest_panel.gd):
##   {"id": StringName, "title": String, "stages": [{"text": String, "done": bool}]}
## ============================================================================

signal quests_changed(quests: Array[Dictionary])
signal quest_started(quest_id: StringName)
signal quest_completed(quest_id: StringName)
signal stage_completed(quest_id: StringName, stage_index: int)

## Статусы задания.
enum Status { INACTIVE, ACTIVE, COMPLETED }

## Стартовый набор: зачистка зимнего биома.
const DEFAULT_QUESTS: Array[Dictionary] = [
	{
		"id": &"winter_clear",
		"title": "Пережить метель",
		"stages": [
			{"text": "Уничтожить цели в биоме", "done": false},
			{"text": "Вернуться к лагерю", "done": false},
		],
	},
]

## quest_id -> {"id", "title", "status", "stages": [{"text", "done"}]}
var _quests: Dictionary[StringName, Dictionary] = {}
var _order: Array[StringName] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_defaults()
	_bind_event_bus()

func _bind_event_bus() -> void:
	var bus: Node = get_tree().root.get_node_or_null("EventBus")
	if bus == null:
		return
	if bus.has_signal("target_progress_changed"):
		bus.connect("target_progress_changed", _on_target_progress)
	if bus.has_signal("level_completed"):
		bus.connect("level_completed", _on_level_completed)

func _load_defaults() -> void:
	_quests.clear()
	_order.clear()
	for template: Dictionary in DEFAULT_QUESTS:
		var quest_id: StringName = template["id"]
		var stages: Array[Dictionary] = []
		for stage: Dictionary in template["stages"]:
			stages.append({"text": str(stage["text"]), "done": bool(stage["done"])})
		_quests[quest_id] = {
			"id": quest_id,
			"title": str(template["title"]),
			"status": Status.ACTIVE,
			"stages": stages,
		}
		_order.append(quest_id)
	_emit_changed()

## Сброс квестов к стартовому набору (используется при «Новой игре»).
func reset_to_defaults() -> void:
	_load_defaults()

# --- Чтение -----------------------------------------------------------------

## Снимок для HUD: только активные задания, этапы в формате панели.
func get_quests() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest_id: StringName in _order:
		var quest: Dictionary = _quests.get(quest_id, {})
		if quest.is_empty() or int(quest["status"]) != Status.ACTIVE:
			continue
		var stages: Array[Dictionary] = []
		for stage: Dictionary in quest["stages"]:
			stages.append({"text": str(stage["text"]), "done": bool(stage["done"])})
		result.append({"id": quest_id, "title": str(quest["title"]), "stages": stages})
	return result

func get_status(quest_id: StringName) -> int:
	var quest: Dictionary = _quests.get(quest_id, {})
	return int(quest.get("status", Status.INACTIVE))

func is_completed(quest_id: StringName) -> bool:
	return get_status(quest_id) == Status.COMPLETED

## Снимок для сохранения: статусы и отметки этапов.
func get_save_data() -> Dictionary:
	var data: Dictionary = {}
	for quest_id: StringName in _order:
		var quest: Dictionary = _quests[quest_id]
		var done_flags: Array[bool] = []
		for stage: Dictionary in quest["stages"]:
			done_flags.append(bool(stage["done"]))
		data[String(quest_id)] = {"status": int(quest["status"]), "stages": done_flags}
	return data

func apply_save_data(data: Dictionary) -> void:
	for key: Variant in data.keys():
		var quest_id := StringName(str(key))
		if not _quests.has(quest_id):
			continue
		var saved: Dictionary = data[key]
		var quest: Dictionary = _quests[quest_id]
		quest["status"] = int(saved.get("status", Status.ACTIVE))
		var flags: Array = saved.get("stages", [])
		var stages: Array = quest["stages"]
		for i: int in mini(flags.size(), stages.size()):
			stages[i]["done"] = bool(flags[i])
	_emit_changed()

# --- Запись -----------------------------------------------------------------

## Запустить задание (или перезапустить, если оно было завершено).
func start_quest(quest_id: StringName) -> void:
	if not _quests.has(quest_id):
		push_warning("[Quests] Нет задания: %s" % quest_id)
		return
	var quest: Dictionary = _quests[quest_id]
	quest["status"] = Status.ACTIVE
	for stage: Dictionary in quest["stages"]:
		stage["done"] = false
	quest_started.emit(quest_id)
	_emit_changed()

## Отметить этап выполненным. Возвращает true, если что-то изменилось.
func complete_stage(quest_id: StringName, stage_index: int) -> bool:
	if not _quests.has(quest_id):
		return false
	var quest: Dictionary = _quests[quest_id]
	var stages: Array = quest["stages"]
	if stage_index < 0 or stage_index >= stages.size():
		return false
	if bool(stages[stage_index]["done"]):
		return false
	stages[stage_index]["done"] = true
	stage_completed.emit(quest_id, stage_index)
	_check_quest_finished(quest_id)
	_emit_changed()
	return true

## Отметить этап по тексту — удобно для геймплея без знания индексов.
func complete_stage_by_text(quest_id: StringName, text: String) -> bool:
	if not _quests.has(quest_id):
		return false
	var stages: Array = _quests[quest_id]["stages"]
	for i: int in stages.size():
		if str(stages[i]["text"]) == text:
			return complete_stage(quest_id, i)
	return false

func _check_quest_finished(quest_id: StringName) -> void:
	var quest: Dictionary = _quests[quest_id]
	for stage: Dictionary in quest["stages"]:
		if not bool(stage["done"]):
			return
	quest["status"] = Status.COMPLETED
	quest_completed.emit(quest_id)

func _emit_changed() -> void:
	quests_changed.emit(get_quests())

# --- Реакция на мир ---------------------------------------------------------

## Прогресс зачистки целей: первый этап закрывается вместе с локацией.
func _on_target_progress(cleared: int, total: int) -> void:
	if total <= 0 or cleared < total:
		return
	complete_stage(&"winter_clear", 0)

func _on_level_completed() -> void:
	complete_stage(&"winter_clear", 0)
	complete_stage(&"winter_clear", 1)
