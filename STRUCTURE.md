# PROJECT: AEGIS-HIVE — АРХИТЕКТУРНАЯ СТРУКТУРА

---

## 1. ТЕКУЩЕЕ ДЕРЕВО ПРОЕКТА (FILE TREE)

```
c:\dev\MegaProject\
│
├── .gitignore
├── export_presets.cfg          ★ конфигурация экспорта (с фильтрами исключения тестового/чернового балласта)
├── project.godot              ★ точка входа ui/menu/main_menu.tscn и регистрация Autoload
├── AegisHive.exe               ★ 1-Click нативный Windows-лаунчер (67 КБ, иконка Aegis-Hive, моментальный запуск)
├── AegisHive-Setup.exe         ★ GUI-установщик и доктор зависимостей (91 КБ, проверка VC++ x64/Vulkan/Godot, ярлыки)
├── Play-Windows.bat            ★ 1-Click консольный лаунчер Windows
├── Play-Linux.sh               ★ 1-Click лаунчер Linux / Steam Deck
├── ROADMAP.md
├── STRUCTURE.md
│
├── docs/
│   ├── STAGES.md
│   ├── STATE.md
│   ├── TOOLS.md
│   ├── RULES.md
│   ├── STYLE_GUIDE.md
│   ├── STYLE_DEEP_RESEARCH.md
│   ├── AUDIT_2026-11-26.md
│   ├── MENU_CODEX_PROMPT.md     ★ исходное ТЗ подэтапа меню и запуска колонии
│   └── PROCEDURAL_MEGACITY_PLAN.md ★ архитектура процедурной генерации мегаструктур (пре-хуки Этапов 4–5 + Фазы A–E Этапа 6)
│
├── autoload/
│   ├── event_bus.gd            ★ сигналы сетей, обороны, угроз/катаклизмов/Сущностей, краха КЦ, директив, исследований и режимов игры
│   ├── game_state.gd           ★ состояние, зерно и правила текущей колонии
│   ├── resource_manager.gd     ★ стартовые запасы, учёт ресурсов и операции can_afford, spend, produce
│   └── settings_manager.gd     ★ user://settings.cfg, видео, аудиошины, InputMap и автопауза
│
├── addons/
│   ├── beehave/                ★ Beehave v2.9.3 (MIT, GDScript) — Behavior Tree runtime для `EnemyAI`
│   ├── gut/                    ★ GUT v9.7.1 (MIT) — фреймворк автотестирования и CLI-раннер
│   ├── phantom_camera/         ★ Phantom Camera v0.12 (MIT, GDScript) — `PhantomCamera2D`, `PhantomCameraHost`, `PhantomCameraNoiseEmitter2D`
│   ├── TileMapDual/            ★ TileMapDual v5.0.3 (MIT) — Dual-Grid автотайлинг
│   └── tree_maps/              ★ Tree Maps v2.0 (MIT) — визуальное дерево технологий (`TechTreePanel`)
│
├── shaders/
│   ├── status_rim_pulse.gdshader ★ общий GPU-шейдер пульсации StatusRim без CPU _process()
│   ├── shield_dome.gdshader    ★ MIT-шейдер силового купола щита (адаптация GDQuest `force_field.gdshader` под 2D изометрию)
│   └── shockwave_2d.gdshader   ★ MIT-шейдер 2D ударной волны Резонансного импульса (база GDQuest `shockwave.gdshader`)
│
├── scenes/
│   ├── main.tscn               ★ игровая сцена с Camera2D, PhantomCameraHost, World и HUD
│   └── world/
│       └── world.tscn          ★ LayerManager, BuildingManager, NetworkManager, DefenseSystem, EnemyManager, CataclysmController, ThreatManager, PhantomCamera2D, CameraShakeEmitter, NetworkOverlay, BuildingPlacer, TickManager, ResearchManager
│
├── scripts/
│   ├── camera/
│   │   └── isometric_camera.gd ★ контроллер WASD/drag/зума поверх `PhantomCamera2D` + decaying shake через `PhantomCameraNoiseEmitter2D`, запросы ярусов, сканкоды и геймпад
│   ├── world/
│   │   ├── world.gd            ★ оркестратор зависимостей мира, инъекция `PhantomCamera2D`/`CameraShakeEmitter`, просветка заслоняющих построек, сетей, обороны, EnemyManager, CataclysmController, ThreatManager и КЦ
│   │   ├── layer_data.gd
│   │   └── layer_manager.gd    ★ создание ярусов, индуктивная + локализованная проверка целостности опор (`5.5` тайлов), каскадный урон, дебаунс алертов и тиковый износ
│   ├── buildings/
│   │   ├── building_data.gd    ★ Resource-класс спецификации (`workers_required`, сетевые, оборонные поля, allowed_layers: above_only)
│   │   ├── building.gd         ★ экземпляр здания (`visual_root` + `set_occlusion_fade`, `StatusBadges` CS2-плашки, GPU StatusRim, `set_process(false)`, КЦ collapse)
│   │   ├── building_manager.gd ★ реестр всех 23 типов зданий, `PILLAR_SUPPORT_RADIUS = 5.5` / `is_position_supported()`, размещение и расчистка
│   │   ├── building_placer.gd  ★ контроллер мыши (`z_index = 95`), постоянная зелёная рамка нижнего лифта, зоны опор, серийная постройка, `_reset_mode_for_switch()`
│   │   └── occupancy_grid.gd   ★ сетка занятости, `grid_revision`, 16×16 `_dirty_chunks`, `pop_dirty_chunks()` и AStarGrid2D-навигация по Z-ярусам
│   ├── combat/                 ★ ПОДСИСТЕМА ВРАГОВ, КАТАКЛИЗМОВ И УГРОЗ (ЭТАП 4)
│   │   ├── bt/                 ★ листья `BeehaveTree` (`bt_choose_target.gd`, `bt_attack_building.gd`, `bt_wall_break.gd`, `bt_move_to.gd`, `bt_change_layer.gd`)
│   │   ├── enemy_data.gd       ★ Resource-класс параметров фауны и Сущностей (`enemy_role`, `target_priority`, `anomaly_shield_hp`, `core_drop`)
│   │   ├── enemy_ai.gd         ★ `EnemyAI extends BeehaveTree` (5 листьев BT + утилиты приоритетных целей, A* обхода и пролома `WallNode`)
│   │   ├── enemy_unit.gd       ★ базовый юнит врага (движение по Z-слою, `take_typed_damage`, атака через `route_building_damage`, HP-бар)
│   │   ├── entity_boss.gd      ★ супербосс `EntityBoss` (`anomaly_shield_hp`, гекса-барьер, резист 95%, `apply_energy_overload`, дроп `entity_cores`)
│   │   ├── enemy_manager.gd    ★ спавн по кромке слоев в `Buildings`, лимит пересчёта 12/кадр, Резонансный импульс колонии
│   │   ├── cataclysm_hazard.gd ★ временные декалы (`acid_crater`, `seismic_fissure`) и динамическая блокировка разломами
│   │   ├── cataclysm_controller.gd ★ катаклизмы (`acid_rain`, `ion_storm`, `seismic_quake`), бронезащита и интеграция с целостностью
│   │   └── threat_manager.gd   ★ живой таймер волн (масштабирование `game_speed`, пауза, `Unlimited`), автоспавн катаклизмов и Сущностей
│   ├── defense/                ★ ПОДСИСТЕМА ОБОРОНЫ (ЭТАП 3 + ОПТИМИЗАЦИИ ЭТАПА 4)
│   │   ├── defense_system.gd   ★ фасад обороны, авто-скан боя `0.15с`, `route_building_damage()`, нисходящее поглощение Бронепалубами
│   │   ├── wall_node.gd        ★ класс бронестены (`WallNode`), разблокировка полного прямоугольника `tile_size` при разрушении
│   │   ├── turret_manager.gd   ★ кэш турелей/сенсоров, послойный залп, `take_typed_damage`, лимит 48 трассеров (`MAX_ACTIVE_TRACERS`)
│   │   ├── shield_controller.gd ★ 2:1 изометрические купола щитов, масштабирование поглощения/радиуса от КПД, «Эгида»
│   │   ├── ammo_supply.gd      ★ логистика боеприпасов и двусторонняя синхронизация с единым источником правды ResourceManager["ammo"]
│   │   └── repair_depot.gd     ★ кэшированный ремонт раненых зданий по слоям за материалы, игнор руин 0 HP
│   ├── networks/               ★ ПОДСИСТЕМА ЛОГИСТИКИ И ОВЕРЛЕЕВ
│   │   ├── network_manager.gd  ★ центральный менеджер и оркестратор пересчета сетей
│   │   ├── network_graph.gd    ★ базовый граф связности (список смежности, BFS, ортогональное и диагональное примыкание)
│   │   ├── power_grid.gd       ★ граф энергосети (8-сторонняя диагональная проводимость, `get_conducting_edges()`, подавление при `ion_storm`)
│   │   ├── supply_chain.gd     ★ граф транспорта (карьеры, конвейеры, склады, снабжение заводов, `get_conducting_edges()`)
│   │   ├── shaft_elevator.gd   ★ вертикальные шахты-лифты 2×2 между соседними ярусами
│   │   └── network_overlay.gd  ★ 2D-оверлеи (`z_index = 96`, F1/F2 строго проводящие связи, F4 Броня + эллипсы опоры колонн `5.5` тайлов)
│   ├── economy/
│   │   ├── research_manager.gd ★ менеджер исследований колонии (ветка Эгиды и заделы Этапа 5)
│   │   └── tick_manager.gd     ★ тиковая экономика (пакетные сигналы, кадры `update_workforce_allocation`, `get_resource_rates`, 0 МВт щита в покое)
│   ├── linux/
│   │   ├── aegis-hive.sh       ★ лаунчер Linux / Steam Deck (--gl / --wayland)
│   │   └── aegis-hive.desktop
│   └── tools/
│       ├── compose_greebles_atlas.py    ★ сборка атласа гриблов
│       ├── fetch_export_templates.py    ★ скачивание экспортных шаблонов Godot
│       ├── generate_armor_deck.py       ★ генерация спрайтов и коллизий бронепалубы
│       ├── generate_figma_svg.py        ★ генерация SVG-макетов интерфейса
│       ├── generate_greebles_atlas.py   ★ генерация/компоновка атласа гриблов
│       ├── generate_modular_greebles.py ★ рендер модулей гриблов в Blender 5.2
│       ├── generate_rotated_and_corners.py ★ генерация повернутых и угловых спрайтов
│       ├── generate_stage6_sprites.py   ★ генерация спрайтов Этапа 6
│       ├── lint_file_casing.py          ★ линтер строгого совпадения регистра res:// для Linux
│       ├── normalize_building_sprites.py ★ пайплайн нормализации и выравнивания спрайтов зданий (2:1)
│       └── test.ps1                     ★ быстрый CLI-раннер тестов (unit / systems / e2e / fast / all / <domain>)
│
├── ui/
│   ├── brutalist_theme.gd      ★ стили индустриального брутализма (`ACCENT_CYAN`), политика FOCUS_NONE, set_button_active
│   ├── hud.tscn                ★ сцена адаптивного HUD (1550–1920×900, 1920×1080 и 1280×800), ColonyCollapseOverlay
│   ├── hud.gd                  ★ верхний бар, приоритет Esc, меню паузы, инструктаж и экран краха
│   ├── workforce_gauge.gd      ★ 3-зонная шкала занятости колонии (`Безработица <70%` | `Зелёная зона 70–100%` | `Перегруженность >100%`)
│   ├── tutorial_panel.gd       ★ неблокирующий 8-шаговый инструктаж игрока с автопрогрессией по `EventBus` (`[F8]`)
│   ├── command_panel.gd        ★ левая панель: Исследования, Директивы (вкл. Энергоперегрузка -25%), Sandbox-панель угроз, кэш приоритетов
│   ├── layer_indicator.gd      ★ перенесён в центр правого края, управляет ярусами и выделяет ⚠ аварийные слои
│   ├── minimap_panel.gd        ★ тактический радар в правом нижнем углу (заглушка до ввода радара)
│   ├── build_toolbar.gd        ★ двухуровневый док (`ACTION_MODE_BUTTON_PRESS`, `MOUSE_FILTER_PASS`) и всплывающая полка BuildShelf на 23 здания
│   ├── speed_control.gd        ★ хронометр тиков и управление скоростью (Пауза, 1x, 2x, 3x)
│   ├── overlay_toggle.gd       ★ вертикальный стек кнопок оверлеев в правом верхнем углу (F1/F2/F4 + soon)
│   └── menu/
│       ├── main_menu.tscn / .gd         ★ навигация и случайный фон из Story/pics/scenes/ с параллаксом
│       ├── main_menu_bg.gdshader       ★ запасной анимированный фон Белого Сердца
│       ├── new_colony_panel.tscn / .gd  ★ зерно мира, стартовый сектор, пресеты и правила колонии
│       ├── pause_menu.tscn / .gd        ★ пауза SceneTree и смена игровой сцены
│       ├── settings_panel.tscn / .gd    ★ настройки из главного меню и паузы
│       ├── about_dialog.tscn / .gd      ★ версия, описание игры и благодарности
│       ├── confirm_dialog.tscn / .gd    ★ подтверждение сброса, перезапуска и выхода
│       └── menu_ui.gd                  ★ общие элементы на базе BrutalistTheme
│
├── data/
│   ├── buildings/              ★ 23 типа зданий на 4 слоях (глубокие каверны, геофронт, поверхность, платформа)
│   │   └── ...
│   ├── research/               ★ 17 ресурсов технологий (`TechData`)
│   └── enemies/                ★ 3 типа фауны + босс-Сущность (`EnemyData`)
│       ├── fauna_swarmer.tres
│       ├── fauna_stalker.tres
│       ├── fauna_burrower.tres
│       └── entity_core_harbinger.tres
│
├── assets/
│   ├── icons/                  ★ SVG-иконки с явной палитрой для CommandPanel
│   │   ├── icon_directives_scroll.svg
│   │   ├── icon_research_flask.svg
│   │   └── icon_slot_locked.svg
│   ├── tiles/
│   │   ├── surface_tile.png
│   │   ├── structure_tile.png
│   │   └── underground_tile.png
│   ├── sprites/
│   │   ├── buildings/          ★ нормализованные изометрические спрайты зданий (+ _rot/_corner)
│   │   ├── enemies/            ★ фауна и EntityBoss (`fauna_swarmer`, `fauna_stalker`, `fauna_burrower`, `entity_core_harbinger`)
│   │   └── hazards/            ★ декалы катаклизмов (`acid_crater`, `seismic_fissure`)
│   ├── portraits/
│   ├── story/
│   └── sounds/
│
├── addons/
│
└── tests/
    ├── test_runner.tscn
    ├── test_runner.gd              ★ GUT-раннер всех тиров (поддержка `--tier=unit|systems|e2e|fast`)
    ├── colony_fixture.gd           ★ базовая GUT-фикстура (`before_all` shared scene + `reset_colony_state()`)
    ├── unit/                       ★ чистые unit-тесты без загрузки `main.tscn` (~2.5 с)
    │   ├── test_core_unit.gd
    │   ├── test_terrain_and_addressing.gd
    │   ├── test_linux_paths_and_settings.gd
    │   └── test_settings_manager.gd
    ├── systems/                    ★ доменные интеграционные тесты (общая сцена на модуль)
    │   ├── test_economy_and_layers.gd
    │   ├── test_networks.gd
    │   ├── test_defense_system.gd
    │   ├── test_combat_system.gd
    │   ├── test_tech_tree.gd
    │   ├── test_procedural_megacity.gd
    │   ├── test_menu_and_pause_flow.gd
    │   └── test_ux_polish.gd
    └── e2e/                        ★ тяжёлые UI-матрицы SubViewport, рестарт сцены и замеры кадра
        ├── test_hud_layout_e2e.gd
        └── test_colony_e2e.gd
```

---
---
---

## 2. ТЕХНИЧЕСКИЙ РЕЕСТР ФАЙЛОВ И ПРАВИЛА АРХИТЕКТУРЫ

> [!NOTE]
> Данный раздел предназначен для парсинга и поддержания инвариантов ИИ-агентом при последующей генерации и модификации кода.

---

### ГЛОБАЛЬНЫЕ СИСТЕМНЫЕ ИНВАРИАНТЫ

1. **Связанность компонентов (Decoupling):**
   * Прямые жесткие ссылки между системами запрещены.
   * Все межсистемные взаимодействия (World <-> UI <-> Camera <-> Logic) происходят исключительно через сигналы `EventBus`.
   * Прямой вызов методов допускается только вниз по иерархии нод (родитель вызывает метод прямого потомка).
2. **Координатная система сетки:**
   * Проекция: 2D Dimetric/Isometric (форма ромба).
   * Соотношение сторон тайла: 2:1 (`tile_size = Vector2i(128, 64)`).
   * `tile_shape = TileSet.TILE_SHAPE_ISOMETRIC`.
   * `tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN`.
3. **Вертикальность (Z-Уровни и Целостность):**
   * 4 типа ярусов: `z < -1` (Глубокие каверны / недра), `z = -1` (Геофронт / шахта), `z = 0` (Поверхность), `z > 0` (Платформы, шпили).
   * Верхние уровни (`z > 0`): требуют индуктивной цепочки живых опорных колонн (`support_pillar`) от `z = 0` до `z - 1` и локального нахождения постройки в радиусе `PILLAR_SUPPORT_RADIUS = 5.5` тайлов (`BuildingManager.is_position_supported()`); постройки вне зоны опоры получают флаг `is_structurally_unsupported`, предупреждающую плашку `⚠`, каскадный урон (`-35%` HP) и тиковый износ конструкций (`0.10` HP/тик).
   * Нижние уровни (`z < 0`): требуют наличия буровой установки (`excavation_rig`, флаг `is_structural = true`) уровнем выше. Дебаунс алертов в `LayerManager` исключает спам при повторных проверках целостности.
   * Постоянная рамка шахт: на активном верхнем ярусе `BuildingPlacer` (`z_index = 95`) всегда отрисовывает зелёную ромбовидную рамку нижнего грузового лифта (`cur_z - 1`).
   * `TileMapLayer.z_index` каждого яруса равен `z * 10` во избежание визуальных артефактов наложения.
4. **Видимость и прозрачность ярусов:**
   * `diff == 0` (активный ярус): `modulate.a = 1.0`, `visible = true`.
   * Выше активного (`z > active_z`): `visible = false`, чтобы верхние платформы не перекрывали обзор; в оверлее `[F4] БРОНЯ` для `z + 1` проецируются контуры `Бронепалуб`.
   * Ниже активного (`z < active_z`, `diff <= 2`): полупрозрачные (`modulate.a <= 0.15`), `visible = true`; далее `diff > 2`: `visible = false`.
5. **Тиковая экономика, кадры, пакетная обработка и приоритеты:**
   * Фазовый расчет: Фаза 0 (`NetworkManager.recalculate_all()` + `update_workforce_allocation()`), генерация энергии, распределение по пользовательским приоритетам категорий (`#1..#4`: `defense`, `life_support`, `logistics`, `industry`), **нулевое потребление щитов в простое** (`0 МВт` вне волн и без «Эгиды»), отключения по боевому перебросу / «Эгиде», добыча и переработка с учётом `get_efficiency()`, продвижение исследований и структурный износ.
   * **Рабочие кадры и шкала занятости:** здания требуют `workers_required` персонала; `TickManager.update_workforce_allocation()` распределяет кадры по приоритетам и рассчитывает `ratio` по 3 зонам (`Безработица <70%` | `Зелёная зона 70–100%` | `Перегруженность >100%`), а `get_resource_rates()` считает прибыль/убыль (`prod`/`cons`/`net`) по всем ресурсам колонии.
   * **Пакетная обработка сигналов (Signal Batching):** вызовы `ResourceManager.spend()` и `ResourceManager.produce()` агрегируются пофазно внутри `TickManager.run_tick()`, что устраняет фризы симуляции (10.8 сек) при масштабировании на 1000+ зданий.
   * **Одиночное списание патронного завода:** в Phase 4/5 патронный завод пропускается во избежание дублирования расходов руды/материалов; снабжение боеприпасами рассчитывается строго в `AmmoSupply`.
   * **Инвариант населения под «Эгидой»:** укрытое в бункерах население жилых блоков сохраняет лимит вместимости `population_capacity` и не порождает ложных дефицитов жилья.
6. **Сетевая логистика, графы связности и AStarGrid2D-навигация:**
   * Энергосеть (`PowerGrid`): поддерживает ортогональные и **диагональные** соединения (8 направлений); проводниками тока выступают только `power_source`, `power_cable` и `elevator`. Здания-потребители являются листьями графа и не передают ток сквозь себя. При разрыве кабельной цепи здание обесточивается (`connected_to_power = false`, `is_operational = false`).
   * Транспортная сеть (`SupplyChain`): проводниками потока сырья выступают `supply_source`, `supply_cable`, `warehouse` и `elevator` (ортогонально). Заводы и патронные заводы (`supply_consumer`) являются листьями.
   * **Прозрачная визуализация графов:** оверлеи `[F1]` и `[F2]` (`NetworkOverlay`, `z_index = 96`) через `get_conducting_edges()` отображают только реально проводящие связи, скрывая обесточенные/изолированные узлы и рёбра за листьями.
   * Межъярусная связь (`ShaftElevator`): парные лифты 2×2 на идентичных XY-координатах соседних ярусов формируют виртуальные вертикальные связи в графах.
   * **Навигация AStarGrid2D:** в `OccupancyGrid` каждый активный Z-ярус управляется собственным экземпляром `AStarGrid2D` с обновлением по чанкам (`_dirty_chunks` / dirty flag) взамен устаревшего BFS, обеспечивая высокую производительность при поиске путей для больших групп мобов.
   * **Центрирование радиусов:** центры зон поражения турелей (`TurretManager`) и зон обслуживания ремонтных депо (`RepairDepot`) рассчитываются со смещением на середину габаритов `Vector2(grid_pos) + Vector2(tile_size) * 0.5`. Трассеры турелей изолируются по активным Z-слоям.
7. **Оборона, повреждения, Бронепалуба и «Эгида»:**
   * Деградация КПД: повреждённые здания пропорционально снижают производительность `get_efficiency()`, при `<50% HP` отображают `DamageOverlay`, при `0 HP` переходят в руины (`get_efficiency() == 0.0`, игнорируются `RepairDepot`, расчищаются с возвратом `25%`).
   * **Защита 0 HP StatusRim:** на разрушенных зданиях (`current_hp <= 0`) полностью отключается пульсация неоновой окантовки StatusRim, а `set_process` переводится в `false` для предотвращения холостых циклов отрисовки. Сеттеры `connected_to_power`, `connected_to_supply`, `is_operational` защищены equality guards.
   * Боевой энергопереброс доступен сразу (отключает `habitation_block` и `industry` в пользу обороны); протокол «Эгида» (`&"aegis_protocol"`) разблокируется во вкладке Исследований и добавляет укрытие населения в бункерах и принудительную боеготовность куполов `ShieldController` с масштабированием радиуса и поглощения от КПД.
   * **Многослойные бронепалубы (`ArmorDeck`):** разрешены только при `z > 0` (`allowed_layers = "above_only"`). Перехватывают орбитальный/верхний урон над нижними ярусами (`DefenseSystem.absorb_overhead_damage`) с последовательным нисходящим поглощением урона сверху вниз (z=2 поглощает раньше z=1) без утечки на защищаемый ярус.
   * **SSOT боеприпасов:** `ResourceManager["ammo"]` является единым источником правды, а `AmmoSupply` обеспечивает двустороннюю синхронизацию остатка.
8. **Геометрия и выравнивание спрайтов зданий (2:1 Grid Alignment):**
   * Ширина текстуры спрайта строго равна `size.x * 128` px (128 для 1×1, 256 для 2×2, 384 для 3×3).
   * Diegetic Status Rim основания идеально вписан в ромб сетки: нижняя вершина на `Y = canvas_height - 3` (с запасом 2px под антиалиасинг).
   * Центр ромба основания гарантированно совпадает с центром тайла через инвариантную формулу: `offset = Vector2(0, size.x * 32.0 + 3.0 - texture_height * 0.5 + data.base_offset_y)` (на **Этапе 4** обобщается до `(size.x + size.y) * 16.0 + 3.0` для прямоугольных тайлов).
   * Проекция Blender 5.2 строго зафиксирована на `BLENDER_EEVEE`, `ORTHO`, `rotation_euler = (radians(60.0), 0.0, radians(45.0))`, `1 tile = 2.0m`.
   * Пайплайн автонормализации: `python scripts/tools/normalize_building_sprites.py`.
9. **Режимы игры (Standard и Unlimited / Sandbox):**
   * Переключение: клавиша `F3` или кнопка `BtnGameMode` в верхнем баре HUD.
   * `Standard Mode`: строгий баланс, проверка ресурсов при строительстве и исследованиях, создание ярусов строго через колонны и буровые.
   * `Unlimited Mode`: свободный режим для быстрого тестирования (`can_afford`/`spend`/`has_ammo` = `true`, мгновенное завершение исследований, символ `∞`, свободное создание ярусов).
10. **Политика фокуса HUD, UX-полировка, просветка и адаптивность:**
    * Все кнопки HUD обязаны иметь `Control.FOCUS_NONE` во избежание перехвата пробела (`Space`) и `Shift+Q/E`. Карточки и кнопки тулбара используют `ACTION_MODE_BUTTON_PRESS`, гарантирующий выбор постройки с 1-го клика без потери выделения при переключении режимов и с сохранением инструмента после постройки до ПКМ/ESC.
    * **Индикация (CS2) и просветка окклюзии:** на `Building` при простое/нехватке отображаются верхние иконографические бейджи `StatusBadges` (`⚡`, `⚡!`, `📦`, `⛏!`, `👷`, `🪖`, `🌩`, `⏸`, `⚠`, `🔧`, `☠`); наведение курсора на переднее здание, заслоняющее заднюю постройку, делает его полупрозрачным через `visual_root.modulate.a = 0.35`.
    * **Обучение и занятость:** двухстрочный `TopBar` показывает чистую прибыль/убыль по всем 6 ресурсам, 3-зонную шкалу `WorkforceGauge` и переключатель неблокирующего 8-шагового `TutorialPanel` (`[F8]`).
    * **Кэширование строк CommandPanel:** динамические строки приоритетов энергосети кэшируются в `_priority_row_nodes`, исключая деструктивное пересоздание нод и глубокое сканирование дерева сцены за каждый тик.
    * **Сохранение бруталистского стиля:** `BrutalistTheme.set_button_active(btn, active)` восстанавливает темный графитовый стиль `StyleBoxFlat` при смене активного состояния кнопок.
    * Компоновка HUD адаптивна под матрицу `1550–1920×900`, `1920×1080` и `1280×800` (взаимоисключающее раскрытие `CommandPanel` и `BuildShelf` в компактном режиме, без перекрытий и выхода за экран).
11. **Инвариант процедурного визуала [План на Этапы 4–7] ([PROCEDURAL_MEGACITY_PLAN.md](docs/PROCEDURAL_MEGACITY_PLAN.md)):**
    * Процедурный директор (`ProceduralVisualDirector`), сшивка ЖК, П-дворы, перекрёстки-подстанции и воздушные catenary-кабели работают строго как **read-only слой презентации** (`4` страты: `FloorDecor` z=0 -> `Buildings` z=1 -> `StatusRim/Overpasses` z=2 -> `AerialDecor` z=3), никогда не меняя `OccupancyGrid`, `PowerGrid`, `SupplyChain` и `find_path()`.
12. **Упаковка и исключение балласта репозитория:**
    * В `export_presets.cfg` настроены фильтры `exclude_filter`, исключающие из боевого пакета `.pck` бэкапы (`assets/sprites/buildings_backup/*`), тестовые спрайты (`buildings_test/*`), тесты (`tests/*`), граф знаний (`graphify-out/*`), временные инструменты (`scratch/*`) и тяжелые макеты. Это обеспечивает ~70% сокращение размера дистрибутива.
    * Строгая гигиена репозитория: вспомогательные скрипты перенесены в `scripts/tools/`, в `.gitignore` добавлены служебные артефакты, в `normalize_building_sprites.py` дедуплицированы ключи спецификаций.

---

### СПЕЦИФИКАЦИЯ ФАЙЛОВ

#### `docs/` (Регламенты, лор и статусы)
* **`docs/STAGES.md`** — Высокоуровневый роадмап и глобальный список этапов проекта.
* **`docs/STATE.md`** — Краткий статус активного этапа и текущих блокеров.
* **`docs/TOOLS.md`** — Инструкции по запуску инструментов генерации ассетов и моделей.
* **`docs/RULES.md`** — Регламент разработки (Fast Track / Stage Track) и ссылка на команды.
* **`docs/STYLE_GUIDE.md`** — Руководство по миру, лору, эстетике мегаструктур и системный промпт для арт-генерации.
* **`docs/STYLE_DEEP_RESEARCH.md`** — Глубокий стилистический манифест брутализма, *Human-to-Titan Scale* и *Empty Signifier*.
* **`docs/AUDIT_2026-11-26.md`** — Срез-аудит сборки, тестов и дефектов от 26.11.2026.
* **`docs/MENU_CODEX_PROMPT.md`** — Исходное ТЗ завершённого подэтапа этапа 6.
* **`docs/PROCEDURAL_MEGACITY_PLAN.md`** — Мастер-план процедурной генерации мегаструктур, кабельно-конвейерных узлов, ЖК-дворов и пре-хуков Этапов 4–6.

#### `autoload/` и `shaders/`
* **`autoload/event_bus.gd`** — Глобальная шина событий (сети, оборона, волны, враги, катаклизмы, `EntityBoss`, крах КЦ, директивы, исследования).
* **`autoload/game_state.gd`** — Состояние колонии, включая режим, скорость, директивы и крах. `apply_new_game_config()` задаёт зерно, режим и правила, `reset_for_new_game(true)` сбрасывает симуляцию перед перезапуском с текущими параметрами.
* **`autoload/resource_manager.gd`** — Реестр ресурсов, `can_afford`, `spend`, `produce`. При высадке стартовые запасы рассчитываются из множителя и ручных значений.
* **`autoload/settings_manager.gd`** — Загружает и сохраняет `user://settings.cfg` через `ConfigFile`, применяет параметры окна, масштаб UI, громкость, настройки камеры и клавиши. Создаёт аудиошины при запуске и открывает паузу при потере фокуса, если эта опция включена.
* **`shaders/status_rim_pulse.gdshader`** — Общий GPU-шейдер пульсации StatusRim без CPU `_process()`.
* **`shaders/shield_dome.gdshader`** — MIT-шейдер силового купола щита (адаптация GDQuest `force_field.gdshader` под 2D изометрию с гекса-сеткой, сканирующей полосой и вспышкой поглощения).
* **`shaders/shockwave_2d.gdshader`** — MIT-шейдер 2D ударной волны Резонансного импульса (на базе GDQuest `shockwave.gdshader`).

#### `scripts/combat/` (Подсистема врагов, катаклизмов и угроз — Этап 4)
* **`scripts/combat/enemy_data.gd`** — Resource-класс спецификации юнитов фауны и Сущностей (`enemy_role`, `target_priority`, `anomaly_shield_hp`, `core_drop`).
* **`scripts/combat/enemy_ai.gd` + `scripts/combat/bt/*.gd`** — `EnemyAI extends BeehaveTree` (Beehave v2.9.3) с 5 листьями (`ChooseTarget`, `AttackBuilding`, `WallBreak`, `MoveTo`, `ChangeLayer`) поверх `OccupancyGrid.find_path()` и утилит пролома `WallNode`.
* **`scripts/combat/enemy_unit.gd`** — Базовый юнит врага (движение по `z_layer`, `take_typed_damage()`, атака построек строго через `DefenseSystem.route_building_damage()`, HP-бар).
* **`scripts/combat/entity_boss.gd`** — Супербосс `EntityBoss` (`anomaly_shield_hp = 2000`, гексагональный барьер, 95% резист по корпусу под барьером, сброс при `apply_energy_overload()`, дроп `entity_cores`).
* **`scripts/combat/enemy_manager.gd`** — Оркестратор волн, спавн по периметру ярусов в страту `Buildings`, лимит 12 пересчётов маршрута/кадр, директива «Резонансный импульс» (400 МВт / 300 МВт при перебросе).
* **`scripts/combat/cataclysm_hazard.gd`** — Временные декалы угроз (`acid_crater`, `seismic_fissure`) и динамическая блокировка тайлов разломами.
* **`scripts/combat/cataclysm_controller.gd`** — Генератор и жизненный цикл катаклизмов (`acid_rain`, `ion_storm`, `seismic_quake`), пересчёт защиты через Бронепалубы и купола, связь с целостностью ярусов.
* **`scripts/combat/threat_manager.gd`** — Режиссёр темпа угроз: живой таймер до волны (`game_speed`, пауза, `Unlimited`), автоматические волны фауны, катаклизмы и `EntityBoss`.

#### `scripts/defense/` (Оборонительная подсистема)
* **`scripts/defense/defense_system.gd`** — Фасад обороны, боевой авто-скан раз в `0.15с`, маршрутизация урона `route_building_damage()` (щит -> HP -> пересчёт сети/целостности) и нисходящее поглощение Бронепалубами.
* **`scripts/defense/wall_node.gd`** — Бронестены с полной разблокировкой `tile_size` в `OccupancyGrid` (`AStarGrid2D`) при разрушении.
* **`scripts/defense/turret_manager.gd`** — Кэшированный по слоям залп турелей/рейлганов (`take_typed_damage`), центрирование радиусов (`tile_size * 0.5`), пул до 48 трассеров (`MAX_ACTIVE_TRACERS`), бонус вышки датчиков.
* **`scripts/defense/shield_controller.gd`** — 2:1 изометрические купола, масштабирование поглощения и радиуса от КПД, принудительная боеготовность по протоколу «Эгида» (без дублирующего тикового расхода МВт).
* **`scripts/defense/ammo_supply.gd`** — Учёт и производство патронов с двусторонней синхронизацией `ResourceManager["ammo"]` (SSOT) и флагом нехватки сырья `has_input_shortage`.
* **`scripts/defense/repair_depot.gd`** — Кэшированный по слоям автономный ремонт повреждённых зданий (центрирование радиуса `tile_size * 0.5`, игнорирование руин `0 HP`).

#### `scripts/economy/` (Экономика и исследования)
* **`scripts/economy/research_manager.gd`** — Управление исследованиями (`&"aegis_protocol"` и будущие ветки Этапа 5).
* **`scripts/economy/tick_manager.gd`** — Пошаговая тиковая симуляция (пакетные сигналы spend/produce, нулевой расход щита в покое, распределение рабочих `update_workforce_allocation()`, ставки доходов/расходов `get_resource_rates()`, одиночное списание патронного завода, динамические приоритеты, директивы, исследования, износ).

#### `scripts/buildings/` (Здания и навигация)
* **`scripts/buildings/building_data.gd`** — Resource-класс спецификации зданий (`workers_required`, сетевые, оборонные и визуальные поля, `is_structural`).
* **`scripts/buildings/building.gd`** — Экземпляр здания (`visual_root` + `set_occlusion_fade()`, `StatusBadges` CS2-плашки, `workforce_efficiency`, `hide_base_sprite`, `orientation_step`, `(sx+sy)*16+3`, GPU-шейдер `StatusRim`, `set_process(false)`, сигнал краха КЦ).
* **`scripts/buildings/building_manager.gd`** — Реестр всех 23 типов зданий на 4 слоях, `PILLAR_SUPPORT_RADIUS = 5.5` и `is_position_supported()`, размещение и снос.
* **`scripts/buildings/building_placer.gd`** — Контроллер мыши (`z_index = 95`), режимы IDLE, BUILDING, DEMOLISHING, CABLING, постоянная зелёная рамка нижнего грузового лифта, зоны опор, серийная постройка, `_reset_mode_for_switch()`, приоритет ESC для отмены призрака.
* **`scripts/buildings/occupancy_grid.gd`** — Сетка занятости тайлов, `grid_revision`, 16×16 `_dirty_chunks`, `pop_dirty_chunks()` и `AStarGrid2D` на каждый Z-ярус.

#### `scripts/networks/` (Подсистема логистики и сетей)
* **`scripts/networks/network_graph.gd`** — Базовый класс графа связности (список смежности, BFS, проверка путей, ортогональное и диагональное примыкание `are_buildings_adjacent_diagonal()`).
* **`scripts/networks/power_grid.gd`** — Граф энергосети (8-направленная диагональная проводимость через кабели и лифты, `get_conducting_edges()`, подавление `z >= 0` во время `ion_storm`).
* **`scripts/networks/supply_chain.gd`** — Граф транспортной сети (доставка руды от карьеров/складов к заводам, `get_conducting_edges()`).
* **`scripts/networks/shaft_elevator.gd`** — Вертикальные логистические лифты между ярусами.
* **`scripts/networks/network_manager.gd`** — Координатор пересчёта графов сетей.
* **`scripts/networks/network_overlay.gd`** — Динамическая 2D-отрисовка оверлеев (`z_index = 96`, `F1`/`F2` строго проводящие связи, `F4` броня/руины/палуба/зоны опоры колонн `5.5` тайлов).

#### `ui/` (Модульный бруталистский HUD)
* **`ui/hud.gd` / `ui/hud.tscn`** — Двухстрочный HUD с ресурсами, шкалой занятости, таймером волн, обучением и кнопкой «☰ Меню». Обработчик `Esc` отдаёт приоритет техдреву, отмене строительства или сноса и закрытию полки. На экране краха доступны перезапуск и возврат в главное меню.
* **`ui/workforce_gauge.gd`** — 3-зонная шкала занятости колонии (`Безработица <70%` | `Зелёная зона 70–100%` | `Перегруженность >100%`).
* **`ui/tutorial_panel.gd`** — Интерактивный неблокирующий 8-шаговый инструктаж (`[F8]`) с автопрогрессией по `EventBus`.
* **`ui/command_panel.gd`** — Левая панель управления (Исследования, Директивы вкл. Энергоперегрузку `-25%` и Резонансный импульс, Sandbox-панель угроз для Unlimited-режима, кэш строк приоритетов).
* **`ui/layer_indicator.gd`** — Переключатель ярусов по правому центру с созданием ярусов и подсветкой `⚠` аварийных слоёв.
* **`ui/build_toolbar.gd`** — Нижний модульный док и всплывающая полка на 23 здания (`ACTION_MODE_BUTTON_PRESS`, `MOUSE_FILTER_PASS`, защита `_is_switching_mode`, расширенные тултипы).
* **`ui/overlay_toggle.gd`** — Стек переключения оверлеев в правом верхнем углу (`F1`, `F2`, `F4`, `soon`).
* **`ui/speed_control.gd`** — Хронометр тиков и управление скоростью симуляции.
* **`ui/minimap_panel.gd`** — Зарезервированная зона тактического радара (правый нижний угол).
* **`ui/brutalist_theme.gd`** — Стили индустриального брутализма (`ACCENT_CYAN`), политика FOCUS_NONE, функция `set_button_active` для сохранения графитового стиля.

#### `ui/menu/` (Подэтап этапа 6 «Меню и запуск колонии»)

* **Точка входа.** `project.godot` запускает `ui/menu/main_menu.tscn`. «Начать высадку» применяет правила колонии и загружает `scenes/main.tscn`. Прямой запуск игровой сцены с начальными значениями использует режим «Стандарт», зерно `1337`, карту `64`, стандартные ресурсы и задержку первой волны `90` секунд.
* **Правила колонии.** `GameState.new_game_config` читают `ResourceManager`, `LayerManager`, `ThreatManager`, `World` и HUD. Параметры рельефа и жил передаются из `LayerManager` в `TerrainGenerator`. `World` открывает стартовые технологии по выбранным правилам, HUD учитывает настройку инструктажа.
* **Пауза.** `PauseMenu` работает поверх HUD с `PROCESS_MODE_WHEN_PAUSED`. Меню выставляет `SceneTree.paused` и при закрытии восстанавливает предыдущее значение тактической паузы `GameState.is_paused`. `SettingsPanel` и `ConfirmDialog` закрываются по `Esc` раньше меню паузы.
* **Настройки.** `SettingsPanel` хранит изменения до нажатия «Применить». Переназначение меняет клавиатурные привязки и сохраняет привязки геймпада. Сброс восстанавливает привязки из `project.godot`. Выход на рабочий стол скрыт в Web.
* **Проверки.** `tests/unit/test_settings_manager.gd` покрывает сохранение настроек, аудиошины, привязки и правила новой колонии. `tests/systems/test_menu_and_pause_flow.gd` проверяет панели меню, приоритет `Esc`, восстановление тактической паузы и передачу правил в игровую сцену.

