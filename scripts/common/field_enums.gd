extends RefCounted
class_name FieldEnums

## ============================================================================
# FieldEnums — все перечисления из TestFieldLocation, вынесены в отдельный модуль
## ============================================================================
## Используются вынесенными классами (FieldWorldData, AtmosphereWeatherController и др.)
## для сохранения структуры проекта без монолитного test_field_location.gd.
## ============================================================================

enum WeatherType {
	CLEAR = 0,
	BREEZY = 1,
	OVERCAST = 2,
	RAIN = 3,
	STORM = 4,
	MORNING_FOG = 5,
}

enum CameraMode {
	THIRD_PERSON = 0,
	FIRST_PERSON = 1,
	FREE_FLY = 2,
}

enum TimePreset {
	DAWN = 0,
	MORNING = 1,
	NOON = 2,
	GOLDEN_HOUR = 3,
	DUSK = 4,
	MIDNIGHT = 5,
}

enum QualityPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
	ULTRA = 3,
}

enum ZoneType {
	CENTRAL_MEADOW = 0,
	POND_SHORE = 1,
	ROCKY_RIDGE = 2,
	DIRT_PATH = 3,
	TEST_ARENA = 4,
	WIND_CORRIDOR = 5,
}

enum SurfaceMaterialType {
	GRASS = 0,
	DIRT = 1,
	ROCK = 2,
	WOOD = 3,
	SHALLOW_WATER = 4,
	TEST_PAD = 5,
}

enum InteractableKind {
	SUNDIAL_ALTAR = 0,
	WEATHER_BEACON = 1,
	JUMP_PAD = 2,
	INFO_SIGN = 3,
	PHYSICS_CRATE = 4,
	WIND_TURBINE = 5,
}