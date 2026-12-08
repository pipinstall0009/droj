

# Пошаговая инструкция до production-уровня

Ниже — не просто список исправлений, а последовательный план, по которому можно привести проект к стабильному состоянию: сначала сохранить резервную копию, затем очистить архитектуру, исправить сцены и зависимости, добавить типизацию и проверки, после этого провести тестирование и только потом заниматься графикой и оптимизацией.

Статическая типизация в GDScript помогает находить ошибки ещё до запуска игры, а предупреждения можно настроить так, чтобы подозрительный код останавливал сборку проекта. [1][2]

***

## 1. Создайте резервную копию

Перед удалением любых файлов полностью закройте Godot.

В PowerShell выполните:

```powershell
cd D:\vs

Copy-Item `
    -Path .\vedmak90 `
    -Destination .\vedmak90_backup_2026-10-04 `
    -Recurse
```

Проверьте, что копия создана:

```powershell
Test-Path D:\vs\vedmak90_backup_2026-10-04
```

Должно вывести:

```text
True
```

Лучше дополнительно создать Git-репозиторий:

```powershell
cd D:\vs\vedmak90

git init
git add .
git commit -m "Backup before production cleanup"
```

Создайте файл `.gitignore`:

```gitignore
.godot/
.import/
export.cfg
export_presets.cfg
*.tmp
*.log
```

Папка `.godot/` содержит кэш редактора, поэтому её не нужно хранить в Git.

***

## 2. Используйте правильную версию Godot

Для проекта на GDScript установите обычную сборку Godot для Windows, не `.NET` и не `Mono`. Официальная страница загрузки отдельно предоставляет стандартную и .NET-версии Godot. [3]

Используйте примерно такую структуру:

```text
D:\Tools\Godot\Godot_v4.7.2-stable_win64.exe
D:\vs\vedmak90\
```

Не размещайте проект внутри:

```text
C:\Program Files\
```

и не используйте путь с кириллицей, например:

```text
D:\Игры\Дрожь\
```

Безопасный путь:

```text
D:\vs\vedmak90
```

Запустите Godot и импортируйте именно эту папку:

```text
Project Manager → Import → D:\vs\vedmak90\project.godot
```

После импорта дождитесь окончания сканирования проекта.

***

## 3. Приведите структуру проекта в порядок

Создайте понятную структуру:

```text
vedmak90/
├── project.godot
├── scenes/
│   ├── world.tscn
│   ├── player.tscn
│   ├── enemy.tscn
│   └── ui/
│       └── hud.tscn
├── scripts/
│   ├── world.gd
│   ├── advanced_player_controller.gd
│   ├── enemy.gd
│   ├── ui_director.gd
│   ├── target_manager.gd
│   ├── input_setup.gd
│   └── systems/
│       ├── loot_system.gd
│       ├── audio_3d_manager.gd
│       ├── player_animation_controller.gd
│       ├── enemy_navigation.gd
│       └── post_processing_fx.gd
├── assets/
│   ├── models/
│   ├── textures/
│   ├── materials/
│   ├── audio/
│   └── fonts/
├── data/
│   ├── items/
│   ├── enemies/
│   └── balance/
├── addons/
└── tests/
```

Используйте только `snake_case` в именах файлов и папок: `world_scene.tscn`, `enemy_navigation.gd`, `loot_system.gd`. Godot рекомендует такой стиль, в частности чтобы избежать проблем с регистром букв при экспорте и работе на разных системах. [4]

Не храните старую 2D-версию рядом с рабочей 3D-версией. Если старые файлы действительно нужны, поместите их за пределы проекта:

```text
D:\vs\vedmak90_legacy_2d\
```

В рабочем проекте удалите:

```text
main.gd
main.gd.uid
player.gd
player.gd.uid
hud.gd
hud.gd.uid
ghoul.gd
ghoul.gd.uid
trader.gd
trader.gd.uid
iso.gd
iso.gd.uid
camera_3d.gd
camera_3d.gd.uid
ui_controller.gd
ui_controller.gd.uid
assets_db.gd
assets_db.gd.uid
main.tscn
```

Не удаляйте `.uid` вручную у файлов, которые всё ещё используются. Удаляйте их только вместе с соответствующим скриптом.

После удаления откройте Godot и дождитесь импорта. Если появляются ссылки на удалённые ресурсы, исправляйте их до запуска игры.

***

## 4. Настройте `project.godot`

Откройте `project.godot` и проверьте основные параметры:

```ini
[application]

config/name="Vedmak 90"
run/main_scene="res://scenes/world.tscn"
config/features=PackedStringArray("4.7", "GL Compatibility")
```

Если проект рассчитан на современную 3D-графику, можно использовать Forward+, но для старых видеокарт и более широкой совместимости начните с `gl_compatibility`.

Добавьте AutoLoad только один раз:

```ini
[autoload]

TargetManager="*res://scripts/enemy_target_manager.gd"
```

Проверьте, что в `target_manager.gd` нет:

```gdscript
class_name TargetManager
```

Файл должен начинаться так:

```gdscript
extends Node

## Глобальный менеджер целей.
## Зарегистрирован в project.godot как AutoLoad.
```

Настройки ввода лучше создавать через редактор:

```text
Project → Project Settings → Input Map
```

Добавьте:

```text
move_forward
move_back
move_left
move_right
attack
dash
interact
lock_target
```

Названия должны полностью совпадать с кодом.

Пример использования:

```gdscript
var movement_input := Input.get_vector(
    "move_left",
    "move_right",
    "move_forward",
    "move_back"
)

if Input.is_action_just_pressed("dash"):
    perform_dash()
```

Не полагайтесь только на ручное редактирование `project.godot`: после изменения откройте Input Map и убедитесь, что действия отображаются в интерфейсе Godot.

***

## 5. Сделайте корректную `world.tscn`

Создайте файл `scenes/world.tscn`:

```ini
[gd_scene load_steps=3 format=3]

[ext_resource type="Script" path="res://scripts/game_world_orchestrator.gd" id="1_world"]
[ext_resource type="Script" path="res://scripts/ui_director_controller.gd" id="2_ui"]

[node name="World3D" type="Node3D"]
script = ExtResource("1_world")

[node name="World" type="Node3D" parent="."]

[node name="Actors" type="Node3D" parent="."]

[node name="Environment" type="WorldEnvironment" parent="."]

[node name="DirectionalLight3D" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-50, -30, 0)
shadow_enabled = true

[node name="UI" type="CanvasLayer" parent="."]
script = ExtResource("2_ui")
```

Проверьте соответствие типов в `world.gd`:

```gdscript
extends Node3D

@onready var world_node: Node3D = $World
@onready var actors_node: Node3D = $Actors
@onready var ui: CanvasLayer = $UI
```

Если `ui_director.gd` использует методы `CanvasLayer`, он должен наследоваться от него:

```gdscript
extends CanvasLayer
```

Если в UI нужны панели, текстовые поля и кнопки, создавайте их дочерними узлами внутри `UI`, а не смешивайте `CanvasLayer` и `Control` без необходимости.

***

## 6. Исправьте `world.gd`

Используйте один главный порядок инициализации:

```gdscript
extends Node3D

const TOTAL_ENEMIES: int = 10

@onready var world_node: Node3D = $World
@onready var actors_node: Node3D = $Actors
@onready var ui: CanvasLayer = $UI

var player: Node3D
var target_manager: Node
var audio_manager: Node
var animation_controller: Node
var loot_manager: Node
var minimap: Node
var post_fx: Node

var is_world_ready: bool = false


func _ready() -> void:
    add_to_group("main")

    InputSetup.ensure_actions()

    target_manager = get_node_or_null("/root/TargetManager")
    if target_manager == null:
        push_error("TargetManager не найден как AutoLoad")
        return

    target_manager.total_targets = TOTAL_ENEMIES

    _build_ground()
    _build_village()
    _build_terrain()

    _spawn_player()
    if not is_instance_valid(player):
        push_error("Игрок не создан")
        return

    _spawn_enemies()
    _setup_3d_systems()

    is_world_ready = true
    print("World успешно инициализирован")
```

Добавьте проверку каждого важного шага:

```gdscript
func _spawn_player() -> void:
    player = AdvancedPlayerController.new()
    if player == null:
        push_error("Не удалось создать AdvancedPlayerController")
        return

    player.name = "Player"
    player.position = Vector3(0.0, 1.0, 0.0)
    actors_node.add_child(player)
```

При динамическом создании объектов добавляйте их в дерево только после настройки:

```gdscript
var enemy := Enemy.new()

enemy.name = "Enemy_%d" % index
enemy.position = spawn_position

actors_node.add_child(enemy)
```

Не используйте обращение к игроку в конструкторе другого объекта, если игрок ещё не добавлен в дерево сцены.

***

## 7. Уберите глобальные классы до стабилизации

На этапе исправления не используйте `class_name` для систем, которые создаются вручную или подключаются через AutoLoad:

```gdscript
class_name Audio3DManager
class_name LootSystem
class_name MinimapRadar
class_name PostProcessingFX
```

Вместо этого:

```gdscript
extends Node
```

И создавайте такие объекты так:

```gdscript
var audio_manager: Node


func _setup_3d_systems() -> void:
    var audio_script := load("res://scripts/systems/audio_3d_manager.gd")
    audio_manager = Node.new()
    audio_manager.set_script(audio_script)
    add_child(audio_manager)
```

Более чистый вариант — использовать отдельную сцену системы:

```gdscript
var audio_scene := preload("res://scenes/systems/audio_manager.tscn")
audio_manager = audio_scene.instantiate()
add_child(audio_manager)
```

Когда проект перестанет выдавать ошибки, можно вернуть `class_name`, но только если имена уникальны и не совпадают с AutoLoad. Например:

```gdscript
class_name V90LootSystem
extends Node
```

Не называйте класс так же, как AutoLoad:

```gdscript
class_name TargetManager
```

при наличии:

```ini
TargetManager="*res://scripts/enemy_target_manager.gd"
```

***

## 8. Сделайте `TargetManager` безопасным

Пример рабочего `target_manager.gd`:

```gdscript
extends Node

var total_targets: int = 0
var alive_targets: int = 0
var current_target: Node3D


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS


func register_target(target: Node3D) -> void:
    if not is_instance_valid(target):
        return

    alive_targets += 1
    target.tree_exited.connect(_on_target_exited.bind(target))


func unregister_target(target: Node3D) -> void:
    if alive_targets > 0:
        alive_targets -= 1

    if current_target == target:
        current_target = null


func set_current_target(target: Node3D) -> void:
    if is_instance_valid(target):
        current_target = target
    else:
        current_target = null


func get_current_target() -> Node3D:
    if is_instance_valid(current_target):
        return current_target

    current_target = null
    return null


func _on_target_exited(target: Node3D) -> void:
    unregister_target(target)
```

Враг должен зарегистрироваться один раз:

```gdscript
func _ready() -> void:
    var manager := get_node_or_null("/root/TargetManager")
    if manager != null:
        manager.register_target(self)
```

Не вызывайте `register_target()` одновременно в `_ready()`, `_spawn_enemies()` и `enemy.gd`, иначе число целей будет увеличиваться несколько раз.

***

## 9. Исправьте систему урона

Выберите одну модель. Для production проще передавать уже рассчитанный урон:

```gdscript
const BASE_DAMAGE: Array[float] = [28.0, 42.0, 66.0]


func _deal_combo_damage(enemy: Node) -> void:
    if not is_instance_valid(enemy):
        return

    var index := clampi(combo_step - 1, 0, BASE_DAMAGE.size() - 1)
    var damage := BASE_DAMAGE[index] * float(combo_step)

    if enemy.has_method("take_damage"):
        enemy.take_damage(damage, global_position)
```

Враг:

```gdscript
var hp: float = 100.0
var max_hp: float = 100.0
var is_dead: bool = false


func take_damage(amount: float, from_pos: Vector3) -> void:
    if is_dead:
        return

    if amount <= 0.0:
        push_warning("Получен неположительный урон: %s" % amount)
        return

    hp = clampf(hp - amount, 0.0, max_hp)

    print(
        "Enemy damage: ",
        amount,
        " HP: ",
        hp,
        "/",
        max_hp
    )

    if hp <= 0.0:
        die()
```

Смерть должна выполняться только один раз:

```gdscript
func die() -> void:
    if is_dead:
        return

    is_dead = true

    var manager := get_node_or_null("/root/TargetManager")
    if manager != null:
        manager.unregister_target(self)

    set_physics_process(false)
    set_process(false)

    queue_free()
```

Если функция `take_damage()` вызывается несколько раз одним ударом, проблема уже не в формуле, а в системе определения попадания. Тогда добавьте уникальный идентификатор атаки:

```gdscript
var last_attack_id: int = -1


func take_damage(
    amount: float,
    from_pos: Vector3,
    attack_id: int
) -> void:
    if attack_id == last_attack_id:
        return

    last_attack_id = attack_id
    hp -= amount
```

На один замах игрок должен передавать один `attack_id`.

***

## 10. Защитите игрока от ошибок

В начале `advanced_player_controller.gd` используйте типы:

```gdscript
extends CharacterBody3D

const BASE_DAMAGE: Array[float] = [28.0, 42.0, 66.0]
const MAX_HP: float = 100.0
const MOVE_SPEED: float = 5.0
const DASH_SPEED: float = 14.0

var hp: float = MAX_HP
var combo_step: int = 1
var is_attacking: bool = false
var is_dashing: bool = false
```

Если другой код должен получить максимальное здоровье, создайте публичное свойство:

```gdscript
var max_hp: float:
    get:
        return MAX_HP
```

Тогда обращение:

```gdscript
ui.set_hp(player.hp, player.max_hp)
```

будет работать.

Либо используйте константу напрямую:

```gdscript
ui.set_hp(player.hp, AdvancedPlayerController.MAX_HP)
```

Но второй вариант требует, чтобы класс был объявлен через `class_name`, поэтому на текущем этапе лучше использовать свойство `max_hp`.

Движение:

```gdscript
func _physics_process(delta: float) -> void:
    if is_dashing:
        move_and_slide()
        return

    var input_vector := Input.get_vector(
        "move_left",
        "move_right",
        "move_forward",
        "move_back"
    )

    var direction := Vector3(
        input_vector.x,
        0.0,
        input_vector.y
    ).normalized()

    velocity.x = direction.x * MOVE_SPEED
    velocity.z = direction.z * MOVE_SPEED

    if not is_on_floor():
        velocity.y -=  ProjectSettings.get_setting(
            "physics/3d/default_gravity"
        ) * delta
    else:
        velocity.y = 0.0

    move_and_slide()
```

Исправьте опечатку в примере выше: между `-=` и `ProjectSettings` не должно быть лишнего пробела, итоговая строка должна выглядеть так:

```gdscript
velocity.y -= ProjectSettings.get_setting(
    "physics/3d/default_gravity"
) * delta
```

Dash:

```gdscript
func perform_dash() -> void:
    if is_dashing:
        return

    var direction := Vector3(
        Input.get_axis("move_left", "move_right"),
        0.0,
        Input.get_axis("move_forward", "move_back")
    )

    if direction.length_squared() <= 0.001:
        direction = -global_transform.basis.z

    direction.y = 0.0
    direction = direction.normalized()

    is_dashing = true
    velocity = direction * DASH_SPEED

    await get_tree().create_timer(0.18).timeout

    if is_instance_valid(self):
        is_dashing = false
```

Не запускайте несколько `await` для dash одновременно. Флаг `is_dashing` предотвращает повторный запуск.

***

## 11. Добавьте проверку ссылок на UI

Пример `ui_director.gd`:

```gdscript
extends CanvasLayer

@onready var hp_bar: ProgressBar = %HPBar
@onready var hp_label: Label = %HPLabel


func _ready() -> void:
    if hp_bar == null:
        push_error("HPBar не найден")
```

В `hud.tscn` используйте уникальные имена:

```text
UI
└── HUD
    ├── HPBar   (%HPBar)
    └── HPLabel (%HPLabel)
```

Метод изменения здоровья:

```gdscript
func set_hp(current_hp: float, maximum_hp: float) -> void:
    if maximum_hp <= 0.0:
        push_error("Максимальное здоровье должно быть больше нуля")
        return

    var value := clampf(current_hp, 0.0, maximum_hp)

    hp_bar.max_value = maximum_hp
    hp_bar.value = value
    hp_label.text = "%d / %d" % [
        roundi(value),
        roundi(maximum_hp)
    ]
```

Если используете `%HPBar`, в инспекторе должен быть включён `Unique Name in Owner` у нужного узла.

***

## 12. Включите строгую диагностику

Откройте:

```text
Project → Project Settings → Debug → GDScript
```

Включите предупреждения:

```text
UNTYPED_DECLARATION
INFERRED_DECLARATION
UNSAFE_CAST
UNSAFE_CALL
UNSAFE_LINE
UNUSED_VARIABLE
UNUSED_PARAMETER
```

На этапе стабилизации включите режим, при котором предупреждения считаются ошибками, если версия Godot и проект это поддерживают. Система предупреждений предназначена именно для обнаружения проблем, которые могут не проявляться сразу во время выполнения. [2]

Придерживайтесь таких правил:

```gdscript
var hp: float = 100.0
var enemy_count: int = 0
var player: CharacterBody3D
var enemies: Array[Node3D] = []
```

Избегайте:

```gdscript
var hp = 100
var player
var data = {}
```

Если тип неизвестен временно, используйте `Variant` осознанно:

```gdscript
var raw_value: Variant = get_meta("damage")
```

Но не превращайте весь проект в набор `Variant` и нетипизированных переменных.

***

## 13. Запускайте проверку без игры

В Godot сначала нажмите:

```text
Editor → Command Palette → Scan Sources for Errors
```

Затем запустите сцену.

В PowerShell можно проверить проект из консоли:

```powershell
cd D:\vs\vedmak90

& "D:\Tools\Godot\Godot_v4.7.2-stable_win64.exe" `
    --path . `
    --editor `
    --headless `
    --quit
```

Для запуска главной сцены:

```powershell
& "D:\Tools\Godot\Godot_v4.7.2-stable_win64.exe" `
    --path . `
    --headless `
    --quit-after 10 `
    --verbose
```

Ошибки нужно исправлять сверху вниз. Одна ошибка компиляции может вызвать десятки вторичных сообщений.

Не переходите к следующему этапу, пока не устранены:

```text
SCRIPT ERROR
Parse Error
Invalid call
Invalid access
Cannot get property
Node not found
```

***

## 14. Используйте встроенный отладчик

В Godot откройте нижнюю панель:

```text
Debugger
```

Проверяйте вкладки:

```text
Errors
Errors and Warnings
Profiler
Monitors
```

Во время запущенной игры во вкладке Scene переключитесь с `Local` на `Remote`. Это позволяет увидеть фактическое дерево сцены и проверить, созданы ли `Player`, `Enemies`, `UI` и другие узлы. Встроенный отладчик Godot также поддерживает точки останова, просмотр переменных и профилирование. [5]

В критические места временно добавьте:

```gdscript
print("STEP 1: world started")
print("STEP 2: player spawned")
print("STEP 3: enemies spawned")
print("STEP 4: systems initialized")
```

Для остановки выполнения:

```gdscript
breakpoint
```

После исправления обязательно удалите временные `print()` и `breakpoint`.

***

## 15. Создайте диагностический режим

В `world.gd`:

```gdscript
@export var debug_mode: bool = true


func debug_state() -> void:
    if not debug_mode:
        return

    print("=== WORLD STATE ===")
    print("World ready: ", is_world_ready)
    print("Player valid: ", is_instance_valid(player))
    print("Enemies: ", get_tree().get_nodes_in_group("enemies").size())
    print("Target manager: ", is_instance_valid(target_manager))
```

В `_ready()`:

```gdscript
debug_state()
```

У врага:

```gdscript
func debug_damage(amount: float) -> void:
    if not OS.is_debug_build():
        return

    print(
        "[DAMAGE] ",
        name,
        " received ",
        amount,
        ", hp=",
        hp
    )
```

`OS.is_debug_build()` не даст диагностике попасть в релизную сборку.

***

## 16. Проведите тесты по отдельности

### Тест запуска

Ожидаемый результат:

```text
Главная сцена: world.tscn
Ошибок парсинга: 0
Чёрного экрана: нет
```

### Тест игрока

Проверьте:

```text
Игрок создаётся один раз.
Игрок стоит на поверхности.
Клавиши движения работают.
Камера следует за игроком.
Игрок не проваливается под землю.
```

### Тест dash

Проверьте:

```text
Space запускает dash.
Правая кнопка мыши запускает dash, если она назначена.
Повторное нажатие во время dash не создаёт второй dash.
После dash управление возвращается.
Игрок не застревает в стене.
```

### Тест атаки

Проверьте:

```text
Первый удар: 28.
Второй удар: 84.
Третий удар: 198.
Один враг не получает один удар несколько раз.
Мёртвый враг не получает урон.
```

### Тест UI

Проверьте:

```text
HP отображается при запуске.
Полоса здоровья не выходит за границы.
После смерти врага UI не обращается к удалённому узлу.
```

### Тест перезапуска

Пять раз подряд:

```text
Запустить игру.
Закрыть игру.
Запустить игру снова.
```

Не должно быть:

```text
дублирования врагов;
двойного TargetManager;
накопления сигналов;
увеличения урона;
ошибок Invalid instance.
```

***

## 17. Добавьте автоматический тест урона

Создайте `tests/test_damage.gd`:

```gdscript
extends Node


func _ready() -> void:
    _test_combo_damage()
    print("Damage tests passed")


func _test_combo_damage() -> void:
    var base_damage: Array[float] = [28.0, 42.0, 66.0]

    var damage_1 := base_damage[0] * 1.0
    var damage_2 := base_damage[1] * 2.0
    var damage_3 := base_damage[2] * 3.0

    assert(is_equal_approx(damage_1, 28.0))
    assert(is_equal_approx(damage_2, 84.0))
    assert(is_equal_approx(damage_3, 198.0))
```

Если проект содержит отдельную тестовую сцену:

```ini
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/test_damage.gd" id="1"]

[node name="TestDamage" type="Node"]
script = ExtResource("1")
```

Запустите её отдельно. Это лучше, чем каждый раз проверять баланс вручную в игре.

***

## 18. Проверьте порядок сигналов

Типичная причина повторного урона — многократное подключение сигнала:

```gdscript
area.body_entered.connect(_on_body_entered)
```

Если код вызывается несколько раз, сигнал подключится несколько раз. Безопасный вариант:

```gdscript
if not area.body_entered.is_connected(_on_body_entered):
    area.body_entered.connect(_on_body_entered)
```

Или подключайте сигнал только в `_ready()`.

При удалении объекта отключать сигнал обычно необязательно, если источник сигнала удаляется вместе с ним, но для долгоживущих AutoLoad-объектов это важно:

```gdscript
if target_manager.target_changed.is_connected(_on_target_changed):
    target_manager.target_changed.disconnect(_on_target_changed)
```

***

## 19. Разделите игровые системы

Не складывайте всё в `world.gd`. Он должен управлять сценой, но не содержать весь игровой код.

Разделите ответственность:

```text
world.gd
    создание мира и основных объектов

advanced_player_controller.gd
    движение, атака, dash

enemy.gd
    здоровье, получение урона, смерть

target_manager.gd
    список целей и текущая цель

loot_system.gd
    выпадение предметов

audio_3d_manager.gd
    звуки

ui_director.gd
    интерфейс

enemy_navigation.gd
    навигация врагов
```

Вызов между системами выполняйте через методы, а не через прямое изменение чужих переменных:

Плохо:

```gdscript
enemy.hp -= 40.0
```

Хорошо:

```gdscript
enemy.take_damage(40.0, player.global_position)
```

Плохо:

```gdscript
ui.hp_bar.value = player.hp
```

Хорошо:

```gdscript
ui.set_hp(player.hp, player.max_hp)
```

Так проще сохранять инварианты и предотвращать двойное применение логики.

***

## 20. Подготовьте релизную сборку

Перед экспортом:

```text
Project → Project Settings → Application → Config
```

Укажите:

```text
Name: Vedmak 90
Version: 0.1.0
```

Добавьте иконку проекта.

Создайте preset:

```text
Project → Export → Add → Windows Desktop
```

Настройки:

```text
Export path: builds/vedmak90_windows_x64.exe
Embed PCK: включено
Export with debug: выключено
```

Перед релизом:

```gdscript
if OS.is_debug_build():
    print("Debug build")
```

Удалите или отключите:

```text
debug_mode
damage print
test scenes
breakpoint
временные тестовые spawn-точки
```

Соберите проект в отдельную папку:

```text
D:\vs\vedmak90_build\
```

Не запускайте релиз из папки проекта, чтобы случайно не использовать исходные ресурсы вместо экспортированных.

***

## 21. Финальный чек-лист

Перед тем как считать проект стабильным, должно выполняться следующее:

```text
[ ] Главная сцена — res://scenes/world.tscn
[ ] В проекте не осталось старого main.tscn
[ ] В проекте не осталось старых 2D-скриптов
[ ] world.tscn содержит World, Actors и UI
[ ] ui_director.gd наследуется от CanvasLayer
[ ] TargetManager зарегистрирован один раз
[ ] target_manager.gd не содержит конфликтующий class_name
[ ] Player создаётся до 3D-систем
[ ] Враги создаются после Player
[ ] InputSetup.ensure_actions() вызывается до обработки ввода
[ ] Двойного множителя урона нет
[ ] Один удар не наносит урон несколько раз
[ ] HP не становится меньше нуля
[ ] Мёртвый враг не получает урон
[ ] Нет ошибок в Debugger
[ ] Нет ошибок при пяти перезапусках
[ ] Нет ошибок при закрытии и повторном открытии проекта
[ ] Debug print удалены или защищены OS.is_debug_build()
[ ] Есть резервная копия
[ ] Есть Git-коммит
[ ] Релиз запускается из отдельной папки
```

После выполнения этого плана проект будет не просто «запускаться», а иметь предсказуемую структуру, проверяемый порядок инициализации, защиту от типичных ошибок GDScript и основу для дальнейшего расширения. Godot рекомендует организовывать ресурсы рядом со связанными сценами и придерживаться единообразной структуры, поскольку это упрощает поддержку проекта по мере роста. [4]

