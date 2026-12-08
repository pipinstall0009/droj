class_name InteractionPrompt
extends Control
## ============================================================================
## INTERACTION PROMPT — «[E] Открыть»: капсула клавиши + текст, slide+fade.
## Данные только из HUDDataBridge: UI не знает, кто и что предлагает.
## ============================================================================

const FROSTED_SHADER: Shader = preload("res://ui/shaders/frosted_panel.gdshader")

var _bg: ColorRect = null
var _capsule: KeyCapsule = null
var _label: Label = null
var _shown: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(UIDesignTokens.S48 * 4, UIDesignTokens.S48)
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = FROSTED_SHADER
	mat.set_shader_parameter("tint", UIDesignTokens.BG_PANEL)
	mat.set_shader_parameter("edge_color", UIDesignTokens.EDGE_ICE)
	mat.set_shader_parameter("frost_tint", UIDesignTokens.FROST_TINT)
	mat.set_shader_parameter("corner_radius_px", float(UIDesignTokens.R_MED))
	mat.set_shader_parameter("edge_width_px", UIDesignTokens.LINE_THIN)
	_bg.material = mat
	add_child(_bg)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	row.add_theme_constant_override("separation", UIDesignTokens.S12)
	add_child(row)
	_capsule = KeyCapsule.new()
	row.add_child(_capsule)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"body"))
	row.add_child(_label)
	visible = false
	resized.connect(func() -> void:
		if _bg.material is ShaderMaterial:
			(_bg.material as ShaderMaterial).set_shader_parameter("panel_size", size))
	HUDDataBridge.interaction_changed.connect(_on_interaction)

func set_frost(value: float) -> void:
	if _bg.material is ShaderMaterial:
		(_bg.material as ShaderMaterial).set_shader_parameter("frost_intensity", value)

func set_ui_time(time_value: float) -> void:
	if _bg.material is ShaderMaterial:
		(_bg.material as ShaderMaterial).set_shader_parameter("ui_time", time_value)

func _on_interaction(data: Dictionary) -> void:
	var should_show: bool = bool(data.get("visible", false))
	_capsule.set_key(str(data.get("key", "E")))
	_label.text = HUDText.t(StringName(data.get("text_key", &"hud.interact.open")))
	if should_show and not _shown:
		_shown = true
		visible = true
		UITweenLibrary.slide_in_fade(self, Vector2(0.0, float(UIDesignTokens.S24)))
	elif not should_show and _shown:
		_shown = false
		UITweenLibrary.slide_out_fade(self, Vector2(0.0, float(UIDesignTokens.S24)))
