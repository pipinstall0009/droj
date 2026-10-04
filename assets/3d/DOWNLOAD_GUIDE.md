# 📥 РУКОВОДСТВО ПО СКАЧИВАНИЮ 3D-МОДЕЛЕЙ

**Проект:** Ведьмак 90  
**Дата:** 2026-10-04  
**Структура:** `assets/3d/`

---

## 🎯 БЫСТРЫЙ СТАРТ (5 минут)

### Шаг 1: Откройте браузер и перейдите по ссылкам ниже

### Шаг 2: Скачайте модели в формате .glb или .fbx

### Шаг 3: Переместите файлы в соответствующие папки:
```
assets/3d/characters/player/     - Игрок
assets/3d/characters/enemies/    - Враги
assets/3d/weapons/swords/        - Мечи
assets/3d/environment/village/   - Деревня
assets/3d/environment/props/     - Предметы
assets/3d/environment/nature/    - Природа
```

---

## 🆓 БЕСПЛАТНЫЕ МОДЕЛИ (CC0 Лицензия)

### 1. КЕННИ (KENNEY.NL) — ЛУЧШИЙ ВЫБОР
**Все модели бесплатные, CC0 лицензия**

#### Персонажи:
- **Robot Character Pack**: https://kenney.nl/assets/robot-character-pack
  - Скачайте → распакуйте → переместите .glb в `assets/3d/characters/player/`
  
- **Sci-Fi Characters**: https://kenney.nl/assets/sci-fi-characters
  - Переместите в `assets/3d/characters/enemies/`

#### Окружение:
- **Medieval Pack**: https://kenney.nl/assets/medieval-pack
  - Переместите в `assets/3d/environment/village/`

#### Оружие:
- **Weapon Pack**: https://kenney.nl/assets/weapon-pack
  - Переместите в `assets/3d/weapons/swords/`

---

### 2. OPENGAMEART.ORG — БОЛЬШОЙ ВЫБОР
**URL**: https://opengameart.org/

#### Поиск:
1. Перейдите на сайт
2. В поиске введите: "robot", "medieval", "swords"
3. Фильтр: "3D"
4. Скачайте модели в формате .obj или .fbx

#### Рекомендуемые паки:
- "Low Poly Medieval Weapons" → `assets/3d/weapons/swords/`
- "Robot Characters" → `assets/3d/characters/enemies/`
- "Medieval Buildings" → `assets/3d/environment/village/`

---

### 3. SKETCHFAB — ПРОФЕССИОНАЛЬНОЕ КАЧЕСТВО
**URL**: https://sketchfab.com/

#### Как скачать:
1. Перейдите на сайт
2. В поиске введите: "robot warrior", "medieval swords"
3. Нажмите "Downloadable" (фильтр)
4. Выберите лицензию: CC0 или CC Attribution
5. Скачайте в формате .glb

#### Рекомендуемые поисковые запросы:
- "robot warrior" → `assets/3d/characters/player/`
- "cyberpunk robot" → `assets/3d/characters/enemies/`
- "medieval swords" → `assets/3d/weapons/swords/`
- "village houses" → `assets/3d/environment/village/`

---

### 4. ITCH.IO — БЕСПЛАТНЫЕ ИГРОВЫЕ АССЕТЫ
**URL**: https://itch.io/game-assets/3d

#### Как использовать:
1. Перейдите в раздел 3D
2. Фильтр: "Free"
3. Скачайте паки
4. Распакуйте и переместите модели

---

## 💰 НЕБОЛЬШИЕ ПЛАТНЫЕ ПАКИ (качество выше)

### 1. GAMEDEV MARKET
**URL**: https://www.gamedevmarket.net/

#### Рекомендуемые паки:
- "Steampunk Prop Pack" — $8 → `assets/3d/environment/props/`
- "Low Poly Buildings Pack" — $5 → `assets/3d/environment/village/`
- "Stylized Fantasy Warrior" — $7 → `assets/3d/characters/player/`

---

### 2. UNITY ASSET STORE
**URL**: https://assetstore.unity.com/

#### Как использовать:
1. Создайте бесплатный аккаунт
2. Найдите паки в разделе 3D
3. Скачайте в формате .fbx
4. Импортируйте в Godot

#### Рекомендуемые:
- "Low Poly Medieval Weapons"
- "Sci-Fi Robot Characters"
- "Village Buildings Pack"

---

## 📋 ЧЕК-ЛИСТ СКАЧИВАНИЯ

### Для игрока:
- [ ] Скачать robot warrior (.glb)
- [ ] Переместить в `assets/3d/characters/player/`
- [ ] Проверить масштаб (1 единица = 1 метр)

### Для врагов:
- [ ] Скачать 2-3 типа роботов (.glb)
- [ ] Переместить в `assets/3d/characters/enemies/`
- [ ] Проверить анимации

### Для оружия:
- [ ] Скачать 3-5 мечей (.glb)
- [ ] Переместить в `assets/3d/weapons/swords/`
- [ ] Проверить текстуры

### Для окружения:
- [ ] Скачать 3-4 дома (.glb)
- [ ] Переместить в `assets/3d/environment/village/`
- [ ] Скачать ящики/бочки → `assets/3d/environment/props/`
- [ ] Скачать деревья/камни → `assets/3d/environment/nature/`

---

## 🔧 ИМПОРТ В GODOT

### Шаг 1: Перетащите .glb файл в проект
```
1. Откройте Godot
2. В окне FileSystem перетащите .glb файл
3. Godot автоматически импортирует
```

### Шаг 2: Проверьте импорт
```
1. Выделите импортированный файл
2. В Inspector проверьте:
   - Scale (должен быть 1.0)
   - Mesh (должен отображаться)
   - Materials (должны быть привязаны)
```

### Шаг 3: Используйте в сцене
```gdscript
# В actor_spawner.gd или другом скрипте
var player_model := preload("res://assets/3d/characters/player/robot_warrior.glb")
var instance := player_model.instantiate()
add_child(instance)
```

---

## 💡 СОВЕТЫ

### Оптимизация:
- Используйте .glb вместо .fbx (меньше размер)
- Компрессия текстур: Project Settings → Import → Compression
- Merge Surfaces: объединяйте поверхности меша

### Организация:
- Называйте файлы понятно: robot_warrior.glb
- Группируйте по категориям
- Используйте подпапки

### Лицензии:
- CC0: можно использовать без указания авторства
- CC-BY: нужно указать автора
- Проверьте лицензию перед коммерческим использованием

---

## 📞 ПОМОЩЬ

Если возникли проблемы:
1. Проверьте формат файла (.glb, .fbx, .obj)
2. Убедитесь, что масштаб правильный (1 единица = 1 метр)
3. Проверьте, что текстуры привязаны
4. Перезапустите Godot после импорта

---

## 🎯 РЕКОМЕНДУЕМЫЙ ПОРЯДОК

1. **Сначала скачайте игрока** (самый важный)
2. **Затем врагов** (для геймплея)
3. **Затем оружие** (для атак)
4. **Затем окружение** (для визуала)
5. **Затем props/nature** (для деталей)

**Удачи с импортом!** 🚀
