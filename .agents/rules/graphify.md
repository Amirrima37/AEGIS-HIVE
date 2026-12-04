---
trigger: manual
description: Optional helper for graphify-out/ architecture queries when explicitly requested or exploring wide cross-module dependencies.
---

## graphify (опционально)

В репозитории может присутствовать граф знаний `graphify-out/`.

* **Не является обязательным шагом.** Не запускай `graphify query` перед обычным чтением известных файлов и **не запускай `graphify update .` автоматически после правок** (тем более `graphify` не добавлен в `PATH` по умолчанию).
* Используй `graphify-out/GRAPH_REPORT.md` или `graphify` только по явному запросу пользователя или при широком архитектурном аудите, помня, что `graphify-out/` может отставать от незакоммиченных изменений в коде.
