---
trigger: always_on
description: Реестр команд Aegis-Hive и риск-ориентированная политика проверок (без лишних прогонов).
---

# Инструменты и проверки Aegis-Hive

```powershell
$GODOT = "C:\Users\Amirrima37\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$PY    = "C:\Users\Amirrima37\.local\bin\python3.14.exe" # python не в PATH по умолчанию
$TEST  = "scripts/tools/test.ps1"
```

## Политика проверок (без бюрократии)

**Запрещено** гонять полный сьют `test_runner.tscn` в начале задачи, в середине работы после каждого мелкого шага и на правках без кода.

| Что изменилось | Что запускать | Что **НЕ** запускать |
|---|---|---|
| `docs/`, тексты, `.tres` без скриптов | Ничего *(если добавлены новые `assets/` → `--import`)* | Тесты, линтер, экспорт |
| Обычная правка `.gd` / `.tscn` (фикс, фича, UI) | **Только таргетный тест** затронутого модуля:<br>`powershell -NoProfile -ExecutionPolicy Bypass -File $TEST <unit\|defense\|combat\|networks\|tech\|ux\|megacity\|hud>` *(или `<suite> <test_name>`)* | Полный `test_runner.tscn` (`all`), `--export-pack`, `--editor --quit`, `STATE.md` |
| Финал крупного этапа / перед коммитом или PR | 1 раз: `powershell -NoProfile -ExecutionPolicy Bypass -File $TEST all` (`exit 0`) | Повторные прогоны внутри этапа |

## Команды проекта

| Задача | Команда |
|---|---|
| Быстрые unit-тесты (без сцен, ~2.5 с) | `powershell -NoProfile -ExecutionPolicy Bypass -File $TEST unit` |
| Таргетный модуль / метод GUT | `powershell -NoProfile -ExecutionPolicy Bypass -File $TEST <domain> [test_name]` |
| Все `unit` + `systems` (без тяжёлого E2E) | `powershell -NoProfile -ExecutionPolicy Bypass -File $TEST fast` |
| Полный сьют + линтер (Stage Gate / PR) | `powershell -NoProfile -ExecutionPolicy Bypass -File $TEST all` |
| Проверка регистра `res://` (Linux CI) | `powershell -NoProfile -ExecutionPolicy Bypass -File $TEST lint` |
| Реимпорт новых ассетов (только при изменении `assets/`) | `& $GODOT --path "c:\dev\MegaProject" --headless --editor --quit` |
| Нормализация спрайтов зданий (только новые в `assets/sprites/buildings/`) | `& $PY scripts/tools/normalize_building_sprites.py` |
| Тест Linux `.pck` (только при правке `export_presets.cfg` / путей) | `& $GODOT --path "c:\dev\MegaProject" --headless --export-pack "Linux/X11" "scratch/test.pck"` |
| Именование файлов | Без имён внешних IP/игр/медиа ([file-naming.md](file-naming.md)) |
| Готовые решения (`addons/`) | `beehave`, `phantom_camera`, `tree_maps`, `TileMapDual`, `gut`, `shaders/` (MIT) |
