# КРАТКАЯ СВОДКА БАГОВ — «Ведьмак 90»

**Дата:** 2026-10-04  
**Всего багов:** 32  
**Критических:** 5  
**Серьёзных:** 5  
**Лёгких:** 10  
**Архитектурных:** 5  
**Производительность:** 4  
**Надёжность:** 3  

---

## ТОП-5 КРИТИЧЕСКИХ БАГОВ

| # | Баг | Файл | Решение | Время |
|---|---|---|---|---|
| 1 | Audio3DManager.timeout → finished | audio_3d_manager.gd:94 | Заменить на `finished` | 5 мин |
| 2 | VRAM-мониторинг сломан | bug_tracker.gd:328 | Убрать деление на `1024*1024` | 5 мин |
| 3 | PostProcessingFX шейдер | post_processing_fx.gd:108 | Использовать `SCREEN_TEXTURE` | 30 мин |
| 4 | EnemyNavigation мёртвый код | enemy_navigation.gd | Удалить или подключить | 10 мин |
| 5 | MinimapRadar приватное поле | minimap_radar.gd:128 | Добавить getter | 10 мин |

---

## ДОКУМЕНТАЦИЯ

| Файл | Описание |
|---|---|
| `AUDIT_REPORT.md` | Полный анализ всех 32 багов |
| `FIXES_GUIDE.md` | Подробные решения с подтверждением из документации |
| `READY_FIXES.md` | Готовые исправления кода "было → стало" |
| `SUMMARY.md` | Этот файл — краткая сводка |

---

## ПОРЯДОК ИСПРАВЛЕНИЙ

1. Начать с КРИТИЧЕСКИХ (C0)
2. Перейти к СЕРЬЁЗНЫМ (C1)
3. Завершить ЛЁГКИМИ (C2)

**Общее время:** ~120 минут (2 часа)

---

## ПОСЛЕ ИСПРАВЛЕНИЯ

1. Запустить игру
2. Проверить, что ничего не сломалось
3. Зафиксировать в Git

---

## ИСТОЧНИКИ

- https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html
- https://docs.godotengine.org/en/stable/classes/class_performance.html
- https://github.com/godotengine/godot-docs/issues?q=hint_screen_texture+spatial
