# Руководство для участников (Contributing Guide)

Мы приветствуем предложения, исправления ошибок и улучшение документации проекта **AEGIS-HIVE**.

## Как внести свой вклад

1. **Создание форка и ветки:**
   * Сделайте форк репозитория и создайте тематическую ветку (`git checkout -b feature/awesome-feature` или `fix/network-recalc`).
2. **Требования к коду:**
   * Проект использует **Godot 4.7.2** и язык **GDScript 2.0**.
   * Придерживайтесь статической типизации параметров и возвращаемых значений функций (`func calculate(delta: float) -> void:`).
   * Все взаимодействия между системами выполняются через `EventBus`, чтобы не создавать жестких циклических зависимостей.
   * Ознакомьтесь с гайдами в каталоге `docs/`:
     * `docs/STYLE_GUIDE.md` — стандарты архитектуры и оформления.
     * `docs/RULES.md` — правила разработки (Fast Track / Stage Track) и ссылка на команды.
3. **Проверка тестов:**
   * Во время работы гоняйте только unit-тесты или таргетный GUT-тест по изменённому модулю (`scripts/tools/test.ps1`):
     ```bash
     godot --headless --path . -s "res://addons/gut/gut_cmdln.gd" -gtest="res://tests/systems/test_defense_system.gd" -gexit
     ```
   * Перед созданием Pull Request один раз проверьте полный сьют и регистр путей (подробнее в `.agents/rules/execution-tools.md`):
     ```bash
     godot --headless --path . "res://tests/test_runner.tscn"
     python scripts/tools/lint_file_casing.py
     ```
4. **Pull Request:**
   * Опишите суть изменений, приложите скриншоты (при изменении UI/графики) и убедитесь, что тесты проходят.
