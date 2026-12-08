<!-- workai:plan:create id="senior-optimization-pass" -->

## План: Сеньор-оптимизация производительности, стабильности и качества кода

Сеньор-проход по кодовой базе: устранить критические рантайм-баги (двойной аниматор игрока, несуществующий аудио-сигнал `timeout`, застывшая миникарта, двойной `free()` в луте), снизить нагрузку на рендер и CPU (до 50 омни-светов у лута, аллокации в hot-path, избыточный QA-аудит) и вычистить дублирование сигналов и нарушение инкапсуляции. Изменения видимого поведения допустимы.

### Проблема
Проект уже частично оптимизирован (MultiMesh, GPU-частицы, кэш материалов), но остались точечные дефекты senior-уровня: в `world.gd` создаётся второй `PlayerAnimationController` вызовом `PlayerAnimationController.new(player)` (у Node-классов `new()` без аргументов) с перезаписью корректного `_anim`; в `audio_3d_manager.gd` подключается несуществующий сигнал `timeout`; миникарта не вызывает `queue_redraw()` и фактически не обновляет позиции; каждый предмет лута имеет собственный `OmniLight3D`; `input_buffer.gd` аллоцирует `duplicate()` массива каждый физический кадр; `bug_tracker.gd` пишет лог и гоняет полный аудит в рантайме. Часть багов уже зафиксирована в [bugs/SUMMARY.md](bugs/SUMMARY.md), но не применена в коде.

### Связанные файлы
- [scripts/game_world_orchestrator.gd](scripts/game_world_orchestrator.gd) — убрать дублирующий анимационный контроллер в `_setup_3d_systems()`, кэшировать ресурсы GPU-взрыва, ограничить `play_step` условием `is_on_floor()`.
- [scripts/spatial_audio_manager.gd](scripts/spatial_audio_manager.gd) — заменить `timeout` на `finished`, ввести пул `AudioStreamPlayer3D`.
- [scripts/minimap_radar_control.gd](scripts/minimap_radar_control.gd) — добавить `queue_redraw()`, заменить доступ к приватному `_mesh_root` на `get_facing_direction()`.
- [scripts/loot_pickup_manager.gd](scripts/loot_pickup_manager.gd) — убрать ручной `free()` в `LootItem._exit_tree()` и `OmniLight3D` у предметов.
- [scripts/post_fx_manager.gd](scripts/post_fx_manager.gd) — кэшировать значения шейдер-параметров вместо `get_shader_parameter()` каждый кадр.
- [scripts/input_buffer.gd](scripts/input_buffer.gd) — убрать `duplicate()` в `purge_stale_commands()`.
- [scripts/debug_tracker.gd](scripts/debug_tracker.gd) — отключить аудит вне debug, батчить запись лога, поправить единицы VRAM/RAM.
- [scripts/twin_stick_player_controller.gd](scripts/twin_stick_player_controller.gd) — удалить неиспользуемые локальные сигналы HP/смерти.
- [scripts/enemy/enemy.gd](scripts/enemy/enemy.gd) — удалить неиспользуемые локальные сигналы HP/смерти.
- [scripts/application_state_manager.gd](scripts/application_state_manager.gd) — закешировать имена состояний вместо `GameState.keys()`.

**Шаги**
1. Удалить в [scripts/game_world_orchestrator.gd](scripts/game_world_orchestrator.gd) строки `PlayerAnimationController.new(player)` / `player.add_child(animation_controller)` / `player.set(&"_anim", animation_controller)` — оставить единственное создание контроллера в `AdvancedPlayerController._ready()`.
2. В [scripts/spatial_audio_manager.gd](scripts/spatial_audio_manager.gd) заменить `player.timeout.connect(...)` на `player.finished.connect(...)` и перевести `play_3d_sound()` на пул из ~8 переиспользуемых плееров вместо создания/`queue_free()` на каждый звук.
3. В [scripts/minimap_radar_control.gd](scripts/minimap_radar_control.gd) вызывать `queue_redraw()` после обновления кэша врагов и заменить `-_player_ref._mesh_root.global_transform.basis.z` на `_player_ref.get_facing_direction()`.
4. В [scripts/loot_pickup_manager.gd](scripts/loot_pickup_manager.gd) убрать ручные `_mesh.free()` и `_light.free()` из `LootItem._exit_tree()` — детей освобождает движок.
5. Удалить метод `_create_light()` и поле `_light` в `LootItem` [scripts/loot_pickup_manager.gd](scripts/loot_pickup_manager.gd), оставив emissive-меши без `OmniLight3D` (убирает до 50 динамических источников света).
6. В [scripts/game_world_orchestrator.gd](scripts/game_world_orchestrator.gd) вынести `BoxMesh`, `StandardMaterial3D` и `ParticleProcessMaterial` из `_spawn_voxel_explosion_gpu()` в кэшируемые член-переменные/`preload`, чтобы не создавать ресурсы на каждый взрыв.
7. В [scripts/post_fx_manager.gd](scripts/post_fx_manager.gd) хранить текущие значения `dof/chroma/grain/vignette` в член-переменных и убрать 4 вызова `get_shader_parameter()` из `_apply_tween_fx()`; удалить неиспользуемый `_tween_fx`.
8. В [scripts/input_buffer.gd](scripts/input_buffer.gd) заменить `_buffer.duplicate()` в `purge_stale_commands()` на обратный обход по индексу с `remove_at(i)`.
9. В [scripts/debug_tracker.gd](scripts/debug_tracker.gd) обернуть `_run_full_audit()` в `OS.is_debug_build()`, писать лог через `FileAccess.APPEND` без открытия файла на каждый `step()`, убрать лишние деления VRAM/RAM (`RENDER_VIDEO_MEM_USED` уже в МБ, `MEMORY_STATIC` в КБ).
10. Удалить неиспользуемые локальные сигналы `hp_changed`/`died` в [scripts/twin_stick_player_controller.gd](scripts/twin_stick_player_controller.gd) и `health_changed`/`died` в [scripts/enemy/enemy.gd](scripts/enemy/enemy.gd) — все слушатели подключены через `EventBus`.
11. В [scripts/game_world_orchestrator.gd](scripts/game_world_orchestrator.gd) вызывать `audio_manager.play_step()` только при `player.is_on_floor()`, а в [scripts/application_state_manager.gd](scripts/application_state_manager.gd) закешировать имена состояний константным массивом вместо `GameState.keys()`.

**Проверка**
1. `godot --headless --path . --quit` — убедиться, что нет ошибок парсинга (`Too many arguments`, `Nonexistent signal`, `Identifier not found`).
2. `godot --headless --path . -- --auto-die-test` — пройти death-pipeline без рантайм-ошибок в логе `ai_debug.log`.
3. В debug-режиме убить врага и проверить, что его точка исчезает с миникарты (`queue_redraw` работает).
4. Через `perf_overlay.tscn` сравнить draw calls до/после при накоплении лута — ожидается заметное падение (исчезли омни-светы лута).
5. `grep_search` по `_mesh_root` в `minimap_radar.gd`, по `\.timeout` в `audio_3d_manager.gd`, по `PlayerAnimationController.new(player)` — убедиться, что проблемные паттерны удалены.

**Решения**
- Разрешено менять видимое поведение: свет у предметов лута убирается, эмиссия меша остаётся как визуальный маркер.
- Пул аудио фиксированный (~8 плееров); при исчерпании пула самый старый плеер переиспользуется, лишние звуки не спавнятся.
- Локальные сигналы HP/смерти никем не слушаются (подтверждено grep — единственный коннект `EventBus.player_hp_changed` в `ui_director.gd`), поэтому удаляются без потери функциональности.
- Существующие отчёты `bugs/*.md` уже документируют часть дефектов (`timeout`, VRAM-единицы, приватное поле миникарты); план применяет их и добавляет не покрытые находки (двойной аниматор, омни-светы лута, `duplicate()` в буфере).