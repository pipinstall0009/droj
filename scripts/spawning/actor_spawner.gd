extends Node
class_name ActorSpawner

## «Дрожь» — actor_spawner.gd: создаёт игрока и врагов в контейнере
## $Actors. Отвечает ТОЛЬКО за спавн актёров; землю/UI/бой/баланс не трогает.
## Игрок возвращается оркестратору, враги возвращаются массивом (их сигналы
## смерти подключает world.gd, где живёт боевая логика).

var _actors_root: Node3D
var _total_enemies: int = 8

## Запасные точки спавна для legacy-мира без процедурной раскладки. Единый мир
## всегда передаёт spots_override из VillageLayout, поэтому это лишь фолбэк.
const FALLBACK_SPAWN_SPOTS: Array[Vector3] = [
	Vector3(6, 0, 6), Vector3(-7, 0, 7), Vector3(9, 0, -6), Vector3(-9, 0, -8),
	Vector3(12, 0, 10), Vector3(-12, 0, 4), Vector3(3, 0, 12), Vector3(-5, 0, -13),
]


## Передаём корень актёров ($Actors) и количество врагов.
func initialize(actors_root: Node3D, total_enemies: int) -> void:
	_actors_root = actors_root
	_total_enemies = total_enemies


## Создаёт игрока и возвращает ссылку на него (оркестратор сам подхватит камеру и UI).
func spawn_player() -> AdvancedPlayerController:
	var player := AdvancedPlayerController.new()
	player.name = "Player"
	# Фикс проваливания: спавним на 0.5 м выше плоскости коллизии пола.
	player.position = Vector3(0.0, 0.5, 0.0)
	# Мягкая подсветка героя: в лунную ночь тёмная куртка сливается с тенью,
	# и силуэт читается только по голове. Омни без теней, радиус 4.5 м —
	# это не свет сцены, а «паспорт» персонажа.
	var hero_fill := OmniLight3D.new()
	hero_fill.name = "HeroFill"
	hero_fill.light_color = Color(0.72, 0.8, 1.0)
	hero_fill.light_energy = 0.22
	hero_fill.omni_range = 3.4
	hero_fill.omni_attenuation = 2.0
	hero_fill.shadow_enabled = false
	hero_fill.position = Vector3(0.0, 1.0, 0.5)
	player.add_child(hero_fill)
	_actors_root.add_child(player)
	return player


## Создаёт всех врагов и возвращает их массив. Сигнал died подключает world.gd,
## чтобы не привязывать спавнер к боевой логике уровня.
## spots_override — точки из процедурной раскладки мира; пусто — запасной набор.
func spawn_enemies(spots_override: Array[Vector3] = []) -> Array[Enemy]:
	var spots: Array[Vector3] = []
	if spots_override.is_empty():
		spots = FALLBACK_SPAWN_SPOTS.duplicate()
	else:
		spots = spots_override
	# Защита от рассинхрона TOTAL_ENEMIES и списка точек: лишние враги не
	# спавнятся с предупреждением вместо краша по индексу.
	if _total_enemies > spots.size():
		push_warning("ActorSpawner: точек спавна %d, а врагов запрошено %d — лишние пропущены." % [spots.size(), _total_enemies])
	var spawned: Array[Enemy] = []
	for i in range(mini(_total_enemies, spots.size())):
		var e := Enemy.new()
		e.name = "Enemy%d" % (i + 1)
		e.position = spots[i]
		_actors_root.add_child(e)
		# Тени врагов сняты: 12 врагов дают ~70 лишних DC в сцене
		# ущелья, а на снегу и камнях тени врагов не читаются.
		for mi in e.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spawned.append(e)
	return spawned