# РЕЖИМ ЭКОНОМИИ
Выполняй строго по инструкции: без анализа, планов и объяснений. Правки файлов: grep по якорю → чтение ±15 строк → точечная замена. Игру и тесты не запускать. Ничего не удалять и не перемещать. Терминал: Windows PowerShell, корень проекта — папка с project.godot. Вывод аудита и списка файлов показывай как есть; пояснения давай только там, где они указаны ниже, простыми словами (я не программист). В конце — итог одной строкой.

# ПОРЯДОК
0. `Test-Path .git`. Если .git есть И `git remote -v` не пуст И `git log --oneline -1` не пуст → сразу перейди в раздел «ОБНОВЛЕНИЕ». Иначе — шаги 1–6.
1. Аудит (ничего не менять), выполни и покажи результат:
```powershell
$f = Get-ChildItem -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\(\.godot|\.git|codebase_contexts)\\' -and $_.Name -notlike 'codebase_context*' }
$f | Where-Object { $_.Extension -in '.gd','.tscn','.tres','.cfg','.godot','.json','.ini','.md','.txt','.env' } | Select-String -Pattern 'api[_-]?key|token|passw|secret|keystore|private key|ghp_|AKIA|bearer' | ForEach-Object { "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }
$f | Where-Object { $_.Name -match '^export_credentials\.cfg$|\.(keystore|jks|p12|pfx|pem|key)$|^\.env' } | ForEach-Object FullName
if (Test-Path .godot\export_credentials.cfg) { Select-String -Path .godot\export_credentials.cfg -Pattern '="[^"]+"' }
Select-String -Path export_presets.cfg -Pattern 'password|identity="[^"]|keystore|host=|user='
$f | Where-Object Length -gt 10MB | ForEach-Object { "{0:N1} МБ  {1}" -f ($_.Length/1MB), $_.FullName }
$f | Where-Object { $_.Name -match '\.(exe|pck|zip|7z|rar|tar|gz|bak|tmp|old|log)$|~$|copy|копия|backup' } | ForEach-Object FullName
if (Test-Path .git) { git status -sb; git remote -v; git log --oneline -5 }
```
   Значения `user@host_ip` и `127.0.0.1` — не секреты, игнорируй. Если найден реальный секрет или файл >50 МБ — покажи файл:строку и ОСТАНОВИСЬ, жди моего решения (ничего не правь). Файлы 10–50 МБ: в одну-две простые фразы объясни про Git LFS («Git хранит каждую версию большого файла целиком; LFS хранит такие файлы отдельно, в репозитории остаются лёгкие ссылки; GitHub не принимает файлы >100 МБ») и спроси, нужен ли LFS; без моего ответа LFS не включать. Если таких файлов нет — напиши «LFS не нужен».
2. Выполни правки файлов: A1 (`.gitignore`), B1 (`README.md`). `.gitattributes` уже содержит `* text=auto eol=lf` — не трогать.
3. Проверка: `git check-ignore -v drone.gd.uid icon.svg.import` — вывод должен быть пустым. Если не пуст — удали из `.gitignore` строку, которая их ловит, и скажи мне.
4. Git:
```powershell
if (-not (Test-Path .git)) { git init -b main } else { git branch -M main }
git config user.name
git config user.email
```
   Если user.name или user.email пусты — спроси у меня значения и выполни `git config user.name "<имя>"` / `git config user.email "<почта>"`.
```powershell
if (-not (git remote get-url origin 2>$null)) { git remote add origin https://github.com/nufbuf/fpv-football.git }
```
5. Список перед коммитом:
```powershell
git add -A
git -c core.quotepath=false status --short
"{0:N1} МБ всего" -f ((git -c core.quotepath=false ls-files | ForEach-Object { (Get-Item -LiteralPath $_).Length } | Measure-Object -Sum).Sum/1MB)
git -c core.quotepath=false ls-files | ForEach-Object { Get-Item -LiteralPath $_ } | Where-Object Length -gt 50MB | ForEach-Object FullName
```
   Покажи вывод. Если есть файл >50 МБ — остановись и скажи. Затем напиши «Жду “ок”» и НЕ коммить до моего «ок».
6. После моего «ок»: `git commit -m "Initial commit"` → `git push -u origin main`. Если push просит авторизацию или падает с ошибкой доступа — объясни по шагам: (1) на Windows откроется окно входа GitHub (Git Credential Manager) — войди и разреши доступ; (2) если окна нет: GitHub → Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token → Repository access: только этот репозиторий, Permissions: Contents = Read and write; (3) при запросе пароля вставь токен вместо пароля. Токен нигде не сохранять в файлах проекта.

# ФАЙЛ 1: `.gitignore` (корень, ~8 строк)
**A1** — строки ~4–7. Якорь: `grep -n "Скомпилированные сборки" .gitignore`. Строки `.godot/` и `/android/` выше не трогать.

Было:
```
# Скомпилированные сборки (не коммитить exe)
/build/*.exe
/build/*.pck
/build/*.zip
```
Стало:
```
# Сборки и экспорт
/build/
/export/
*.exe
*.pck
*.apk
*.aab
*.dmg
# Архивы
*.zip
*.7z
*.rar
*.tar
*.gz
# Временное и бэкапы
*.tmp
*.bak
*.old
*.log
*~
# Редакторы и ОС
.vscode/
.idea/
Thumbs.db
.DS_Store
# Секреты
export_credentials.cfg
*.keystore
*.jks
*.p12
*.pfx
*.pem
.env
config.local.cfg
# Служебные выгрузки кода
/codebase_contexts/
codebase_context*.txt
```

# ФАЙЛ 2: `README.md` (корень, новый файл)
**B1** — создать файл, если его нет (`Test-Path README.md`); если есть — не трогать. Содержимое:
```
# obi94 FPV Simulator

FPV-футбол на дронах. Godot 4.

Все права защищены.
```

# ОБНОВЛЕНИЕ (когда репозиторий уже настроен)
U1. Покажи изменённые файлы: `git -c core.quotepath=false status --short` и `git diff --stat`.
U2. Проверь новые и изменённые файлы:
```powershell
$new = git -c core.quotepath=false ls-files --others --exclude-standard
$chg = git -c core.quotepath=false diff --name-only
$all = @($new) + @($chg) | Where-Object { $_ } | Sort-Object -Unique
$all | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue } | Where-Object { -not $_.PSIsContainer -and ($_.Length -gt 50MB -or $_.Name -match '\.(exe|pck|zip|7z|rar|tar|gz|bak|tmp|old|log|keystore|jks|p12|pfx|pem)$|^export_credentials\.cfg$|^\.env') } | ForEach-Object FullName
$all | Where-Object { $_ -match '\.(gd|tscn|tres|cfg|godot|json|ini|md|txt)$' } | ForEach-Object { Select-String -LiteralPath $_ -Pattern 'api[_-]?key|token|passw|secret|private key|ghp_|AKIA|bearer' }
```
U3. Если найдены сборки, архивы, файлы >50 МБ или ключи: добавь их имя/маску в конец `.gitignore` отдельной строкой, для уже отслеживаемых выполни `git rm --cached <файл>` (файл на диске остаётся), и скажи мне, что добавил. Если найден реальный секрет внутри кода — не коммить, покажи файл:строку и остановись.
U4. `git add -A` → `git commit -m "<одна строка по-русски, простыми словами: что изменилось, по результату git diff --stat>"` → `git push`. Если push не принят из-за авторизации — шаг 6 выше.
# РЕЖИМ ЭКОНОМИИ
Выполняй по шагам без анализа, планов и объяснений. Игру и тесты не запускать. Ничего не удалять и не перемещать на диске. Терминал: Windows PowerShell, корень проекта — папка с project.godot. Вывод команд показывай как есть, пояснения — только где указано, простыми словами (я не программист). В конце — итог одной строкой.

# ЗАДАЧА: залить новую версию проекта на GitHub

**1. Проверка репозитория.**
```powershell
git remote -v
git log --oneline -1
```
Если remote пуст или коммитов нет — напиши «Репозиторий не настроен, нужен промпт первого пуша» и остановись.

**2. Список изменений.**
```powershell
git -c core.quotepath=false status --short
git diff --stat
```
Покажи вывод. Если изменений нет — напиши «Изменений нет» и остановись.

**3. Проверка перед коммитом.**
```powershell
git add -A
$s = git -c core.quotepath=false diff --cached --name-only
$s | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue } | Where-Object { -not $_.PSIsContainer -and ($_.Length -gt 50MB -or $_.Name -match '\.(exe|pck|zip|7z|rar|tar|gz|bak|tmp|old|log|keystore|jks|p12|pfx|pem)$|^export_credentials\.cfg$|^\.env') } | ForEach-Object FullName
git diff --cached -U0 | Select-String -Pattern '^\+(?!\+\+).*((api[_-]?key|token|passw\w*|secret|bearer)\s*[:=]\s*["''][^"'']{6,}["'']|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY)'
```
- Если вторая команда вывела файлы (сборка, архив, бэкап, ключ, файл >50 МБ): дописать имя файла или маску отдельной строкой в конец `.gitignore`, выполнить `git rm --cached -r --ignore-unmatch -- "<файл>"` (файл на диске остаётся), затем `git add -A` и перезапустить проверку. После этого скажи мне, что именно добавил в `.gitignore`.
- Если третья команда вывела строки (возможный секрет в коде): выполни `git reset -q`, покажи файл и строку, НЕ коммить и остановись.

**4. Коммит и пуш.**
Сообщение коммита: одна строка по-русски, простыми словами, что изменилось (по `git diff --cached --stat`, формат «Добавил …», «Исправил …», «Изменил …»).
```powershell
git commit -m "<сообщение>"
git push
```

**5. Если push не прошёл из-за авторизации:** (1) на Windows откроется окно входа GitHub — войди и разреши доступ, затем повтори `git push`; (2) если окна нет: GitHub → Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token → Repository access: только этот репозиторий, Permissions: Contents = Read and write; (3) при запросе пароля вставь токен вместо пароля. Токен нигде не сохранять в файлах проекта. Если push отклонён из-за «rejected / non-fast-forward» — не используй `--force`, покажи ошибку и остановись.
