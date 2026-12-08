class_name HUDPanel
extends Control
## ============================================================================
## HUD PANEL — базовая панель HUD.
## Frosted-подложка (SDF-шейдер, без NinePatch), въезд/выезд в сторону,
## подписка на иней через set_frost(). Инстанс создаётся один раз HUDManager'ом.
## ============================================================================

const FROSTED_SHADER: Shader = preload("res://ui/shaders/frosted_panel.gdshader")
const CONTENT_MARGIN: int = UIDesignTokens.S24

var tokens: UIDesignTokens = null
var panel_id: int = -1
var is_open: bool = false
var blur_enabled: bool = true

var _frost_bg: ColorRect = null
var _content: MarginContainer = null
var _frost_value: float = 0.0

func setup(t: UIDesignTokens, id: int) -> void:
	tokens = t
	panel_id = id
	mouse_filter = Control.MOUSE_FILTER_STOP
	_frost_bg = ColorRect.new()
	_frost_bg.name = "FrostBG"
	_frost_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frost_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = FROSTED_SHADER
	_frost_bg.material = mat
	add_child(_frost_bg)
	_content = MarginContainer.new()
	_content.name = "Content"
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for margin: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		_content.add_theme_constant_override(margin, CONTENT_MARGIN)
	add_child(_content)
	resized.connect(_sync_shader_size)
	visible = false
	_sync_shader_size()
	_apply_frost_uniforms()

func content() -> MarginContainer:
	return _content

func set_frost(value: float) -> void:
	_frost_value = value
	_apply_frost_uniforms()

func set_ui_time(time_value: float) -> void:
	if _frost_bg != null and _frost_bg.material is ShaderMaterial:
		(_frost_bg.material as ShaderMaterial).set_shader_parameter("ui_time", time_value)

func _apply_frost_uniforms() -> void:
	if _frost_bg == null or tokens == null:
		return
	var mat := _frost_bg.material as ShaderMaterial
	mat.set_shader_parameter("tint", UIDesignTokens.BG_PANEL)
	mat.set_shader_parameter("edge_color", UIDesignTokens.EDGE_ICE)
	mat.set_shader_parameter("frost_tint", UIDesignTokens.FROST_TINT)
	mat.set_shader_parameter("corner_radius_px", float(UIDesignTokens.R_LARGE))
	mat.set_shader_parameter("edge_width_px", UIDesignTokens.LINE_THIN)
	mat.set_shader_parameter("blur_strength", 1.0 if blur_enabled else 0.0)
	mat.set_shader_parameter("darkening", 0.35)
	mat.set_shader_parameter("frost_intensity", _frost_value)

func _sync_shader_size() -> void:
	if _frost_bg != null and _frost_bg.material is ShaderMaterial:
		(_frost_bg.material as ShaderMaterial).set_shader_parameter("panel_size", size)

## direction: -1 слева, +1 справа, 0 снизу.
func open(direction: int) -> void:
	is_open = true
	visible = true
	on_open()
	var offset := Vector2(float(direction) * float(UIDesignTokens.SLIDE_DISTANCE), 0.0)
	if direction == 0:
		offset = Vector2(0.0, float(UIDesignTokens.SLIDE_DISTANCE))
	UITweenLibrary.slide_in_fade(self, offset)

func close(direction: int) -> void:
	is_open = false
	on_close()
	var offset := Vector2(float(direction) * float(UIDesignTokens.SLIDE_DISTANCE), 0.0)
	UITweenLibrary.slide_out_fade(self, offset)

func on_open() -> void:
	pass

func on_close() -> void:
	UITweenLibrary.kill(self)
