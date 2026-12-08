class_name SettingsData
extends Resource
## ============================================================================
## SETTINGS DATA — настройки игры, сохраняются в user://settings.cfg через ConfigFile.
## ============================================================================

var master_volume: float = 1.0
var music_volume: float = 0.8
var sfx_volume: float = 0.9
var fullscreen: bool = false
var vsync: bool = true

const SETTINGS_PATH := "user://settings.cfg"

## Сохранить настройки в файл.
func save() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "vsync", vsync)
	var err := config.save(SETTINGS_PATH)
	if err != OK:
		push_error("SettingsData: не удалось сохранить %s (ошибка %d)." % [SETTINGS_PATH, err])

## Загрузить настройки из файла. Если файла нет — используются значения по умолчанию.
func load() -> void:
	var config := ConfigFile.new()
	var err := config.load(SETTINGS_PATH)
	if err != OK:
		push_warning("SettingsData: файл %s не найден, используются значения по умолчанию." % SETTINGS_PATH)
		return
	master_volume = float(config.get_value("audio", "master_volume", 1.0))
	music_volume = float(config.get_value("audio", "music_volume", 0.8))
	sfx_volume = float(config.get_value("audio", "sfx_volume", 0.9))
	fullscreen = bool(config.get_value("video", "fullscreen", false))
	vsync = bool(config.get_value("video", "vsync", true))

## Применить настройки к движению (AudioServer, окно, VSync).
func apply() -> void:
	# Громкость через AudioServer.
	AudioServer.set_bus_volume_db(0, _linear_to_db(master_volume))
	# Полноэкранный режим.
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	)
	# VSync.
	Engine.time_scale = 1.0  # защита
	if vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

## Линейная громкость -> децибелы для AudioServer.
func _linear_to_db(linear: float) -> float:
	if linear <= 0.0:
		return -80.0
	return clampf(log(linear) * 20.0 / log(10.0), -80.0, 0.0)