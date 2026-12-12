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

## Пресеты качества мира (единая таблица). Сцена читает их при загрузке:
## дальность генерации/туман, радиус чанков, тени массовки, снег, MSAA.
const QUALITY_PRESETS := {
	"low": {
		"view_distance": 112.0,
		"spawn_radius": 1,
		"msaa": 1,                 # Viewport.MSAA_2X
		"mass_shadows": false,
		"ssao": false,
		"snow": 450,
		"shadow_distance": 50.0,
	},
	"medium": {
		"view_distance": 168.0,
		"spawn_radius": 2,
		"msaa": 2,                 # Viewport.MSAA_4X
		"mass_shadows": true,
		"ssao": true,
		"snow": 900,
		"shadow_distance": 80.0,
	},
	"high": {
		"view_distance": 224.0,
		"spawn_radius": 2,
		"msaa": 2,
		"mass_shadows": true,
		"ssao": true,
		"snow": 1200,
		"shadow_distance": 100.0,
	},
}

signal settings_applied

var fullscreen: bool = false
var vsync: bool = true
var volume_master: float = 80.0   # проценты 0..100
var volume_music: float = 70.0
var volume_sfx: float = 85.0
var keybinds: Dictionary = {}     # action -> physical_keycode (int)
## Пресет качества мира: "low" | "medium" | "high".
var quality: String = "medium"
## Accessibility (XAG 117): переключатель тряски камеры для фоточувствительности.
var camera_shake_enabled: bool = true
## Доступность HUD (XAG 117): масштаб, прозрачность, reduced motion, субтитры.
var hud_scale: float = 1.0          # 0.8 … 1.5
var hud_opacity: float = 1.0        # 0.4 … 1.0
var reduce_motion: bool = false     # выключает дрожь/пульсацию HUD
var subtitle_size: int = 20         # 16 … 32
var colorblind_mode: String = "off" # off | deuter | prot | trit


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


## Accessibility (XAG 117): включить/выключить тряску камеры.
func set_camera_shake(enabled: bool) -> void:
	camera_shake_enabled = enabled
	save_settings()
	settings_applied.emit()


## Доступность HUD (XAG 117): масштаб, прозрачность, reduced motion, субтитры.
func set_hud_scale(value: float) -> void:
	hud_scale = clampf(value, 0.5, 2.0)
	save_settings()
	settings_applied.emit()


func set_hud_opacity(value: float) -> void:
	hud_opacity = clampf(value, 0.2, 1.0)
	save_settings()
	settings_applied.emit()


func set_reduce_motion(value: bool) -> void:
	reduce_motion = value
	save_settings()
	settings_applied.emit()


func set_subtitle_size(value: int) -> void:
	subtitle_size = clampi(value, 12, 48)
	save_settings()
	settings_applied.emit()


func set_colorblind_mode(mode: String) -> void:
	colorblind_mode = mode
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


## Имя клавиши действия: кастомный биндинг, затем клавиатура из InputMap,
## затем мышь. «Атака» по умолчанию — ЛКМ, и пустая строка «—» в настройках
## выглядела бы как незаданное действие.
func get_key_name(action: String) -> String:
	if keybinds.has(action):
		return OS.get_keycode_string(int(keybinds[action]))
	var mouse_name: String = ""
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			if key.physical_keycode != 0:
				return OS.get_keycode_string(key.physical_keycode)
		elif event is InputEventMouseButton and mouse_name.is_empty():
			mouse_name = _mouse_button_name((event as InputEventMouseButton).button_index)
	if not mouse_name.is_empty():
		return mouse_name
	return "—"


## Человекочитаемое имя кнопки мыши для строки перебинда.
func _mouse_button_name(button_index: int) -> String:
	match button_index:
		MOUSE_BUTTON_LEFT:
			return "ЛКМ"
		MOUSE_BUTTON_RIGHT:
			return "ПКМ"
		MOUSE_BUTTON_MIDDLE:
			return "СКМ"
		MOUSE_BUTTON_WHEEL_UP:
			return "Колесо ↑"
		MOUSE_BUTTON_WHEEL_DOWN:
			return "Колесо ↓"
		_:
			return "Мышь %d" % button_index


## Действие, уже занятое этой клавишей (кроме самого action). Пустая строка —
## конфликта нет. Нужно для предупреждения в настройках: две атаки на одну
## клавишу иначе молча ломают управление.
func find_key_conflict(action: String, keycode: int) -> String:
	for other in InputMap.get_actions():
		var other_action := str(other)
		if other_action == action:
			continue
		if keybinds.has(other_action) and int(keybinds[other_action]) == keycode:
			return other_action
		for event in InputMap.action_get_events(other_action):
			if event is InputEventKey and (event as InputEventKey).physical_keycode == keycode:
				return other_action
	return ""


## Сменить пресет качества. MSAA применяется сразу к текущему вьюпорту,
## дальность/туман/снег — при следующей загрузке мира (их читает сцена).
func set_quality(preset: String) -> void:
	if not QUALITY_PRESETS.has(preset):
		return
	quality = preset
	apply_quality()
	save_settings()
	settings_applied.emit()


## Профиль текущего пресета (или medium, если запись битая).
func get_quality_profile() -> Dictionary:
	return QUALITY_PRESETS.get(quality, QUALITY_PRESETS["medium"])


func reset_to_defaults() -> void:
	fullscreen = false
	vsync = true
	quality = "medium"
	volume_master = 80.0
	volume_music = 70.0
	volume_sfx = 85.0
	camera_shake_enabled = true
	hud_scale = 1.0
	hud_opacity = 1.0
	reduce_motion = false
	subtitle_size = 20
	colorblind_mode = "off"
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
	apply_quality()
	settings_applied.emit()


## MSAA/TAA — общие для всех сцен: настраиваем корневой вьюпорт.
## (Остальные параметры пресета сцена читает сама при загрузке.)
func apply_quality() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = int(get_quality_profile()["msaa"])
		vp.use_taa = false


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
	config.set_value("graphics", "quality", quality)
	config.set_value("audio", "master", volume_master)
	config.set_value("audio", "music", volume_music)
	config.set_value("audio", "sfx", volume_sfx)
	config.set_value("controls", "keybinds", keybinds)
	config.set_value("accessibility", "camera_shake", camera_shake_enabled)
	config.set_value("accessibility", "hud_scale", hud_scale)
	config.set_value("accessibility", "hud_opacity", hud_opacity)
	config.set_value("accessibility", "reduce_motion", reduce_motion)
	config.set_value("accessibility", "subtitle_size", subtitle_size)
	config.set_value("accessibility", "colorblind_mode", colorblind_mode)
	config.save(SETTINGS_PATH)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return  # поля уже в дефолтах
	fullscreen = bool(config.get_value("graphics", "fullscreen", false))
	vsync = bool(config.get_value("graphics", "vsync", true))
	quality = str(config.get_value("graphics", "quality", "medium"))
	if not QUALITY_PRESETS.has(quality):
		quality = "medium"
	volume_master = clampf(float(config.get_value("audio", "master", 80.0)), 0.0, 100.0)
	volume_music = clampf(float(config.get_value("audio", "music", 70.0)), 0.0, 100.0)
	volume_sfx = clampf(float(config.get_value("audio", "sfx", 85.0)), 0.0, 100.0)
	camera_shake_enabled = bool(config.get_value("accessibility", "camera_shake", true))
	hud_scale = clampf(float(config.get_value("accessibility", "hud_scale", 1.0)), 0.5, 2.0)
	hud_opacity = clampf(float(config.get_value("accessibility", "hud_opacity", 1.0)), 0.2, 1.0)
	reduce_motion = bool(config.get_value("accessibility", "reduce_motion", false))
	subtitle_size = clampi(int(config.get_value("accessibility", "subtitle_size", 20)), 12, 48)
	colorblind_mode = str(config.get_value("accessibility", "colorblind_mode", "off"))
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
