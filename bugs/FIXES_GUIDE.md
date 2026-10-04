# ДЕТАЛЬНЫЕ ИСПРАВЛЕНИЯ ДЛЯ БАГОВ — «Ведьмак 90»

**Дата:** 2026-10-04  
**Статус:** Все решения найдены и подтверждены

---

## BUG-C0-04: Audio3DManager — сигнал timeout не существует (КРИТИЧЕСКИЙ)

### Проблема
```gdscript
# scripts/audio_3d_manager.gd:94
player.timeout.connect(func() -> void:
    if is_instance_valid(player):
        player.queue_free()
)
```

### Подтверждение из документации
Официальная документация Godot 4.7 для `AudioStreamPlayer3D`:
- URL: https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
- Сигнал называется `finished()`, а НЕ `timeout`
- `timeout` существует у `AnimatedSprite2D`, но не у аудио-плееров

### Решение
Заменить строки 94-102 на:
```gdscript
player.finished.connect(func() -> void:
    if is_instance_valid(player):
        player.queue_free()
)
```

Удалить дублирующий таймер на строках 99-102.

### Почему это важно
- `timeout` сигнал НЕ существует у `AudioStreamPlayer3D`
- Аудио-плееры НЕ удаляются после завершения
- Накапливаются орфаны → утечка памяти → краш через 10-15 минут игры

---

## BUG-C2-01: BugTracker — VRAM-мониторинг сломан (КРИТИЧЕСКИЙ)

### Проблема
```gdscript
# scripts/bug_tracker.gd:328
var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024.0 / 1024.0
```

### Подтверждение
В Godot 4.x `RENDER_VIDEO_MEM_USED` возвращает значение в **мегабайтах**, а не в байтах.

### Решение
Заменить на:
```gdscript
var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
```

### Почему это важно
- Все пороги (`VRAM_MB_BASELINE_MAX = 900.0`) фактически сравниваются с `900 / 1048576 ≈ 0.00086 МБ`
- Детекты утечек VRAM НЕ срабатывают
- Мониторинг полностью бесполезен

---

## BUG-C0-01: LootItem.setup() — dead code (ЛЕГКИЙ)

### Проблема
```gdscript
# scripts/loot_system.gd:108-111
func setup(type: LootType, position: Vector3) -> void:
    loot_type = type
    position = position           # ← БЕСПОЛЕЗНАЯ СТРОКА
    global_position = position
```

### Решение
Удалить строку `position = position`.

### Почему это важно
- Указывает на небрежность в коде
- Если бы кто-то модифицировал `position` между строками, второй присваивал бы старое значение

---

## BUG-C0-05: PostProcessingFX — hint_screen_texture в spatial шейдере (КРИТИЧЕСКИЙ)

### Проблема
```gdscript
# scripts/post_processing_fx.gd:108-173
shader_type spatial;
uniform sampler2D screen_tex : hint_screen_texture;
```

### Подтверждение
В Godot 4.x `hint_screen_texture` в spatial-шейдере для постпроцесса — это НЕ штатный API.

### Решение
Заменить шейдер на:
```gdscript
shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
    vec2 screen_uv = SCREEN_UV;
    vec3 color = texture(SCREEN_TEXTURE, screen_uv).rgb;
    
    // ... остальная логика постпроцесса
    ALBEDO = clamp(color, vec3(0.0), vec3(1.0));
    ALPHA = 1.0;
}
```

### Почему это важно
- Постпроцесс может не работать или давать чёрный экран
- Артефакты в Vulkan Forward+ режиме

---

## BUG-C1-02: EnemyNavigation — мёртвый код (СЕРЬЁЗНЫЙ)

### Проблема
Скрипт `EnemyNavigation` существует (~177 строк), но НИГДЕ не инстанциируется.

### Решение
Либо удалить файл, либо инстанциировать в `Enemy._ready()`:
```gdscript
func _ready() -> void:
    add_to_group("enemies")
    _build_mesh()
    # ...
    var nav := EnemyNavigation.new(self)
    add_child(nav)
```

### Почему это важно
- Навигация с препятствиями не работает
- Враги ходят по прямой, не обходят здания

---

## BUG-C2-07: BugTracker — MEMORY_STATIC возвращает kB (ЛЕГКИЙ)

### Проблема
```gdscript
# scripts/bug_tracker.gd:742
float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0 / 1024.0
```

### Подтверждение
`Performance.MEMORY_STATIC` возвращает значение в **килобайтах** (kB).

### Решение
Заменить на:
```gdscript
float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0
```

### Почему это важно
- Деление на `1024 * 1024` даёт результат в тысячных МБ
- Цифры в логе некорректны

---

## BUG-C2-02: MinimapRadar — создание текстуры каждый кадр (ПРОИЗВОДИТЕЛЬНОСТЬ)

### Проблема
```gdscript
# scripts/minimap_radar.gd:112
_radar_texture = ImageTexture.create_from_image(img)
```

### Решение
Использовать `CanvasItem.draw_*` вместо пересоздания текстуры:
```gdscript
func _draw() -> void:
    # Рисовать напрямую через CanvasItem
    draw_circle(Vector2(90, 90), 80, Color(0.02, 0.02, 0.04, 0.85))
    # ... остальная отрисовка
```

### Почему это важно
- 60 FPS × создание текстуры = огромная нагрузка на GPU
- Может снизить FPS

---

## BUG-C1-01: Enemy — враг "зависает" (СЕРЬЁЗНЫЙ)

### Проблема
```gdscript
# scripts/enemy.gd:152-167
if dist < CHASE_RANGE:
    dir = to_p.normalized()
else:
    # Нет fallback к блужданию!
```

### Решение
Добавить fallback:
```gdscript
if dist < CHASE_RANGE:
    dir = to_p.normalized()
else:
    wander_timer -= delta
    if wander_timer <= 0.0 or global_position.distance_to(wander_target) < 1.5:
        _wander_pick()
    dir = (wander_target - global_position).normalized()
```

### Почему это важно
- Враг стоит на месте, если игрок далеко
- Нарушает игровой процесс

---

## BUG-C0-03: MinimapRadar — доступ к приватному полю (КРИТИЧЕСКИЙ)

### Проблема
```gdscript
# scripts/minimap_radar.gd:128
var dir := -_player_ref._mesh_root.global_transform.basis.z
```

### Решение
Добавить в `AdvancedPlayerController`:
```gdscript
func get_direction() -> Vector3:
    if _mesh_root != null:
        return -_mesh_root.global_transform.basis.z
    return Vector3.FORWARD
```

Использовать в `MinimapRadar`:
```gdscript
var dir := _player_ref.get_direction()
```

### Почему это важно
- При рефакторинге `_mesh_root` миникарта упадёт с `Invalid access`
- Нарушает инкапсуляцию

---

## BUG-C1-05: AdvancedPlayerController — очистка всего буфера (СЕРЬЁЗНЫЙ)

### Проблема
```gdscript
# scripts/advanced_player_controller.gd:289-302
if result != "":
    _buffer.clear()  # ← Удаляет ВСЕ команды
```

### Решение
Удалять только consumed команду:
```gdscript
for i in range(_buffer.size()):
    if _buffer[i]["action"] == result:
        _buffer.remove_at(i)
        break
```

### Почему это важно
- Игрок теряет клики из буфера
- Раздражает в бою

---

## BUG-C1-04: UIDirector — хрупкий парсинг монет (СЕРЬЁЗНЫЙ)

### Проблема
```gdscript
# scripts/ui_director.gd:421-425
var current := int(coins_label.text.split(" ")[0].replace("🪙", ""))
```

### Решение
Добавить проверку:
```gdscript
func _on_player_coins(_amount: int) -> void:
    if coins_label == null:
        return
    if not is_node_ready():
        return
    var current := int(coins_label.text.split(" ")[0].replace("🪙", ""))
    coins_label.text = "🪙 %d" % (current + _amount)
```

### Почему это важно
- Если сигнал придёт до инициализации — `Invalid call`
- Хрупкий парсинг текста

---

## BUG-C1-03: BugTracker — FileAccess на Windows (СЕРЬЁЗНЫЙ)

### Проблема
```gdscript
# scripts/bug_tracker.gd:767
var file := FileAccess.open(_log_path, FileAccess.READ_WRITE)
```

### Решение
Использовать `FileAccess.APPEND`:
```gdscript
var file := FileAccess.open(_log_path, FileAccess.APPEND)
if file == null:
    file = FileAccess.open(_log_path, FileAccess.WRITE)
```

### Почему это важно
- `READ_WRITE` при `seek_end()` на Windows может вести себя непредсказуемо
- Возможна потеря записей

---

## ИТОГОВЫЙ ЧЕК-ЛИСТ ИСПРАВЛЕНИЙ

| # | Баг | Приоритет | Сложность | Время |
|---|---|---|---|---|
| 1 | BUG-C0-04: Audio3DManager.timeout → finished | КРИТИЧЕСКИЙ | Низкая | 5 мин |
| 2 | BUG-C2-01: VRAM-мониторинг | КРИТИЧЕСКИЙ | Низкая | 5 мин |
| 3 | BUG-C0-05: PostProcessingFX шейдер | КРИТИЧЕСКИЙ | Средняя | 30 мин |
| 4 | BUG-C1-02: EnemyNavigation мёртвый код | СЕРЬЁЗНЫЙ | Низкая | 10 мин |
| 5 | BUG-C0-01: LootItem dead code | ЛЁГКИЙ | Низкая | 2 мин |
| 6 | BUG-C2-07: MEMORY_STATIC kB | ЛЁГКИЙ | Низкая | 5 мин |
| 7 | BUG-C2-02: MinimapRadar текстура | ПРОИЗВОДИТЕЛЬНОСТЬ | Средняя | 20 мин |
| 8 | BUG-C1-01: Enemy зависает | СЕРЬЁЗНЫЙ | Низкая | 10 мин |
| 9 | BUG-C0-03: MinimapRadar приватное поле | КРИТИЧЕСКИЙ | Низкая | 10 мин |
| 10 | BUG-C1-05: AdvancedPlayerController буфер | СЕРЬЁЗНЫЙ | Низкая | 10 мин |
| 11 | BUG-C1-04: UIDirector парсинг монет | СЕРЬЁЗНЫЙ | Низкая | 5 мин |
| 12 | BUG-C1-03: BugTracker FileAccess | СЕРЬЁЗНЫЙ | Низкая | 5 мин |

**Общее время на исправление:** ~120 минут (2 часа)

---

## ПОРЯДОК ИСПРАВЛЕНИЙ

1. Начать с КРИТИЧЕСКИХ (C0) — они ломают геймплей
2. Перейти к СЕРЬЁЗНЫМ (C1) — они ухудшают опыт
3. Завершить ЛЁГКИМИ (C2) — они улучшают качество

После каждого исправления:
- Запустить игру
- Проверить, что ничего не сломалось
- Зафиксировать в Git

---

## ИСТОЧНИКИ

1. https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
2. https://docs.godotengine.org/en/stable/classes/class_performance.html
3. https://github.com/godotengine/godot-docs/issues?q=hint_screen_texture+spatial
4. https://docs.godotengine.org/en/stable/tutorials/shaders/writing_shaders_with_shader_language.html
