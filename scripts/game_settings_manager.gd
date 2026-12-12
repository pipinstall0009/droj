extends Node
## ============================================================================
## SETTINGS MANAGER — тонкий сервис-менеджер (Autoload).
##
## Хранит единственный экземпляр _data: SettingsData как единый источник правды.
## Отвечает за:
##   • применение настроек к API движка (AudioServer, DisplayServer, InputMap)
##   • атомарное сохранение (tmp → bak → rename с откатом)
##   • проксирование свойств для обратной совместимости с UI
##
## Специально НЕ здесь: пресеты постобработки (SSAO/Glow/SSR живут в кодовых
## WorldEnvironment каждой сцены) и локализация (весь текст RU в коде).
## ============================================================================

signal settings_applied

const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_TMP_PATH: String = "user://settings.cfg.tmp"
const SETTINGS_BAK_PATH: String = "user://settings.cfg.bak"

const BUS_MASTER: String = "Master"
const BUS_MUSIC: String = "Music"
const BUS_SFX: String = "SFX"

## Пресеты качества мира (единая таблица). Сцена читает их при загрузке:
## дальность генерации/туман, радиус чанков, тени массовки, снег, MSAA.
const QUALITY_PRESETS: Dictionary = {
	&"low": {
		"view_distance": 112.0,
		"spawn_radius": 1,
		"msaa": 1,
		"mass_shadows": false,
		"ssao": false,
		"snow": 450,
		"shadow_distance": 50.0,
	},
	&"medium": {
		"view_distance": 168.0,
		"spawn_radius": 2,
		"msaa": 2,
		"mass_shadows": true,
		"ssao": true,
		"snow": 900,
		"shadow_distance": 80.0,
	},
	&"high": {
		"view_distance": 224.0,
		"spawn_radius": 2,
		"msaa": 2,
		"mass_shadows": true,
		"ssao": true,
		"snow": 1200,
		"shadow_distance": 100.0,
	},
}

## Единственный источник правды — экземпляр SettingsData.
var _data: SettingsData


# ------------------------------------------------------------------ инициализация

func _ready() -> void:
	_data = SettingsData.new()
	_load_settings()
	_apply_all()


# ------------------------------------------------------------------ доступ к данным

## Получить экземпляр данных (для чтения UI).
func get_data() -> SettingsData:
	return _data


# ------------------------------------------------------------------ публичные геттеры
## Проксирование свойств для обратной совместимости с UI.
## settings_overlay.gd и settings_menu.gd обращаются к SettingsManager.fullscreen
## и т.д. напрямую — эти геттеры обеспечивают совместимость.

func get_fullscreen() -> bool:
	return _data.fullscreen

func get_vsync() -> bool:
	return _data.vsync

func get_quality() -> String:
	return String(_data.quality)

func get_volume_master() -> float:
	return _data.master_volume

func get_volume_music() -> float:
	return _data.music_volume

func get_volume_sfx() -> float:
	return _data.sfx_volume

func get_keybinds() -> Dictionary:
	return _data.keybinds

func get_camera_shake_enabled() -> bool:
	return _data.camera_shake_enabled

func get_hud_scale() -> float:
	return _data.hud_scale

func get_hud_opacity() -> float:
	return _data.hud_opacity

func get_reduce_motion() -> bool:
	return _data.reduce_motion

func get_subtitle_size() -> int:
	return _data.subtitle_size

func get_colorblind_mode() -> String:
	return String(_data.colorblind_mode)


# ------------------------------------------------------------------ публичный API (Getters)

## Имя клавиши действия: кастомный биндинг, затем клавиатура из InputMap,
## затем мышь. «Атака» по умолчанию — ЛКМ, и пустая строка «—» в настройках
## выглядела бы как незаданное действие.
func get_key_name(action: String) -> String:
	if _data.keybinds.has(action):
		return OS.get_keycode_string(int(_data.keybinds[action]))

	var mouse_name: String = ""
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_event: InputEventKey = event as InputEventKey
			if key_event.physical_keycode != 0:
				return OS.get_keycode_string(key_event.physical_keycode)
		elif event is InputEventMouseButton and mouse_name.is_empty():
			mouse_name = _mouse_button_name((event as InputEventMouseButton).button_index)

	if not mouse_name.is_empty():
		return mouse_name
	return "\u2014"  # длинное тире


## Действие, уже занятое этой клавишей (кроме самого action). Пустая строка —
## конфликта нет. Нужно для предупреждения в настройках: две атаки на одну
## клавишу иначе молча ломают управление.
func find_key_conflict(action: String, keycode: int) -> String:
	for other: Variant in InputMap.get_actions():
		var other_action: String = str(other)
		if other_action == action:
			continue
		if _data.keybinds.has(other_action) and int(_data.keybinds[other_action]) == keycode:
			return other_action
		for event: InputEvent in InputMap.action_get_events(other_action):
			if event is InputEventKey and (event as InputEventKey).physical_keycode == keycode:
				return other_action
	return ""


## Профиль текущего пресета (или medium, если запись битая).
func get_quality_profile() -> Dictionary:
	return QUALITY_PRESETS.get(_data.quality, QUALITY_PRESETS[&"medium"])


# ------------------------------------------------------------------ публичный API (Setters)

func set_fullscreen(enabled: bool) -> void:
	_data.fullscreen = enabled
	_apply_window()
	_save_settings_atomic()
	settings_applied.emit()


func set_vsync(enabled: bool) -> void:
	_data.vsync = enabled
	_apply_vsync()
	_save_settings_atomic()
	settings_applied.emit()


func set_volume(bus: String, percent: float) -> void:
	var clamped: float = clampf(percent, 0.0, 100.0)
	match bus:
		BUS_MASTER:
			_data.master_volume = clamped
		BUS_MUSIC:
			_data.music_volume = clamped
		BUS_SFX:
			_data.sfx_volume = clamped
		_:
			return
	_apply_volumes()
	_save_settings_atomic()
	settings_applied.emit()


## Accessibility (XAG 117): включить/выключить тряску камеры.
func set_camera_shake(enabled: bool) -> void:
	_data.camera_shake_enabled = enabled
	_save_settings_atomic()
	settings_applied.emit()


## Доступность HUD (XAG 117): масштаб, прозрачность, reduced motion, субтитры.
func set_hud_scale(value: float) -> void:
	_data.hud_scale = clampf(value, 0.5, 2.0)
	_save_settings_atomic()
	settings_applied.emit()


func set_hud_opacity(value: float) -> void:
	_data.hud_opacity = clampf(value, 0.2, 1.0)
	_save_settings_atomic()
	settings_applied.emit()


func set_reduce_motion(value: bool) -> void:
	_data.reduce_motion = value
	_save_settings_atomic()
	settings_applied.emit()


func set_subtitle_size(value: int) -> void:
	_data.subtitle_size = clampi(value, 12, 48)
	_save_settings_atomic()
	settings_applied.emit()


func set_colorblind_mode(mode: String) -> void:
	_data.colorblind_mode = StringName(mode)
	_save_settings_atomic()
	settings_applied.emit()


## Перебиндить действие на клавишу (physical_keycode). Мышиные биндинги
## действия не трогаются.
func set_keybinding(action: String, keycode: int) -> void:
	if not InputMap.has_action(action):
		return
	_data.keybinds[action] = keycode
	_apply_keybind(action)
	_save_settings_atomic()
	settings_applied.emit()


## Сменить пресет качества. MSAA применяется сразу к текущему вьюпорту,
## дальность/туман/снег — при следующей загрузке мира (их читает сцена).
func set_quality(preset: String) -> void:
	if not preset in ["low", "medium", "high"]:
		return
	_data.quality = StringName(preset)
	_apply_quality()
	_save_settings_atomic()
	settings_applied.emit()


func reset_to_defaults() -> void:
	_data = SettingsData.new()  # сброс к дефолтным значениям Resource
	InputMap.load_from_project_settings()  # сброс InputMap к проектным значениям
	_apply_all()
	_save_settings_atomic()
	settings_applied.emit()


# ------------------------------------------------------------------ применение к движку

func _apply_all() -> void:
	_apply_window()
	_apply_vsync()
	_apply_volumes()
	_apply_keybinds()
	_apply_quality()
	settings_applied.emit()


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode: int = DisplayServer.WINDOW_MODE_FULLSCREEN if _data.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func _apply_vsync() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vsync_mode: int = DisplayServer.VSYNC_ENABLED if _data.vsync else DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(vsync_mode)


func _apply_volumes() -> void:
	_set_bus_volume(BUS_MASTER, _data.master_volume)
	_set_bus_volume(BUS_MUSIC, _data.music_volume)
	_set_bus_volume(BUS_SFX, _data.sfx_volume)


func _apply_quality() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.msaa_3d = int(get_quality_profile()["msaa"])
		vp.use_taa = false


func _apply_keybinds() -> void:
	for action: Variant in _data.keybinds:
		_apply_keybind(str(action))


func _apply_keybind(action: String) -> void:
	if not _data.keybinds.has(action) or not InputMap.has_action(action):
		return

	# Стираем только клавиатурные события: мышь (ПКМ у рывка) остаётся.
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)

	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = int(_data.keybinds[action])
	InputMap.action_add_event(action, key_event)


func _set_bus_volume(bus_name: String, percent: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus(AudioServer.get_bus_count())
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, bus_name)

	var db: float = -80.0 if percent <= 0.05 else linear_to_db(clampf(percent, 0.1, 100.0) / 100.0)
	AudioServer.set_bus_volume_db(idx, db)


func _mouse_button_name(button_index: int) -> String:
	match button_index:
		MOUSE_BUTTON_LEFT:
			return "ЛКМ"
		MOUSE_BUTTON_RIGHT:
			return "ПКМ"
		MOUSE_BUTTON_MIDDLE:
			return "СКМ"
		MOUSE_BUTTON_WHEEL_UP:
			return "Колесо \u2191"
		MOUSE_BUTTON_WHEEL_DOWN:
			return "Колесо \u2193"
		_:
			return "Мышь %d" % button_index


# ------------------------------------------------------------------ хранение (атомарная запись, п. 3 стандарта)

## Загрузка из multi-section ConfigFile (совместимость с существующими сохранениями).
func _load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return  # поля уже в дефолтах

	# Собираем все секции в один словарь для from_dict()
	var raw_data: Dictionary = {}

	for section: String in config.get_sections():
		for key: String in config.get_section_keys(section):
			raw_data[key] = config.get_value(section, key)

	_data.from_dict(raw_data)


## Атомарное сохранение: tmp → bak → rename с откатом при сбое.
## Формат: multi-section ConfigFile (совместимость с существующими сохранениями).
func _save_settings_atomic() -> void:
	var config: ConfigFile = ConfigFile.new()

	# Графика
	config.set_value("graphics", "fullscreen", _data.fullscreen)
	config.set_value("graphics", "vsync", _data.vsync)
	config.set_value("graphics", "quality", String(_data.quality))

	# Звук
	config.set_value("audio", "master", _data.master_volume)
	config.set_value("audio", "music", _data.music_volume)
	config.set_value("audio", "sfx", _data.sfx_volume)

	# Управление
	var binds_dict: Dictionary = {}
	for action: Variant in _data.keybinds:
		binds_dict[String(action)] = _data.keybinds[action]
	config.set_value("controls", "keybinds", binds_dict)

	# Доступность
	config.set_value("accessibility", "camera_shake", _data.camera_shake_enabled)
	config.set_value("accessibility", "hud_scale", _data.hud_scale)
	config.set_value("accessibility", "hud_opacity", _data.hud_opacity)
	config.set_value("accessibility", "reduce_motion", _data.reduce_motion)
	config.set_value("accessibility", "subtitle_size", _data.subtitle_size)
	config.set_value("accessibility", "colorblind_mode", String(_data.colorblind_mode))

	var err: Error = config.save(SETTINGS_TMP_PATH)
	if err != OK:
		push_error("SettingsManager: не удалось записать временный файл настроек. Ошибка: %d" % err)
		return

	# Атомарная замена: backup старого → rename нового
	if FileAccess.file_exists(SETTINGS_BAK_PATH):
		DirAccess.remove_absolute(SETTINGS_BAK_PATH)

	if FileAccess.file_exists(SETTINGS_PATH):
		err = DirAccess.rename_absolute(SETTINGS_PATH, SETTINGS_BAK_PATH)
		if err != OK:
			push_error("SettingsManager: не удалось создать бэкап настроек. Ошибка: %d" % err)
			DirAccess.remove_absolute(SETTINGS_TMP_PATH)
			return

	err = DirAccess.rename_absolute(SETTINGS_TMP_PATH, SETTINGS_PATH)
	if err != OK:
		push_error("SettingsManager: атомарное сохранение не удалось, выполняется откат. Ошибка: %d" % err)
		if FileAccess.file_exists(SETTINGS_BAK_PATH):
			DirAccess.rename_absolute(SETTINGS_BAK_PATH, SETTINGS_PATH)
		DirAccess.remove_absolute(SETTINGS_TMP_PATH)
