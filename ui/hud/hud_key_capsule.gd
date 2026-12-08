class_name KeyCapsule
extends Control
## ============================================================================
## KEY CAPSULE — клавиша-капсула: рисуется кодом (_draw), стиль из токенов.
## Ни одного внешнего ассета: рамка, заливка и буква — примитивы CanvasItem.
## ============================================================================

const PAD_H: int = UIDesignTokens.S8
const PAD_V: int = UIDesignTokens.S4
const MIN_WIDTH: int = UIDesignTokens.S32

var key_text: String = "E"
var _font: Font = null
var _font_size: int = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tokens := UIDesignTokens.new()
	_font = tokens.font_for(&"caption")
	_font_size = tokens.font_size(&"caption")
	custom_minimum_size = Vector2(MIN_WIDTH, UIDesignTokens.S24)

func set_key(value: String) -> void:
	key_text = value
	queue_redraw()

func _draw() -> void:
	if _font == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIDesignTokens.BG_ELEVATED
	sb.border_color = UIDesignTokens.EDGE_ICE
	sb.set_border_width_all(int(UIDesignTokens.LINE_THIN))
	sb.set_corner_radius_all(UIDesignTokens.R_MED)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var text_size: Vector2 = _font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size)
	draw_string(_font, Vector2((size.x - text_size.x) * 0.5, size.y * 0.5 + text_size.y * 0.3),
		key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, UIDesignTokens.ACCENT_ICE_BRIGHT)
