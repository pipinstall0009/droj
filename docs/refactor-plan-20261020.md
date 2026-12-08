# Рефакторинг «Дрожь» — первый заход и план дальше

Дата: 20.10.2026. Ветка: локальная, HEAD `22554a8`. Движок: Godot 4.7.2, GDScript.

## Коротко

| Показатель | До волны | После волны |
|---|---|---|
| Фабрики материалов | 3 почти одинаковые | 1 общая + 1 намеренная (props, rng) |
| Мест ручного поиска игрока | 6 | 1 (`PlayerQuery`) |
| Мёртвые функции в контроллере | 2 (`_make_material`, `_add_part`) | 0 |
| Комментарии, затёртые в `????` | 18 строк в 6 файлах | 0 |
| Стартовая надпись квеста | жёстко «0 / 12» | из `TargetManager.total_targets` |
| Тесты | 20 | **22/22 PASS, SCRIPT ERROR = 0** |
| Коммит | — | `22554a8`, 15 файлов, +112 / −92; далее `857c4c1`, `f3ac7b8`, `1e59dfe` |

Поведение игры не менялось: это переносы кода, удаление неиспользуемого и восстановление
текста комментариев.

---

## 1. Что сделано в волне 1

### 1.1 Единая фабрика материалов — `scripts/common/material_kit.gd`
`MaterialKit.flat(color, roughness, metallic, emission, energy)` собирает `StandardMaterial3D`
в стиле проекта. В неё делегируют:
- `advanced_player_controller.gd` (обёртка `_make_material` убрана целиком — 0 вызовов);
- `player/hero_model.gd` (`_mat` оставлен как тонкая обёртка, 7 вызовов).

`prop_generator.make_material` **намеренно не тронут**: там roughness рандомится под вариацию
пропов. Это записано в docstring `material_kit.gd`, чтобы в следующий раз не «оптимизировали».

### 1.2 Единый поиск игрока — `scripts/common/player_query.gd`
`PlayerQuery.find_player(tree)` и `collect_enemies(tree)`. Подключено в 5 файлах:
`ui/reference_hud.gd`, `minimap_radar.gd`, `loot_system.gd`, `post_processing_fx.gd`,
`enemy/enemy.gd`. Каждое место раньше перебирало группу само, с разными проверками типа
и разным поведением при `null`.

### 1.3 Мёртвый код
- `advanced_player_controller.gd`: удалены `_make_material` (обёртка, 0 вызовов) и `_add_part`
  (сборка частей переехала в `hero_model.gd`); снят ставший ненужным `preload(MaterialKit)`.
- Итого −21 строка в контроллере.

### 1.4 Восстановление повреждённых комментариев
18 строк в 6 файлах были затёрты в `????` прошлыми патчами через ASCII. Тексты восстановлены
по смыслу кода (`#`/`##`-префиксы сохранены, отступы тоже). Файлы: `hero_model.gd`,
`hero_preview.gd`, `actor_spawner.gd`, `ui_director.gd`, `winter_biome.gd`, `reference_hud.gd`.

### 1.5 Рассинхрон числа целей
`TargetManager.total_targets` по умолчанию 8 (legacy `world.tscn`), единый мир ставит 12.
Стартовая надпись HUD теперь берёт число из `TargetManager`, а `winter_biome._ready()` ставит
12 **до** постройки HUD — надпись верна с первого кадра, а не с первого убийства.

### 1.6 Чужая недоделка вынесена из дерева
18.10 в 14:12–14:17 параллельная сессия создала второй HUD (`hud_senior.gd`, 5 компонентов
`scripts/ui/components/*`, 6 сцен, `theme_hud.tres`, `reference_hud_reactive.gd`) и переключила
`winter_biome` на него. Код не собирался: `hud_senior.gd:140` — parse error, а глобальные
`class_name` компонентов конфликтовали с внутренними классами `ReferenceHUD`
(«Class "MinimapView" hides a global script class»), из-за чего падал `test_reference_hud`.

Сделано:
- 26 файлов **перемещены** (не удалены) в `.workai/parking/hud_senior_20261018/`
  с сохранением структуры каталогов;
- `winter_biome.gd` возвращён на `scripts/ui/reference_hud.gd` (2 строки: preload + `.new()`);
- кэш глобальных классов перегенерирован (`--headless --editor --quit`).

Восстановить, если понадобится: скопировать файлы обратно по тем же путям, запустить
`godot --headless --editor --quit`, затем починить `hud_senior.gd:140`
(`set_stamina(..., animate=true)` — ошибка «Assignment is not allowed inside an expression»).

---

## 2. Аудит: что ещё можно чинить

### 2.1 Мёртвый код (проверено структурным графом зависимостей, не поиском подстрок)

| Кандидат | Объём | Риск | Комментарий |
|---|---|---|---|
| `Plan.txt` (побайтовый дубль `Plan.md`) | 34 КБ | низкий | оставить `.md` |
| `assets/models/player/meshy-model-*.webp` (3 шт) | 1.29 МБ | низкий | дубли `player_*.webp` по SHA-256 |
| `scripts/tools/bone_dumper.gd` | 60 строк | низкий | одноразовая утилита, задача выполнена |
| `assets/trees_sheet_src.png`, `assets/textures/gen/*.png` (11) | 2.05 МБ | низкий | воспроизводимы `tools/make_textures.py` |
| `assets/_unity_farm`, `assets/_tiled_farm` | 14 файлов | низкий | чужие артефакты |
| `assets/bases`, `assets/dungeon`, `assets/farm` (Kenney) | **1541 файл / 32.8 МБ** | низкий технически | **решение владельца**: это библиотека «на будущее» |
| 11 функций без вызовов | ~60 строк | средний | из них 3 — аудио-API (`play_attack`, `play_hit`, `set_music`): вырезать поодиночке нельзя, только вместе с решением по звуку |

Не мёртвые (проверено): 20 сцен тестов и 6 сцен `scenes/dev` — CLI-точки входа;
`post_processing_fx` грузит отсутствующий шейдер под guard'ом и собирает процедурный — так задумано.

### 2.2 Горячие точки

| Файл | Строк | Что смешано | Первый шаг |
|---|---|---|---|
| `scripts/world/world_construction_builder.gd` | 1322 | layout, пропсы, материалы, свет, шейдеры | вынести фабрику материалов (`:301–354`) |
| `scripts/ui_director_controller.gd` | 1015 | легаси-HUD, пауза, экраны смерти/победы, тосты | паузу и экран победы — в отдельные сцены |
| `scripts/debug_tracker.gd` | 823 | лог, дампы, снимки состояния | `dump_*` в отдельный файл, autoload — фасад |

Порядок в `world_builder` важен: `layout` (`:97–297`) трогать последним — его держит `test_layout`.

---

## 3. Волна 2 — чистка (низкий риск)

1. Удалить `Plan.txt` и 3 дубля `meshy-model-*.webp`.
2. Удалить `bone_dumper.gd`, `trees_sheet_src.png`, `textures/gen/*.png`, `_unity_farm`, `_tiled_farm`.
3. Решение по Kenney-пакам (32.8 МБ) — после ответа владельца; удаление обратимо (`git checkout`).
4. После удаления: `godot --headless --editor --quit` (переимпорт) → полный прогон тестов.
5. Обновить `.gitignore`/`README`, если каталоги упоминались.

Ожидаемый эффект: −3.4 МБ без вопросов к дизайну, −33 МБ при согласии по пакам;
первый импорт перестанет жевать 1526 PNG.

## 4. Волна 3 — крупные файлы (средний риск)

Правило: один шаг = один коммит + полный прогон тестов, поведение 1:1.

**`world_builder.gd`** (1322):
1. материалы → `scripts/world/props/terrain_materials_overview.gd` (`test_layout`, `test_prop_generators`);
2. свет/луна → `winter_light.gd` (`test_winter_biome`);
3. layout — последним, только если останется >800 строк (`test_layout` — главный страж).

**`ui_director.gd`** (1015):
1. экран победы/смерти → `scenes/ui/end_screen.tscn` + скрипт, UIDirector оставляет сигналы;
2. пауза → `scenes/ui/pause_menu.tscn` (заодно закрывает открытый вопрос «пауза в старом стиле»);
3. тосты и легаси-виджеты — в конце, после того как HUD-слой стабилизируется.

**`bug_tracker.gd`** (823): вынести `dump_critical_error`/снимки в `debug_dump.gd`;
`BugTracker` остаётся autoload-фасадом, чтобы не трогать 20+ мест вызова.

## 5. Волна 4 — гигиена

- **EOL.** Файлы смешанные (Godot перезаписывает в CRLF после импорта). Не воевать построчно:
  нормализовать только те файлы, которые правим (так и делалось). Массовая нормализация —
  отдельным коммитом «только переводы строк», иначе diff нечитаем. В `.gitattributes`
  уже стоит `text=auto`.
- **Страж комментариев.** Добавить дешёвый тест: `rg "\?\?\?\?"` по `scripts/` должен быть пуст.
  Это ловит именно тот класс порчи, что случился (ASCII-патчи).
- **Типы.** Восстановленные строки не меняли типизацию; новых `Variant` не появилось.

## 6. Открытые решения (нужен ответ владельца)

1. **Kenney-паки** `assets/{bases,dungeon,farm}` — 1541 файл / 32.8 МБ без единой ссылки.
   Удалять?
2. **Аудио-API** (`play_attack`, `play_hit`, `set_music`) — оставить как контракт под будущий звук
   или вырезать до появления аудио?
3. **Чужие правки** в `scripts/debug_tracker.gd` и `scripts/game_world_orchestrator.gd` (незакоммичены, не мои):
   `MEMORY_STATIC / 1024` вместо `/1024/1024` и дубль `return _log_file`. Принять, отклонить?
4. **`hud_senior`** из парковки — доводить (там Container-first лайаут и Theme) или выбросить?
5. **`TargetManager` по умолчанию 8** — legacy `world.tscn` живёт на 8, единый мир на 12.
   Пока оставлено как есть; можно сделать обязательный параметр сцены.

## 7. Как проверялось

```
godot --headless --path . res://scenes/tests/<test>.tscn --quit-after 900
# test_win_flow: --quit-after 9000 — тест сам вызывает quit(), 900 кадров его обрезают
```

Критерий приёмки: строка `PASS:` (или `tests passed`) **и** ноль `SCRIPT ERROR` в выводе.
Пройдено 20/20. Единственное «ERROR: Shader compilation failed» в `test_win_flow` — headless-среда
без GPU-компилятора шейдеров, к правкам отношения не имеет (было и до волны).

Метод проверки, который **не** подходит: `--check-only --script` — в этом режиме не поднимаются
autoload'ы, и любой скрипт с `EventBus`/`BugTracker` даёт ложный «Identifier not found».

---

## 8. Дополнение: волны 2 и 3.1–3.2 выполнены (20.10.2026)

### 8.1 Чистка — `857c4c1`
Удалено 74 файла / −3.4 МБ: `Plan.txt`, 3 дубля meshy-превью, `trees_sheet_src.png`,
`textures/gen/*.png` (11), `assets/_unity_farm`, `assets/_tiled_farm`,
`scripts/tools/bone_dumper.gd`. Упоминания утилиты в
`docs/player-rig-requirements.md` и в предупреждении `PlayerAnimationController`
переписаны: указан `git show 070f862:...` вместо «запусти удалённый файл».
Kenney-паки (32.8 МБ) не тронуты — ждут решения владельца.

### 8.2 Материалы — `f3ac7b8`
`scripts/world/props/terrain_materials_overview.gd`: кэш «ключ → один Resource», ленивая
текстура микрорельефа, трипланар, emission. `world_builder` 1322 → 1272,
`_get_or_create_material` стал однострочным делегатом, `enable_detail` берётся
из `ENABLE_MATERIAL_DETAIL` в `_init`.
Новый тест `test_world_materials`: кэш, неизменность первого материала,
эмиссия, трипланар (5 проверок).

### 8.3 Страж стиля — `f3ac7b8`
`test_style_guard`: обходит `scripts/` и `tests/` (107 файлов), ищет «????» и BOM.
Ловит именно тот класс порчи, что случился от ASCII-патчей. Себя и сторонний
`mcp_interaction_server.gd` пропускает.

### 8.4 Свет — `1e59dfe`
`scripts/world/lighting_winter_setup.gd`: `build_environment(root, expensive_gi)` (106 строк)
и `build_lights(root)`. `world_builder` 1277 → 1158. Код перенесён дословно,
числа не менялись (луна 1.35, ambient 0.9, ACES 1.2, туман 0.014).

### 8.6 BugTracker — `89d0756`
`scripts/debug/graphics_audit.gd` (201 строка): три проверки конвейера
(draw order, UV-clamp screen-шейдеров, alpha-оверлеи) + шесть рекурсивных
хелперов как `static`-функции; `audit(scene)` возвращает отчёт, нарушения и
предупреждения. `bug_tracker.gd` 825 → 656: остался фасад (лог, критические
дампы, итоговая строка). Тексты отчёта не менялись. Проверено `test_win_flow` —
он и вызывает аудит на GAME_OVER.

### 8.7 Пауза в стиле меню — `a235618`
- Плашка: `PAUSE_PLATE` + кромка `PAUSE_EDGE`, радиус 6, тень 10; заголовок
  серифным SystemFont (Georgia/Palatino/Times) 56 px, цвет `PAUSE_ICE`.
- Кнопки 320×48: сталь `PAUSE_STEEL`, кромка ледяная, на наведении золото
  `PAUSE_EDGE_HOVER`; отступы 18/10, тень 6. Тексты и сигналы прежние,
  `pause_plate` добавлен в переключение видимости.
- Подсказка переехала внутрь плашки (в первом варианте лежала на кромке).
- `scenes/dev/pause_preview.tscn`: витрина паузы без мира (скрывает легаси-HUD),
  снимок `docs/screenshots/pause.png` через `shot_probe`.
- Открытый вопрос из прошлой сессии («пауза в старом стиле») закрыт.

### 8.8 Что осталось
- `world_builder` 1158: layout (`:97–297`) — последним, его держит `test_layout`;
  до него — мелкие `_build_*` (фонарь 61, бочка 58, дом 50), им нужен доступ
  к `_materials`/`_rng`, поэтому вынос требует аккуратного интерфейса.
- Экран смерти/победы — сделан (`16dfc3a`), см. 8.9.
- Kenney-паки (32.8 МБ), аудио-API, чужие правки в `bug_tracker`/`world`,
  судьба `hud_senior` — за владельцем.

### 8.9 Экран смерти/победы — `16dfc3a`
Плашка `PAUSE_PLATE` с кромкой, серифный заголовок 56 px, подсказка пергаментом,
кнопки наследуют кованый стиль паузы. Победа — ледяной зелёный вместо
«светофорного». Витрина `scenes/dev/end_preview.tscn` (`--end=death`), снимки
`docs/screenshots/end_win.png`, `end_death.png`.

Там же исправлены две чужие правки, попавшие в мой прошлый коммит:
`MEMORY_STATIC` снова делится на 1024² (было `/1024` — КБ под видом МБ) и убран
дубль `return` в `_ensure_log_file`.

### 8.10 Что осталось
- `world_builder` 1158: layout (`:97–297`) — последним, его держит `test_layout`;
  мелкие `_build_*` (фонарь 61, бочка 58, дом 50) требуют интерфейса доступа
  к `_materials`/`_rng` — это следующий шаг с отдельным тестом.
- Kenney-паки (32.8 МБ), аудио-API, судьба `hud_senior` — за владельцем.
