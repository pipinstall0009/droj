class_name InventorySlotWidget
extends Button
## ============================================================================
## INVENTORY SLOT — слот рюкзака.
## Frosted-рамка без blur (бюджет), нативный Drag&Drop, тултип по правилам.
## Данные — через мост: слот не знает, откуда берутся предметы.
## ============================================================================

const FROSTED_SHADER: Shader = preload("res://ui/shaders/frosted_panel.gdshader")

signal tooltip_requested(text: String, at: Vector2)
signal tooltip_dismissed

var index: int = -1
var _bg: ColorRect = null
var _icon: TextureRect = null
var _fallback: Label = null
var _count: Label = null
var _mat: ShaderMaterial = null

func _ready() -> void:
	custom_minimum_size = Vector2(UIDesignTokens.SLOT_SIZE, UIDesignTokens.SLOT_SIZE)
	flat = true
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = FROSTED_SHADER
	_mat.set_shader_parameter("tint", UIDesignTokens.BG_PANEL)
	_mat.set_shader_parameter("edge_color", UIDesignTokens.EDGE_ICE)
	_mat.set_shader_parameter("frost_tint", UIDesignTokens.FROST_TINT)
	_mat.set_shader_parameter("blur_strength", 0.0)
	_mat.set_shader_parameter("corner_radius_px", float(UIDesignTokens.R_MED))
	_mat.set_shader_parameter("edge_width_px", UIDesignTokens.LINE_THIN)
	_mat.set_shader_parameter("panel_size", Vector2(UIDesignTokens.SLOT_SIZE, UIDesignTokens.SLOT_SIZE))
	_bg.material = _mat
	add_child(_bg)
	_icon = TextureRect.new()
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_fallback = Label.new()
	_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fallback.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"title"))
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fallback)
	_count = Label.new()
	_count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_count.offset_left = -float(UIDesignTokens.S24)
	_count.offset_top = -float(UIDesignTokens.S24)
	_count.add_theme_font_size_override("font_size", UIDesignTokens.new().font_size(&"micro"))
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)
	mouse_entered.connect(_on_hover)
	mouse_exited.connect(func() -> void: tooltip_dismissed.emit())
	focus_entered.connect(_on_hover)
	focus_exited.connect(func() -> void: tooltip_dismissed.emit())
	pressed.connect(func() -> void: UITweenLibrary.spring_press(self))

func set_frost(value: float) -> void:
	_mat.set_shader_parameter("frost_intensity", value)

func set_ui_time(time_value: float) -> void:
	_mat.set_shader_parameter("ui_time", time_value)

## Слот пуст: в проекте нет InventoryManager, поэтому содержимое задаётся
## снаружи через set_item (мост/геймплей), а не читается из синглтона.
func set_item(display_name: String, icon: Texture2D, count: int) -> void:
	var has_item: bool = not display_name.is_empty()
	_icon.visible = has_item and icon != null
	_icon.texture = icon if has_item else null
	_fallback.visible = has_item and icon == null
	_fallback.text = display_name.substr(0, 1).to_upper() if has_item else ""
	_count.visible = has_item and count > 1
	_count.text = str(count) if has_item else ""
	set_meta(&"item_name", display_name)

func _on_hover() -> void:
	var item_name: String = str(get_meta(&"item_name", ""))
	if not item_name.is_empty():
		tooltip_requested.emit(item_name, global_position + Vector2(size.x, 0.0))
