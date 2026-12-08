class_name UIIcon
extends Control
## ============================================================================
## UI ICON — иконка с состояниями normal/dimmed/critical (modulate по токенам).
## Появление scale 0.6 TRANS_BACK; критическая пульсация — шейдер, не Tween.
## Нет ассета → силуэт через _draw() (# TODO: [ICON]).
## ============================================================================

enum State { NORMAL, DIMMED, CRITICAL }

const PULSE_SHADER: Shader = preload("res://ui/shaders/pulse.gdshader")
const FALLBACK_STROKE: float = UIDesignTokens.LINE_MED

var icon_name: StringName = &""
var state: State = State.NORMAL
var _texture: Texture2D = null
var _pulse_mat: ShaderMaterial = null

func _ready() -> void:
	custom_minimum_size = Vector2(UIDesignTokens.ICON_SIZE, UIDesignTokens.ICON_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture = IconLibrary.get_icon(icon_name)
	if _texture != null:
		var rect := TextureRect.new()
		rect.texture = _texture
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rect)
	_apply_state()

func setup(name_value: StringName) -> void:
	icon_name = name_value
	if is_inside_tree():
		_texture = IconLibrary.get_icon(icon_name)
		queue_redraw()

func set_state(new_state: State) -> void:
	state = new_state
	_apply_state()

func appear() -> void:
	UITweenLibrary.scale_pop(self)

func _apply_state() -> void:
	match state:
		State.NORMAL:
			modulate = UIDesignTokens.ACCENT_ICE_BRIGHT
		State.DIMMED:
			modulate = UIDesignTokens.TEXT_DISABLED
		State.CRITICAL:
			modulate = UIDesignTokens.ACCENT_DANGER
	if state == State.CRITICAL:
		if _pulse_mat == null:
			_pulse_mat = ShaderMaterial.new()
			_pulse_mat.shader = PULSE_SHADER
			_pulse_mat.set_shader_parameter("mode", 0.0)
			_pulse_mat.set_shader_parameter("amount", 0.45)
		material = _pulse_mat
	else:
		material = null

## Силуэты-заглушки: узнаваемая форма, не серый квадрат.
func _draw() -> void:
	if _texture != null:
		return
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.36
	var col: Color = UIDesignTokens.ACCENT_ICE_BRIGHT
	match icon_name:
		&"thermometer":
			draw_line(c + Vector2(0, -r), c + Vector2(0, r * 0.4), col, FALLBACK_STROKE)
			draw_circle(c + Vector2(0, r * 0.6), r * 0.35, col)
		&"check":
			draw_polyline(PackedVector2Array([c + Vector2(-r, 0), c + Vector2(-r * 0.2, r * 0.7), c + Vector2(r, -r * 0.6)]), col, FALLBACK_STROKE)
		&"map":
			draw_rect(Rect2(c - Vector2(r, r * 0.7), Vector2(r * 2, r * 1.4)), col, false, FALLBACK_STROKE)
			draw_line(c + Vector2(-r * 0.3, -r * 0.7), c + Vector2(-r * 0.3, r * 0.7), col, FALLBACK_STROKE)
		&"quest":
			for i: int in 3:
				draw_line(c + Vector2(-r, -r * 0.6 + float(i) * r * 0.6), c + Vector2(r, -r * 0.6 + float(i) * r * 0.6), col, FALLBACK_STROKE)
		&"inventory":
			draw_rect(Rect2(c - Vector2(r * 0.8, r * 0.6), Vector2(r * 1.6, r * 1.4)), col, false, FALLBACK_STROKE)
			draw_arc(c + Vector2(0, -r * 0.6), r * 0.4, PI, TAU, 12, col, FALLBACK_STROKE)
		&"weight":
			draw_circle(c, r * 0.8, col)
		&"marker_camp", &"marker_danger", &"marker_poi":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)
		_:
			draw_arc(c, r, 0.0, TAU, 20, col, FALLBACK_STROKE)
