# CONSPECT — «Ведьмак из 90-х 3D»

> Полная архитектурная спецификация проекта. Уровень: Senior Architect / Tech Lead.
> Создано: 2026-10-07. Движок: Godot 4.7 (GDScript 2.0).

---

## 1. ОБЩИЙ ОБЗОР ПРОЕКТА

### 1.1. Название и жанр
- **Полное название:** «Ведьмак из 90-х 3D» (The Witcher from the 90s 3D)
- **Жанр:** Low-poly 3D action / Hack-and-slash с комбо-системой
- **Камера:** TPS (Third-Person Shooter), вид за плечом
- **Сеттинг:** Ночная low-poly деревня с избами, кострами, фонарями, лесом и скалами
- **Визуальный стиль:** Ретро-вайб 90-х + кибер-роботы + glow-эmissive материал
- **Целевая аудитория:** Инди-геймеры, фанаты low-poly эстетик

### 1.2. Ключевые особенности
- Комбо-систа ударов меча (3 ступени, ритм-клик ЛКМ)
- Приоритетный стек Hit-Stop (заморозка кадров при попадании)
- GPU-взрывы (VoxelExplosion_GPU) — ноль нагрузки на CPU-физику
- Процедурные текстуры HUD (2048×2048, кэш PNG)
- 3D-аудио менеджер (шаги, атаки, окружение)
- Постобработка: DoF, Chromatic Aberration, Film Grain, Vignette
- Миникарта-радар (CanvasItem.draw_* GPU-рендеринг)
- Система лута (зелья, монеты, кристаллы)
- Навигация врагов (NavigationAgent3D + Obstacle Avoidance)
- Процедурная анимация скелета (Bone-mode fallback)

### 1.3. Технические характеристики
- **Разрешение:** 1920×1080 (viewport)
- **Stretch mode:** canvas_items
- **Тонмаппинг:** ACES (кинематографичный контраст)
- **Освещение:** DirectionalLight3D (луна) + OmniLight3D (костры, фонари)
- **Тени:** Только луна (тени фонарей/костров выключены для производительности)
- **SSAO:** Включён (глубина на стыках)
- **SDFGI:** Выключен (белые артефакты на тёмных сценах)
- **Volumetric Fog:** Выключен (~30-40% FPS падение)
- **Glow:** Включён (bloom вокруг эмиссивных элементов)
- **Туман:** Экспоненциальный (density 0.014)

### 1.4. Управление
| Действие | Клавиша |
|---|---|
| Движение | WASD / Стрелки |
| Атака | ЛКМ (Left Mouse Button) |
| Рывок (Dash) | Space / ПКМ (Right Mouse Button) |
| Перезапуск | Ctrl+R |
| Взаимодействие | E (задел на будущее) |

---

## 2. АРХИТЕКТУРНЫЕ ПАТТЕРНЫ

### 2.1. Event Bus (Decoupled Messenger Pattern)
- **Класс:** `EventBus` (Autoload, первый в load-order)
- **Роль:** Единственный «нервный узел» игры
- **Принцип:** Компоненты общаются через шину, не зная друг о друге
- **Защита:** Все динамические объекты передают себя аргументом `origin`
- **Валидация:** Слушатели обязаны использовать `is_instance_valid()` перед использованием
- **Процесс-мод:** `PROCESS_MODE_ALWAYS` (работает при паузе игры)
- **Логирование:** Отложено через `call_deferred()` (после готовности всех Autoload)

### 2.2. State Machine (FSM)
- **Класс:** `GameStateManager` (Autoload)
- **Состояния:** BOOT → MAIN_MENU → GAMEPLAY ↔ PAUSE_MENU → GAME_OVER
- **Пауза:** Централизованная через `get_tree().paused`
- **Signal:** `state_changed(new_state: String)`
- **Защита:** `PROCESS_MODE_ALWAYS` — UI жив при паузе

### 2.3. Priority Stack (Hit-Stop Impact Matrix)
- **Класс:** `GameManager` (Autoload)
- **Принцип:** Если за один кадр несколько ударов — фриз НЕ игнорируется, а углубляется
- **Параметры:** `duration` (длительность), `scale` (степень замедления)
- **Возврат:** Нелинейный cubic ease-out (экспонента 2.5)
- **Signal:** `hitstop_finished`

### 2.4. Defensive Programming
- **Принцип:** Все публичные методы валидируют входящие аргументы
- **Методы:** `is_instance_valid()`, проверки на `null`, `<= 0`
- **Логирование:** `BugTracker.step()` / `BugTracker.dump_critical_error()`
- **Критические ошибки:** Прерывают выполнение, логируют путь к скрипту

### 2.5. Deterministic Explicit Disposal
- **Класс:** `DebrisFactory`
- **Принцип:** Перед `queue_free()` родительского `RigidBody3D` фабрика принудительно освобождает дочерние `MeshInstance3D` / `CollisionShape3D` через `.free()`
- **Результат:** Ноль нод-сирот, ноль утечек RAM/VRAM при массовых взрывах

### 2.6. Material Caching
- **Метод:** `_get_or_create_material()` в `WorldBuilder`
- **Принцип:** Одинаковые параметры → один `Resource` (меньше памяти, меньше draw calls)
- **Ключ:** Строковое соответствие параметров (albedo, roughness, metallic, emission)

### 2.7. MultiMesh Batching
- **Принцип:** Одна геометрия → один draw call на тип
- **Применение:** Камни (16 → 1), трава (144 → 1), деревья (стволы + кроны = 2), скалы (1), забор (1)
- **Результат:** Снижение draw calls с ~200 до ~10

### 2.8. Procedural Texture Generation
- **Класс:** `UITextureFactory` (static util)
- **Разрешение:** 2048×2048 RGBA8
- **Кэш:** Память (Dictionary) → Диск (PNG в `user://ui_textures/`) → Генерация
- **Производительность:** FastNoiseLite.get_image() — быстрая C++-реализация без per-pixel вызовов из GDScript
- **Текстуры:** iron_dark, steel_bright, steel_frame, gold_antique, blood_sludge, blood_vignette

---

## 3. СЦЕНА И ИЕРАРХИЯ УЗЛОВ

### 3.1. Корневая сцена: world.tscn
- **Тип:** World3D
- **Контейнеры:**
  - `$World` — геометрия мира (земля, деревня, ландшафт)
  - `$Actors` — игрок и враги
  - `$UI` — CanvasLayer с HUD
  - `$PostProcessing` — постобработка (DoF, Chromatic Aberration)
  - `$Audio` — 3D-аудио менеджер
  - `$LootSystem` — система лута
  - `$MinimapRadar` — миникарта

### 3.2. Иерархия Actors
```
$Actors/
├── Player (AdvancedPlayerController)
│   ├── _mesh_root (Node3D)
│   │   ├── Torso (MeshInstance3D)
│   │   ├── Head (MeshInstance3D)
│   │   ├── Eye_L / Eye_R (MeshInstance3D, emissive red)
│   │   ├── ChestStrip (MeshInstance3D, emissive)
│   │   ├── Arm_L / Arm_R (MeshInstance3D)
│   │   └── Leg_L / Leg_R (MeshInstance3D)
│   ├── CameraRig (Node3D)
│   │   └── Camera3D (AdvancedCamera3D)
│   ├── Sword (MeshInstance3D)
│   ├── PlayerAnimationController
│   └── PlayerStateController (Node)
│       ├── PlayerStateMachine (RefCounted)
│       ├── PlayerMovementController
│       ├── PlayerCombatController
│       └── InputBuffer
│
└── Enemy (CharacterBody3D)
    ├── MeshRoot (Node3D)
    │   ├── Torso / Head / Eye_L / Eye_R / ChestStrip
    │   └── Arm_L / Arm_R / Leg_L / Leg_R
    ├── CollisionShape3D (CapsuleShape3D h=2.0 r=0.45)
    └── NavigationAgent3D (создаётся кодом в _ready)
        └── EnemyStateMachine (RefCounted)
            ├── EnemyStatePatrol
            ├── EnemyStateChase
            ├── EnemyStateAttack
            ├── EnemyStateStagger
            └── EnemyStateDead
```

### 3.3. Иерархия World
```
$World/
├── Ground (StaticBody3D)
│   ├── MeshInstance3D (BoxMesh 90×2×90)
│   └── CollisionShape3D (BoxShape3D)
├── Village (StaticBody3D)
│   ├── House_1 (StaticBody3D)
│   │   ├── Walls (MeshInstance3D)
│   │   ├── Roof (MeshInstance3D, PrismMesh)
│   │   ├── Window (MeshInstance3D, emissive)
│   │   └── CollisionShape3D
│   ├── House_2
│   ├── LampPosts (5× StaticBody3D)
│   │   ├── Shaft (MeshInstance3D, CylinderMesh)
│   │   ├── LampGlow (MeshInstance3D, SphereMesh, emissive)
│   │   ├── CollisionShape3D
│   │   └── OmniLight3D (shadow=false, мигающий)
│   ├── FireBarrels (3× StaticBody3D)
│   │   ├── Barrel (MeshInstance3D)
│   │   ├── Ember (MeshInstance3D, emissive)
│   │   ├── CollisionShape3D
│   │   └── OmniLight3D (shadow=false)
│   └── Crates (3× StaticBody3D)
├── Terrain (MultiMeshInstance3D)
│   ├── Hills (5× StaticBody3D, SphereMesh)
│   ├── Rocks (1× MultiMeshInstance3D, 16 instances)
│   ├── Grass (1× MultiMeshInstance3D, 144 instances, wind shader)
│   ├── Cliffs (1× MultiMeshInstance3D, 14 instances)
│   ├── Trees (2× MultiMeshInstance3D: trunks + crowns, 12 trees)
│   └── Fence (1× MultiMeshInstance3D, 48 rails)
└── GPUParticleCollision (GPUParticlesCollisionBox3D)
```

### 3.4. Иерархия UI
```
$UI/ (CanvasLayer)
├── CombatUI (Control)
│   ├── BossHealthBar (TextureRect)
│   │   ├── Background (TextureRect, iron_dark)
│   │   ├── Fill (TextureRect, blood_sludge)
│   │   └── Frame (TextureRect, steel_frame + gold_antique)
│   ├── ComboCounter (Label)
│   ├── CoinsDisplay (Label)
│   └── DamageNumbers (CanvasLayer)
│       └── DamageNumber (Label, animated)
├── PostProcessingUI (CanvasLayer)
│   └── PostProcessQuad (MeshInstance3D, shader)
└── MinimapRadar (Control)
    ├── RadarRect (TextureRect, background)
    └── (draw signal handler)
```

---

## 4. AUTOLOAD СИНГЛТОНЫ

### 4.1. EventBus (первый в load-order)
```gdscript
class_name EventBus
extends Node

# Player Pipeline
signal player_hp_changed(current: float, max_value: float)
signal player_died
signal player_rhythm_triggered(state: String, combo_step: int)
signal player_strike_landed(enemy: Node3D, damage_delivered: float)
signal camera_impulse_requested(direction: Vector3, strength: float)
signal player_coins_changed(amount: int)

# Enemy Pipeline
signal enemy_spawned(enemy: Node3D)
signal enemy_damaged(enemy: Node3D, current_hp: float, max_hp: float)
signal enemy_died(enemy: Node3D)

# Systems Pipeline
signal target_progress_changed(cleared: int, total: int)
signal level_completed
```

### 4.2. BugTracker
- **Роль:** Логирование и отладка
- **Методы:** `step(message)`, `dump_critical_error(message, script_path)`
- **Режим:** `PROCESS_MODE_ALWAYS`
- **Путь логов:** `user://ai_debug.log`

### 4.3. GameManager
```gdscript
class_name GameManager
extends Node

signal hitstop_finished

# Методы
func apply_hitstop(duration: float = 0.07, scale: float = 0.1) -> void
func hitstop() -> void  # legacy compatibility
```

### 4.4. GameStateManager
```gdscript
class_name GameStateManager
extends Node

enum GameState { BOOT, MAIN_MENU, GAMEPLAY, PAUSE_MENU, GAME_OVER }
signal state_changed(new_state: String)

func change_state(new_state: GameState) -> void
func is_gameplay_active() -> bool
```

### 4.5. TargetManager
```gdscript
# НЕ class_name — конфликт с автолоадом
extends Node

signal progress_changed(cleared: int, total: int)
signal level_completed

@export var total_targets: int = 8
var cleared_targets: int = 0
var _is_level_completed: bool = false

func register_target_destruction(target_node: Node3D) -> void
```

---

## 5. ИГРОК (AdvancedPlayerController)

### 5.1. Общая информация
- **Класс:** `AdvancedPlayerController` (extends CharacterBody3D)
- **Группа:** `"player"`
- **Спавн:** Позиция (0, 0.5, 0) — на 0.5м выше пола для фиксации от проваливания
- **Слой коллизии:** 1 (мир), маска: 1 (только мир, без врагов)
- **Создание:** `ActorSpawner.spawn_player()` → возвращает ссылку оркестратору

### 5.2. Публичные свойства
```gdscript
@export var player_hp: float = 100.0
@export var player_max_hp: float = 100.0
const SPEED := 5.0
const JUMP_VELOCITY := 4.5
const SPRINT_SPEED := 8.0
const DASH_SPEED := 15.0
const DASH_DURATION := 0.25
const DASH_COOLDOWN := 1.0
const MAX_HP := 100.0
var alive := true
```

### 5.3. Публичные сигналы
```gdscript
signal hp_changed(current: float, max_value: float)
signal died
signal attacked(enemy: Enemy)
```

### 5.4. Публичные методы
```gdscript
func take_damage(amount: float, from_pos: Vector3) -> void
func heal(amount: float) -> void
func get_player_hp() -> float
func get_player_max_hp() -> float
func get_player_position() -> Vector3
func get_facing_direction() -> Vector3
func apply_facing_yaw(yaw: float) -> void
func animate_sword(angle: float) -> void
func emit_attacked(enemy: Enemy) -> void
```

### 5.5. Внутренняя структура
```
AdvancedPlayerController (CharacterBody3D)
├── _mesh_root (Node3D) — визуальная модель
│   └── PlayerModel (Node3D, GLB-модель из res://assets/models/player/player.glb)
│       ├── Skeleton3D (скелет, импортирован из glTF)
│       ├── MeshInstance3D (mesh-части модели)
│       └── AnimationPlayer (анимационные клипы из glTF)
├── PlayerAnimationTree (AnimationTree, создаётся программно)
│   └── AnimationNodeStateMachine (E3 StateMachine)
│       ├── Idle / Locomotion (BlendSpace1D) / Attack / Dash
│       ├── Jump / Fall / Land / Stun / Dead
│       └── Кроссфейды: XFADE_* (см. 5.11)
├── CameraRig (Node3D) — привязка камеры
│   └── Camera3D (AdvancedCamera3D)
├── Sword (MeshInstance3D) — меч игрока (внутри GLB)
├── PlayerAnimationController (E3: AnimationTree + StateMachine)
├── PlayerStateController (Node) — FSM-контейнер
│   ├── PlayerStateMachine (RefCounted) — FSM
│   ├── PlayerMovementController — физика движения
│   ├── PlayerCombatController — боевая логика
│   └── InputBuffer — буферизация ввода
└── AudioStreamPlayer3D — 3D-звук шагов
```

### 5.6. PlayerStateMachine (FSM)
```gdscript
class_name PlayerStateMachine
extends RefCounted

enum State { IDLE, MOVE, ATTACK, DASH, STUN, DEAD }
signal state_changed(from_state: State, to_state: State)

var current_state: State = State.IDLE

func get_state() -> State
func set_state(new_state: State) -> bool
func can_dash() -> bool  # IDLE, MOVE, ATTACK
func can_attack() -> bool  # IDLE, MOVE, ATTACK
```

### 5.7. PlayerMovementController
- **Роль:** Физика движения, гравитация, прыжки, спринт, рывок
- **Гравитация:** Стандартная Godot (9.8 м/с²)
- **Спринт:** Увеличение скорости до 8.0 (по требованию)
- **Рывок (Dash):**
  - Скорость: 15.0 на 0.25 сек
  - Кулдаун: 1.0 сек
  - Приоритет в InputBuffer: DASH > ATTACK
  - Отменяет замах/активную атаку

### 5.8. InputBuffer
```gdscript
class_name InputBuffer
extends RefCounted

const INPUT_BUFFER_TTL_MS := 200  # время жизни команды
const COMMAND_DASH := "dash"
const COMMAND_ATTACK := "attack"

func push(action: String) -> void
func purge_stale_commands() -> void
func consume_command() -> String  # приоритет: DASH > ATTACK
func clear() -> void
func is_empty() -> bool
```

### 5.9. PlayerCombatController
```gdscript
# Фрейм-даты комбо (Anticipation / Active / Recovery)
const ANTICIPATION := [0.16, 0.18, 0.20]  # замах по 3 ступеням
const ACTIVE_DURATION := 0.10               # окно нанесения урона
const RECOVERY := [0.26, 0.28, 0.30]        # выход из анимации
const MAX_COMBO := 3
const BASE_DAMAGE := [28.0, 42.0, 66.0]     # урон по ступеням
const ATTACK_RADIUS := 2.5                   # радиус конуса
const ATTACK_HALF_ANGLE := deg_to_rad(65.0)  # половина угла конуса
const MAGNET_RADIUS := 4.0                   # магнитный доводчик

# Подфазы: anticipation → active → recovery
# Уникальный attack_id для защиты от двойного урона
static var _attack_id_counter: int = 0

func start_attack() -> void
func enter_active_phase() -> void
func enter_recovery_phase() -> void
func resolve_hits() -> void  # физический расчёт урона в конусе
func execute_strike_magnetism() -> void  # авто-доводчик корпуса
```

### 5.10. Комбо-систа
- **Ступени:** 1 (28 урона) → 2 (42 урона) → 3 (66 урона)
- **Механика:** Каждый клик ЛКМ = следующий удар
- **Удержание:** Комбо держится, пока игрок кликает в ритм
- **Ресет:** Если игрок перестаёт кликать — сброс до ступени 1
- **Анимация меча:** `animate_sword(-1.15)` (anticipation), `animate_sword(1.35)` (active), `animate_sword(-0.55)` (recovery)

### 5.11. PlayerAnimationController (E3)
```gdscript
class_name PlayerAnimationController
extends Node3D

enum Mode { ANIMATION_TREE, ANIMATION_PLAYER, BONES }

# CLIP_ALIASES: logical -> glTF-имена (idle/walk/run/attack/dash/jump/fall/land/stun/death)
# STATE_*: StringName-константы состояний StateMachine
# BLEND_RUN_SPEED = SPEED (5.0), BLEND_SPRINT_SPEED = SPRINT_SPEED (8.0)
# XFADE_*: кроссфейды переходов (Loco=0.2, Attack=0.1, Dash=0.0, Stun=0.05, Dead=0.2)

func setup(mesh_root: Node) -> void     # ищет AnimationPlayer, строит AnimationTree
func update_animation(velocity, attacking, aim_yaw) -> void  # вызывается из _physics_process
func get_mode() -> Mode
```

**Поток анимации:**
```
Player._physics_process()
  → PlayerAnimationController.update_animation(velocity, attacking, aim_yaw)
    → _classify(speed, vy, attacking) → StringName (STATE_IDLE/LOCO/ATTACK/DASH/JUMP/FALL/LAND/STUN/DEAD)
    → _request_state(want)
      → Mode.ANIMATION_TREE: _playback.travel(state) + BlendSpace1D по скорости
      → Mode.ANIMATION_PLAYER: _anim_player.play(target, xfade)
      → Mode.BONES: legacy procedural (fallback)
```

**Blend-локомоция:**
- `AnimationNodeBlendSpace1D` для walk↔run↔sprint
- Позиции: walk=0.0, run=5.0 (SPEED), sprint=8.0 (SPRINT_SPEED)
- Плавный бленд по `velocity.length()`, ноль рывков

**StateMachine-переходы:**
- Loco ↔ Idle: xfade 0.2
- Attack из Idle/Loco: xfade 0.1, возврат 0.1
- Dash: SWITCH_MODE_IMMEDIATE (0.0 xfade), отменяет attack
- Jump→Fall→Land: цепочка для воздушной фазы
- Stun/Dead: из любого активного состояния

### 5.12. Каскад анимации (E3)
```
Player._physics_process()
  → PlayerAnimationController.update_animation(velocity, attacking, aim_yaw)
    → _classify(speed, vy, attacking)
      → attacking → STATE_ATTACK
      → vy < -1.0 → STATE_FALL
      → vy > 0.5 → STATE_JUMP
      → speed >= 10.0 → STATE_DASH
      → speed < 0.5 → STATE_IDLE
      → else → STATE_LOCO
    → _request_state(want)
      → Mode.ANIMATION_TREE: _playback.travel(state)
        → BlendSpace1D: _anim_tree.set(^"parameters/Locomotion/blend_position", clampf(speed, 0, 8))
      → Mode.ANIMATION_PLAYER: _anim_player.play(target, xfade)
      → Mode.BONES: legacy procedural (fallback)
```

**StateMachine-переходы:**
```
Idle ↔ Locomotion (xfade 0.2)
Idle → Attack → Idle/Loco (xfade 0.1)
Loco → Attack → Idle/Loco (xfade 0.1)
Idle/Loco/Attack → Dash (IMMEDIATE), Dash → Idle/Loco (xfade 0.1)
Idle/Loco → Jump → Fall → Land → Idle/Loco
Любой → Stun (xfade 0.05)
Любой → Dead (xfade 0.2)
```

---

## 6. ВРАГИ (Enemy)

### 6.1. Общая информация
- **Класс:** `Enemy` (extends CharacterBody3D)
- **Группа:** `"enemies"`
- **Внешний вид:** Кубический робот-гуманоид (low-poly, metallic materials)
- **Создание:** `ActorSpawner.spawn_enemies()` → 8 врагов на старте

### 6.2. Базовые параметры
```gdscript
const SPEED := 2.6
const CHASE_RANGE := 22.0
const ATTACK_RANGE := 1.9
const ATTACK_COOLDOWN := 1.8
const DAMAGE := 5.0
const STAGGER_DURATION_MS := 400.0
const KNOCKBACK := 4.5
const MAX_HP := 110.0
```

### 6.3. Визуальная модель
```
Enemy (CharacterBody3D)
├── MeshRoot (Node3D) — визуальная модель, именуется через @export mesh_root_path
│   ├── Torso (BoxMesh, grey metallic 0.55)
│   ├── Head (BoxMesh, dark metallic 0.7)
│   ├── Eye_L (BoxMesh, red emissive)
│   ├── Eye_R (BoxMesh, red emissive)
│   ├── ChestStrip (BoxMesh, orange emissive)
│   ├── Arm_L / Arm_R (CylinderMesh, dark)
│   └── Leg_L / Leg_R (CylinderMesh, dark)
├── CollisionShape3D (CapsuleShape3D, h=2.0, r=0.45)
└── NavigationAgent3D (создаётся кодом в _ready)
```
**Примечание:** В сцене `enemy.tscn` корневая нода `CharacterBody3D` должна содержать дочернюю ноду `MeshRoot` (или задать альтернативный путь в Inspector). Внутренние ноды `MeshRoot` — `Eye_L`, `Eye_R`, `ChestStrip` — регистрозависимые, используются для гашения эмиссива при смерти.

### 6.4. Слои коллизий
- **collision_layer:** 2 (враги)
- **collision_mask:** 1 (мир) — враги НЕ сталкиваются друг с другом
- **Оптимизация:** Нет N×N парных коллизий, враги не «слипаются» в кучу

### 6.5. Поведенческая логика (_physics_process)
```
_physics_process делегирует в EnemyStateMachine.physics_process(delta).
Текущий стейт — EnemyStateMachine.State enum (PATROL/CHASE/ATTACK/STAGGER/DEAD).

Пайплайн кадра:
1. Если не alive → return
2. Уменьшить attack_ready, _player_check_cooldown
3. FSM: текущий стейт обрабатывает логику
   ├─ PATROL: wander + aggro-check (squared distance)
   ├─ CHASE: repath to player + aggro-loss + attack-request
   ├─ ATTACK: windup → deal damage → recovery → back to CHASE
   ├─ STAGGER: decay knockback → recover to CHASE/PATROL
   └─ DEAD: no-op
4. State sets _movement_intent (horizontal) + _use_navmesh flag
5. Gravity: vy = -GRAVITY if not on floor
6. NavMesh: NavigationAgent3D.desired_velocity + velocity_computed callback
   или direct move_and_slide (STAGGER knockback, DEAD)
7. move_and_slide()
```

### 6.6. Stagger-механика
- **Длительность:** 400 мс после получения урона
- **Вход:** через `EnemyStateMachine.begin_stagger(knockback_vel, duration_ms/1000.0)`, вызывается из `Enemy.take_damage()`
- **Эффект:** полная блокировка логики, физический откат (knockback с decay)
- **Визуал:** сжатие меша — `Enemy.play_stagger_visual()` (Tween 0.05s in / 0.3s out)
- **Выход:** автоматический переход в CHASE (если игрок в aggro-радиусе) или PATROL

### 6.7. Смерть врага
```gdscript
func _die() -> void:
    alive = false
    remove_from_group("enemies")
    collision_layer = 0  # CONSPECT 6.7: disable all collisions
    if _nav_agent != null:
        _nav_agent.avoidance_enabled = false
    health_changed.emit(0.0, MAX_HP)
    EventBus.enemy_died.emit(self)
    died.emit(self)
    _state_machine.transition_to(EnemyStateMachine.State.DEAD)
```
Визуальный пайплайн (падение на бок + scale down + гашение эмиссива) перенесён в `EnemyStateDead.enter()` → `Enemy.play_death_visual()`. Порядок событий в пайплайне 9.2 сохранён.

### 6.8. Сигналы врага
```gdscript
signal died(enemy: Enemy)
signal health_changed(current: float, max_value: float)
```

### 6.9. Навигация и структура нод
`EnemyNavigation` удалён. Навигация теперь — `NavigationAgent3D` как дочерняя нода `Enemy`, создаётся в `Enemy._setup_navigation_agent()`. Константы `NAVIGATION_UPDATE_INTERVAL=0.2`, `ARRIVE_DISTANCE=1.5`, `OBSTACLE_AVOIDANCE_RADIUS=3.0` переехали в `EnemyStateChase.REPATH_INTERVAL`, `Enemy.NAV_ARRIVE_DISTANCE`, `Enemy.NAV_AGENT_RADIUS` соответственно.

**Новая структура нод:**
```
Enemy (CharacterBody3D)
├── MeshRoot (Node3D)
│   ├── Torso / Head / Eye_L / Eye_R / ChestStrip / Arm_L/R / Leg_L/R
├── CollisionShape3D (CapsuleShape3D h=2.0 r=0.45)
└── NavigationAgent3D (создаётся кодом в _ready)
```

---

## 7. МИР (World & WorldBuilder)

### 7.1. World (world.gd) — Оркестратор
- **Роль:** Главный контроллер сцены, связывает все системы
- **Инициализация:** `_ready()` → setup_world() → setup_actors() → setup_ui()
- **Боевая логика:** Подключение сигналов смерти врагов к TargetManager

### 7.2. WorldBuilder (world_builder.gd)
- **Роль:** Строит ночной low-poly ландшафт, деревню, окружение
- **Не создаёт:** Игрока, врагов (это ActorSpawner)

#### Методы WorldBuilder
```gdscript
func initialize(world_root, world_node)
func setup_environment()   # Небо, освещение, туман, SSAO, Glow, ACES
func setup_lights()        # DirectionalLight3D (луна)
func build_ground()        # StaticBody3D (90×2×90) + дороги
func build_village()       # Избы, фонари, костры, ящики
func build_terrain()       # Холмы, камни, трава, скалы, деревья, забор
func setup_gpu_particle_collisions()  # GPUParticlesCollisionBox3D
```

### 7.3. Environment (настройки рендера)
```gdscript
# Небо: ProceduralSkyMaterial (индиго/фиолетовый, без солнца)
sky_top_color = Color(0.02, 0.03, 0.11)
sky_horizon_color = Color(0.11, 0.045, 0.17)

# Тонмаппинг: ACES (exposure 1.2)
# SDFGI: OFF (артефакты на тёмных сценах)
# SSAO: ON (radius 1.2, intensity 2.0, power 1.5)
# SSIL: OFF (дорогой)
# Volumetric Fog: OFF (~30-40% FPS падение)
# Экспоненциальный туман: density 0.014

# Glow: intensity 0.8, strength 1.0, bloom 0.2
# Луна: DirectionalLight3D (energy 1.35, color 0.66/0.72/0.9)
# Тени: только луна (shadow_enabled = true)
```

### 7.4. ActorSpawner (actor_spawner.gd)
```gdscript
func initialize(actors_root, total_enemies)
func spawn_player() -> AdvancedPlayerController
func spawn_enemies() -> Array[Enemy]  # 8 позиций на карте

# Позиции спавна врагов:
# (6,0,6), (-7,0,7), (9,0,-6), (-9,0,-8),
# (12,0,10), (-12,0,4), (3,0,12), (-5,0,-13)
```

### 7.5. InputSetup (input_setup.gd)
- **Роль:** Автоматическая настройка InputMap при первом запуске
- **Жёсткое разделение рук:**
  - БОЕВАЯ рука (правая): атака — строго ЛКМ
  - МАНЕВРЕННАЯ рука (левая): рывок — Space + дубль на ПКМ
- **Камера:** Полностью автономна (AdvancedCamera3D)

---

## 8. ДОПОЛНИТЕЛЬНЫЕ СИСТЕМЫ

### 8.1. Audio3DManager (audio_3d_manager.gd)
```gdscript
class_name Audio3DManager
extends Node

# AudioBus: SFX, Music, Ambience
# Методы:
static func play_3d_sound(position, stream, range=8.0, volume=-6.0)
func play_step(position, delta)           # шаги игрока
func play_attack(position)                # звук атаки
func play_hit(position)                   # звук попадания
func play_enemy_death(position)           # звук смерти врага
func set_ambience(stream)                 # фоновая атмосфера
func set_music(stream)                    # музыка
func load_audio_assets()                  # загрузка из res://assets/sounds/
```

### 8.2. LootSystem (loot_system.gd)
```gdscript
class_name LootSystem
extends Node3D

enum LootType { HEALTH_POTION, COIN, GEM }
const SPAWN_RADIUS := 0.8
const PICKUP_RADIUS := 1.5
const MAX_LOOT := 50

# Спавн при смерти врагов:
func spawn_loot(position, loot_type, quantity=1)

# Подбор при контакте с игроком:
# HEALTH_POTION → heal(30.0)
# COIN → EventBus.player_coins_changed.emit(10)
# GEM → EventBus.player_coins_changed.emit(50)

# Вложенный класс LootItem extends Node3D
# Типы: красная сфера (зелье), золотой диск (монета), зелёный кристалл (gem)
# Анимация: bobbing + rotation
```

### 8.3. PostProcessingFX (post_processing_fx.gd)
```gdscript
class_name PostProcessingFX
extends Node

# Эффекты:
# - DoF (Depth of Field) — размытие фона
# - Chromatic Aberration — разведение каналов RGB
# - Film Grain — зерно плёнки
# - Vignette — затемнение краёв
# - Цветокоррекция: тёплые тени, холодные света (pow(0.95, 1.0, 1.05))

# Методы:
func _set_dof(strength)
func _set_chromatic_aberration(strength)
func _set_film_grain(amount)
func _set_vignette(intensity)
func set_enabled(enabled)
func apply_game_effects()  # CA/vignette при низком HP
```

### 8.4. MinimapRadar (minimap_radar.gd)
```gdscript
class_name MinimapRadar
extends Control

const RADAR_SIZE := Vector2(180, 180)
const MAX_RADIUS := 30.0  # метры на радаре

# Отрисовка через CanvasItem.draw_* (GPU):
# - Враги: красные точки (Color 1.0, 0.2, 0.15)
# - Игрок: белый треугольник (направление взгляда)
# Фон: тёмный круг с сеткой (ImageTexture, создаётся один раз)
```

### 8.5. DebrisFactory (debris_factory.gd)
```gdscript
class_name DebrisFactory
extends Node

# Deterministic Explicit Disposal:
# Перед queue_free() → .free() для дочерних MeshInstance3D / CollisionShape3D
const MAXIMUM_SYSTEM_NODES_THRESHOLD: int = 450

static func spawn_robot_shards(scene_tree, spawn_position, shard_count=6)
static func _dispose_shard(shard_body, mesh_instance, collision_shape)

# Параметры осколков:
# - BoxMesh (0.14-0.36 куб)
# - Metallic 0.8, roughness 0.35
# - Раскалённые осколки светятся (emission)
# - Bounce 0.4, friction 0.25
# - Время жизни: 1.6-2.8 сек
```

### 8.6. UITextureFactory (ui_texture_factory.gd)
```gdscript
class_name UITextureFactory
extends Object

# Константы: SIZE = 2048, CACHE_DIR = "user://ui_textures"
# Кэш: memory (Dictionary) → disk (PNG) → generation

static func iron_dark() -> Texture2D     # кованое железо
static func steel_bright() -> Texture2D  # шлифованная сталь
static func steel_frame() -> Texture2D   # рама с заклёпками
static func gold_antique() -> Texture2D  # старое гравированное золото
static func blood_sludge() -> Texture2D  # густая запёкшаяся кровь
static func blood_vignette() -> Texture2D  # кровавая виньетка экрана смерти
static func flat_color(color: Color) -> Texture2D  # плоская заливка
```

### 8.7. AdvancedCamera3D (advanced_camera_3d.gd)
```gdscript
class_name AdvancedCamera3D
extends Camera3D

# TPS Auto-Camera: вид за плечом героя
@export var target_player: CharacterBody3D
@export var follow_speed: float = 7.0
@export var default_offset: Vector3 = Vector3(0, 2.6, 5.0)
@export var velocity_lead_factor: float = 1.4

# Lead-смещение по ходу бега:
# lead.z = -clampf(speed / 8.0, 0.0, 1.0) * velocity_lead_factor * 0.35

# Hit-Shake:
func apply_impulse_shake(intensity)
# Decay: _shake_intensity -= _shake_decay * delta (7.5)
```

### 8.8. VoxelExplosion_GPU (в world.gd)
- **Роль:** Аппаратный GPU-взрыв при смерти врага
- **Механизм:** GPUParticles3D + ShaderMaterial
- **Особенность:** Ноль нагрузки на CPU-физику
- **Collision:** GPUParticlesCollisionBox3D (отскок от пола силами GPU)

---

## 9. ПОТОКИ ДАННЫХ И СИГНАЛОВ

### 9.1. Поток урона (Damage Pipeline)
```
[Игрок: ЛКМ клик]
    → InputBuffer.push("attack")
    → PlayerMovementController.consume_command() → "attack"
    → PlayerStateMachine.set_state(ATTACK)
    → PlayerCombatController.start_attack()
    → [anticipation: 0.16-0.20s]
    → PlayerCombatController.enter_active_phase()
    → resolve_hits()
        → Для каждого врага в конусе (radius 2.5, angle 65°):
            → enemy.take_damage(damage, enemy.global_position, combo_multiplier, attack_id)
                → current_hp -= amount * combo_multiplier
                → health_changed.emit(current_hp, MAX_HP)
                → EventBus.enemy_damaged.emit(enemy, current_hp, MAX_HP)
                → _state_machine.begin_stagger(kb_dir * KNOCKBACK, 0.4)
                → DebrisFactory.spawn_robot_shards()
            → EventBus.player_strike_landed.emit(enemy, damage)
            → EventBus.camera_impulse_requested.emit(forward, 0.4)
    → GameManager._on_player_strike_landed()
        → apply_hitstop(0.08, 0.08)
    → [recovery: 0.26-0.30s]
    → PlayerStateMachine.set_state(IDLE/MOVE)
```

### 9.2. Поток смерти врага (Enemy Death Pipeline)
```
[Враг: hp <= 0]
    → Enemy._die()
        → alive = false
        → remove_from_group("enemies")
        → collision_layer = 0
        → health_changed.emit(0.0, MAX_HP)
        → EventBus.enemy_died.emit(self)
        → died.emit(self)
        → модель заваливается на бок
        → глаза/полоса гаснут
    → world.gd: _on_enemy_died(enemy)
        → TargetManager.register_target_destruction(enemy)
            → cleared_targets += 1
            → progress_changed.emit(cleared_targets, total_targets)
            → EventBus.target_progress_changed.emit(cleared_targets, total_targets)
            → LootSystem.spawn_loot(enemy.global_position, random_type)
            → Audio3DManager.play_enemy_death(enemy.global_position)
            → VoxelExplosion_GPU (GPU-взрыв)
        → Если cleared_targets == total_targets:
            → _execute_level_completion()
                → _is_level_completed = true
                → level_completed.emit()
                → EventBus.level_completed.emit()
```

### 9.3. Поток состояния игры (Game State Pipeline)
```
[BOOT]
    → GameStateManager.change_state(BOOT)
    → world.tscn загружается
    → GameStateManager.change_state(GAMEPLAY)
        → get_tree().paused = false
    → World._ready() → setup_world() → setup_actors() → setup_ui()
    → Игрок управляет персонажем

[GAMEPLAY → PAUSE_MENU]
    → GameStateManager.change_state(PAUSE_MENU)
        → get_tree().paused = true
    → UI: пауза-меню показывается (PROCESS_MODE_ALWAYS)

[PAUSE_MENU → GAMEPLAY]
    → GameStateManager.change_state(GAMEPLAY)
        → get_tree().paused = false
    → UI: пауза-меню скрывается

[GAMEPLAY → GAME_OVER]
    → EventBus.player_died.emit()
    → GameStateManager.change_state(GAME_OVER)
    → UI: экран смерти (blood_vignette, Blood Sludge)
```

### 9.4. Поток лута (Loot Pipeline)
```
[Враг убит]
    → LootSystem.spawn_loot(position, random_type, quantity)
        → LootItem.new()
        → setup(loot_type, position + random_offset)
        → create mesh (sphere/disc/prism)
        → create OmniLight3D
        → add to _loot_items array
    → Игрок подходит (dist < PICKUP_RADIUS 1.5m)
        → _pickup_item(item)
            → HEALTH_POTION → _player_ref.heal(30.0)
            → COIN → EventBus.player_coins_changed.emit(10)
            → GEM → EventBus.player_coins_changed.emit(50)
            → item.queue_free()
            → _loot_items.remove_at(index)
```

### 9.5. Поток Hit-Stop (Hit-Stop Pipeline)
```
[Попадание по врагу]
    → EventBus.player_strike_landed.emit(enemy, damage)
    → GameManager._on_player_strike_landed(enemy, damage)
        → apply_hitstop(0.08, 0.08)
            → Если уже заморожен:
                → scale = min(new_scale, active_scale)
                → duration = max(new_duration, active_timer)
            → Иначе:
                → _is_frozen = true
                → Engine.time_scale = scale (0.08)
    → _process(delta):
        → _active_timer -= delta
        → Если _active_timer <= 0:
            → cubic ease-out: Engine.time_scale = lerpf(scale, 1.0, eased)
            → hitstop_finished.emit()
```

---

## 10. ЗАВИСИМОСТИ И СВЯЗИ МЕЖДУ СИСТЕМАМИ

### 10.1. Карта зависимостей (Dependency Graph)
```
world.gd (оркестратор)
├── WorldBuilder (мир)
├── ActorSpawner (актёры)
├── UIDirector (UI)
├── EventBus (сигналы)
├── TargetManager (цели)
├── LootSystem (лут)
├── Audio3DManager (звук)
├── PostProcessingFX (постпроцесс)
├── MinimapRadar (миникарта)
├── GameManager (hit-stop)
└── GameStateManager (состояния)

AdvancedPlayerController
├── PlayerStateMachine (FSM)
├── PlayerMovementController (физика)
├── PlayerCombatController (бой)
├── InputBuffer (ввод)
├── PlayerAnimationController (анимация)
├── AdvancedCamera3D (камера)
└── AudioStreamPlayer3D (шаги)

Enemy
├── EventBus (сигналы смерти/урона)
├── DebrisFactory (осколки при ранении)
├── EnemyStateMachine (RefCounted, FSM: PATROL/CHASE/ATTACK/STAGGER/DEAD)
│   ├── EnemyStatePatrol (wander + aggro-check)
│   ├── EnemyStateChase (repath + aggro-loss + attack-request)
│   ├── EnemyStateAttack (windup → deal → recovery)
│   ├── EnemyStateStagger (knockback decay → recover)
│   └── EnemyStateDead (visual death tween)
├── NavigationAgent3D (создаётся в _ready, avoidance)
└── LootSystem (спавн лута при смерти)
```

### 10.2. Цепочки вызовов (Call Chains)
```
1. Инициализация мира:
   world.gd._ready()
   → InputSetup.ensure_actions()
   → WorldBuilder.initialize(self, $World)
   → WorldBuilder.setup_environment()
   → WorldBuilder.setup_lights()
   → WorldBuilder.build_ground()
   → WorldBuilder.build_village()
   → WorldBuilder.build_terrain()
   → WorldBuilder.setup_gpu_particle_collisions()
   → ActorSpawner.initialize($Actors, 8)
   → ActorSpawner.spawn_player()
   → ActorSpawner.spawn_enemies()
   → UIDirector.initialize($UI)
   → Подключение сигналов смерти врагов

2. Боевой цикл:
   Player._physics_process()
   → PlayerMovementController._physics_process()
     → InputBuffer.purge_stale_commands()
     → cmd = InputBuffer.consume_command()
     → Если cmd == "attack":
       → PlayerCombatController.tick()
       → PlayerCombatController.start_attack()
       → PlayerStateMachine.set_state(ATTACK)
     → Если cmd == "dash":
       → PlayerStateMachine.set_state(DASH)
       → velocity = direction * DASH_SPEED
     → PlayerAnimationController.update_animation()

3. Рендер-цикл:
   _process(delta) (world.gd)
   → Анимация мигающих ламп (light.light_energy = flicker)
   → PostProcessingFX.apply_game_effects() (CA/vignette при низком HP)
   → MinimapRadar._process() (обновление кэша врагов)
```

### 10.3. Слои коллизий (Collision Layers)
| Слой | Объекты |
|---|---|
| 1 | Мир (Ground, Village, Terrain, GPUParticleCollision) |
| 2 | Враги (Enemy) |
| 3 | Игрок (AdvancedPlayerController) |
| 0 | Отключено (мёртвые враги, собранный лут) |

| Объект | layer | mask |
|---|---|---|
| Игрок | 1 | 1 |
| Враг | 2 | 1 |
| Оскоки | 1 | 1 |
| Лут | 0 (Area3D) | — |
| GPUParticleCollision | — | collision для GPU |

---

## 11. ПРОИЗВОДИТЕЛЬНОСТЬ И ОПТИМИЗАЦИЯ

### 11.1. GPU-взрывы (VoxelExplosion_GPU)
- **Проблема:** CPU-физика при смерти врага = N RigidBody3D на каждый взрыв
- **Решение:** GPUParticles3D с ShaderMaterial — частицы обрабатываются GPU
- **Collision:** GPUParticlesCollisionBox3D — отскок кубических осколков от пола силами GPU
- **Результат:** Ноль нагрузки на CPU-физику при смерти врагов
- **Применение:** Вызывается в world.gd при _on_enemy_died()

### 11.2. MultiMesh Batching
- **Принцип:** Одна геометрия → один draw call на тип
- **До:** 16 камней + 144 травинки + 24 дерева + 14 скал + 48 заборов = ~200 draw calls
- **После:** 5 MultiMeshInstance3D = ~5 draw calls
- **Экономия:** ~95% draw calls на ландшафт

### 11.3. Material Caching
- **Метод:** `_get_or_create_material()` в WorldBuilder
- **Принцип:** Одинаковые параметры → один StandardMaterial3D
- **Пример:** Все стены изб используют один материал `house_wall`
- **Экономия:** Память (меньше resource-узлов) + авто-батчинг draw calls

### 11.4. Shadow Optimization
- **Проблема:** 5 фонарей + 3 костра с тенями = 8 омни-светов с тенями
- **Результат:** Draw calls 933, primitives 632k, артефактные полосы
- **Решение:** Тени выключены у всех источников кроме луны
- **Глубина:** SSAO (radius 1.2, intensity 2.0) компенсирует отсутствие теней

### 11.5. SDFGI / Volumetric Fog — Выключены
- **SDFGI:** Белые артефакты-«сетки» на тёмных ночных сценах, каскады 2
- **Volumetric Fog:** ~30-40% FPS падение (full-screen ray-marching)
- **Альтернатива:** Экспоненциальный туман (density 0.014) + SSAO

### 11.6. Node Ceiling
- **Лимит:** 450 узлов (DebrisFactory.MAXIMUM_SYSTEM_NODES_THRESHOLD)
- **Защита:** При превышении — спавн осколков пропускается
- **Мониторинг:** `Performance.get_monitor(Performance.OBJECT_NODE_COUNT)`

### 11.7. Audio Optimization
- **AudioStreamPlayer3D:** Автоматическое удаление после завершения (`one_shot = true`)
- **Таймаут:** `create_timer(lifetime).timeout.connect(queue_free)` — защита от зависания
- **Шаги:** STEP_COOLDOWN = 0.35 сек — не более 3 шагов/сек

### 11.8. UI Texture Caching
- **Генерация:** Первый запуск ~5-15 секунд (2048×2048 per-pixel)
- **Кэш:** PNG в `user://ui_textures/` — все последующие загрузки мгновенные
- **Память:** static Dictionary — повторные запросы без диска/генерации

### 11.9. Process Mode Optimization
- **PROCESS_MODE_ALWAYS:** EventBus, GameManager, GameStateManager, Audio3DManager, Camera3D
- **Зачем:** Работают при `get_tree().paused = true` (Hit-Stop, пауза-меню)
- **Экономия:** Не нужно вручную приостанавливать/запускать

### 11.10. Collision Layer Optimization
- **Враги:** collision_mask = 1 (мир) — НЕ 2 (другие враги)
- **Результат:** Нет N×N парных коллизий между врагами
- **Игрок:** collision_layer = 1, mask = 1 — только мир
- **Мёртвые враги:** collision_layer = 0 — полностью отключены

---

## 12. ПОТЕНЦИАЛЬНЫЕ ПРОБЛЕМЫ И УЛУЧШЕНИЯ

### 12.1. Критические проблемы

#### P1: Дублирование логики движения врагов — RESOLVED
- **Статус:** Закрыто. Дублирующая chase/wander логика удалена, единственный движок движения — `EnemyStateMachine` + `NavigationAgent3D`.
- **Решение:** `EnemyStateMachine` (RefCounted) с состояниями PATROL/CHASE/ATTACK/STAGGER/DEAD. Каждый state — отдельный класс в `res://scripts/enemy/states/`.

#### P2: EnemyNavigation не подключён к Enemy — RESOLVED
- **Статус:** Закрыто. `NavigationAgent3D` инстансируется в `Enemy._ready()` через `add_child()`. Avoidance через `velocity_computed` callback.
- **Решение:** Удалён `EnemyNavigation` как отдельный класс. Навигация — встроенная в `Enemy` через `NavigationAgent3D` дочернюю ноду.

#### P3: LootSystem не в autoload
- **Проблема:** LootSystem инстансируется как дочерний узел world.gd
- **Риск:** При перезагрузке сцены — потеря ссылки на _player_ref
- **Рекомендация:** Либо добавить в autoload, либо пересоздавать ссылку при смене сцены
- **Приоритет:** LOW

### 12.2. Улучшения геймплея

#### E1: Отсутствие системы сохранений
- **Текущее состояние:** Нет save/load прогресса
- **Рекомендация:** Добавить JSON-сериализацию в `user://savegame.json`
- **Что сохранять:** cleared_targets, player_hp, coins, total_targets

#### E2: Отсутствие балансировки сложности
- **Текущее состояние:** Фиксированные 8 врагов, фиксированный урон
- **Рекомендация:** Добавить Difficulty enum (Easy/Medium/Hard)
- **Параметры:** enemy_count, enemy_hp, player_hp, damage_multiplier

#### E3: Отсутствие анимаций (AnimationTree/AnimationPlayer) ✅ CLOSED
- **Текущее состояние:** PlayerAnimationController с AnimationTree + AnimationNodeStateMachine
- **Реализация:** Программное построение StateMachine (idle/walk/run/attack/dash/jump/fall/land/stun/dead)
- **Blend-локомоция:** BlendSpace1D по скорости (walk=0, run=5.0, sprint=8.0)
- **Кроссфейды:** XFADE_* константы, Dash — SWITCH_MODE_IMMEDIATE
- **Fallback:** AnimationPlayer → BONES (процедурный)
- **Приоритет:** MEDIUM → **closed**

#### E4: Отсутствие звуковых ресурсов
- **Текущее состояние:** Audio3DManager ожидает файлы в `res://assets/sounds/`
- **Риск:** Папка не существует — звуки не воспроизводятся
- **Рекомендация:** Добавить placeholder-звуки или сгенерировать через AudioStreamGenerator

### 12.3. Улучшения архитектуры

#### A1: Унификация сигналов
- **Текущее состояние:** Каждый сигнал дублируется в системе и EventBus
- **Пример:** `health_changed.emit()` + `EventBus.enemy_damaged.emit()`
- **Рекомендация:** Оставить только EventBus-сигналы, убрать локальные
- **Приоритет:** LOW

#### A2: Конфигурация через JSON/Resources
- **Текущее состояние:** Все константы захардкожены в скриптах
- **Рекомендация:** Вынести в JSON-файлы (player_stats.json, enemy_stats.json)
- **Плюсы:** Балансировка без перекомпиляции, hot-reload

#### A3: State Machine для врагов — RESOLVED
- **Статус:** Закрыто. `EnemyStateMachine` реализован, состояния — `RefCounted`-классы в `res://scripts/enemy/states/`.
- **Состояния:** PATROL (wander + aggro-check) → CHASE (repath + attack-request) → ATTACK (windup → damage → recovery) → STAGGER (knockback decay) → DEAD (visual death).
- **Плюсы:** Читаемость, расширяемость, отладка, zero-alloc transitions.

#### A4: ECS-архитектура (опционально)
- **Текущее состояние:** ООП с наследованием (CharacterBody3D → Enemy)
- **Рекомендация:** Для масштабирования >100 врагов — рассмотреть ECS
- **Плюсы:** Лучший cache locality, batch processing
- **Минусы:** Сложность, потеря читаемости для инди-проекта

### 12.4. Улучшения графики

#### G1: Включение SDFGI на мощных ПК
- **Условие:** RTX 3070+ / 16GB RAM
- **Реализация:** Detect hardware → env.sdfsi_enabled = true
- **Каскады:** 2 (баланс качество/производительность)

#### G2: Volumetric Fog на мощных ПК
- **Условие:** FPS > 55 (steady)
- **Реализация:** Adaptive volumetric fog density
- **Параметры:** density 0.008, length 48.0

#### G3: Dynamic Resolution Scaling
- **Проблема:** Фиксированное 1920×1080
- **Рекомендация:** Адаптивное разрешение при FPS < 45
- **Метод:** viewport.get_visible_rect().size * scale_factor

#### G4: LOD (Level of Detail) для врагов
- **Проблема:** Одинаковая геометрия на любой дистанции
- **Рекомендация:** LOD0 (full mesh) / LOD1 (simplified) / LOD2 (billboard)
- **Пороги:** 0-10m / 10-25m / 25m+

### 12.5. Улучшения UX

#### U1: Индикатор направления к ближайшей цели
- **Проблема:** Нет визуальной подсказки где цель
- **Рекомендация:** Arrow3D над головой игрока, указывает на ближайшего врага
- **Реализация:** Sprite3D с поворотом к цели

#### U2: Экран загрузки с прогресс-баром
- **Проблема:** Мгновенная загрузка без обратной связи
- **Рекомендация:** LoadingScreen с прогрессом (0-100%)
- **Реализация:** Async scene loading + tween progress bar

#### U3: Настройки управления
- **Проблема:** Фиксированные клавиши
- **Рекомендация:** Input remapping в pause-меню
- **Реализация:** InputMap.action_erase_events() + action_add_event()

---

## 13. СПРАВОЧНИК КОНСТАНТ И ПАРАМЕТРОВ

### 13.1. AdvancedPlayerController
| Константа | Значение | Описание |
|---|---|---|
| SPEED | 5.0 | Базовая скорость движения |
| JUMP_VELOCITY | 4.5 | Сила прыжка |
| SPRINT_SPEED | 8.0 | Скорость спринта |
| DASH_SPEED | 15.0 | Скорость рывка |
| DASH_DURATION | 0.25 | Длительность рывка (сек) |
| DASH_COOLDOWN | 1.0 | Кулдаун рывка (сек) |
| MAX_HP | 100.0 | Максимальное здоровье |

### 13.1.1. PlayerAnimationController (E3)
| Константа | Значение | Описание |
|---|---|---|
| BLEND_RUN_SPEED | 5.0 | Позиция run в BlendSpace1D (= SPEED) |
| BLEND_SPRINT_SPEED | 8.0 | Позиция sprint в BlendSpace1D (= SPRINT_SPEED) |
| WALK_THRESHOLD | 0.5 | Мин. скорость для walk-состояния |
| DASH_SPEED_HINT | 10.0 | Порог для dash-состояния |
| XFADE_LOCO | 0.20 | Кроссфейд loco↔idle |
| XFADE_ATTACK | 0.10 | Кроссфейд attack |
| XFADE_DASH | 0.00 | Мгновенный переход (SWITCH_MODE_IMMEDIATE) |
| XFADE_STUN | 0.05 | Кроссфейд stun |
| XFADE_DEAD | 0.20 | Кроссфейд death |
| XFADE_JUMP | 0.08 | Кроссфейд jump |
| XFADE_LAND | 0.10 | Кроссфейд land |
| XFADE_AIRBORNE | 0.15 | Кроссфейд fall/jump |

### 13.2. PlayerCombatController
| Константа | Значение | Описание |
|---|---|---|
| ANTICIPATION | [0.16, 0.18, 0.20] | Фаза замаха по ступеням |
| ACTIVE_DURATION | 0.10 | Фаза нанесения урона |
| RECOVERY | [0.26, 0.28, 0.30] | Фаза восстановления |
| MAX_COMBO | 3 | Максимальная ступень комбо |
| BASE_DAMAGE | [28.0, 42.0, 66.0] | Урон по ступеням |
| ATTACK_RADIUS | 2.5 | Радиус конуса атаки |
| ATTACK_HALF_ANGLE | 65° | Половина угла конуса |
| MAGNET_RADIUS | 4.0 | Радиус авто-поворота к цели |

### 13.3. Enemy
| Константа | Значение | Описание |
|---|---|---|
| SPEED | 2.6 | Скорость движения |
| CHASE_RANGE | 22.0 | Дальность обнаружения игрока |
| ATTACK_RANGE | 1.9 | Дальность атаки |
| ATTACK_COOLDOWN | 1.8 | Кулдаун атаки (сек) |
| DAMAGE | 5.0 | Урон по игроку |
| STAGGER_DURATION_MS | 400.0 | Длительность оглушения (мс) |
| KNOCKBACK | 4.5 | Сила отбрасывания |
| MAX_HP | 110.0 | Здоровье врага |
| GRAVITY | 9.8 | Гравитация (м/с²) |
| MESH_TURN_RATE | 8.0 | Скорость поворота меша |
| PLAYER_RECHECK_INTERVAL | 0.25 | Интервал поиска игрока (сек) |
| NAV_ARRIVE_DISTANCE | 1.5 | Расстояние прибытия NavAgent |
| NAV_AGENT_RADIUS | 0.45 | Радиус агента (avoidance) |
| NAV_PATH_DESIRED_DISTANCE | 0.5 | Желаемое расстояние пути |

### 13.4. WorldBuilder / Environment
| Параметр | Значение | Описание |
|---|---|---|
| Ground size | 90×2×90 | Размер карты |
| Fog density | 0.014 | Экспоненциальный туман |
| SSAO intensity | 2.0 | Глубина теней |
| SSAO radius | 1.2 | Радиус SSAO |
| Glow intensity | 0.8 | Сила bloom |
| Glow bloom | 0.2 | Интенсивность bloom |
| Tonemapping | ACES | Кинематографичный контраст |
| Exposure | 1.2 | Яркость сцены |
| Moon energy | 1.35 | Мощность лунного света |
| Lamp energy | 4.5 | Мощность фонаря |
| Fire energy | 5.5 | Мощность костра |

### 13.5. LootSystem
| Константа | Значение | Описание |
|---|---|---|
| SPAWN_RADIUS | 0.8 | Радиус спавна лута |
| PICKUP_RADIUS | 1.5 | Радиус подбора |
| MAX_LOOT | 50 | Максимум предметов на карте |
| Heal amount | 30.0 | Восстановление зелья |
| Coin value | 10 | Стоимость монеты |
| Gem value | 50 | Стоимость кристалла |

### 13.6. Audio3DManager
| Константа | Значение | Описание |
|---|---|---|
| STEP_COOLDOWN | 0.35 | Минимальный интервал шагов |
| Ambience volume | -12 dB | Громкость фона |
| Music volume | -6 dB | Громкость музыки |
| Step range | 4.0 | Дальность шагов |
| Attack range | 6.0 | Дальность атаки |
| Hit range | 5.0 | Дальность попадания |
| Death range | 12.0 | Дальность смерти |

### 13.7. MinimapRadar
| Константа | Значение | Описание |
|---|---|---|
| RADAR_SIZE | 180×180 | Размер радарного окна |
| RADAR_MARGIN | 16, 16 | Отступ от краёв |
| MAX_RADIUS | 30.0 | Максимальная дальность (м) |

### 13.8. DebrisFactory
| Константа | Значение | Описание |
|---|---|---|
| MAXIMUM_SYSTEM_NODES_THRESHOLD | 450 | Лимит узлов в сцене |
| Shard count | 6 | Количество осколков |
| Shard size | 0.14-0.36 | Размер осколка |
| Bounce | 0.4 | Упругость осколков |
| Friction | 0.25 | Трение осколков |
| Lifetime | 1.6-2.8 сек | Время жизни осколка |

### 13.9. UITextureFactory
| Константа | Значение | Описание |
|---|---|---|
| SIZE | 2048 | Разрешение текстур |
| CACHE_DIR | user://ui_textures/ | Путь к кэшу PNG |

### 13.10. EnemyStateMachine
| Параметр | Значение | Описание |
|---|---|---|
| REPATH_INTERVAL | 0.2 | Пересчёт пути в CHASE (сек) |
| WANDER_RADIUS | 7.0 | Радиус выбора wander-точки |
| WANDER_PICK_COOLDOWN | 2.5 | Интервал смены wander-точки (сек) |
| AGGRO_HYSTERESIS | 1.2 | Множитель CHASE_RANGE для потери аггро |
| ATTACK_WINDUP | 0.2 | Фаза замаха |
| ATTACK_RECOVERY | 0.25 | Фаза восстановления после удара |
| ATTACK_CANCEL_RANGE_MULTIPLIER | 2.5 | Множитель ATTACK_RANGE для отмены |

### 13.11. AdvancedCamera3D
| Параметр | Значение | Описание |
|---|---|---|
| follow_speed | 7.0 | Скорость следования |
| default_offset | (0, 2.6, 5.0) | Смещение камеры |
| velocity_lead_factor | 1.4 | Забега по ходу бега |
| FOV tilt | -14° | Наклон камеры вниз |
| Shake decay | 7.5 | Затухание тряски |

---

## 14. СПРАВОЧНИК СИГНАЛОВ

### 14.1. EventBus сигналы
| Сигнал | Параметры | Отправитель | Слушатели |
|---|---|---|---|
| player_hp_changed | current, max_value | Player | UI, PostProcessing |
| player_died | — | Player | GameStateManager, UI |
| player_rhythm_triggered | state, combo_step | Player | UI ComboCounter |
| player_strike_landed | enemy, damage | PlayerCombatController | GameManager, UI |
| camera_impulse_requested | direction, strength | PlayerCombatController | AdvancedCamera3D |
| player_coins_changed | amount | LootSystem | UI CoinsDisplay |
| enemy_spawned | enemy | Enemy | EventBus, UI |
| enemy_damaged | enemy, current_hp, max_hp | Enemy | UI BossHealthBar |
| enemy_died | enemy | Enemy | TargetManager, LootSystem, Audio3DManager, world.gd |
| target_progress_changed | cleared, total | TargetManager | UI |
| level_completed | — | TargetManager | GameStateManager, UI |

### 14.2. Локальные сигналы
| Сигнал | Класс | Параметры | Описание |
|---|---|---|---|
| died | Enemy | enemy | Сигнал смерти врага |
| health_changed | Enemy | current, max_value | Изменение HP врага |
| hp_changed | Player | current, max_value | Изменение HP игрока |
| died | Player | — | Сигнал смерти игрока |
| attacked | Player | enemy | Сигнал атаки по врагу |
| state_changed | GameStateManager | new_state | Переход состояния игры |
| state_changed | PlayerStateMachine | from, to | Переход состояния игрока |
| hitstop_finished | GameManager | — | Завершение Hit-Stop |
| progress_changed | TargetManager | cleared, total | Прогресс зачистки |
| level_completed | TargetManager | — | Уровень зачищен |

---

## 15. СПРАВОЧНИК AUTOLOAD

| Имя | Скрипт | Process Mode | Роль |
|---|---|---|---|
| EventBus | scripts/event_bus.gd | ALWAYS | Шина событий |
| BugTracker | scripts/bug_tracker.gd | ALWAYS | Логирование |
| GameManager | scripts/game_manager.gd | ALWAYS | Hit-Stop менеджер |
| GameStateManager | scripts/game_state_manager.gd | ALWAYS | FSM состояний |
| TargetManager | scripts/target_manager.gd | default | Менеджер целей |

> **Примечание:** EventBus объявлен ПЕРВЫМ в [autoload] — гарантирована его доступность
> для всех остальных синглтонов при инициализации.

---

## 16. СТРУКТУРА ФАЙЛОВ ПРОЕКТА

```
vedmak90/
├── project.godot                  # Конфигурация движка
├── CONSPECT.md                    # Этот файл (архитектурный конспект)
├── Plan.md                        # План разработки v2.0
├── run_game.bat                   # Скрипт запуска
│
├── scenes/
│   └── world.tscn                 # Корневая сцена (World3D)
│
├── scripts/
│   ├── advanced_player_controller.gd   # Игрок (CharacterBody3D)
│   ├── event_bus.gd                     # Шина событий (Autoload)
│   ├── bug_tracker.gd                   # Логирование (Autoload)
│   ├── game_manager.gd                  # Hit-Stop (Autoload)
│   ├── game_state_manager.gd            # FSM (Autoload)
│   ├── target_manager.gd                # Цели (Autoload)
│   ├── world.gd                         # Оркестратор сцены
│   ├── ui_director.gd                   # Менеджер UI
│   ├── input_setup.gd                   # Настройка ввода
│   ├── loot_system.gd                   # Система лута
│   ├── audio_3d_manager.gd              # 3D-аудио
│   ├── minimap_radar.gd                 # Миникарта
│   ├── post_processing_fx.gd            # Постобработка
│   ├── debris_factory.gd                # Физика осколков
│   ├── player_animation_controller.gd   # Анимация игрока
│   ├── ui_texture_factory.gd            # Процедурные текстуры HUD
│   ├── advanced_camera_3d.gd            # TPS камера
│   │
│   ├── enemy/
│   │   ├── enemy.gd                     # Враг (CharacterBody3D)
│   │   ├── enemy_state_machine.gd       # FSM (RefCounted)
│   │   └── states/
│   │       ├── enemy_state.gd           # Базовый класс состояния
│   │       ├── enemy_state_patrol.gd    # PATROL: wander + aggro-check
│   │       ├── enemy_state_chase.gd     # CHASE: repath + attack-request
│   │       ├── enemy_state_attack.gd    # ATTACK: windup → damage → recovery
│   │       ├── enemy_state_stagger.gd   # STAGGER: knockback decay
│   │       └── enemy_state_dead.gd      # DEAD: visual death tween
│   │
│   ├── player/
│   │   ├── player_state_machine.gd      # FSM игрока
│   │   ├── player_combat_controller.gd  # Боевая логика
│   │   ├── player_movement_controller.gd # Движение
│   │   └── input_buffer.gd              # Буфер ввода
│   │
│   ├── spawning/
│   │   └── actor_spawner.gd             # Спавн актёров
│   │
│   └── world/
│       └── world_builder.gd             # Генерация мира
│
├── shaders/
│   ├── wind.gdshader                    # Шейдер ветра для травы/кронов
│   └── post_process.gdshader            # Шейдер постобработки (опционально)
│
├── docs/
│   └── map_expansion_plan.md            # План расширения карты
│
├── bugs/
│   └── AUDIT_REPORT.md                  # Аудит багов
│
└── assets/
    └── sounds/                          # Звуковые ресурсы (опционально)
```

---

## 17. ГЛОССАРИЙ

| Термин | Определение |
|---|---|
| **Hit-Stop** | Механика заморозки кадров при попадании для ощущения «сочности» удара |
| **Combo System** | Система комбо-ударов: 3 ступени с нарастающим уроном |
| **Stagger** | Состояние оглушения врага (400мс полной блокировки) |
| **Knockback** | Физический импульс отбрасывания при получении урона |
| **Strike Magnetism** | Авто-поворот корпуса игрока к ближайшему врагу перед ударом |
| **Priority Stack** | Механика углубления Hit-Stop при мульти-хитах |
| **MultiMesh Batching** | Техника объединения множества объектов в один draw call |
| **GPU Particle Collision** | Отскок частиц от коллизий силами GPU (без CPU-физики) |
| **ACES** | ACES Filmic Tonemapping — кинематографичная цветокоррекция |
| **SSAO** | Screen-Space Ambient Occlusion — экранные тени в углах/стыках |
| **SDFGI** | Screen-Space Dynamic Global Illumination — динамическое GI |
| **Volumetric Fog** | Объёмный туман (ray-marching, дорогой для GPU) |
| **Emissive Material** | Материал с собственным свечением (emission_enabled = true) |
| **Process Mode Always** | Узел обрабатывается даже при get_tree().paused = true |
| **Autoload** | Глобальный синглтон Godot, загружается автоматически |
| **Event Bus** | Паттерн событийно-ориентированной коммуникации |
| **FSM** | Finite State Machine — конечный автомат |
| **Input Buffer** | Буферизация ввода с TTL для отзывчивого управления |
| **Debris Factory** | Фабрика физических осколков с детерминированной очисткой памяти |
| **VoxelExplosion_GPU** | Аппаратный взрыв через GPUParticles3D |
| **UIDirector** | Менеджер UI-состояний (HUD, пауза, экран смерти) |
| **LootItem** | Класс предмета лута (зелье/монета/кристалл) |
| **MinimapRadar** | Миникарта с GPU-рендерингом через CanvasItem.draw_* |

---

> **Конспект создан:** 2026-10-07
> **Автор:** Senior Architect AI
> **Версия проекта:** Godot 4.7
> **Статус:** Полный обзор архитектуры — все системы покрыты


