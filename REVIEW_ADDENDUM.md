# Дополнение к ревью DROJ — исправление ложноотрицательного результата

**Статус:** основной отчёт `REVIEW_REPORT.md` содержит критическую пропущенную ошибку (ложноотрицательный результат).  
**Дата:** Wed Dec 09 2026

---

## 0. Главное: ревью дало ложноотрицательный результат

В отчёте написано:

> «Удаление `UIDirector` complete: в коде нет живых ссылок на него (остались только комментарии и сломанный тест)»  
> «Сцены `.tscn` не читались текстом… проверка сцен возможна только внутри редактора»

**Это фактическая ошибка, и именно она пропустила блокер более严重的, чем B-1.**

`.tscn` и `.tres` в Godot 4 — **обычный текст** (INI-подобный формат). Бинарные форматы — это `.scn` и `.res`. Сцены не только можно, но **обязательно** нужно grep'ать при удалении файлов. Ваш лог это доказывает:

```
res://scenes/world.tscn:4 - ext_resource, invalid UID: uid://bdguxmang11sn
  - using text path instead: res://scripts/ui_director_controller.gd
ERROR: Attempt to open script ... 'File not found'
ERROR: Cannot set object script.
```

### Цепочка отказа (что именно произошло)

| Шаг | Что делает движок | Где |
|-----|-------------------|-----|
| 1 | Читает `[ext_resource ... uid="uid://bdguxmang11sn" path="res://scripts/ui_director_controller.gd"]` | `world.tscn:4` |
| 2 | UID не найден в кэше (файл `.gd.uid` удалён вместе со скриптом) → **warning**, фолбэк на текстовый путь | `resource_format_text.cpp:501` |
| 3 | Файла по пути тоже нет → **ERROR: File not found** | загрузчик ресурсов |
| 4 | Ресурс не загружен → `script = ExtResource(...)` присваивает `null` → **Cannot set object script** | `Object.set_script()` |
| 5 | Узел остаётся без скрипта: legacy-мир грузится «полумёртвым» | runtime |

Warning приходит **дважды** — значит сцена грузится из двух мест (например, `preload` в тесте + загрузка сцены). Это отдельный сигнал: ищите оба вызова.

**Новый блокер B-0 (выше B-1):** `scenes/world.tscn` ссылается на удалённый скрипт. Ломается не тест, а игровая сцена.

---

## 1. P0 — починить ссылки. Пошагово

### Шаг 1.1. Найти ВСЕ битые ссылки (Windows PowerShell)

```powershell
cd D:\vs\DROJ

# Полный скан по текстовым ассетам, включая untracked
Get-ChildItem -Path . -Recurse -File -Include *.tscn,*.tres,*.gd,*.godot,*.cfg |
  Where-Object { $_.FullName -notmatch '\\(addons|\.godot|sandbox|builds|\.git)\\' } |
  Select-String -Pattern 'ui_director_controller|reference_hud|UIDirector|ReferenceHud|bdguxmang11sn' |
  Select-Object @{n='File';e={$_.Path.Replace("$PWD\",'')}}, LineNumber, Line |
  Format-Table -AutoSize -Wrap
```

Быстрый вариант через git (покрывает и untracked):

```powershell
git grep --untracked -n -E "ui_director_controller|reference_hud|UIDirector|ReferenceHud" -- "*.tscn" "*.tres" "*.gd" "*.godot"
```

Ожидаемый улов минимум:
- `scenes/world.tscn` — ext_resource + узел UI
- `tests/test_reference_hud.gd` — preload
- `scenes/tests/test_reference_hud.tscn` — ссылка на тестовый скрипт
- `scripts/dev/end_preview.gd`, `scripts/dev/pause_preview.gd` — превью-сцены
- возможно `scenes/dev/*.tscn`, `scenes/ui/*.tscn`

### Шаг 1.2. Починить `scenes/world.tscn` вручную

Откройте файл в текстовом редакторе (не в Godot — Godot может «потерять» узел молча).

**Было (пример):**
```ini
[gd_scene load_steps=8 format=3 uid="uid://eax8f2k"]

[ext_resource type="Script" uid="uid://bdguxmang11sn" path="res://scripts/ui_director_controller.gd" id="1_abc"]
[ext_resource type="Script" path="res://scripts/game_world_orchestrator.gd" id="2_def"]
...
[node name="World" type="Node3D"]
script = ExtResource("2_def")

[node name="UI" type="CanvasLayer" parent="."]
script = ExtResource("1_abc")
```

**Стало:**
```ini
[gd_scene load_steps=7 format=3 uid="uid://eax8f2k"]

[ext_resource type="Script" path="res://scripts/game_world_orchestrator.gd" id="2_def"]
...
[node name="World" type="Node3D"]
script = ExtResource("2_def")
```

Что сделать точно:
1. **Удалить строку** `[ext_resource ... ui_director_controller.gd ...]` целиком.
2. **Удалить блок узла**, который использовал этот `id` — от `[node name="UI" ...]` до следующего `[node ...]` или `[connection ...]`.
3. **Удалить все `[connection ...]`**, где `from="UI"` или `to="UI"`.
4. **Удалить дочерние узлы** с `parent="UI"` или `parent="UI/..."`.
5. **Уменьшить `load_steps` на 1** (это подсказка для прогресс-бара; Godot терпит расхождение, но держать корректно — гигиена).

Проверка, что не осталось висячих `ExtResource`:

```powershell
Select-String -Path scenes\world.tscn -Pattern 'ExtResource\("1_abc"\)'
# должно быть пусто
```

### Шаг 1.3. Альтернатива через редактор (если правка вручную страшна)

1. Временно создайте файл-заглушку `scripts/ui_director_controller.gd`:
   ```gdscript
   extends CanvasLayer
   func _ready() -> void:
       queue_free()
   ```
2. Откройте `scenes/world.tscn` в Godot — сцена загрузится без ошибок.
3. Удалите узел `UI` в дереве сцены, сохраните (`Ctrl+S`).
4. Закройте сцену, удалите файл-заглушку **и** `scripts/ui_director_controller.gd.uid`.
5. Проверьте лог: warning про UID должен исчезнуть.

Этот путь безопаснее, потому что Godot сам корректно перепишет `load_steps`, `ExtResource`-id и connections.

### Шаг 1.4. Правило удаления файлов (запомнить навсегда)

При удалении `foo.gd` в Godot 4.4+ удаляются **два** файла:
```
scripts/foo.gd
scripts/foo.gd.uid      ← sidecar с uid://
```
И **до** удаления — поиск по всем текстовым форматам: `.gd`, `.tscn`, `.tres`, `.godot`, `.cfg`. Ссылка может быть по UID, а не по пути — поэтому grep по имени файла недостаточен, нужен ещё grep по `uid://`.

### Шаг 1.5. Если warning про UID остался

Кэш UID живёт в `.godot/uid_cache.bin`. Пересборка:

```powershell
# закрыть Godot
Remove-Item -Recurse -Force .godot
& "D:\Godot\Godot_v4.7.2-stable_win64.exe" --headless --path . --import
```

`.godot/` полностью регенерируется, удалять безопасно (это кэш, не исходники).

### Шаг 1.6. Починить B-1 (сломанный тест)

Три варианта, рекомендую **третий**:

| Вариант | Действие | Когда |
|---------|----------|-------|
| A | Восстановить `reference_hud.gd` | Никогда — это откат рефакторинга |
| B | Перенаправить тест на `HUDManager` | Если в тесте есть уникальные проверки |
| C | **Удалить тест + сцену** | Проверки уже покрыты `test_hud_unified.gd` |

```powershell
# Вариант C
git rm tests/test_reference_hud.gd tests/test_reference_hud.gd.uid
git rm scenes/tests/test_reference_hud.tscn
# и убрать сцену из списка тестов в tests/test_runner.gd, если он есть
```

### Шаг 1.7. Верификация

```powershell
# 1. Ни одной живой ссылки
git grep --untracked -n -E "ui_director_controller|reference_hud" -- "*.tscn" "*.tres" "*.gd"
# ожидаемо: пусто (или только комментарии, которые тоже лучше убрать)

# 2. Загрузка main scene без ошибок
& $godot --headless --path . --quit-after 120

# 3. Загрузка legacy-мира
& $godot --headless --path . res://scenes/world.tscn --quit-after 120

# 4. Прогон тестов
& $godot --headless --path . res://scenes/tests/test_hud_unified.tscn
```

---

## 2. Улучшение №1: автоматический gate целостности ссылок

Это то, что не даст повториться ни B-0, ни B-1. Скрипт читает **текст** сцен и проверяет каждую ссылку.

**Файл:** `tests/check_resource_refs.gd`

```gdscript
extends SceneTree
## ============================================================================
## ЦЕЛОСТНОСТЬ ССЫЛОК. Ловит битые ext_resource в .tscn/.tres ДО запуска игры.
## Именно этот gate пропустило ревью: .tscn — текст, его нужно сканировать.
##
## Запуск:
##   godot --headless --path . --script tests/check_resource_refs.gd
## Код выхода: 0 = чисто, 1 = найдены битые ссылки.
## ============================================================================

const SKIP_DIRS := ["addons", ".godot", ".git", "sandbox", "builds", ".vscode"]
const SCAN_EXT := ["tscn", "tres", "gd", "godot", "cfg"]

var _broken: Array[String] = []
var _dangling: Array[String] = []


func _init() -> void:
	var files: Array[String] = []
	_collect("res://", files)
	print("Проверка файлов: %d" % files.size())

	for path in files:
		var text := FileAccess.get_file_as_string(path)
		if text.is_empty():
			continue
		_check_ext_resources(path, text)
		_check_preloads(path, text)

	_report()


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			if not entry.begins_with(".") and entry not in SKIP_DIRS:
				_collect(full, out)
		elif entry.get_extension() in SCAN_EXT:
			out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


## Проверка [ext_resource ... path="res://..."] и висячих ExtResource("id").
func _check_ext_resources(file_path: String, text: String) -> void:
	var declared: Dictionary = {}

	var re_ext := RegEx.new()
	re_ext.compile("\\[ext_resource[^\\]]*?path=\"([^\"]+)\"[^\\]]*?id=\"([^\"]+)\"")
	for m in re_ext.search_all(text):
		var res_path := m.get_string(1)
		var res_id := m.get_string(2)
		declared[res_id] = true
		if not _resource_exists(res_path):
			_broken.append("%s → %s (ext_resource)" % [file_path, res_path])

	# Все используемые id должны быть объявлены
	var re_use := RegEx.new()
	re_use.compile("ExtResource\\(\\s*\"?([^\"\\)\\s]+)\"?\\s*\\)")
	for m in re_use.search_all(text):
		var used_id := m.get_string(1)
		if not declared.has(used_id):
			_dangling.append("%s → ExtResource(\"%s\") не объявлен" % [file_path, used_id])


## Проверка preload("res://...") / load("res://...") в скриптах.
func _check_preloads(file_path: String, text: String) -> void:
	if file_path.get_extension() != "gd":
		return
	var re := RegEx.new()
	re.compile("(?:preload|load)\\(\\s*\"(res://[^\"]+)\"")
	for m in re.search_all(text):
		var res_path := m.get_string(1)
		if not _resource_exists(res_path):
			_broken.append("%s → %s (preload/load)" % [file_path, res_path])


## ResourceLoader.exists учитывает ремап импорта; FileAccess — только сырой файл.
func _resource_exists(path: String) -> bool:
	if path.is_empty():
		return false
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


func _report() -> void:
	if _broken.is_empty() and _dangling.is_empty():
		print("[refs-check] PASS: битых ссылок нет")
		quit(0)
		return
	for line in _broken:
		printerr("[BROKEN] ", line)
	for line in _dangling:
		printerr("[DANGLING] ", line)
	printerr("[refs-check] FAILED: битых=%d, висячих=%d" % [_broken.size(), _dangling.size()])
	quit(1)
```

**Почему именно текстовая проверка, а не просто `load()`:** загрузка `.tscn` с отсутствующим скриптом **не падает** — Godot вернёт `PackedScene` с `null`-скриптом и напечатает ошибку в консоль. Тест, который делает только `load()`, формально «пройдёт». Поэтому проверять надо путь, а не результат загрузки.

### Вторая ступень: проверка загрузки всех сцен

**Файл:** `tests/check_scenes_load.gd`

```gdscript
extends SceneTree
## Проверяет, что каждая .tscn загружается как PackedScene.
## Не инстанцирует (чтобы не запускать игровую логику) — только load.

func _init() -> void:
	var scenes: Array[String] = []
	_collect("res://scenes", scenes)
	_collect("res://ui/scenes", scenes)
	var failed := 0
	for path in scenes:
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		if packed == null:
			printerr("[scene-load] FAIL: ", path)
			failed += 1
	if failed == 0:
		print("[scene-load] PASS (%d сцен)" % scenes.size())
		quit(0)
	else:
		quit(1)

func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var e := dir.get_next()
	while e != "":
		var full := dir_path.path_join(e)
		if dir.current_is_dir():
			_collect(full, out)
		elif e.ends_with(".tscn"):
			out.append(full)
		e = dir.get_next()
	dir.list_dir_end()
```

---

## 3. Улучшение №2: HUD ставится один раз в GameFlow, а не в каждой сцене

Сейчас `HUDManager.install()` вызывается из `biome_winter_setup._build_ui()`. После удаления узла `UI` из `world.tscn` **legacy-мир останется без HUD**. И интро тоже.

**Правильное место — автолоад `GameFlow`:**

```gdscript
# scripts/game_flow_manager.gd

func _ready() -> void:
	# ... существующая инициализация ...
	# HUD создаётся один раз на всё приложение и переживает смену сцен.
	HUDManager.install(get_tree().root)
	GameStateManager.state_changed.connect(_on_state_changed)


## HUD существует всегда, но геймплейные слои видны только в игре.
func _on_state_changed(new_state: int) -> void:
	var root := get_tree().root.get_node_or_null("HUDRoot")
	if root == null:
		return
	var gameplay := new_state == GameStateManager.GameState.GAMEPLAY
	var persistent := root.get_node_or_null("Persistent")
	if persistent is CanvasItem:
		(persistent as CanvasItem).visible = gameplay
```

И **удалить** `HUDManager.install()` из `biome_winter_setup._build_ui()` — иначе получите два вызова (install идемпотентен, но ответственность размазана).

Побочный выигрыш: `world.tscn` больше не нуждается в узле `UI` вообще — то есть удаление узла в шаге 1.2 становится не костылём, а корректной архитектурой.

---

## 4. Фиксы остальных findings из вашего ревью

### F-02: `set_camera_freeze()` — `pass` в `post_fx_manager.gd:261`

**Проблема не в заглушке, а в неверном владельце.** Post-FX не владеет камерой. Удалите метод оттуда и реализуйте там, где камера доступна.

```gdscript
# scripts/story/intro_camera.gd — добавить

var _freeze_until_ms: int = 0
var _frozen_xform: Transform3D

## Заморозка кадра на N секунд РЕАЛЬНОГО времени.
## Engine.time_scale не влияет — иначе при хитстопе заморозка растянется.
func freeze_for(seconds: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_frozen_xform = cam.global_transform
	_freeze_until_ms = Time.get_ticks_msec() + int(seconds * 1000.0)


func _process(_delta: float) -> void:
	if _freeze_until_ms == 0:
		return
	if Time.get_ticks_msec() >= _freeze_until_ms:
		_freeze_until_ms = 0
		return
	var cam := get_viewport().get_camera_3d()
	if is_instance_valid(cam):
		cam.global_transform = _frozen_xform
```

И в `intro_scene.gd` заменить вызов `_pp.call("set_camera_freeze", ...)` на `_camera.freeze_for(3.5)`.

### F-03: мост эмитит температуру вместо HP

```gdscript
# ui/hud/hud_player_data_bridge.gd

signal hp_changed(current: float, maximum: float)
signal temperature_changed(value: float, stage: int)

func _on_eventbus_hp(current: float, maximum: float) -> void:
	hp_current = current
	hp_max = maximum
	hp_changed.emit(current, maximum)
	# Temperaturу НЕ трогаем: у неё отдельный источник (ColdSystem).


func _bind_eventbus() -> void:
	EventBus.player_hp_changed.connect(_on_eventbus_hp)
	# Тепло приходит своим сигналом, а не «заодно с HP».
	if EventBus.has_signal("player_warmth_changed"):
		EventBus.player_warmth_changed.connect(_on_eventbus_warmth)


func _on_eventbus_warmth(value: float, stage: int) -> void:
	temperature_changed.emit(value, stage)
```

### F-04: `rifle_ammo` с иконкой `torch.svg`

Неверная иконка хуже отсутствующей: `_icon_for()` уже возвращает `null` → UI рисует букву-заглушку, это честно.

```gdscript
&"rifle_ammo": {"name": "Патрон", "weight": 0.02, "max_stack": 12,
                "icon": "res://assets/icons/ammo.svg"},
```
Затем положить `ammo.svg` (game-icons.net, CC-BY → в `CREDITS`).

### F-06: `_coins` дублирует `InventoryManager`

```gdscript
# scripts/world/biome_winter_setup.gd
# УДАЛИТЬ поле var _coins

func _get_coins() -> int:
	return InventoryManager.count_of(&"coin")

# в get_save_data():
"coins": _get_coins(),

# при загрузке — не писать в кэш, а класть предметы:
var coins := int(load_data.get("coins", 0))
if coins > 0:
	InventoryManager.add_item(&"coin", coins)
	EventBus.player_coins_changed.emit(coins)
```

### F-07: мёртвые сигналы — аудит одной командой

```powershell
foreach ($s in @('boss_encounter_started','boss_encounter_ended','player_ammo_changed',
                 'toast_requested','interaction_prompt_shown','request_open_settings')) {
  $hits = (git grep --untracked -c $s -- "*.gd" | Measure-Object).Count
  "{0,-32} файлов: {1}" -f $s, $hits
}
```
Если сигнал встречается только в `global_event_bus.gd` — он мёртвый. Правило: **сигнал добавляется вместе с подписчиком в том же коммите**, иначе не добавляется.

### D-2: закомментированный легаси в оркестраторе

Удалить строки 12–13 и 85–88. Закомментированный код — это не история (история в git), это шум, который через месяц начнёт врать.

---

## 5. Улучшение №3: правка самого процесса ревью

Ваш отчёт структурно хорош, но содержит системный пробел. Три правки:

### 5.1. Границы ревью — включить текстовые ассеты

| Было | Стало |
|------|-------|
| «Сцены `.tscn` не читались текстом» | **`.tscn`/`.tres` — текст, входят в обязательный скан** |
| Игнорируем `.uid` | `.uid` проверять **на осиротевание** (есть `.uid` без `.gd`) |

Формулировка для шаблона:
> Форматы Godot: `.tscn`, `.tres`, `.gd`, `.godot`, `.cfg` — текстовые, подлежат grep. Бинарные `.scn`, `.res` — вне текстового ревью, проверяются загрузкой в CI.

### 5.2. Чек-лист «удаление файла» (новый обязательный раздел)

```markdown
## Удаление скрипта/ресурса
- [ ] grep по имени файла в *.gd, *.tscn, *.tres, *.godot, *.cfg
- [ ] grep по uid:// удалённого файла (ссылки могут быть по UID, не по пути)
- [ ] удалён sidecar .uid
- [ ] удалены узлы в сценах, использовавшие скрипт
- [ ] удалены [connection] на эти узлы
- [ ] load_steps уменьшен
- [ ] удалены/перенаправлены тесты на этот файл
- [ ] tests/check_resource_refs.gd → PASS
- [ ] tests/check_scenes_load.gd → PASS
```

### 5.3. Раздел «Ограничения» → превращать в задачи

Сейчас: «тесты не запущены — нет бинарника Godot». Это не ограничение, которое можно принять — это **блокер верификации**. Правильная формулировка:

> Вердикт **условный**: статический анализ чист, но runtime не проверен. Мерж разрешён только после прогона `check_resource_refs` + `check_scenes_load` + тестового набора в CI.

Именно так B-0 и был бы найден.

---

## 6. CI: gate, который ловит B-0 автоматически

**Файл:** `.github/workflows/integrity.yml`

```yaml
name: Integrity
on: [push, pull_request]

jobs:
  refs:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: chickensoft-games/setup-godot@v2
        with:
          version: 4.7.2-stable
          use-dotnet: false

      - name: Import assets
        run: godot --headless --path . --import

      - name: Broken references gate
        run: godot --headless --path . --script tests/check_resource_refs.gd

      - name: Scenes load gate
        run: godot --headless --path . --script tests/check_scenes_load.gd

      - name: HUD regression
        run: godot --headless --path . res://scenes/tests/test_hud_unified.tscn
```

`--import` обязателен перед проверками: без него `ResourceLoader.exists()` не знает про импортированные ресурсы и даст ложные срабатывания.

---

## 7. Порядок работ

| # | Задача | Время | Критерий готовности |
|---|--------|-------|---------------------|
| 1 | Найти все битые ссылки (шаг 1.1) | 5 мин | Список файлов получен |
| 2 | Починить `world.tscn` (1.2 или 1.3) | 15 мин | `--headless res://scenes/world.tscn` без ERROR |
| 3 | Удалить `test_reference_hud` + сцену | 5 мин | Тестовый набор стартует |
| 4 | Почистить `dev/*_preview.gd` и их сцены | 10 мин | grep пуст |
| 5 | Написать `check_resource_refs.gd` | 30 мин | PASS на текущем дереве |
| 6 | Написать `check_scenes_load.gd` | 15 мин | PASS |
| 7 | HUD install в `GameFlow` + скрытие по состоянию | 20 мин | HUD есть в меню/интро/мире, слои скрываются |
| 8 | F-02 / F-03 / F-04 / F-06 | 40 мин | По одному коммиту на фикс |
| 9 | Удалить мёртвые сигналы и закомментированный код | 15 мин | Аудит-скрипт показывает 0 |
| 10 | CI workflow | 20 мин | Зелёный прогон на push |

Итого ~3 часа. Пункты 1–4 — блокер, делать сейчас. 5–6 — защита от повторения, делать в тот же день.

---

## 8. Справочники: адрес + описание

- https://docs.godotengine.org/en/stable/contributing/development/file_formats/tscn.html — **формат `.tscn`**: структура `ext_resource`, `sub_resource`, `node`, `connection`, смысл `load_steps`. Ключевой источник для этого инцидента: подтверждает, что сцены — текст.
- https://docs.godotengine.org/en/stable/classes/class_resourceuid.html — `ResourceUID`: как устроены `uid://`, почему удаление `.uid` ломает ссылки и как работает фолбэк на путь.
- https://docs.godotengine.org/en/stable/classes/class_resourceloader.html — `exists()`, `load()`: корректная проверка ресурсов с учётом ремапа импорта.
- https://docs.godotengine.org/en/stable/classes/class_fileaccess.html — `file_exists()`, `get_file_as_string()`: чтение текстовых ассетов для статической проверки.
- https://docs.godotengine.org/en/stable/classes/class_diraccess.html — обход дерева проекта в проверочных скриптах.
- https://docs.godotengine.org/en/stable/classes/class_regex.html — `compile()`, `search_all()`: извлечение `ext_resource` и `preload` из текста.
- https://docs.godotengine.org/en/stable/classes/class_scenetree.html — `quit(code)`, `paused`: сценарии-проверки с кодом выхода для CI.
- https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html — `--headless`, `--script`, `--import`, `--quit-after`: флаги для автоматических gate.
- https://docs.godotengine.org/en/stable/tutorials/best_practices/scene_organization.html — организация сцен и связи между ними: почему HUD не должен быть узлом внутри каждой мировой сцены.
- https://docs.godotengine.org/en/stable/classes/class_camera3d.html — `make_current()`, `global_transform`: реализация заморозки кадра без правки контроллера игрока.
- https://github.com/chickensoft-games/setup-godot — GitHub Action для установки Godot в CI.
- https://google.github.io/eng-practices/review/reviewer/ — как ревьюеру формулировать замечания и явно标注 слепые зоны (ваш раздел «Ограничения» — правильный инстинкт, нужно лишь превращать его в задачи).
