extends Node
## ============================================================================
## ARCHITECT LEVEL GLOBAL EVENT BUS (Decoupled Messenger Pattern)
## CLASS: EventBus (Registered as AutoLoad "EventBus" — ПЕРВЫМ в load-order)
## ENGINE VERSION: Godot 4.x (GDScript 2.0 Strong Typing & StringName Hashing)
## ============================================================================
## Единственный «нервный узел» игры: компоненты общаются через шину, не зная
## друг о друге. Все динамические объекты передают себя аргументом origin —
## слушатели обязаны валидировать ссылку через is_instance_valid() перед
## использованием (защита от Ghost Connections / Memory Leaks).
##
## ВАЖНО (load-order закон): EventBus объявлен ПЕРВЫМ в [autoload], поэтому он
## не может зависеть от BugTracker в _ready — логирование инициализации
## отложено через call_deferred() (выполняется после готовности всех Autoload).

# --- СИГНАЛЫ ИГРОКА (Player Pipeline)
## Изменение HP игрока.
signal player_hp_changed(current: float, max_value: float)

## Игрок появился в сцене.
signal player_spawned(player: Node3D)

## Гибель игрока (реактивный GAME_OVER без жёстких ссылок).
signal player_died

## Переключение комбо-индикации ("idle" | "windup" | "attack").
signal player_rhythm_triggered(state: String, combo_step: int)

## Успешное попадание мечом по врагу (origin + нанесённый урон).
signal player_strike_landed(enemy: Node3D, damage_delivered: float)

## Запрос на содрогание/направленный толчок камеры (Camera Juicing).
signal camera_impulse_requested(direction: Vector3, strength: float)

## Рывок игрока (Dash): направление + триггер для аудио/комбат-эффектов.
signal player_dash_started(direction: Vector3)

## Изменение количества монет/очков игрока.
signal player_coins_changed(amount: int)


# --- СИГНАЛЫ ВРАГОВ (Enemy Pipeline)
## Регистрация спавна робота в рантайме.
signal enemy_spawned(enemy: Node3D)

## Динамическое изменение здоровья врага (для босс-бара).
signal enemy_damaged(enemy: Node3D, current_hp: float, max_hp: float)

## Физическая смерть врага.
signal enemy_died(enemy: Node3D)


# --- СИГНАЛЫ УРОВНЯ И СИСТЕМ (Systems Pipeline)
## Изменение счётчика зачистки целей.
signal target_progress_changed(cleared: int, total: int)

## Полная зачистка локации (условие победы).
signal level_completed


# --- СИГНАЛЫ HUD / ГЕЙМПЛЕЙНЫХ ПОКАЗАТЕЛЕЙ
## Изменение стамины игрока.
signal player_stamina_changed(current: float, max_value: float)

## Тепло/холод игрока (кольцо тепла).
signal player_warmth_changed(value: float, stage: int)

## Изменение патронов текущего оружия.
signal player_ammo_changed(loaded: int, reserve: int, weapon_id: StringName)

## Направление полученного урона (для компаса урона).
signal player_damaged_from(direction: Vector3)

## Показать подсказку взаимодействия.
signal interaction_prompt_shown(text: String, key_action: StringName)

## Скрыть подсказку взаимодействия.
signal interaction_prompt_hidden

## Тост (лут, квест, сохранение).
signal toast_requested(text: String, kind: StringName)

# --- СИГНАЛЫ УПРАВЛЕНИЯ СОСТОЯНИЕМ ИГРЫ (для HUDRoot) ---
## Запрос на перезапуск текущей локации (из экрана смерти).
signal request_respawn

## Запрос на возврат в главное меню (из любого экрана).
signal request_quit_to_menu

## Запрос на открытие настроек поверх паузы.
signal request_open_settings

# --- СИГНАЛЫ БОССОВ ---
## Начало встречи с боссом. Аргументы: имя босса и его максимальное HP.
signal boss_encounter_started(boss_name: String, max_hp: float)

## Окончание встречи с боссом (смерть или уход из арены).
signal boss_encounter_ended


func _ready() -> void:
	# Defensive Programming: шина обязана работать даже при паузе игры.
	process_mode = PROCESS_MODE_ALWAYS
	# Отложенное логирование: к моменту call_deferred все Autoload уже созданы.
	call_deferred("_report_ready")


func _report_ready() -> void:
	if BugTracker != null:
		BugTracker.step("EventBus Infrastructure initialized successfully.")
