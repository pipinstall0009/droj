# Tooling quirks

Грабли тулчейна, на которые уже наступали. Проверено на Godot 4.7.2 и WorkAI/Godot-MCP-Native.

## 1. `validate_script` / `detect_broken_scripts` врут на `class_name` с циклическими зависимостями

**Симптом:** `Script has syntax errors` со строкой `0` и без деталей для `scripts/enemy/enemy.gd`,
`scripts/enemy/enemy_state_machine.gd`, `scripts/advanced_player_controller.gd`.

**Причина:** скан компилирует исходник во временном скрипте, а цикл
`Enemy -> EnemyStateMachine -> EnemyStatePatrol -> EnemyState -> Enemy` в таком контексте не разрешается.
Вдобавок `detect_broken_scripts` помечает многострочные вызовы и даже строку-комментарий, поэтому его
список нельзя читать как перечень ошибок.

**Workaround:** источник истины — парсер самого редактора (панель Output, `get_editor_logs source=editor_panel`)
и загрузка скрипта с диска:

```gdscript
var s: Resource = ResourceLoader.load("res://scripts/enemy/enemy.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
print((s as GDScript).get_instance_base_type())  # пусто => скрипт не компилируется
```

То же касается `scripts/enemy/states/enemy_state.gd`: одиночная загрузка падает на цикле, хотя в проекте
скрипт грузится штатно.

## 2. `git_stage_files` (MCP) падает на резолве путей

**Симптом:** `fatal: ../../project.godot: '../../project.godot' is outside repository at 'D:/vs/vedmak90'`
на корректных workspace-relative путях.

**Workaround:** коммиты делать терминалом (`git add <пути>; git commit -m "..."`). Тулу доверять только чтение —
`git_status` работает нормально.

## 3. О поведении игры нельзя судить по сессии с runtime-probe

**Симптом:** «игрок сам двигается и сам убивает врагов». В чистом headless-прогоне
(`--headless res://scenes/world.tscn --quit-after 900`, ноль событий ввода) получено `enemies=8`,
`боевых событий 0`, дрейф позиции `0.00 м` — фантома в коде нет.

**Причина:** в той же сессии в игру отправлялся ввод и удалялись узлы инструментами probe:
`simulate_runtime_input_action`, `delete_runtime_node`, `update_runtime_node_property`.
Убрать врага из группы `enemies` может не только `Enemy._die()` (`scripts/enemy/enemy.gd:374`),
но и debug-инструмент (`scripts/mcp_interaction_server.gd:2034`, `:2059`).

**Правило:** прежде чем сообщать о «самоходном» поведении, воспроизведи его прогоном без инъекций.
Инвариант «без ввода нет боя» держит `tests/test_player_idle.gd`.

## 4. Тесты запускаются сценой, GUT в проекте нет

`addons/gut` отсутствует, а MCP-раннер (`list_project_tests` / `run_project_tests`) ищет тесты только в
`res://test/` и ожидает Python или GUT. Поэтому тесты лежат в `tests/`, собираются как сцены
`scenes/tests/<имя>.tscn` и завершают процесс сами через `get_tree().quit(code)`:

```bash
godot --headless --path . res://scenes/tests/test_player_idle.tscn
```

Набор: `test_damage`, `test_navigation`, `test_floor_collision`, `test_enemy_visual`, `test_player_idle`.
