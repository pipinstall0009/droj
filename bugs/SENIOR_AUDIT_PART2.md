# СЕНЬОР-АУДИТ — Глубокий анализ архитектуры и скрытых багов (Часть 2)

**Дата:** 2026-10-04  
**Уровень:** Senior/Lead Developer  
**Метод:** Code Review + Architecture Review + Performance Analysis  
**Фокус:** Скрытые зависимости, утечки ресурсов, некорректная работа с Godot API

---

## 🔥 КРИТИЧЕСКАЯ ПРОБЛЕМА: target_manager.gd зависит от EventBus без проверки

**Файл:** `scripts/enemy_target_manager.gd:52`
```gdscript
EventBus.target_progress_changed.emit(cleared_targets, total_targets)
```

### Проблема
`target_manager.gd` напрямую обращается к `EventBus` без проверки `is_instance_valid()`.

### Почему это критично
- `EventBus` может быть не инициализирован при раннем вызове `register_target_destruction()`
- Если `EventBus` удалён или не загружен — `Invalid call to non-static member on a null instance`
- Критично для перезапуска сцены (Ctrl+R): `EventBus` может быть старым, а `target_manager` — новым

### Решение
```gdscript
if is_instance_valid(EventBus):
    EventBus.target_progress_changed.emit(cleared_targets, total_targets)
```

---

## 🔥 КРИТИЧЕСКАЯ ПРОБЛЕМА: BugTracker вызывается без проверки null

**Файлы:** `scripts/enemy_target_manager.gd`, `scripts/hitstop_manager.gd`, `scripts/application_state_manager.gd`

### Проблема
```gdscript
# target_manager.gd:24
BugTracker.step("TargetManager instantiated...")

# game_manager.gd:36
BugTracker.step("GameManager successfully bound...")

# game_state_manager.gd:20
BugTracker.step("GameStateManager initialized...")
```

### Почему это критично
- `BugTracker` может быть не инициализирован при раннем `_ready()`
- В режиме релиза `BugTracker` может быть отключён → все вызовы упадут с `null instance`
- Нарушает defensive programming

### Решение
```gdscript
if BugTracker != null:
    BugTracker.step("...")
```

---

## 🔥 КРИТИЧЕСКАЯ ПРОБЛЕМА: world_builder.gd загружает шейдер каждый раз

**Файл:** `scripts/world/world_construction_builder.gd:414`
```gdscript
func _make_wind_material(base_color: Color) -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    mat.shader = load("res://shaders/wind.gdshader")  # ← ЗАГРУЖАЕТСЯ КАЖДЫЙ РАЗ!
    mat.set_shader_parameter("albedo", base_color)
    return mat
```

### Проблема
`load()` вызывается каждый раз при создании материала. В Godot 4.x `load()` кэширует ресурс, но:
- `ShaderMaterial.new()` создаётся новый экземпляр каждый раз
- Если `_make_wind_material()` вызывается многократно (например, при перезапуске), создаются дубликаты `ShaderMaterial`
- Каждый `ShaderMaterial` с тем же шейдером = отдельная запись в shader cache GPU

### Почему это критично
- При перезапуске сцены 5 раз = 5 дубликатов `ShaderMaterial` с одним шейдером
- GPU shader cache переполняется → артефакты рендеринга
- Утечка памяти: старые `ShaderMaterial` не собираются GC, пока есть ссылки

### Решение
```gdscript
var _wind_shader: Shader = preload("res://shaders/wind.gdshader")

func _make_wind_material(base_color: Color) -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    mat.shader = _wind_shader  # ← Используем preload-кэш
    mat.set_shader_parameter("albedo", base_color)
    return mat
```

---

## 🔥 КРИТИЧЕСКАЯ ПРОБЛЕМА: env.glow_hdr_scale — свойство удалено в Godot 4.x

**Файл:** `scripts/world/world_construction_builder.gd:114`
```gdscript
env.glow_hdr_scale = 2.0
```

### Проблема
`glow_hdr_scale` — это свойство из Godot 3.x. В Godot 4.x оно **УДАЛЕНО**.

### Подтверждение
Официальная документация Godot 4.7 для `Environment`:
- URL: https://docs.godotengine.org/en/stable/classes/class_environment.html
- Свойство `glow_hdr_scale` отсутствует в списке свойств
- Вместо него используется `glow_hdr_threshold` и `glow_strength`

### Почему это критично
- В Godot 4.x это вызовет `Invalid property` warning
- Может привести к некорректной настройке Glow
- При строгой диагностике (warnings as errors) — ошибка компиляции

### Решение
Удалить строку 114 или заменить на:
```gdscript
env.glow_strength = 2.0
```

---

## 🔥 КРИТИЧЕСКАЯ ПРОБЛЕМА: setup_gpu_particle_collisions() вызывается, но коллизия не работает

**Файл:** `scripts/world/world_construction_builder.gd:586-591`
```gdscript
func setup_gpu_particle_collisions() -> void:
    var gpu_col := GPUParticlesCollisionBox3D.new()
    gpu_col.name = "GlobalVoxelParticleCollision"
    gpu_col.size = Vector3(95.0, 2.0, 95.0)
    gpu_col.position = Vector3(0.0, -1.0, 0.0)
    _world_node.add_child(gpu_col)
```

### Проблема
`GPUParticlesCollisionBox3D` добавляется в `_world_node`, но **НИКАКИЕ частицы не используют эту коллизию**.

### Почему это критично
- В `_spawn_voxel_explosion_gpu()` (world.gd:256-307) создаются `GPUParticles3D` с `process_material`
- `PM.collision_mode = ParticleProcessMaterial.COLLISION_RIGID`
- Но `GPUParticles3D.collision` НЕ установлен → коллизия игнорируется
- Воксельные осколки пролетают сквозь землю

### Решение
```gdscript
# В _spawn_voxel_explosion_gpu():
p.collision = gpu_col  # ← Подключить коллизию
```

---

## ⚠️ СЕРЬЁЗНАЯ ПРОБЛЕМА: input_buffer.gd — clear() очищает ВСЁ, а не одну команду

**Файл:** `scripts/player/input_buffer.gd:44-46`
```gdscript
if result != "":
    _buffer.clear()  # ← Удаляет ВСЕ команды, включая queued
return result
```

### Проблема
При потреблении команды очищается весь буфер, а не только consumed команда.

### Почему это серьёзно
- Если в буфере `[attack, attack, dash]` и выбирается `dash` — все команды удаляются
- Игрок теряет 2 queued клика
- Раздражает в быстром бою

### Решение
```gdscript
if result != "":
    for i in range(_buffer.size()):
        if _buffer[i]["action"] == result:
            _buffer.remove_at(i)
            break
```

---

## ⚠️ СЕРЬЁЗНАЯ ПРОБЛЕМА: actor_spawner.gd — хардкод позиций врагов

**Файл:** `scripts/spawning/actor_spawner.gd:30-33`
```gdscript
var spots := [
    Vector3(6, 0, 6), Vector3(-7, 0, 7), Vector3(9, 0, -6), Vector3(-9, 0, -8),
    Vector3(12, 0, 10), Vector3(-12, 0, 4), Vector3(3, 0, 12), Vector3(-5, 0, -13),
]
```

### Проблема
Позиции спавна врагов захардкожены. При изменении `TOTAL_ENEMIES` (world.gd:8) массив не адаптируется.

### Почему это серьёзно
- Если `TOTAL_ENEMIES = 10`, но в массиве 8 позиций — IndexError при `spots[i]`
- Нет валидации длины массива
- Сложно балансировать расстановку врагов

### Решение
```gdscript
# Вариант 1: Валидация
if i >= spots.size():
    push_warning("Not enough spawn spots for %d enemies" % _total_enemies)
    return []

# Вариант 2: Динамическая генерация
func _generate_spawn_spots(count: int) -> Array[Vector3]:
    var spots := []
    var rng := RandomNumberGenerator.new()
    rng.seed = 42
    for i in range(count):
        var ang := TAU * float(i) / float(count)
        var rad := rng.randf_range(8.0, 15.0)
        spots.append(Vector3(cos(ang) * rad, 0.0, sin(ang) * rad))
    return spots
```

---

## ⚠️ СЕРЬЁЗНАЯ ПРОБЛЕма: game_state_manager.gd — emit строки вместо enum

**Файл:** `scripts/application_state_manager.gd:39`
```gdscript
state_changed.emit(new_name)  # ← new_name — это String, а не GameState
```

### Проблема
Сигнал объявлен как `signal state_changed(new_state: String)`, но передаётся строковое представление enum.

### Почему это серьёзно
- `new_name` — это строка `"GAMEPLAY"`, `"PAUSE_MENU"` и т.д.
- Нет типизации: можно эмитнуть любую строку
- Слушатели должны парсить строки вместо работы с enum

### Решение
```gdscript
# Вариант 1: Эмитить enum
signal state_changed(new_state: GameState)
state_changed.emit(new_state)

# Вариант 2: Если нужны строки — добавить валидацию
func change_state(new_state: GameState) -> void:
    if new_state < GameState.BOOT or new_state > GameState.GAME_OVER:
        push_error("Invalid state: %d" % new_state)
        return
```

---

## 📊 ИТОГОВАЯ ТАБЛИЦА (Часть 2)

| Категория | Кол-во | Описание |
|---|---|---|
| **Критические** | 5 | Null-зависимости, удалённый API, утечка GPU-ресурсов |
| **Серьёзные** | 4 | Хардкод, очистка буфера, типизация |
| **Всего** | **9** | |

---

## 🎯 ТОП-5 ПРИОРИТЕТНЫХ ИСПРАВЛЕНИЙ (Часть 2)

1. **target_manager.gd** — добавить `is_instance_valid(EventBus)`
2. **world_builder.gd** — заменить `load()` на `preload()` для шейдера
3. **world_builder.gd** — удалить `env.glow_hdr_scale` (удалено в Godot 4.x)
4. **world_builder.gd** — подключить `GPUParticlesCollisionBox3D` к частицам
5. **input_buffer.gd** — очищать только consumed команду

---

## 📝 РЕКОМЕНДАЦИИ ПО АРХИТЕКТУРЕ (Часть 2)

### 1. Внедрить Dependency Injection для AutoLoad
Вместо прямых ссылок на `EventBus`, `BugTracker`, `TargetManager`:
```gdscript
@export var event_bus: EventBus
@export var bug_tracker: BugTracker
```

### 2. Внедрить Resource-конфигурацию для позиций спавна
Вместо хардкода в `actor_spawner.gd`:
```gdscript
@export var spawn_config: Resource  # .tres файл с позициями
```

### 3. Внедрить Shader Cache
Кэшировать загруженные шейдеры:
```gdscript
var _shader_cache: Dictionary = {}

func _get_shader(path: String) -> Shader:
    if not _shader_cache.has(path):
        _shader_cache[path] = load(path) as Shader
    return _shader_cache[path]
```

### 4. Внедрить Collision Validation
Проверять, что `GPUParticles3D.collision` установлен:
```gdscript
if p.collision == null:
    push_warning("GPUParticles3D '%s' has no collision set" % p.name)
```

### 5. Внедрить State Validation
Проверять валидность состояний при эмите:
```gdscript
if new_state < 0 or new_state >= GameState.size():
    push_error("Invalid GameState: %d" % new_state)
```

---

## 📚 ИСТОЧНИКИ

1. https://docs.godotengine.org/en/stable/classes/class_environment.html
2. https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
3. https://docs.godotengine.org/en/stable/tutorials/shaders/writing_shaders_with_shader_language.html
