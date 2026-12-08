# Рефакторинг архитектуры «Дрожь» — живой журнал

Движок: Godot 4.7.2 (mono build), GDScript. Тесты запускаются сценами,
GUT в проекте нет, тесты сами вызывают `get_tree().quit(code)`.

Запуск одного теста:

```powershell
& "D:\Godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe" `
    --headless --path . res://scenes/tests/<name>.tscn --quit-after 9000
```

Критерий приёмки: строка `PASS` (или `tests passed`) **и** ноль `SCRIPT ERROR`.

---

## Базовая линия (до правок)

Прогон всех 24 тестов-сцен: **22/24 PASS, 0 SCRIPT ERROR во всех**.

Предсуществующие «красные» тесты (падают до любых правок, известный фон):

| Тест | Сообщение | Причина |
|---|---|---|
| `test_render_budget` | «в деревне нет MultiMesh ели» | генерация массовки в `level_chunk_streamer` |
| `test_zone_props` | 5× «в чанке нет массовки …» (все зоны) | массовка зон не появляется в чанках |

Эти два относятся к генерации чанков, а не к глобальному слою/архитектуре
менеджеров. Любая новая ошибка сверх этого фона считается регрессией.

Зелёная база (22): biome_map, chunk_streamer, damage, enemy_visual,
floor_collision, game_loop, hud, inventory_quests, layout, meta_systems,
minimap, navigation, player_idle, player_model, prop_generators,
reference_hud, style_guard, ui_menus, unified_world, win_flow, winter_biome,
world_materials.

---

## Журнал волн

(заполняется по мере выполнения)

### Итог: 24/24 PASS, 0 SCRIPT ERROR

Все тесты-сцены зелёные, включая ранее красные `test_render_budget` и
`test_zone_props` (причина была в именах файлов как ключах `MASS_TYPES` —
заменены на стабильные `id` в `level_chunk_streamer.gd`).

### Волна 1 — глобальный слой
- `is_instance_valid` вокруг `EventBus`/`TargetManager`: `enemy_target_manager.gd`,
  `biome_winter_setup.gd`, `reference_hud.gd`.
- `application_state_manager.gd`: `signal state_changed(new_state: GameState)`
  вместо строки; слушатели обновлены.
- Менеджеры `loot_pickup_manager`, `spatial_audio_manager`, `post_fx_manager`
  уже корректно живут как узлы сцены — правок не потребовалось.
- `.kilo/.gdignore` добавлен, чтобы Godot не импортировал рабочие каталоги.

### Волна 2 — распил крупных файлов
- `world_construction_builder.gd` (1158) → фасад ~680 строк + три модуля:
  `scripts/world/village_layout.gd` (`VillageLayout`), `prop_model_spawner.gd`
  (`PropModelSpawner`), `terrain_builder.gd` (`TerrainBuilder`). GDScript не
  резолвит `const X = OtherClass.CONST`, поэтому алиасы констант убраны;
  `tests/test_layout.gd` переведён на `VillageLayout.ENEMY_SPAWN_*`.
- `ui_director_controller.gd` (1098) → ~864 строки + `scripts/ui/ui_style.gd`
  (`UIStyle`), `scripts/ui/end_screen_panel.gd` (`EndScreenPanel`),
  `scripts/ui/controllers/pause_menu_controller.gd` на `UIStyle`. Публичные
  `pause_menu_box`/`save_overlay_box`/`save_slot_buttons` сохранены для
  `scripts/dev/pause_preview.gd`; добавлен `is_end_screen_shown()`.
- `debug_tracker.gd` (655) → 576 строк + `scripts/debug/debug_dump.gd`
  (`DebugDump`): журнал, история, `step`, `dump_critical_error`, файловый кэш.
  `BugTracker` остаётся autoload-фасадом, поэтому 20+ мест вызова не тронуты.

### Волна 3 — конфигурация и API-аудиты
- `actor_spawner.gd`: фолбэк-точки спавна вынесены в `FALLBACK_SPAWN_SPOTS`
  (единый мир всё равно передаёт `spots_override` из `VillageLayout`).
- `shaders/post_process.gdshader` и процедурный фолбэк в `post_fx_manager.gd`:
  `screen_uv = clamp(SCREEN_UV, 0..1)` — убрано предупреждение
  `graphics_audit` о кровотечении экранной текстуры на Vulkan.
- Уже были закрыты ранее и подтверждены при повторной проверке:
  `input_buffer` удаляет только потреблённую команду; `Audio3DManager` держит
  пул плееров (без `timeout`); VRAM-мониторинг без двойного деления;
  `MinimapRadar` рисует через `CanvasItem.draw_*`; ветровой шейдер — `preload`.
- Ложные срабатывания аудита (не менялись): `p.collision` у `GPUParticles3D`
  в Godot 4 не существует (коллизии `GPUParticlesCollision3D` действуют в
  пределах мира автоматически); `Environment.glow_hdr_scale` в Godot 4.7 есть.

### Волна 4 — гигиена и открытые решения
- `test_style_guard` уже обходит `scripts/` и `tests/`, ловит «????» и BOM.
- `.kilo/.gdignore` на месте.
- **DI через `@export` (рекомендация аудита) намеренно не внедрялась:** autoload-
  контракт (`EventBus`/`BugTracker`/`TargetManager`) — несущий, его замена
  затронула бы 20+ мест вызова и рисковала стабильностью ради архитектурной
  чистоты. Оставлено на решение владельца.
- Открытые вопросы из `refactor-plan-20261020.md` (Kenney-паки, аудио-API,
  судьба `hud_senior`) по-прежнему за владельцем.

