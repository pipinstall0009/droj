# ТЕХНИЧЕСКИЙ АУДИТ И АНАЛИЗ БАГОВ — «Ведьмак 90»

**Дата:** 2026-10-04  
**Версия Godot:** 4.7  
**Проект:** D:\vs\vedmak90  
**Всего скриптов:** 20  
**Строк кода:** ~4 700  
**Автозагрузок:** 5 (EventBus, BugTracker, GameManager, GameStateManager, TargetManager)

---

## СВОДНАЯ СТАТИСТИКА

| Категория | Кол-во | Описание |
|---|---|---|
| **C0 — Критические** | 5 | Краши, утечки памяти, неработающий постпроцесс, сломанный VRAM-мониторинг |
| **C1 — Серьёзные** | 5 | Ломают геймплей, мёртвый код, null-доступы |
| **C2 — Лёгкие** | 10 | Code smells, хрупкий код, неэффективность |
| **A0 — Архитектурные** | 5 | SRP, дублирование, избыточная типизация |
| **P0 — Производительность** | 4 | Пиксельные циклы, GDNative-аллокации, рекурсивные обходы |
| **S0 — Надёжность** | 3 | Read-only файловая система, обход видимости, lifecycle |
| **ВСЕГО** | **32** | |

---

## КРИТИЧЕСКИЕ БАГИ (C0)

### BUG-C0-01: LootItem.setup() — dead code
**Файл:** `scripts/loot_system.gd:108-111`
```gdscript
func setup(type: LootType, position: Vector3) -> void:
    loot_type = type
    position = position           # ← БЕСПОЛЕЗНАЯ СТРОКА
    global_position = position
```
**Решение:** Удалить строку `position = position`.

---

### BUG-C0-02: LootSystem — доступ к null перед инициализацией
**Файл:** `scripts/loot_system.gd:36`
**Решение:** Добавить `if _player_ref == null: return` до доступа к `.alive`.

---

### BUG-C0-03: MinimapRadar — доступ к приватному полю
**Файл:** `scripts/minimap_radar.gd:128`
```gdscript
var dir := -_player_ref._mesh_root.global_transform.basis.z
```
**Решение:** Добавить публичный getter в `AdvancedPlayerController`:
```gdscript
func get_direction() -> Vector3:
    if _mesh_root != null:
        return -_mesh_root.global_transform.basis.z
    return Vector3.FORWARD
```

---

### BUG-C0-04: Audio3DManager — сигнал timeout не существует (ПОДТВЕРЖДЕНО)
**Файл:** `scripts/audio_3d_manager.gd:94`
```gdscript
player.timeout.connect(func() -> void: ...)  # ← timeout не существует!
```
**Подтверждение из официальной документации Godot 4.7:**
- https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
- Сигнал называется `finished()`, а не `timeout`
- `timeout` есть у `AnimatedSprite2D`, но НЕ у `AudioStreamPlayer3D`

**Решение:**
```gdscript
player.finished.connect(func() -> void:
    if is_instance_valid(player):
        player.queue_free()
)
```
Удалить дублирующий таймер на строке 99.

---

### BUG-C0-05: PostProcessingFX — hint_screen_texture в spatial шейдере
**Файл:** `scripts/post_processing_fx.gd:108-173`
```gdscript
shader_type spatial;
uniform sampler2D screen_tex : hint_screen_texture;
```
**Решение:** Использовать встроенные uniforms Godot 4:
```gdscript
shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
    vec2 screen_uv = SCREEN_UV;
    vec3 color = texture(SCREEN_TEXTURE, screen_uv).rgb;
    // ... остальная логика
}
```

---

## СЕРЬЁЗНЫЕ БАГИ (C1)

### BUG-C1-01: Enemy — враг "зависает" при dist >= CHASE_RANGE
**Файл:** `scripts/enemy.gd:152-167`
**Решение:** Добавить fallback к блужданию:
```gdscript
if dist < CHASE_RANGE:
    dir = to_p.normalized()
else:
    # Fallback к блужданию
    wander_timer -= delta
    if wander_timer <= 0.0 or global_position.distance_to(wander_target) < 1.5:
        _wander_pick()
    dir = (wander_target - global_position).normalized()
```

---

### BUG-C1-02: EnemyNavigation — мёртвый код
**Файл:** `scripts/enemy_navigation.gd`
**Решение:** Либо удалить файл, либо инстанциировать в `Enemy._ready()`:
```gdscript
var nav: EnemyNavigation = EnemyNavigation.new(self)
add_child(nav)
```

---

### BUG-C1-03: BugTracker — FileAccess.READ_WRITE на Windows
**Файл:** `scripts/bug_tracker.gd:767`
**Решение:** Использовать `FileAccess.APPEND` вместо `READ_WRITE`.

---

### BUG-C1-04: UIDirector — хрупкий парсинг монет
**Файл:** `scripts/ui_director.gd:421-425`
**Решение:** Добавить проверку `is_node_ready()` перед доступом к `coins_label`.

---

### BUG-C1-05: AdvancedPlayerController — очистка всего буфера при одном consumed действии
**Файл:** `scripts/advanced_player_controller.gd:289-302`
**Решение:** Удалять только consumed команду:
```gdscript
_loot_items.remove_at(i)  # Удалять только i-й элемент, а не весь массив
```

---

## ЛЁГКИЕ БАГИ (C2)

### BUG-C2-01: BugTracker — VRAM-мониторинг сломан (ПОДТВЕРЖДЕНО)
**Файл:** `scripts/bug_tracker.gd:328`
```gdscript
var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024.0 / 1024.0
```
**Подтверждение:** В Godot 4.x `RENDER_VIDEO_MEM_USED` возвращает значение в **мегабайтах**, а не байтах.
**Решение:** Убрать деление:
```gdscript
var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
```

---

### BUG-C2-02: MinimapRadar — создание текстуры каждый кадр
**Файл:** `scripts/minimap_radar.gd:112`
**Решение:** Использовать `CanvasItem.draw_*` вместо пересоздания `ImageTexture`.

---

### BUG-C2-03: UIDirector — дублирование `_dimension_scan_timer`
**Файл:** `scripts/ui_director.gd:446-449`
**Решение:** Добавить `var _dimension_scan_timer: float = 0.0` в UIDirector.

---

### BUG-C2-04: PostProcessingFX — постоянный `_try_attach_to_camera()`
**Файл:** `scripts/post_processing_fx.gd:33-42`
**Решение:** Проверять только при изменении камеры.

---

### BUG-C2-05: EnemyNavigation — доступ к path[0] без проверки
**Файл:** `scripts/enemy_navigation.gd:76`
**Решение:** Добавить `if path.is_empty(): return` перед обращением к элементам.

---

### BUG-C2-06: InputSetup — конфликт с project.godot
**Файл:** `scripts/input_setup.gd:43-58`
**Решение:** Либо полностью управлять инпутом через код, либо убрать из `project.godot`.

---

### BUG-C2-07: BugTracker — MEMORY_STATIC возвращает kB
**Файл:** `scripts/bug_tracker.gd:742`
```gdscript
float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0 / 1024.0
```
**Решение:** Заменить на `/ 1024.0` (kB → MB).

---

### BUG-C2-08: AdvancedPlayerController — static метод
**Файл:** `scripts/advanced_player_controller.gd:618`
**Решение:** Добавить `## Private` в комментарий.

---

### BUG-C2-09: World — RandomNumberGenerator зависит от платформы
**Файл:** `scripts/world.gd:641-767`
**Решение:** Добавить комментарий с версией Godot.

---

### BUG-C2-10: EnemyNavigation — создание CapsuleShape3D каждый кадр
**Файл:** `scripts/enemy_navigation.gd:94-128`
**Решение:** Удалить или инстанциировать.

---

## АРХИТЕКТУРНЫЕ ПРОБЛЕМЫ (A0)

### ARCH-A0-01: Конфликт class_name и AutoLoad
**Решение:** Убрать `class_name` из `Audio3DManager`, `LootSystem`, `MinimapRadar`, `PostProcessingFX`.

---

### ARCH-A0-02: BugTracker — 784 строки, нарушает SRP
**Решение:** Вынести в `debug_auditor.gd` с условием `if OS.is_debug_build()`.

---

### ARCH-A0-03: world.gd — 865 строк, Godot-ди
**Решение:** Разделить на `world_builder.gd` и `world.gd`.

---

### ARCH-A0-04: Дублирование навигации врагов
**Файлы:** `scripts/enemy.gd:140-176`, `scripts/enemy_navigation.gd:43-91`
**Решение:** Либо удалить встроенную навигацию из `Enemy`, либо удалить `EnemyNavigation`.

---

### ARCH-A0-05: EventBus — сигнал player_strike_landed передаёт Node3D
**Решение:** Добавить проверку `if enemy is Enemy` в слушатели.

---

## ПРОБЛЕМЫ ПРОИЗВОДИТЕЛЬНОСТИ (P0)

### PERF-P0-01: MinimapRadar — O(N²) отрисовка сетки
**Файл:** `scripts/minimap_radar.gd:76-80`
**Решение:** Использовать `Image.fill()` и `CanvasItem.draw_line()`.

---

### PERF-P0-02: UITextureFactory — 60M вызовов GDNative
**Файл:** `scripts/ui_texture_factory.gd:110-117`
**Решение:** Использовать `FastNoiseLite.get_image()` для базового шума.

---

### PERF-P0-03: BugTracker — 14 аудитов каждую секунду
**Файл:** `scripts/bug_tracker.gd:99-121`
**Решение:** Уменьшить частоту тяжёлых аудитов до 5-10 секунд.

---

### PERF-P0-04: LootSystem — линейный поиск
**Файл:** `scripts/loot_system.gd:41-51`
**Решение:** Можно оставить как есть (50 элементов).

---

## БЕЗОПАСНОСТЬ И НАДЁЖНОСТЬ (S0)

### SEC-S0-01: BugTracker — запись в res:// не работает в экспорте
**Файл:** `scripts/bug_tracker.gd:17`
**Решение:** Сразу использовать `user://` для логов.

---

### SEC-S0-02: world.gd — set() для приватного поля
**Файл:** `scripts/world.gd:128`
**Решение:** Добавить публичный метод `player.set_animation_controller(controller)`.

---

### SEC-S0-03: Enemy._die() — tween после alive = false
**Файл:** `scripts/enemy.gd:237-257`
**Решение:** Добавить `tw.set_process_mode(Node.PROCESS_MODE_ALWAYS)`.

---

## ТОП-5 ПРИОРИТЕТНЫХ ИСПРАВЛЕНИЙ

1. **BUG-C0-04** — заменить `timeout` на `finished` в Audio3DManager
2. **BUG-C2-01** — убрать двойное деление в VRAM-мониторинге
3. **BUG-C1-02** — удалить или подключить EnemyNavigation
4. **BUG-C0-01** — удалить dead code в LootItem.setup()
5. **BUG-C0-05** — исправить шейдер постпроцесса на SCREEN_TEXTURE

---

## ИСТОЧНИКИ

- https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
- https://docs.godotengine.org/en/stable/classes/class_performance.html
- https://github.com/godotengine/godot-docs/issues?q=hint_screen_texture+spatial
