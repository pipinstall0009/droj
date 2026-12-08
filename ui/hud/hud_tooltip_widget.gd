class_name HUDTooltip
extends PanelContainer
## ============================================================================
## HUD TOOLTIP — подсказка с задержкой 150 мс (токен).
## Тень из темы, без blur (бюджет размытия), прижимается к краям экрана.
## ============================================================================

const MAX_WIDTH: float = 280.0
const OFFSET: Vector2 = Vector2(float(UIDesignTokens.S16), float(UIDesignTokens.S16))

var _label: Label = null
var _delay_tween: Tween = null
var _pending_text: String = ""
var _pending_pos: Vector2 = Vector2.ZERO

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(MAX_WIDTH, 0.0)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(MAX_WIDTH - float(UIDesignTokens.S32), 0.0)
	_label.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"caption"))
	add_child(_label)

func show_delayed(text: String, at: Vector2) -> void:
	_pending_text = text
	_pending_pos = at
	if _delay_tween != null and _delay_tween.is_valid():
		_delay_tween.kill()
	_delay_tween = create_tween()
	_delay_tween.set_ignore_time_scale(true)
	_delay_tween.tween_interval(UIDesignTokens.TOOLTIP_DELAY)
	_delay_tween.tween_callback(_show_now)

func hide_tooltip() -> void:
	if _delay_tween != null and _delay_tween.is_valid():
		_delay_tween.kill()
	if visible:
		UITweenLibrary.slide_out_fade(self, Vector2(0.0, float(UIDesignTokens.S8)))

func _show_now() -> void:
	_label.text = _pending_text
	visible = true
	modulate.a = 1.0
	global_position = _pending_pos + OFFSET
	call_deferred("_clamp")
	UITweenLibrary.slide_in_fade(self, Vector2(0.0, float(UIDesignTokens.S8)), UIDesignTokens.DUR_FAST)

func _clamp() -> void:
	var view: Vector2 = get_viewport_rect().size
	global_position = Vector2(
		clampf(global_position.x, 0.0, maxf(0.0, view.x - size.x)),
		clampf(global_position.y, 0.0, maxf(0.0, view.y - size.y)))
