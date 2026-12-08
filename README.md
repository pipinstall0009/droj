# DROJ - Проект "Дрожь"

**Godot 4.7 проект** — 3D RPG Survival Action игра от третьего лица.

## О проекте

**Дрожь** — это 3D RPG Survival Action игра от третьего лица, где игрок:
- Исследует процедурно генерируемые подземелья и локации
- Выживает, собирая ресурсы и управляя здоровем
- Сражается с врагами в экшен-боях
- Развивает персонажа и снаряжение

Ключевые особенности:
- Процедурная генерация подземельев и_locations
- Система физики боя и взаимодействий
- Управление игроком с dash-способностью (прыжок/скольжение)
- Навигация и поведение врагов
- Система выпадения лута (loot system)
- Цикл дня и ночи
- Управление инвентарем и квестами

Проект разрабатывается как демонстрация Godot 4.7 возможностей с акцентом на GDScript и нативные решения без Node.js зависимостей.

## Структура проекта

```
DROJ/
├── project.godot          # Конфигурация Godot проекта
├── scenes/                # Сцены игры
│   ├── main_menu.tscn     # Главное меню
│   ├── world.tscn         # Мир и Umgebung
│   ├── player.tscn        # Игрок (CharacterBody3D)
│   ├── enemy.tscn         # Враг
│   └── pause_menu.tscn    # Меню паузы
│
├── scripts/               # GDScript файлы
│   ├── global_event_bus.gd        # Глобальный event bus
│   ├── debug_tracker.gd           # Debug-система
│   ├── hitstop_manager.gd         # Менеджер временных остановок
│   ├── enemy_target_manager.gd    # Менеджер целей врагов
│   ├── ui_manager.gd              # Менеджер интерфейса
│   ├── ui_layout_scale_manager.gd # Масштабирование UI
│   ├── ui_icon_library.gd         # Библиотека иконок
│   ├── hud_player_data_bridge.gd  # Мост данных игрока для HUD
│   ├── loot_system.gd             # Система выпадения лута
│   ├── audio_3d_manager.gd        # 3D аудио менеджер
│   ├── player_animation_controller.gd # Контроллер анимаций
│   ├── enemy_navigation.gd        # Навигация врагов
│   ├── random_number_generator.gd # Генератор случайных чисел
│   ├── day_cycle.gd               # Цикл дня/ночи
│   └── config_manager.gd          # Менеджер конфигурации
│
├── assets/                # Ресурсы
│   ├── textures/                # Текстуры
│   │   ├── player.png
│   │   └── ground.png
│   ├── models/                 # 3D модели
│   │   └── player.glb
│   ├── audio/                  # Звуки
│   │   └── move_sound.ogg
│   └── fonts/                  # Шрифты
│       └── game_font.ttf
│
├── addons/                # Добавки
│   └── godot_mcp/             # Godot MCP Native
│
└── .gitignore             # Игнорируемые файлы
```

## Управление

| Действие | Кнопка |
|----------|--------|
| Движение | WASD |
| Атака    | ЛКМ |
| Dash     | Space или ПКМ |
| Инвентарь | I |
| Квест    | J |
| Карта    | M |
| Следующий панель | PgUp |
| Предыдущий панель | PgDown |
| Закрыть UI | Esc |
| Рестарт  | R |

## Экспорт

- **Platform**: Windows x64
- **Путь к экспорту**: `builds/vedmak90_windows_x64.exe`
- **PCK**: Включено
- **Debug режим**: Выключен для релиза

## Технические детали

- **Engine**: Godot 4.7 (стандартная сборка, не .NET)
- **Language**: GDScript
- **Architecture**: Node-based с decoupling через GlobalEventBus
- **Автозагрузки**: EventBus, BugTracker, GameManager, GameStateManager, TargetManager, SaveManager, SettingsManager, GameFlow, InventoryManager, QuestManager, MenuStateMachine, UIManager, UIScaleManager, IconLibrary, HUDDataBridge, MCPRuntimeProbe

## Разработка

### Запуск проекта

1. Установите Godot 4.7 (рекомендуется стандартная сборка, не .NET/Mono)
2. Откройте проект `project.godot`
3. Нажмите **Run** (треугольник) или **F5**

### Структура инициализации

Проект следует паттерну:
```
InputSetup → TargetManager → World → Player → Enemies → 3D системы
```

Все автозагружаемые скрипты регистрируются в `project.godot` и доступны как `*res://scripts/...`.

### Добавление новых скриптов

1. Создайте файл в `scripts/`
2. Добавьте имя файла в `project.godot` секцию `[autoload]`
3. Используйте GlobalEventBus для связи между системами

## Лицензия

Проект открыт для изучения и модификации. Обратите внимание на структуру автозагрузок и порядок инициализации при добавлении новых функциональностей.