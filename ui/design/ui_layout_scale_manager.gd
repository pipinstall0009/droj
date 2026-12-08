extends Node
## ============================================================================
## UI SCALE MANAGER — автолоад: масштаб HUD из настроек.
## Персист в user://ui_settings.cfg, пресеты 0.85 / 1.0 / 1.15 / 1.3.
## ============================================================================

signal scale_changed(value: float)

const SETTINGS_PATH: String = "user://ui_settings.cfg"
const SECTION: String = "hud"
const KEY: String = "scale"
const PRESETS: Array[float] = [0.85, 1.0, 1.15, 1.3]
const DEFAULT_INDEX: int = 1

var scale_value: float = 1.0

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		scale_value = clampf(float(cfg.get_value(SECTION, KEY, 1.0)), PRESETS[0], PRESETS[-1])
	else:
		scale_value = PRESETS[DEFAULT_INDEX]

func set_scale_value(value: float) -> void:
	scale_value = clampf(value, PRESETS[0], PRESETS[-1])
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SECTION, KEY, scale_value)
	cfg.save(SETTINGS_PATH)
	scale_changed.emit(scale_value)

func cycle_preset() -> void:
	var idx: int = PRESETS.find(scale_value)
	set_scale_value(PRESETS[(idx + 1) % PRESETS.size()])
