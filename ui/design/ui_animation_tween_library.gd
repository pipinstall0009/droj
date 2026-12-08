class_name UITweenLibrary
extends RefCounted
## ============================================================================
## UI TWEEN LIBRARY — библиотека переходов HUD.
## Один активный Tween на ноду (хранится в мете): 20 циклов открытия/закрытия
## без утечек. ignore_time_scale: UI живёт в реальном времени даже при slow-mo.
## ============================================================================

const META_TWEEN: StringName = &"ui_tween"
const SPRING_DAMPING: float = 6.0
const SPRING_FREQUENCY: float = 9.0
const PRESS_SCALE: float = 0.94
const POP_FROM: float = 0.6

static var _curves: Dictionary[StringName, Curve] = {}

static func _static_init() -> void:
	var slide := Curve.new()
	slide.add_point(Vector2(0.0, 0.0), 0.0, 3.0)
	slide.add_point(Vector2(1.0, 1.0), 0.0, 0.0)
	_curves[&"slide"] = slide
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(1.0, 1.0))
	_curves[&"fade"] = fade

## Инспекторные Curve-ресурсы подменяют запечённые.
static func set_curve(curve_name: StringName, curve: Curve) -> void:
	_curves[curve_name] = curve

static func kill(node: CanvasItem) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_meta(META_TWEEN):
		var old: Tween = node.get_meta(META_TWEEN)
		if old != null and old.is_valid():
			old.kill()
		node.remove_meta(META_TWEEN)

static func tween(node: CanvasItem) -> Tween:
	kill(node)
	var tw := node.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	node.set_meta(META_TWEEN, tw)
	return tw

static func slide_in_fade(node: Control, offset: Vector2, duration: float = UIDesignTokens.DUR_NORMAL) -> void:
	var target: Vector2 = node.position
	node.position = target + offset
	node.modulate.a = 0.0
	var curve: Curve = _curves[&"slide"]
	var tw := tween(node)
	tw.tween_method(func(t: float) -> void:
		node.position = (target + offset).lerp(target, curve.sample(t)), 0.0, 1.0, duration)
	tw.parallel().tween_property(node, "modulate:a", 1.0, duration * 0.7)

static func slide_out_fade(node: Control, offset: Vector2, duration: float = UIDesignTokens.DUR_FAST) -> void:
	var start: Vector2 = node.position
	var tw := tween(node)
	tw.tween_method(func(t: float) -> void:
		node.position = start.lerp(start + offset, t), 0.0, 1.0, duration)
	tw.parallel().tween_property(node, "modulate:a", 0.0, duration)
	tw.tween_callback(func() -> void: node.visible = false)

static func scale_pop(node: Control, duration: float = UIDesignTokens.DUR_NORMAL) -> void:
	node.pivot_offset = node.size * 0.5
	node.scale = Vector2.ONE * POP_FROM
	var tw := tween(node)
	tw.tween_property(node, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func stagger_cascade(nodes: Array, offset: Vector2) -> void:
	for i: int in nodes.size():
		var node: Control = nodes[i]
		if node == null or not is_instance_valid(node):
			continue
		var target: Vector2 = node.position
		node.position = target + offset
		node.modulate.a = 0.0
		var tw := tween(node)
		tw.tween_property(node, "position", target, UIDesignTokens.DUR_NORMAL) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(float(i) * UIDesignTokens.DUR_STAGGER)
		tw.parallel().tween_property(node, "modulate:a", 1.0, UIDesignTokens.DUR_NORMAL) \
			.set_delay(float(i) * UIDesignTokens.DUR_STAGGER)

## Ручная пружина: затухающий осциллятор, overshoot авторский (не TRANS_ELASTIC).
static func spring_press(node: Control) -> void:
	node.pivot_offset = node.size * 0.5
	var tw := tween(node)
	tw.tween_property(node, "scale", Vector2.ONE * PRESS_SCALE, UIDesignTokens.DUR_FAST * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void:
		var osc: float = exp(-SPRING_DAMPING * t) * cos(SPRING_FREQUENCY * t * PI)
		node.scale = Vector2.ONE * (1.0 - (1.0 - PRESS_SCALE) * osc), 0.0, 1.0, UIDesignTokens.DUR_NORMAL)

## Дыхание — шейдерное (time-based), не Tween-цикл: работает в паузе и slow-mo.
static func breathe(target: CanvasItem, pulse_shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = pulse_shader
	mat.set_shader_parameter("mode", 1.0)
	mat.set_shader_parameter("amount", 0.18)
	target.material = mat
	return mat
