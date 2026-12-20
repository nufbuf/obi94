# obi94 Discord — setup pack

Ready-to-paste structure and texts for the community server. Step-by-step setup guide (in Russian) is at the end.

## 1. Channel structure

**INFO**
- `#welcome` — greeting + links (read-only)
- `#rules` — server rules (read-only)
- `#announcements` — releases and news (read-only, Admin/Mod post)
- `#roadmap` — what is planned (read-only)
- `#downloads` — GitHub Releases / itch.io links (read-only)

**COMMUNITY**
- `#general-en` — main English chat
- `#general-ru` — русский чат
- `#looking-for-match` — find players for 1v1 / 2v2 / 4v4
- `#clips-and-replays` — clips, demos, screenshots

**CREATE & MODDING**
- `#maps-showcase` — share `.obimap` maps (Map Creator role)
- `#editor-help` — map editor questions
- `#feedback` — ideas and suggestions
- `#bug-reports` — bugs (template pinned)

**VOICE**
- `Lobby`, `1v1 / Duels`, `2v2`, `4v4`, `Chill`

## 2. Roles

| Role | Purpose | Permissions |
|---|---|---|
| `Admin` | owner/dev | Administrator |
| `Mod` | moderators | Manage Messages, Timeout, Kick; no Administrator |
| `Map Creator` | published a map | can post in `#maps-showcase` (give manually) |
| `Pilot` | everyone (auto-role after rules screening) | send messages, voice |

`@everyone`: no Mention @everyone, no Manage anything, no Create Invite (except Mod+).

## 3. Texts

### #welcome
```
Welcome to the obi94 community! 🚁
obi94 is a free, open-source FPV drone simulator (Godot 4) with multiplayer game modes and a map editor.

Get the game: <GITHUB_RELEASES_LINK>
Source code: <GITHUB_REPO_LINK>
Read #rules, then say hi in #general-en. Русскоязычным — #general-ru.
Fly safe!
```

### #rules
```
1. Be respectful. No harassment, hate speech or personal attacks.
2. No spam, self-promotion or unrelated invites.
3. Keep channels on topic (bugs in #bug-reports, maps in #maps-showcase).
4. No cheating tools, exploits or pirated content. Share only maps/assets you have the rights to.
5. No NSFW or illegal content.
6. English in English channels, Russian in #general-ru.
7. Follow moderators' decisions; appeal by DM to a Mod.
```

### #bug-reports (pinned template)
```
**Version:** (e.g. v0.1.0)
**What happened:**
**What you expected:**
**Steps to reproduce:**
**Mode / map / online or offline:**
**Log / screenshot (optional):**
```

### Channel descriptions
- `#announcements`: Official releases and news.
- `#looking-for-match`: Find pilots for 1v1, 2v2, 4v4. Post mode, region and time.
- `#clips-and-replays`: Show your best flights and demos.
- `#maps-showcase`: Share your maps (`.obimap`) with a screenshot and short description.
- `#editor-help`: Questions about the map editor.
- `#feedback`: Ideas and suggestions for obi94.
- `#bug-reports`: Use the pinned template.

### Release announcement template (`v0.1.0`)
```
🚁 obi94 v0.1.0 is out!

First public release of the free, open-source FPV drone simulator.
• Multiplayer modes (1v1 / 2v2 / 4v4)
• Built-in map editor + Workshop
• English and Russian UI

Download: <GITHUB_RELEASES_LINK>
Bugs: #bug-reports · Ideas: #feedback
Fly safe!
```

RU:
```
🚁 Вышел obi94 v0.1.0!

Первый публичный релиз бесплатного open-source FPV-симулятора.
• Мультиплеер (1v1 / 2v2 / 4v4)
• Редактор карт и Мастерская
• Интерфейс на английском и русском

Скачать: <GITHUB_RELEASES_LINK>
Баги: #bug-reports · Идеи: #feedback
```

## 4. Инструкция по созданию (для владельца)

1. Discord → «+» слева → **Create My Own → For a club or community**, имя `obi94`.
2. **Server Settings → Enable Community** (нужны каналы правил и обновлений: укажи `#rules` и `#announcements`). Включи проверку: Verification Level = Medium.
3. Создай категории и каналы по разделу 1. Для инфо-каналов у `@everyone` отключи **Send Messages**.
4. Создай роли по разделу 2 (**Server Settings → Roles**). У `@everyone` отключи Mention Everyone, Create Invite, Manage-права.
5. Авто-роль: **Onboarding / Rules Screening** → после принятия правил выдавать `Pilot` (или вручную добавь `Pilot` по умолчанию).
6. Вставь тексты из раздела 3 и закрепи шаблон баг-репорта.
7. Постоянная ссылка: правый клик по `#welcome` → **Invite People → Edit invite link → Expire After: Never, Max uses: No limit**. Скопируй.
8. Проверь ссылку в окне инкогнито (должна открываться без протухания).
9. Пришли ссылку в чат — я пропишу её в `README.md` (и при желании в главное меню игры).
