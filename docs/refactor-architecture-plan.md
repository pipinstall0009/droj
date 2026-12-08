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
