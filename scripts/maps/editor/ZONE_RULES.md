# Правила зоны: Редактор карт (9-слойная цепочка)

- Цепочка наследования: `editor_base.gd → editor_sel.gd → editor_layers.gd → editor_tpl.gd → editor_ui_misc.gd → editor_giz.gd → editor_xf.gd → editor_ui_build.gd → map_editor.gd`.
- **ЖЁСТКО:** все верхнеуровневые `var` в `editor_base.gd` держи строго ДО первой `func`.
- При правке цепочки сначала меняй `editor_base.gd`, затем дочерние файлы; перед поиском символов запускай `py -3 -X utf8 tools/obi.py editor-chain [query]`.
- После правок обязательно прогоняй `py -3 -X utf8 tools/obi.py check --changed` (проверяет всю цепочку и порядок `var`) и `py -3 -X utf8 tools/obi.py test --match editor_scripts_compile`.
- Напоминай пользователю нажать в открытом Godot: **Проект → Перезагрузить текущий проект**.
