class_name StatusPanel
extends Control
## ============================================================================
## STATUS PANEL — постоянный HUD: кольцо температуры + тонкая выносливость.
## Выносливость прячется при полной: HUD не занимает экран без нужды.
## Все значения — по сигналам, ни одного счётчика в _process.
## ============================================================================

var _ring: TemperatureRing = null
var _stamina: ColorRect = null
var _stamina_fill: ColorRect = null
var _stamina_visible: bool = true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UIDesignTokens.S8)
	add_child(column)
	_ring = TemperatureRing.new()
	column.add_child(_ring)
	var caption := Label.new()
	caption.text = HUDText.t(&"hud.temperature")
	caption.add_theme_font_override("font", UIDesignTokens.new().font_for(&"micro"))
	caption.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"micro"))
	caption.add_theme_color_override("font_color", UIDesignTokens.TEXT_SECONDARY)
	column.add_child(caption)
	_stamina = ColorRect.new()
	_stamina.custom_minimum_size = Vector2(UIDesignTokens.RING_SIZE, UIDesignTokens.STAMINA_HEIGHT)
	_stamina.color = Color(UIDesignTokens.TEXT_DISABLED, 0.3)
	column.add_child(_stamina)
	_stamina_fill = ColorRect.new()
	_stamina_fill.color = UIDesignTokens.ACCENT_ICE
	_stamina_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stamina.add_child(_stamina_fill)
	HUDDataBridge.stamina_changed.connect(_on_stamina)
	_on_stamina(HUDDataBridge.stamina01)

func _on_stamina(value01: float) -> void:
	_stamina_fill.anchor_right = value01
	var should_show: bool = value01 < 0.999
	if should_show != _stamina_visible:
		_stamina_visible = should_show
		if should_show:
			_stamina.visible = true
			UITweenLibrary.slide_in_fade(_stamina, Vector2(-float(UIDesignTokens.S16), 0.0), UIDesignTokens.DUR_FAST)
		else:
			UITweenLibrary.slide_out_fade(_stamina, Vector2(-float(UIDesignTokens.S16), 0.0), UIDesignTokens.DUR_FAST)

func set_frost(value: float) -> void:
	_ring.set_frost(value)

func set_ui_time(time_value: float) -> void:
	_ring.set_ui_time(time_value)
