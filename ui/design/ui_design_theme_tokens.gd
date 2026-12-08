class_name UIDesignTokens
extends Resource
## ============================================================================
## UI DESIGN TOKENS — единый источник стилей «тихий лёд».
## Тема HUD собирается кодом отсюда: ни одного hex-цвета и произвольного
## отступа в UI-скриптах. Контраст ключевых пар проверяется при build_theme().
## ============================================================================

# --- Палитра: слои
const BG_DEEP: Color = Color(0.024, 0.035, 0.055, 1.0)
const BG_PANEL: Color = Color(0.043, 0.063, 0.094, 0.72)
const BG_ELEVATED: Color = Color(0.078, 0.106, 0.149, 0.94)
# --- Палитра: текст
const TEXT_PRIMARY: Color = Color(0.910, 0.945, 0.973, 1.0)
const TEXT_SECONDARY: Color = Color(0.624, 0.706, 0.784, 1.0)
const TEXT_DISABLED: Color = Color(0.353, 0.420, 0.486, 1.0)
# --- Палитра: акценты и состояния
const ACCENT_ICE: Color = Color(0.545, 0.776, 0.898, 1.0)
const ACCENT_ICE_BRIGHT: Color = Color(0.741, 0.910, 0.992, 1.0)
const ACCENT_DANGER: Color = Color(0.878, 0.353, 0.306, 1.0)
const STATE_OK: Color = Color(0.553, 0.788, 0.624, 1.0)
const STATE_WARN: Color = Color(0.898, 0.722, 0.392, 1.0)
const EDGE_ICE: Color = Color(0.678, 0.851, 0.957, 0.55)
const FROST_TINT: Color = Color(0.812, 0.898, 0.976, 1.0)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.45)

# --- Типографика: множители базового кегля + трекинг
const FONT_BASE: int = 16
const TYPE_SCALE: Dictionary[StringName, float] = {
	&"display": 2.0, &"title": 1.5, &"body": 1.0, &"caption": 0.8125, &"micro": 0.6875,
}
const TYPE_TRACKING: Dictionary[StringName, int] = {
	&"display": 3, &"title": 2, &"body": 0, &"caption": 1, &"micro": 2,
}

# --- Spacing: только этот ряд
const S4: int = 4
const S8: int = 8
const S12: int = 12
const S16: int = 16
const S24: int = 24
const S32: int = 32
const S48: int = 48

# --- Радиусы / линии / длительности
const R_SMALL: int = 4
const R_MED: int = 8
const R_LARGE: int = 12
const LINE_THIN: float = 1.0
const LINE_MED: float = 2.0
const DUR_FAST: float = 0.12
const DUR_NORMAL: float = 0.24
const DUR_SLOW: float = 0.48
const DUR_STAGGER: float = 0.05
const TOOLTIP_DELAY: float = 0.15

# --- Размеры компонентов (кратны модулю 4)
const ICON_SIZE: int = 24
const RING_SIZE: int = 96
const SLOT_SIZE: int = 64
const COMPASS_WIDTH: int = 480
const COMPASS_HEIGHT: int = 32
const STAMINA_HEIGHT: int = 4
const WEIGHT_HEIGHT: int = 8
const PANEL_WIDTH: int = 720
const PANEL_HEIGHT: int = 520
const MAP_RENDER_SIZE: int = 1024
const FOG_RESOLUTION: int = 128
const SLIDE_DISTANCE: int = 48
const MIN_CONTRAST: float = 4.5

var _font_cache: Dictionary[StringName, FontVariation] = {}

func font_size(level: StringName) -> int:
	return int(round(float(FONT_BASE) * float(TYPE_SCALE.get(level, 1.0))))

## FontVariation с трекингом на уровень — кэшируется.
func font_for(level: StringName) -> FontVariation:
	if _font_cache.has(level):
		return _font_cache[level]
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.spacing_glyph = int(TYPE_TRACKING.get(level, 0))
	_font_cache[level] = fv
	return fv

func style_panel(bg: Color, radius: int, border: Color = Color.TRANSPARENT, border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.content_margin_left = S16
	sb.content_margin_right = S16
	sb.content_margin_top = S12
	sb.content_margin_bottom = S12
	sb.shadow_color = SHADOW
	sb.shadow_size = S8
	return sb

## Тема HUD собирается здесь, а не в инспекторе.
func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = font_for(&"body")
	theme.default_font_size = font_size(&"body")
	for type_name: StringName in [&"Label", &"Button", &"RichTextLabel"]:
		theme.set_font("font", type_name, font_for(&"body"))
		theme.set_font_size("font_size", type_name, font_size(&"body"))
	theme.set_color("font_color", "Label", TEXT_PRIMARY)
	theme.set_color("font_color", "Button", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "Button", ACCENT_ICE_BRIGHT)
	theme.set_color("font_pressed_color", "Button", ACCENT_ICE)
	theme.set_color("font_disabled_color", "Button", TEXT_DISABLED)
	theme.set_color("font_focus_color", "Button", ACCENT_ICE_BRIGHT)
	var btn_normal := style_panel(BG_ELEVATED, R_MED, EDGE_ICE, int(LINE_THIN))
	var btn_hover := style_panel(BG_ELEVATED.lightened(0.06), R_MED, ACCENT_ICE, int(LINE_THIN))
	var btn_pressed := style_panel(BG_DEEP, R_MED, ACCENT_ICE, int(LINE_MED))
	var btn_focus := style_panel(Color.TRANSPARENT, R_MED, ACCENT_ICE_BRIGHT, int(LINE_MED))
	var btn_disabled := style_panel(BG_PANEL, R_MED, Color.TRANSPARENT, 0)
	for pair: Array in [["normal", btn_normal], ["hover", btn_hover], ["pressed", btn_pressed],
			["focus", btn_focus], ["disabled", btn_disabled]]:
		theme.set_stylebox(pair[0], "Button", pair[1])
	theme.set_stylebox("panel", "PanelContainer", style_panel(BG_ELEVATED, R_LARGE, EDGE_ICE, int(LINE_THIN)))
	theme.set_stylebox("panel", "TooltipPanel", style_panel(BG_ELEVATED, R_MED, EDGE_ICE, int(LINE_THIN)))
	theme.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = BG_DEEP
	bar_bg.set_corner_radius_all(R_SMALL)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = ACCENT_ICE
	bar_fill.set_corner_radius_all(R_SMALL)
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	var scroll_bg := StyleBoxFlat.new()
	scroll_bg.bg_color = Color(BG_DEEP, 0.4)
	scroll_bg.set_corner_radius_all(R_SMALL)
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = EDGE_ICE
	grabber.set_corner_radius_all(R_SMALL)
	theme.set_stylebox("scroll", "VScrollBar", scroll_bg)
	theme.set_stylebox("grabber", "VScrollBar", grabber)
	theme.set_stylebox("grabber_highlight", "VScrollBar", grabber)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grabber)
	theme.set_constant("separation", "VBoxContainer", S8)
	theme.set_constant("separation", "HBoxContainer", S8)
	validate_contrast()
	return theme

## WCAG-проверка ключевых пар на композитном фоне панели.
func validate_contrast() -> void:
	var composited := BG_DEEP.lerp(Color(BG_PANEL.r, BG_PANEL.g, BG_PANEL.b), BG_PANEL.a)
	for pair: Array in [[TEXT_PRIMARY, "primary"], [TEXT_SECONDARY, "secondary"], [ACCENT_ICE, "ice"]]:
		var ratio: float = _contrast(pair[0], composited)
		if ratio < MIN_CONTRAST:
			push_warning("[Tokens] Контраст %s = %.2f < %.1f" % [pair[1], ratio, MIN_CONTRAST])

func _luminance(c: Color) -> float:
	var rgb := Vector3(c.r, c.g, c.b)
	var lin := Vector3(
		pow((rgb.x + 0.055) / 1.055, 2.4) if rgb.x > 0.04045 else rgb.x / 12.92,
		pow((rgb.y + 0.055) / 1.055, 2.4) if rgb.y > 0.04045 else rgb.y / 12.92,
		pow((rgb.z + 0.055) / 1.055, 2.4) if rgb.z > 0.04045 else rgb.z / 12.92)
	return 0.2126 * lin.x + 0.7152 * lin.y + 0.0722 * lin.z

func _contrast(a: Color, b: Color) -> float:
	var la: float = _luminance(a)
	var lb: float = _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)
