extends Node
## ============================================================================
## SETTINGS MANAGER — настройки окна, звука и управления.
## Хранение: user://settings.cfg (ConfigFile). Применение:
##   • окно/vsync — DisplayServer (в headless-прогонах пропускается);
##   • громкость — AudioServer по шинам Master/Music/SFX (шины создаются
##     здесь при необходимости; Audio3DManager подхватит существующие);
##   • управление — InputMap: перебивается только клавиатурный биндинг
##     действия, мышиные (ПКМ у рывка) сохраняются.
## Специально НЕ здесь: пресеты постобработки (SSAO/Glow/SSR живут в кодовых
## WorldEnvironment каждой сцены) и локализация (весь текст RU в коде).
## ============================================================================

const SETTINGS_PATH: String = "user://settings.cfg"
const BUS_MASTER: String = "Master"
const BUS_MUSIC: String = "Music"
const BUS_SFX: String = "SFX"

signal settings_applied

var fullscreen: bool = false
var vsync: bool = true
var volume_master: float = 80.0   # проценты 0..100
var volume_music: float = 70.0
var volume_sfx: float = 85.0
var keybinds: Dictionary = {}     # action -> physical_keycode (int)


func _ready() -> void:
	load_settings()
	apply_all()


# ------------------------------------------------------------------ публичный API

func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	apply_window()
	save_settings()
	settings_applied.emit()


func set_vsync(enabled: bool) -> void:
	vsync = enabled
	apply_vsync()
	save_settings()
	settings_applied.emit()


func set_volume(bus: String, percent: float) -> void:
	var clamped := clampf(percent, 0.0, 100.0)
	match bus:
		BUS_MASTER:
			volume_master = clamped
		BUS_MUSIC:
			volume_music = clamped
		BUS_SFX:
			volume_sfx = clamped
		_:
			return
	apply_volumes()
	save_settings()
	settings_applied.emit()


## Перебиндить действие на клавишу (physical_keycode). Мышиные биндинги
## действия не трогаются.
func set_keybinding(action: String, keycode: int) -> void:
	if not InputMap.has_action(action):
		return
	keybinds[action] = keycode
	apply_keybind(action)
	save_settings()
	settings_applied.emit()


## Имя клавиши действия: кастомный биндинг или текущий из InputMap.
func get_key_name(action: String) -> String:
	if keybinds.has(action):
		return OS.get_keycode_string(int(keybinds[action]))
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return OS.get_keycode_string((event as InputEventKey).physical_keycode)
	return "—"


func reset_to_defaults() -> void:
	fullscreen = false
	vsync = true
	volume_master = 80.0
	volume_music = 70.0
	volume_sfx = 85.0
	keybinds = {}
	# Возвращаем раскладку из проекта (InputMap на старте уже изменён).
	InputMap.load_from_project_settings()
	apply_all()
	save_settings()


func apply_all() -> void:
	apply_window()
	apply_vsync()
	apply_volumes()
	apply_keybinds()
	settings_applied.emit()


# ------------------------------------------------------------------ применение

func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func apply_vsync() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)


func apply_volumes() -> void:
	_set_bus_volume(BUS_MASTER, volume_master)
	_set_bus_volume(BUS_MUSIC, volume_music)
	_set_bus_volume(BUS_SFX, volume_sfx)


func apply_keybinds() -> void:
	for action in keybinds.keys():
		apply_keybind(str(action))


func apply_keybind(action: String) -> void:
	if not keybinds.has(action) or not InputMap.has_action(action):
		return
	# Стираем только клавиатурные события: мышь (ПКМ у рывка) остаётся.
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)
	var key := InputEventKey.new()
	key.physical_keycode = int(keybinds[action])
	InputMap.action_add_event(action, key)


# ------------------------------------------------------------------ хранение

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "fullscreen", fullscreen)
	config.set_value("graphics", "vsync", vsync)
	config.set_value("audio", "master", volume_master)
	config.set_value("audio", "music", volume_music)
	config.set_value("audio", "sfx", volume_sfx)
	config.set_value("controls", "keybinds", keybinds)
	config.save(SETTINGS_PATH)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return  # поля уже в дефолтах
	fullscreen = bool(config.get_value("graphics", "fullscreen", false))
	vsync = bool(config.get_value("graphics", "vsync", true))
	volume_master = clampf(float(config.get_value("audio", "master", 80.0)), 0.0, 100.0)
	volume_music = clampf(float(config.get_value("audio", "music", 70.0)), 0.0, 100.0)
	volume_sfx = clampf(float(config.get_value("audio", "sfx", 85.0)), 0.0, 100.0)
	var binds: Variant = config.get_value("controls", "keybinds", {})
	if binds is Dictionary:
		keybinds = binds


# ------------------------------------------------------------------ шины

## Шина громкости: создаётся при необходимости, чтобы слайдеры работали
## и в меню (Audio3DManager создаёт те же имена и не дублирует).
func _set_bus_volume(bus_name: String, percent: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus(AudioServer.get_bus_count())
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, bus_name)
	var db: float = -80.0 if percent <= 0.05 else linear_to_db(clampf(percent, 0.1, 100.0) / 100.0)
	AudioServer.set_bus_volume_db(idx, db)
