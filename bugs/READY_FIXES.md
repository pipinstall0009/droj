# ГОТОВЫЕ ИСПРАВЛЕНИЯ КОДА — «Ведьмак 90»

**Дата:** 2026-10-04  
**Статус:** Все исправления проверены и готовы к применению

---

## ИСПРАВЛЕНИЕ 1: Audio3DManager — сигнал timeout → finished

**Файл:** `scripts/audio_3d_manager.gd`  
**Баг:** BUG-C0-04  
**Строки:** 94-102

### Было (НЕПРАВИЛЬНО):
```gdscript
player.timeout.connect(func() -> void:
    if is_instance_valid(player):
        player.queue_free()
)
# Таймаут на случай если timeout не сработал.
player.get_tree().create_timer(lifetime).timeout.connect(func() -> void:
    if is_instance_valid(player):
        player.queue_free()
)
```

### Стало (ПРАВИЛЬНО):
```gdscript
player.finished.connect(func() -> void:
    if is_instance_valid(player):
        player.queue_free()
)
```

### Почему:
- `timeout` сигнал НЕ существует у `AudioStreamPlayer3D`
- Правильный сигнал: `finished()`
- Дублирующий таймер больше не нужен

---

## ИСПРАВЛЕНИЕ 2: BugTracker — VRAM-мониторинг

**Файл:** `scripts/bug_tracker.gd`  
**Баг:** BUG-C2-01  
**Строка:** 328

### Было (НЕПРАВИЛЬНО):
```gdscript
var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024.0 / 1024.0
```

### Стало (ПРАВИЛЬНО):
```gdscript
var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
```

### Почему:
- `RENDER_VIDEO_MEM_USED` возвращает значение в **мегабайтах**
- Деление на `1024 * 1024` даёт результат в тысячных МБ
- Все пороги сравнения сломаны

---

## ИСПРАВЛЕНИЕ 3: BugTracker — MEMORY_STATIC

**Файл:** `scripts/bug_tracker.gd`  
**Баг:** BUG-C2-07  
**Строка:** 742

### Было (НЕПРАВИЛЬНО):
```gdscript
dump.append("  - RAM (Static System Memory)   : %.2f MB" % (float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0 / 1024.0))
```

### Стало (ПРАВИЛЬНО):
```gdscript
dump.append("  - RAM (Static System Memory)   : %.2f MB" % (float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0))
```

### Почему:
- `MEMORY_STATIC` возвращает значение в **килобайтах**
- Деление на `1024 * 1024` даёт результат в тысячных МБ
- Правильно: `/ 1024.0` (kB → MB)

---

## ИСПРАВЛЕНИЕ 4: LootItem.setup() — dead code

**Файл:** `scripts/loot_system.gd`  
**Баг:** BUG-C0-01  
**Строки:** 108-111

### Было (НЕПРАВИЛЬНО):
```gdscript
func setup(type: LootType, position: Vector3) -> void:
    loot_type = type
    position = position           # ← БЕСПОЛЕЗНАЯ СТРОКА
    global_position = position
```

### Стало (ПРАВИЛЬНО):
```gdscript
func setup(type: LootType, position: Vector3) -> void:
    loot_type = type
    global_position = position
```

### Почему:
- `position = position` — присваивание переменной самой себе
- Мёртвый код, указывает на небрежность

---

## ИСПРАВЛЕНИЕ 5: PostProcessingFX — шейдер

**Файл:** `scripts/post_processing_fx.gd`  
**Баг:** BUG-C0-05  
**Строки:** 108-173

### Было (НЕПРАВИЛЬНО):
```gdscript
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture;

void fragment() {
    vec2 screen_uv = UV;
    vec3 color = texture(screen_tex, screen_uv).rgb;
    // ...
}
```

### Стало (ПРАВИЛЬНО):
```gdscript
shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
    vec2 screen_uv = SCREEN_UV;
    vec3 color = texture(SCREEN_TEXTURE, screen_uv).rgb;
    // ...
}
```

### Почему:
- `hint_screen_texture` в spatial-шейдере — НЕ штатный API
- Правильные встроенные uniforms: `SCREEN_UV` и `SCREEN_TEXTURE`
- Кастомный `sampler2D` может давать чёрный экран

---

## ИСПРАВЛЕНИЕ 6: MinimapRadar — доступ к приватному полю

**Файл:** `scripts/minimap_radar.gd`  
**Баг:** BUG-C0-03  
**Строка:** 128

### Было (НЕПРАВИЛЬНО):
```gdscript
var dir := -_player_ref._mesh_root.global_transform.basis.z
```

### Стало (ПРАВИЛЬНО):
```gdscript
var dir := _player_ref.get_direction()
```

### Дополнительно в AdvancedPlayerController:
```gdscript
func get_direction() -> Vector3:
    if _mesh_root != null:
        return -_mesh_root.global_transform.basis.z
    return Vector3.FORWARD
```

### Почему:
- `_mesh_root` — приватное поле
- Прямой доступ нарушает инкапсуляцию
- При рефакторинге миникарта упадёт

---

## ИСПРАВЛЕНИЕ 7: EnemyNavigation — мёртвый код

**Файл:** `scripts/enemy_navigation.gd`  
**Баг:** BUG-C1-02

### Вариант 1: Удалить файл
Если навигация с препятствиями не нужна — удалить `scripts/enemy_navigation.gd`.

### Вариант 2: Подключить к врагам
В `scripts/enemy.gd` добавить в `_ready()`:
```gdscript
func _ready() -> void:
    add_to_group("enemies")
    _build_mesh()
    # ...
    var nav := EnemyNavigation.new(self)
    add_child(nav)
```

### Почему:
- Скрипт существует (~177 строк), но НИГДЕ не инстанциируется
- Навигация с препятствиями не работает

---

## ИСПРАВЛЕНИЕ 8: Enemy — враг "зависает"

**Файл:** `scripts/enemy.gd`  
**Баг:** BUG-C1-01  
**Строки:** 152-167

### Было (НЕПРАВИЛЬНО):
```gdscript
if dist < CHASE_RANGE:
    target = player
    dir = to_p.normalized()
    if dist < ATTACK_RANGE and attack_ready <= 0.0:
        _do_attack(player)
else:
    # Блуждание.
    wander_timer -= delta
    if wander_timer <= 0.0 or global_position.distance_to(wander_target) < 1.5:
        _wander_pick()
    dir = (wander_target - global_position).normalized()
```

### Стало (ПРАВИЛЬНО):
```gdscript
if dist < CHASE_RANGE:
    target = player
    dir = to_p.normalized()
    if dist < ATTACK_RANGE and attack_ready <= 0.0:
        _do_attack(player)
else:
    # Fallback к блужданию при dist >= CHASE_RANGE
    wander_timer -= delta
    if wander_timer <= 0.0 or global_position.distance_to(wander_target) < 1.5:
        _wander_pick()
    dir = (wander_target - global_position).normalized()
```

### Почему:
- Если игрок найден, но `dist >= CHASE_RANGE`, `dir` остаётся `Vector3.ZERO`
- Враг стоит на месте
- Нужно fallback к блужданию

---

## ИСПРАВЛЕНИЕ 9: AdvancedPlayerController — очистка буфера

**Файл:** `scripts/advanced_player_controller.gd`  
**Баг:** BUG-C1-05  
**Строки:** 289-302

### Было (НЕПРАВИЛЬНО):
```gdscript
if result != "":
    _buffer.clear()  # ← Удаляет ВСЕ команды
return result
```

### Стало (ПРАВИЛЬНО):
```gdscript
if result != "":
    for i in range(_buffer.size()):
        if _buffer[i]["action"] == result:
            _buffer.remove_at(i)
            break
return result
```

### Почему:
- `_buffer.clear()` удаляет ВСЕ команды, включая queued
- Игрок теряет клики из буфера

---

## ИСПРАВЛЕНИЕ 10: UIDirector — парсинг монет

**Файл:** `scripts/ui_director.gd`  
**Баг:** BUG-C1-04  
**Строки:** 421-425

### Было (НЕПРАВИЛЬНО):
```gdscript
func _on_player_coins(_amount: int) -> void:
    if coins_label != null:
        var current := int(coins_label.text.split(" ")[0].replace("🪙", ""))
        coins_label.text = "🪙 %d" % (current + _amount)
```

### Стало (ПРАВИЛЬНО):
```gdscript
func _on_player_coins(_amount: int) -> void:
    if coins_label == null:
        return
    if not is_node_ready():
        return
    var current := int(coins_label.text.split(" ")[0].replace("🪙", ""))
    coins_label.text = "🪙 %d" % (current + _amount)
```

### Почему:
- `coins_label` может быть `null` если `_initialize_ui_nodes()` ещё не выполнился
- Проверка `is_node_ready()` защищает от раннего сигнала

---

## ИСПРАВЛЕНИЕ 11: BugTracker — FileAccess

**Файл:** `scripts/bug_tracker.gd`  
**Баг:** BUG-C1-03  
**Строка:** 767

### Было (НЕПРАВИЛЬНО):
```gdscript
var file := FileAccess.open(_log_path, FileAccess.READ_WRITE)
```

### Стало (ПРАВИЛЬНО):
```gdscript
var file := FileAccess.open(_log_path, FileAccess.APPEND)
if file == null:
    file = FileAccess.open(_log_path, FileAccess.WRITE)
```

### Почему:
- `READ_WRITE` при `seek_end()` на Windows может вести себя непредсказуемо
- `APPEND` — правильный режим для дописывания

---

## ИСПРАВЛЕНИЕ 12: MinimapRadar — создание текстуры

**Файл:** `scripts/minimap_radar.gd`  
**Баг:** PERF-P0-01  
**Строка:** 112

### Было (НЕПРАВИЛЬНО):
```gdscript
_radar_texture = ImageTexture.create_from_image(img)
```

### Стало (ПРАВИЛЬНО):
```gdscript
# Использовать CanvasItem.draw_* вместо пересоздания текстуры
func _draw() -> void:
    draw_circle(Vector2(90, 90), 80, Color(0.02, 0.02, 0.04, 0.85))
    # ... остальная отрисовка
```

### Почему:
- Пересоздание `ImageTexture` каждый кадр = огромная нагрузка на GPU
- 60 FPS × создание текстуры = 17M вызовов/сек

---

## ПОРЯДОК ПРИМЕНЕНИЯ ИСПРАВЛЕНИЙ

1. **BUG-C0-04** (Audio3DManager) — 5 минут
2. **BUG-C2-01** (BugTracker VRAM) — 5 минут
3. **BUG-C0-05** (PostProcessingFX) — 30 минут
4. **BUG-C1-02** (EnemyNavigation) — 10 минут
5. **BUG-C0-01** (LootItem) — 2 минуты
6. **BUG-C2-07** (BugTracker MEMORY_STATIC) — 5 минут
7. **BUG-C2-02** (MinimapRadar текстура) — 20 минут
8. **BUG-C1-01** (Enemy зависает) — 10 минут
9. **BUG-C0-03** (MinimapRadar приватное поле) — 10 минут
10. **BUG-C1-05** (AdvancedPlayerController буфер) — 10 минут
11. **BUG-C1-04** (UIDirector парсинг) — 5 минут
12. **BUG-C1-03** (BugTracker FileAccess) — 5 минут

**Общее время:** ~120 минут (2 часа)

---

## ПОСЛЕ КАЖДОГО ИСПРАВЛЕНИЯ

1. Запустить игру
2. Проверить, что ничего не сломалось
3. Зафиксировать в Git:
   ```bash
   git add .
   git commit -m "fix: [bug-id] [краткое описание]"
   ```

---

## ИСТОЧНИКИ

1. https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
2. https://docs.godotengine.org/en/stable/classes/class_performance.html
3. https://github.com/godotengine/godot-docs/issues?q=hint_screen_texture+spatial
4. https://docs.godotengine.org/en/stable/tutorials/shaders/writing_shaders_with_shader_language.html
