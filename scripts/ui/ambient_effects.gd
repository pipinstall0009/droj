class_name AmbientEffects
extends Node2D
## ============================================================================
## AMBIENT EFFECTS — легкая анимация фона меню:
## мерцание заголовка («морозное дыхание»), виньетка, дрейф тумана.
## ============================================================================

const BREATH_DURATION := 3.0
const BREATH_MIN_ALPHA := 0.85
const BREATH_MAX_ALPHA := 1.0
const FOG_DRIFT_SPEED := 0.15
const FOG_ALPHA := 0.25

@onready var vignette: TextureRect = $Vignette
@onready var fog: TextureRect = $Fog
@onready var snowfall: ColorRect = $Snowfall

var _breath_tween: Tween = null
var _fog_tween: Tween = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_title_breath()
	_start_fog_drift()
	_setup_snowfall()

func _setup_snowfall() -> void:
	# SnowfallShader применяется через материал ColorRect.
	var shader := preload("res://shaders/snowfall.gdshader")
	var material := ShaderMaterial.new()
	material.shader = shader
	snowfall.material = material
	# TODO: [WINTER] — подставить реальные текстурные материалы для тумана и виньетки.
	if snowfall.is_inside_tree():
		pass

func _start_title_breath() -> void:
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
	_breath_tween = create_tween().set_loops()
	_breath_tween.tween_property(vignette, "modulate:a", BREATH_MIN_ALPHA, BREATH_DURATION * 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath_tween.tween_property(vignette, "modulate:a", BREATH_MAX_ALPHA, BREATH_DURATION * 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _start_fog_drift() -> void:
	if _fog_tween != null and _fog_tween.is_valid():
		_fog_tween.kill()
	_fog_tween = create_tween().set_loops()
	_fog_tween.tween_property(fog, "offset:left", 0.0, 60.0) \
		.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	_fog_tween.tween_property(fog, "offset:left", -60.0, 60.0) \
		.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)

func set_fog_alpha(alpha: float) -> void:
	if fog != null:
		fog.modulate.a = clampf(alpha, 0.0, 1.0)

func set_vignette_alpha(alpha: float) -> void:
	if vignette != null:
		vignette.modulate.a = clampf(alpha, 0.0, 1.0)

func _exit_tree() -> void:
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
	if _fog_tween != null and _fog_tween.is_valid():
		_fog_tween.kill()