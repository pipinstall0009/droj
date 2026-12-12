extends Node
class_name TestFieldAPI

## ============================================================================
# TestFieldAPI — Глобальный шлюз к процедурной локации «Поле» (TestFieldLocation)
## ============================================================================
## Позволяет любому скрипту в проекте вызывать ключевые функции, получать
## статистику и подписываться на события локации, не держа жёстких ссылок на
## Node3D-экземпляр. Регистрируется в [autoload] проекта.
##
## Подключение:
#   TestFieldAPI.teleport_player_to_zone(TestFieldLocation.ZoneType.TEST_ARENA)
#   var stats := TestFieldAPI.get_location_stats()
#   TestFieldAPI.location_initialized.connect(_on_init)
## ============================================================================

# --- Сигналы (пробрасываются от активной локации) ---------------------------

signal location_registered(instance: Object)
signal location_unregistered()

signal location_initialized(total_instances: int, build_time_ms: float)
signal weather_changed(new_weather: int, previous_weather: int)
signal time_of_day_changed(hour: float, phase_name: String)
signal player_entered_zone(zone_type: int, zone_name: String)
signal player_surface_changed(surface_type: int)
signal interaction_triggered(target_name: String, details: String)
signal quality_changed(new_preset: int)
signal self_test_completed(passed: bool, report_lines: PackedStringArray)

# --- Состояние --------------------------------------------------------------

## Активный экземпляр локации (null, пока не зарегистрирована).
var location: TestFieldLocation = null
## Флаг готовности API.
var is_ready: bool = false setget _set_is_ready

# --- Жизненный цикл ---------------------------------------------------------

func _ready() -> void:
	# Defensive: шина всегда активна даже на паузе (если используется в дереве).
	process_mode = PROCESS_MODE_ALWAYS


## Регистрирует активный экземпляр TestFieldLocation (вызывается из _ready
#   самой локации). После этого все прокси-методы и сигналы становятся доступны.
func register_location(instance: TestFieldLocation) -> void:
	if instance == null:
		push_error("[TestFieldAPI] register_location: instance is null.")
		return
	location = instance
	is_ready = true
	_connect_signals()
	location_registered.emit(location)
	print("[TestFieldAPI] TestFieldLocation registered: ", instance.name)


## Отменяет регистрацию (вызывается из _exit_tree локации).
func unregister_location() -> void:
	_disconnect_signals()
	if location != null:
		location_unregistered.emit(location)
	location = null
	is_ready = false


func _set_is_ready(value: bool) -> void:
	is_ready = value
	if not value and location != null:
		location = null


func _connect_signals() -> void:
	if location == null:
		return
	location.location_initialized.connect(_on_location_initialized)
	location.weather_changed.connect(_on_weather_changed)
	location.time_of_day_changed.connect(_on_time_of_day_changed)
	location.player_entered_zone.connect(_on_player_entered_zone)
	location.player_surface_changed.connect(_on_player_surface_changed)
	location.interaction_triggered.connect(_on_interaction_triggered)
	location.quality_changed.connect(_on_quality_changed)
	location.self_test_completed.connect(_on_self_test_completed)


func _disconnect_signals() -> void:
	if location == null:
		return
	location.location_initialized.disconnect(_on_location_initialized)
	location.weather_changed.disconnect(_on_weather_changed)
	location.time_of_day_changed.disconnect(_on_time_of_day_changed)
	location.player_entered_zone.disconnect(_on_player_entered_zone)
	location.player_surface_changed.disconnect(_on_player_surface_changed)
	location.interaction_triggered.disconnect(_on_interaction_triggered)
	location.quality_changed.disconnect(_on_quality_changed)
	location.self_test_completed.disconnect(_on_self_test_completed)


# --- Публичное API (прокси к активной локации) ------------------------------

## Телепортировать игрока в зону (см. ZoneType).
func teleport_player_to_zone(zone: int) -> void:
	if _assert_ready():
		location.teleport_player_to_zone(zone)


## Сбросить тестовую арену (физика, объекты).
func reset_test_arena() -> void:
	if _assert_ready():
		location.reset_test_arena()


## Перегенерировать локацию с новым сидом.
func regenerate_with_seed(new_seed: int) -> void:
	if _assert_ready():
		location.regenerate_with_seed(new_seed)


## Запустить встроенную диагностику/self-test.
func run_diagnostics() -> void:
	if _assert_ready():
		location.run_diagnostics()


## Словарь статистики локации (seed, build_time, инстансы, зона, поверхность, погода).
func get_location_stats() -> Dictionary:
	if _assert_ready():
		return location.get_location_stats_dictionary()
	return {}


## Текущий час суток (0-24).
func get_time_hour() -> float:
	if _assert_ready():
		return location.get_time_hour()
	return 0.0


## Текущая погода (WeatherType).
func get_current_weather() -> int:
	if _assert_ready():
		return location.get_current_weather()
	return int(TestFieldLocation.WeatherType.CLEAR)


## Текущая зона (ZoneType).
func get_current_zone() -> int:
	if _assert_ready():
		return location.get_current_zone()
	return int(TestFieldLocation.ZoneType.CENTRAL_MEADOW)


## Текущая поверхность (SurfaceMaterialType).
func get_current_surface() -> int:
	if _assert_ready():
		return location.get_current_surface()
	return int(TestFieldLocation.SurfaceMaterialType.GRASS)


## Включить/выключить цикл времени суток.
func set_day_night_cycle(enabled: bool) -> void:
	if _assert_ready():
		location.set_day_night_cycle(enabled)


## Установить скорость цикла времени (часов в секунду).
func set_day_cycle_speed(hours_per_sec: float) -> void:
	if _assert_ready():
		location.set_day_cycle_speed(hours_per_sec)


## Установить пресет качества (QualityPreset).
func set_quality_preset(preset: int) -> void:
	if _assert_ready():
		location.quality_preset = TestFieldLocation.QualityPreset(preset)


## Имя зоны для отображения.
static func get_zone_display_name(z: int) -> String:
	return TestFieldLocation.get_zone_display_name(z)


## Имя поверхности для отображения.
static func get_surface_display_name(s: int) -> String:
	return TestFieldLocation.get_surface_display_name(s)


## Имя погоды для отображения.
static func get_weather_display_name(w: int) -> String:
	return TestFieldLocation.get_weather_display_name(w)


## Имя режима камеры для отображения.
static func get_camera_display_name(c: int) -> String:
	return TestFieldLocation.get_camera_display_name(c)


# --- Вспомогательное --------------------------------------------------------

func _assert_ready() -> bool:
	if not is_ready or location == null:
		push_warning("[TestFieldAPI] TestFieldLocation not registered yet. "
		             "Make sure the location scene is instanced and TestFieldAPI is in [autoload].")
		return false
	return true