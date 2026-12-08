<!-- workai:plan:create id="procedural-range-integration" -->

## План: Интеграция полигона «ПОЛИГОН» в игру

Полигон из вставленного текста в проекте отсутствует — ни одного файла `range_*.gd`, `procedural_range_*.gd`, `scenes/dev/procedural_range.tscn` нет. План: создать 28 файлов, адаптировать мост под фактические сигнатуры проекта (они теперь известны) и подключить полигон как третью локацию в главное меню.

### Проблема

Вставленный код писался без доступа к репозиторию, поэтому мост `range_project_bridge.gd` угадывает сигнатуры. Фактическая картина иная, и без правок полигон не заработает:

- **Генераторы пропсов не отдают `Mesh`.** `structure_tree_generator.gd`, `structure_rock_generator.gd`, `structure_crate_generator.gd`, `structure_lantern_generator.gd`, `campfire_generator.gd` — все `extends structure_prop_generator.gd` (`Node3D`), API: `setup(seed: int)` → `build() -> void`, результат — дочерние `MeshInstance3D`. Метода `build_mesh()`/`create_mesh()` нет ни у одного. Мост в текущем виде вернёт `null` для всех пяти типов и уйдёт в примитивы.
- **`structure_prop_generator.gd` — `Node3D`, а не `RefCounted`.** Мост вызывает `instantiate()` и затем `free()`; для `Node3D` нужен `queue_free()` или `free()` после `remove_child`, иначе узел останется в дереве.
- **`Enemy` — `class_name Enemy extends CharacterBody3D`** ([scripts/enemy/enemy.gd](scripts/enemy/enemy.gd), строка 1). `Enemy.new()` работает, но враг сам ищет игрока через `PlayerQuery` и `NavigationAgent3D`; без навигации он перейдёт в фолбэк-режим. Полигон должен либо ставить навмеш до спавна, либо принимать это как известное ограничение.
- **Смерть врага идёт через `EventBus.enemy_died`**, а не через прямой вызов. `TargetManager.register_target_destruction()` вызывается в `biome_winter_setup.gd:283`. Полигон не должен трогать `TargetManager` — иначе зачистка полигона сломает счётчик основной игры.
- **`environment_fire_flicker.gd` — `Node3D` с методом `register(light: OmniLight3D)`**, а не «прикрепи и работает». Мост `attach_flicker()` создаёт узел и добавляет в дерево, но не регистрирует источники — мерцания не будет.
- **`palette.gd` не содержит ключей `TREE`/`ROCK`.** Есть `PINE`, `STONE`, `WOOD_DARK`, `SNOW`, `WARM_LIGHT`, `EMBER`, `REED`, `WATER`. `palette_color(&"TREE", …)` вернёт фолбэк.
- **`BiomeMap.BASE_PROFILES` — ключи `trees/rocks/houses/campfires/lanterns/crates`**, а не `zone_trees/zone_rocks/…`. Мост `density_profile()` вернёт словарь, но `RangePropsConfig` его не читает — профили захардкожены в конфиге.
- **`NavigationRegion3D` в проекте строится через `NavigationServer3D.parse_source_geometry_data` + `bake_from_source_geometry_data`** ([scripts/world/services_winter_system.gd](scripts/world/services_winter_system.gd), строки 65–80), а не через `bake_navigation_mesh()`. Оба пути рабочие, но у полигона `SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN` требует, чтобы меши рельефа были в группе — это надо проверить.
- **F6–F10 свободны.** В `project.godot` заняты W/A/S/D, стрелки, Ctrl+R, Space, M, J, I, F1, Q, F2. Конфликта нет, проверка `hotkey_conflicts()` пройдёт.

### Связанные файлы

**Создать (28 файлов, из вставленного текста, с правками):**
- [scripts/dev/range_seeds.gd](scripts/dev/range_seeds.gd) — без изменений
- [scripts/dev/range_terrain_config.gd](scripts/dev/range_terrain_config.gd) — без изменений
- [scripts/dev/range_zones_config.gd](scripts/dev/range_zones_config.gd) — без изменений
- [scripts/dev/range_props_config.gd](scripts/dev/range_props_config.gd) — **правка**: профили зон читать из `BiomeMap.BASE_PROFILES` через мост, а не хардкодить
- [scripts/dev/range_atmosphere_config.gd](scripts/dev/range_atmosphere_config.gd) — без изменений
- [scripts/dev/range_gameplay_config.gd](scripts/dev/range_gameplay_config.gd) — без изменений
- [scripts/dev/range_audit_config.gd](scripts/dev/range_audit_config.gd) — без изменений
- [scripts/dev/range_config.gd](scripts/dev/range_config.gd) — без изменений
- [scripts/dev/range_material_cache.gd](scripts/dev/range_material_cache.gd) — без изменений
- [scripts/dev/range_poisson.gd](scripts/dev/range_poisson.gd) — без изменений
- [scripts/dev/range_height_field.gd](scripts/dev/range_height_field.gd) — без изменений
- [scripts/dev/range_build_scheduler.gd](scripts/dev/range_build_scheduler.gd) — без изменений
- [scripts/dev/range_project_bridge.gd](scripts/dev/range_project_bridge.gd) — **переписать**: реальные сигнатуры генераторов, `Node3D`-инстанцирование, `register()` для мерцания, ключи палитры
- [scripts/dev/range_terrain_builder.gd](scripts/dev/range_terrain_builder.gd) — **правка**: добавить меши патчей в группу `range_nav_source` (иначе навмеш пустой)
- [scripts/dev/range_zone_mask.gd](scripts/dev/range_zone_mask.gd) — без изменений
- [scripts/dev/range_props_layer.gd](scripts/dev/range_props_layer.gd) — **правка**: собирать меш из `MeshInstance3D`-детей генератора через `SurfaceTool.append_from()`
- [scripts/dev/range_atmosphere_layer.gd](scripts/dev/range_atmosphere_layer.gd) — **правка**: `attach_flicker` → `register(light)` для каждого фонаря
- [scripts/dev/range_gameplay_layer.gd](scripts/dev/range_gameplay_layer.gd) — **правка**: не трогать `TargetManager`, подключать `EventBus.enemy_died` только для локального счётчика
- [scripts/dev/range_audit_layer.gd](scripts/dev/range_audit_layer.gd) — без изменений
- [scripts/dev/range_stats_probe.gd](scripts/dev/range_stats_probe.gd) — без изменений
- [scripts/dev/range_fly_camera.gd](scripts/dev/range_fly_camera.gd) — без изменений
- [scripts/dev/procedural_range_director.gd](scripts/dev/procedural_range_director.gd) — **правка**: `autostart = false` по умолчанию, чтобы сцена не строилась при загрузке из меню
- [scripts/dev/procedural_range_panel.gd](scripts/dev/procedural_range_panel.gd) — без изменений
- [tests/test_procedural_range.gd](tests/test_procedural_range.gd) — без изменений
- [scenes/dev/procedural_range.tscn](scenes/dev/procedural_range.tscn) — без изменений
- [scenes/tests/test_procedural_range.tscn](scenes/tests/test_procedural_range.tscn) — без изменений
- [tests/run_range_checks.ps1](tests/run_range_checks.ps1) — **правка**: путь к Godot вынести в переменную окружения, добавить `test_main_menu_actions` в список
- [dev_configs/range_combat.json](dev_configs/range_combat.json) — без изменений

**Изменить (3 файла):**
- [scripts/game_flow_manager.gd](scripts/game_flow_manager.gd) — добавить третью запись в `LOCATIONS` (строки 22–33): `{"scene": "res://scenes/dev/procedural_range.tscn", "title": "ПОЛИГОН", "subtitle": "процедурная тестовая локация · 6 слоёв"}`
- [scripts/ui/location_overlay.gd](scripts/ui/location_overlay.gd) — карта мира для полигона: вместо схемы зон `BiomeMap` показывать нейтральную заглушку «процедурная генерация»
- [scripts/ui/gallery_overlay.gd](scripts/ui/gallery_overlay.gd) — карточка полигона в галерее

### Поток

```mermaid
flowchart LR
    Menu[Главное меню] -->|"ЛОКАЦИЯ · ПОЛИГОН"| Flow[GameFlow.start_new_game]
    Flow -->|change_scene| Range[procedural_range.tscn]
    Range --> Director[ProceduralRangeDirector]
    Director --> L1[L1 Terrain]
    Director --> L2[L2 Zones]
    Director --> L3[L3 Props]
    Director --> L4[L4 Atmosphere]
    Director --> L5[L5 Gameplay]
    Director --> L6[L6 Audit]
    L1 -->|"height(x,z)"| L3
    L1 -->|"height(x,z)"| L5
    L2 -->|"zone_at(x,z)"| L3
    L2 -->|"zone_at(x,z)"| L5
    L1 -->|"меши в группе"| Nav[NavigationRegion3D]
    Bridge[RangeProjectBridge] -->|"setup+build"| Gen[Генераторы пропсов]
    Bridge -->|"Enemy.new"| Enemy[Enemy]
    Bridge -->|"register"| Flicker[FireFlicker]
```

**Шаги**

1. Создать 12 файлов без правок: `range_seeds.gd`, `range_terrain_config.gd`, `range_zones_config.gd`, `range_atmosphere_config.gd`, `range_gameplay_config.gd`, `range_audit_config.gd`, `range_config.gd`, `range_material_cache.gd`, `range_poisson.gd`, `range_height_field.gd`, `range_build_scheduler.gd`, `range_zone_mask.gd`.
2. Переписать `range_project_bridge.gd` под фактические сигнатуры: `prop_mesh()` → `prop_node()` возвращает `Node3D` с детьми-`MeshInstance3D`; `instantiate()` для `Node3D` через `new()` без `free()`; `attach_flicker()` → `register_flicker(light)`; ключи палитры `PINE`/`STONE`/`REED`/`WARM_LIGHT`.
3. Создать `range_terrain_builder.gd` с добавлением каждого `MeshInstance3D` патча в группу `range_nav_source` (иначе `SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN` не найдёт меши).
4. Создать `range_props_layer.gd` с методом `_merge_generator_meshes(node: Node3D) -> ArrayMesh`: обход детей-`MeshInstance3D`, `SurfaceTool.append_from(mi.mesh, 0, mi.transform)`, один слитый меш на тип.
5. Создать `range_atmosphere_layer.gd` с `register_flicker(light)` вместо `attach_flicker(self)`; один `FireFlicker` на слой, все фонари регистрируются в нём.
6. Создать `range_gameplay_layer.gd` без вызовов `TargetManager`; локальный счётчик `enemies_killed`, подписка на `EventBus.enemy_died` с фильтром «враг — мой ребёнок».
7. Создать `range_audit_layer.gd`, `range_stats_probe.gd`, `range_fly_camera.gd`, `procedural_range_director.gd` (с `autostart = false`), `procedural_range_panel.gd`.
8. Создать `range_props_config.gd` с чтением профилей из `BiomeMap.BASE_PROFILES` через мост: `trees`/`rocks`/`reeds`/`grass` вместо `zone_trees`/`zone_rocks`/….
9. Создать `scenes/dev/procedural_range.tscn`, `scenes/tests/test_procedural_range.tscn`, `tests/test_procedural_range.gd`, `tests/run_range_checks.ps1`, `dev_configs/range_combat.json`.
10. Добавить третью запись в `GameFlow.LOCATIONS` и обновить `location_overlay.gd` + `gallery_overlay.gd` для полигона.
11. Прогнать `tests/run_range_checks.ps1` и убедиться, что 24 существующих теста не сломались.

**Проверка**

1. `powershell -ExecutionPolicy Bypass -File tests\run_range_checks.ps1` — синтаксис 23 файлов, тест полигона, 24 теста проекта.
2. Запуск `scenes/dev/procedural_range.tscn` в окне: `F10` открывает панель, `F7` переключает пресеты, `F9` меняет сид.
3. Пресет «Стресс»: в строке Live `MultiMesh ≤ 24`, `StaticBody3D ≤ 90`, `OmniLight3D ≤ 6`, `теней ≤ 2`, `тел ≤ 20`.
4. Главное меню: кнопка «ЛОКАЦИЯ» циклически переключает три локации, «ПОЛИГОН» запускает сцену.
5. `scenes/tests/test_unified_world.tscn` и `test_winter_biome.tscn` — регрессии нет.

**Решения**

- **Полигон — отдельная сцена, а не часть зимнего мира.** Он не трогает `BiomeMap`, `ChunkStreamer`, `ZoneSpawner` и `TargetManager`. Это изолированная тестовая локация, как и задумано в исходном тексте.
- **Мост переписывается, а не подстраивается.** Исходный `range_project_bridge.gd` проектировался вслепую; теперь сигнатуры известны, и угадывание через `call_matching()` можно заменить прямыми вызовами `setup(seed)` + `build()`.
- **`autostart = false`.** При загрузке из меню сцена не должна строить мир до того, как игрок нажмёт «Пересобрать» — иначе первый кадр будет длинным.
- **`TargetManager` не трогаем.** Полигон — тестовая локация; его враги не должны считаться целями основной игры.
- **F6–F10 свободны**, конфликта с `project.godot` нет — проверено.
- **`run_range_checks.ps1`** содержит захардкоженный путь `D:\Godot\...`; вынесу в переменную `$env:GODOT_BIN` с фолбэком на текущий путь.

**Риски**

- **`Thread` + `height()`.** Воркер считает высоты, главный поток ставит пропсы. `FastNoiseLite` потокобезопасен для чтения, но `_exit_tree` обязан вызвать `wait_to_finish()` — иначе краш при выходе из сцены.
- **Навмеш в headless.** `bake_navigation_mesh(on_thread=true)` может не успеть за `--quit-after 9000` на медленной машине → ложный FAIL. Лечится увеличением лимита кадров.
- **`CULL_DISABLED` на рельефе.** Страховка от CW/CCW, но если кто-то включит culling обратно — рельеф исчезнет. Нормали аналитические, так что «чёрного меша» не будет.
- **Детерминизм держится только при идентичном конфиге.** Смена `min_distance`/`base_count`/`sector_size` меняет порядок точек — снимки перестанут совпадать. Тест фиксирует конфиг.
- **Слияние мешей генераторов.** `SurfaceTool.append_from()` требует, чтобы у меша были индексы; у `CylinderMesh`/`SphereMesh` они есть, но у `PrismMesh` — надо проверить. Если нет — `generate_normals()` + `index()`.
- **`Enemy` без навигации.** Если навмеш не запёкся, враг перейдёт в фолбэк-режим `_use_navmesh = false` и будет двигаться напрямую. Это не краш, но поведение отличается от основной игры.