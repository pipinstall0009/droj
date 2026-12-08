class_name QuestPanel
extends HUDPanel
## ============================================================================
## QUEST PANEL — задания из моста данных.
## UI не считает логику заданий: только отображает то, что пришло сигналом.
## ============================================================================

var _list: VBoxContainer = null
var _empty: Label = null
var _rows: Dictionary[StringName, QuestStageRow] = {}

func on_open() -> void:
	_build_once()
	_refresh(HUDDataBridge.quests)
	if not HUDDataBridge.quests_changed.is_connected(_refresh):
		HUDDataBridge.quests_changed.connect(_refresh)

func on_close() -> void:
	super()
	if HUDDataBridge.quests_changed.is_connected(_refresh):
		HUDDataBridge.quests_changed.disconnect(_refresh)

func _build_once() -> void:
	if _list != null:
		return
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content().add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UIDesignTokens.S16)
	scroll.add_child(_list)
	_empty = Label.new()
	_empty.text = HUDText.t(&"hud.quest.empty")
	_empty.add_theme_color_override("font_color", UIDesignTokens.TEXT_SECONDARY)
	content().add_child(_empty)

func _refresh(quests: Array[Dictionary]) -> void:
	_build_once()
	var seen: Dictionary[StringName, bool] = {}
	var cascade: Array = []
	for quest: Dictionary in quests:
		var quest_id: StringName = StringName(quest.get("id", quest.get("title", "")))
		var title: String = str(quest.get("title", ""))
		var stages: Array = quest.get("stages", [])
		for i: int in stages.size():
			var stage: Dictionary = stages[i]
			var row_id: StringName = StringName("%s_%d" % [quest_id, i])
			seen[row_id] = true
			var row: QuestStageRow = _rows.get(row_id)
			if row == null:
				row = QuestStageRow.new()
				_rows[row_id] = row
				_list.add_child(row)
				cascade.append(row)
			var done: bool = bool(stage.get("done", false))
			row.setup("%s — %s" % [title, str(stage.get("text", ""))], done)
			if done:
				row.mark_done()
	for row_id: StringName in _rows.keys():
		if not seen.has(row_id):
			_rows[row_id].queue_free()
			_rows.erase(row_id)
	_empty.visible = quests.is_empty()
	if not cascade.is_empty():
		UITweenLibrary.stagger_cascade(cascade, Vector2(float(UIDesignTokens.S24), 0.0))
