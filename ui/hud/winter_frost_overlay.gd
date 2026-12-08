class_name FrostOverlay
extends Control
## ============================================================================
## FROST OVERLAY — полноэкранный иней + критический хрустальный звон.
## Иней — шейдер (единый язык с панелями), звон — синтезированная заглушка.
## ============================================================================

const OVERLAY_SHADER: Shader = preload("res://ui/shaders/frost_overlay.gdshader")
const CHIME_COOLDOWN: float = 6.0
const CHIME_RATE: int = 22050

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _chime: AudioStreamPlayer = null
var _chime_cooldown: float = 0.0
var _was_critical: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = OVERLAY_SHADER
	_mat.set_shader_parameter("frost_tint", UIDesignTokens.FROST_TINT)
	_rect.material = _mat
	add_child(_rect)
	_chime = AudioStreamPlayer.new()
	_chime.stream = _make_chime()
	add_child(_chime)

func set_intensity(value: float) -> void:
	_mat.set_shader_parameter("intensity", value)
	var critical: bool = value > 1.0 - HUDDataBridge.CRITICAL_THRESHOLD
	if critical and not _was_critical and _chime_cooldown <= 0.0:
		_chime.play() # TODO: [SOUND] заменить на ассет хрустального звона
		_chime_cooldown = CHIME_COOLDOWN
	_was_critical = critical

func set_ui_time(time_value: float) -> void:
	_mat.set_shader_parameter("ui_time", time_value)

func _process(delta: float) -> void:
	_chime_cooldown = maxf(0.0, _chime_cooldown - delta)

## Заглушка: два синусоидальных партиала с экспоненциальным затуханием.
func _make_chime() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(CHIME_RATE / 2)
	for i: int in samples.size():
		var t: float = float(i) / float(CHIME_RATE)
		samples[i] = (sin(TAU * 1568.0 * t) * 0.4 + sin(TAU * 2093.0 * t) * 0.25) * exp(-t * 7.0)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i: int in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = CHIME_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
