class_name SubtitleLine
extends Control
## ============================================================================
## СТРОКА НАРРАТИВА. Сухой текст, без кавычек, 30 симв/с.
## Держится на экране по длине фразы, потом уходит без анимации-«фейерверка».
## Используется интро (intro_interact_shown) и репликами соседа.
## ============================================================================

const CHARS_PER_SECOND := 30.0
const HOLD_PER_CHAR := 0.045
const MIN_HOLD := 2.2

var _label: RichTextLabel
var _tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = RichTextLabel.new()
	_label.bbcode_enabled = false          # сухой текст, без разметки
	_label.fit_content = true
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.custom_minimum_size = Vector2(900, 0)
	add_child(_label)
	_label.visible_characters = 0
	_label.modulate.a = 1.0


func say(text: String) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_label.text = text
	_label.visible_characters = 0

	var type_time := float(text.length()) / CHARS_PER_SECOND
	var hold := maxf(MIN_HOLD, float(text.length()) * HOLD_PER_CHAR)

	_tween = create_tween()
	_tween.tween_property(_label, "visible_characters", text.length(), type_time)
	_tween.tween_interval(hold)
	_tween.tween_property(_label, "modulate:a", 0.0, 0.6)
	_tween.tween_callback(func():
		_label.text = ""
		_label.modulate.a = 1.0
	)


## Размер шрифта субтитров (доступность).
func set_subtitle_size(size: int) -> void:
	_label.add_theme_font_size_override("font_size", size)
	_label.custom_minimum_size = Vector2(maxf(900.0, float(size) * 15.0), 0)
