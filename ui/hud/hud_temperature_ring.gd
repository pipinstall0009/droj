class_name TemperatureRing
extends Control
## ============================================================================
## TEMPERATURE RING — кольцо температуры.
## Значение приходит только сигналом моста, иней — uniform шейдера.
## ============================================================================

const RING_SHADER: Shader = preload("res://ui/shaders/temperature_ring.gdshader")

var _ring: ColorRect = null
var _value_label: Label = null
var _mat: ShaderMaterial = null

func _ready() -> void:
	custom_minimum_size = Vector2(UIDesignTokens.RING_SIZE, UIDesignTokens.RING_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring = ColorRect.new()
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = RING_SHADER
	_mat.set_shader_parameter("ring_color", UIDesignTokens.ACCENT_ICE)
	_mat.set_shader_parameter("ring_bg_color", Color(UIDesignTokens.TEXT_DISABLED, 0.3))
	_mat.set_shader_parameter("frost_tint", UIDesignTokens.FROST_TINT)
	_mat.set_shader_parameter("danger_color", UIDesignTokens.ACCENT_DANGER)
	_mat.set_shader_parameter("thickness_px", UIDesignTokens.LINE_MED * 3.0)
	_mat.set_shader_parameter("size_px", float(UIDesignTokens.RING_SIZE))
	_ring.material = _mat
	add_child(_ring)
	_value_label = Label.new()
	_value_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value_label.add_theme_font_override("font", UIDesignTokens.new().font_for(&"title"))
	_value_label.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"title"))
	add_child(_value_label)
	HUDDataBridge.temperature_changed.connect(_on_temperature)
	_on_temperature(HUDDataBridge.temperature01)

func _on_temperature(value01: float) -> void:
	_mat.set_shader_parameter("fill01", value01)
	var critical: bool = value01 < HUDDataBridge.CRITICAL_THRESHOLD
	_mat.set_shader_parameter("critical", 1.0 if critical else 0.0)
	_value_label.text = "%d%%" % int(value01 * 100.0)
	_value_label.add_theme_color_override("font_color",
		UIDesignTokens.ACCENT_DANGER if critical else UIDesignTokens.TEXT_PRIMARY)

func set_frost(value: float) -> void:
	_mat.set_shader_parameter("frost_intensity", value)

func set_ui_time(time_value: float) -> void:
	_mat.set_shader_parameter("ui_time", time_value)
