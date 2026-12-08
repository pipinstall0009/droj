"""Копирует файлы генерации локации на рабочий стол и пишет индекс со ссылками.

Запуск: python tools/export_world_files.py
"""

from __future__ import annotations

import shutil
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
DESKTOP = Path.home() / "Desktop"
TARGET = DESKTOP / "DROJ_локация"

# (путь в проекте, группа, описание)
FILES: list[tuple[str, str, str]] = [
    # Ядро
    ("scripts/world/level_chunk_streamer.gd", "Ядро", "Стриминг чанков: tick_now -> _update_streaming -> _build_chunk -> _batch_mass -> _get_prototype"),
    ("scripts/world/biome_winter_setup.gd", "Ядро", "Точка сборки мира: рельеф, игрок, стример, снег, UI, враги"),
    ("scripts/world/biome_definition_map.gd", "Ядро", "Профили биома, плотности, радиусы"),
    ("scripts/world/terrain_builder.gd", "Ядро", "Генерация меша земли, height_at()"),
    ("scripts/world/terrain_winter_layout.gd", "Ядро", "Раскладка зимнего рельефа"),
    ("scripts/world/props/structure_prop_generator.gd", "Ядро", "Базовый класс всех генераторов объектов"),
    ("scripts/world/props/mesh_merger_utils.gd", "Ядро", "Склейка мешей, снижение draw call"),
    ("scripts/world/props/palette.gd", "Ядро", "Палитра цветов мира"),
    # Генераторы объектов
    ("scripts/world/props/structure_tree_generator.gd", "Генераторы", "Ели и дубы"),
    ("scripts/world/props/structure_rock_generator.gd", "Генераторы", "Камни и валуны"),
    ("scripts/world/props/structure_house_generator.gd", "Генераторы", "Дома"),
    ("scripts/world/props/structure_crate_generator.gd", "Генераторы", "Ящики"),
    ("scripts/world/props/structure_lantern_generator.gd", "Генераторы", "Фонари"),
    ("scripts/world/props/campfire_generator.gd", "Генераторы", "Костры"),
    # Планировка
    ("scripts/world/village_layout.gd", "Планировка", "Раскладка деревни"),
    ("scripts/world/world_construction_builder.gd", "Планировка", "Сборка статичных построек"),
    ("scripts/world/landmark_zone_placement.gd", "Планировка", "Размещение зон-достопримечательностей"),
    ("scripts/world/prop_model_spawner.gd", "Планировка", "Спавн моделей пропов"),
    # Зоны
    ("scripts/world/props/zones/zone_kit_framework.gd", "Зоны", "Каркас зон массовки"),
    ("scripts/world/props/zones/zone_forest_oak_definition.gd", "Зоны", "Лес: дубы"),
    ("scripts/world/props/zones/zone_forest_log_definition.gd", "Зоны", "Лес: брёвна"),
    ("scripts/world/props/zones/zone_forest_windfall_definition.gd", "Зоны", "Лес: бурелом"),
    ("scripts/world/props/zones/zone_ruin_column_definition.gd", "Зоны", "Руины: колонны"),
    ("scripts/world/props/zones/zone_ruin_arch_definition.gd", "Зоны", "Руины: арки"),
    ("scripts/world/props/zones/zone_ruin_rubble_definition.gd", "Зоны", "Руины: обломки"),
    ("scripts/world/props/zones/zone_ruin_tower_definition.gd", "Зоны", "Руины: башни"),
    ("scripts/world/props/zones/zone_swamp_reeds_definition.gd", "Зоны", "Болото: камыш"),
    ("scripts/world/props/zones/zone_swamp_snag_definition.gd", "Зоны", "Болото: коряги"),
    ("scripts/world/props/zones/zone_swamp_puddle_definition.gd", "Зоны", "Болото: лужи"),
    ("scripts/world/props/zones/zone_swamp_mist_definition.gd", "Зоны", "Болото: дымка"),
    ("scripts/world/props/zones/zone_swamp_boardwalk_definition.gd", "Зоны", "Болото: настилы"),
    ("scripts/world/props/zones/zone_swamp_altar_definition.gd", "Зоны", "Болото: алтарь"),
    ("scripts/world/props/zones/zone_gorge_arch_definition.gd", "Зоны", "Ущелье: арки"),
    ("scripts/world/props/zones/zone_gorge_boulder_definition.gd", "Зоны", "Ущелье: валуны"),
    ("scripts/world/props/zones/zone_grass_definition.gd", "Зоны", "Поле: трава"),
    ("scripts/world/props/zones/zone_perimeter_obelisk_definition.gd", "Зоны", "Периметр: обелиски"),
    ("scripts/world/props/zones/zone_beacon_definition.gd", "Зоны", "Периметр: маяки"),
    ("scripts/world/props/zones/zone_fence_definition.gd", "Зоны", "Периметр: заборы"),
    # Сцена
    ("scenes/winter_biome.tscn", "Сцена", "Сцена мира, которую запускает игра"),
]


def main() -> None:
    TARGET.mkdir(parents=True, exist_ok=True)

    rows: list[tuple[str, str, str, str, int]] = []
    missing: list[str] = []

    for rel_path, group, description in FILES:
        source = PROJECT_ROOT / rel_path
        if not source.is_file():
            missing.append(rel_path)
            continue

        destination = TARGET / Path(rel_path).name
        shutil.copy2(source, destination)
        size_kb = max(1, round(source.stat().st_size / 1024))
        rows.append((group, Path(rel_path).name, rel_path, description, size_kb))

    index = TARGET / "ИНДЕКС.md"
    lines = [
        "# Файлы генерации локации (единый мир)",
        "",
        "Проект: DROJ, Godot 4.7, GDScript.",
        f"Файлов: {len(rows)}.",
        "",
    ]

    current_group = None
    for group, name, rel_path, description, size_kb in rows:
        if group != current_group:
            lines += ["", f"## {group}", "", "| Файл | Путь в проекте | Размер | Назначение |", "|---|---|---|---|"]
            current_group = group
        lines.append(f"| [{name}]({name}) | `{rel_path}` | {size_kb} КБ | {description} |")

    lines += [
        "",
        "## Что нельзя ломать",
        "",
        "- `_get_prototype` в `level_chunk_streamer.gd` обязан возвращать `Node3D`.",
        "- Все генераторы наследуют `structure_prop_generator.gd`.",
        "- Меши склеиваются через `mesh_merger_utils.gd`.",
        "- Код должен быть рабочим GDScript под Godot 4.7, не псевдокод.",
        "",
    ]

    if missing:
        lines += ["## Не найдены", ""] + [f"- `{path}`" for path in missing] + [""]

    index.write_text("\n".join(lines), encoding="utf-8")

    print(f"Скопировано файлов: {len(rows)}")
    print(f"Папка: {TARGET}")
    print(f"Индекс: {index}")
    if missing:
        print("Не найдены: " + ", ".join(missing))


if __name__ == "__main__":
    main()
