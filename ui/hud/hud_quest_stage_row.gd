class_name QuestStageRow
extends Control
## ============================================================================
## QUEST STAGE ROW — этап задания.
## Зачёркивание рисуется _draw и анимируется Tween по прогрессу (не polling).
## ============================================================================

var _label: Label = null
var _icon: UIIcon = null
var _strike: float = 0.0
var _done: bool = false

func _ready() -> void:
	custom_minimum_size = Vector2(0, UIDesignTokens.S32)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", UIDesignTokens.S12)
	add_child(row)
	_icon = UIIcon.new()
	_icon.icon_name = &"check"
	row.add_child(_icon)
	_label = Label.new()
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"body"))
	row.add_child(_label)

func setup(text: String, done: bool) -> void:
	_label.text = text
	_done = done
	_strike = 1.0 if done else 0.0
	_icon.set_state(UIIcon.State.NORMAL if done else UIIcon.State.DIMMED)
	_label.add_theme_color_override("font_color",
		UIDesignTokens.TEXT_DISABLED if done else UIDesignTokens.TEXT_PRIMARY)
	queue_redraw()

## Анимация зачёркивания при завершении этапа (сигнал, не polling).
func mark_done() -> void:
	if _done:
		return
	_done = true
	_icon.set_state(UIIcon.State.NORMAL)
	_icon.appear()
	_label.add_theme_color_override("font_color", UIDesignTokens.TEXT_DISABLED)
	var tw := UITweenLibrary.tween(self)
	tw.tween_method(func(v: float) -> void:
		_strike = v
		queue_redraw(), 0.0, 1.0, UIDesignTokens.DUR_SLOW)

func _draw() -> void:
	if _strike <= 0.0:
		return
	var y: float = size.y * 0.5
	var x0: float = float(UIDesignTokens.S48)
	var x1: float = x0 + (size.x - x0 - float(UIDesignTokens.S16)) * _strike
	draw_line(Vector2(x0, y), Vector2(x1, y), UIDesignTokens.ACCENT_ICE, UIDesignTokens.LINE_THIN)
