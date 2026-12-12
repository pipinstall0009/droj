extends CanvasLayer
class_name FieldDebugHUD

## ============================================================================
# FieldDebugHUD — Отладочный HUD для процедурной локации «Поле»
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Показывает текущую зону,
## поверхность, погоду, время суток, статистику генерации.
## Зависимости: FieldEnums.
## ============================================================================

var show_hud: bool = true
var show_controls: bool = true
var _label: Label = null

func _init(parent: Node3D, world_data: FieldWorldData, post_material: ShaderMaterial,
		show_hud_param: bool, show_controls_param: bool, callbacks: Dictionary) -> void:
	show_hud = show_hud_param
	show_controls = show_controls_param


func _ready() -> void:
	_label = Label.new()
	_label.name = "FieldDebugLabel"
	_label.position = Vector2(16, 16)
	_label.autowrap = false
	add_child(_label)


func update_stats(zone: int, surface: int, weather: int, time_hour: float,
		grass_chunks: int, grass_inst: int, flower_inst: int, prop_inst: int) -> void:
	if not show_hud:
		_label.visible = false
		return
	_label.visible = true
	var zone_name: String = match_zone(zone)
	var surf_name: String = match_surface(surface)
	var weather_name: String = match_weather(weather)
	var phase: String = get_phase_name(time_hour)
	_label.text = "Зона: %s\nПоверхность: %s\nПогода: %s\nВремя: %s\n\nТрава: %d чанков, %d инстансов\nЦветы: %d\nПропы: %d" % [
		zone_name, surf_name, weather_name, phase,
		grass_chunks, grass_inst, flower_inst, prop_inst
	]


func toggle() -> void:
	show_hud = not show_hud


func match_zone(z: int) -> String:
	match z:
		FieldEnums.ZoneType.CENTRAL_MEADOW: return "Центральный луг"
		FieldEnums.ZoneType.POND_SHORE: return "Берег пруда"
		FieldEnums.ZoneType.ROCKY_RIDGE: return "Скальный хребет"
		FieldEnums.ZoneType.DIRT_PATH: return "Грунтовая дорога"
		FieldEnums.ZoneType.TEST_ARENA: return "Тестовая арена"
		FieldEnums.ZoneType.WIND_CORRIDOR: return "Коридор ветра"
		_: return "Неизвестно"


func match_surface(s: int) -> String:
	match s:
		FieldEnums.SurfaceMaterialType.GRASS: return "Трава"
		FieldEnums.SurfaceMaterialType.DIRT: return "Грунт"
		FieldEnums.SurfaceMaterialType.ROCK: return "Камень"
		FieldEnums.SurfaceMaterialType.WOOD: return "Дерево"
		FieldEnums.SurfaceMaterialType.SHALLOW_WATER: return "Мелкая вода"
		FieldEnums.SurfaceMaterialType.TEST_PAD: return "Полигон"
		_: return "Неизвестно"


func match_weather(w: int) -> String:
	match w:
		FieldEnums.WeatherType.CLEAR: return "Ясно"
		FieldEnums.WeatherType.BREEZY: return "Ветерок"
		FieldEnums.WeatherType.OVERCAST: return "Облачно"
		FieldEnums.WeatherType.RAIN: return "Дождь"
		FieldEnums.WeatherType.STORM: return "Шторм"
		FieldEnums.WeatherType.MORNING_FOG: return "Утренний туман"
		_: return "Неизвестно"


func get_phase_name(hour: float) -> String:
	var h: float = hour
	if h >= 4.5 and h < 7.0:
		return "рассвет"
	elif h >= 7.0 and h < 11.5:
		return "утро"
	elif h >= 11.5 and h < 15.5:
		return "полдень"
	elif h >= 15.5 and h < 19.5:
		return "вечер"
	elif h >= 19.5 and h < 22.0:
		return "сумерки"
	else:
		return "ночь"