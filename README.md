<p align="center">
  <img src="screenshots/banner.jpg" alt="ForeverUI" width="100%">
</p>

# ForeverUI

**Fan-made World of Warcraft 3.3.5a (WotLK / Nozdor) UI Suite**

[Русский](#foreverui-ru) · [English](#foreverui-en) · [Лицензия и отказ от ответственности / License & Disclaimer](#license-and-disclaimer)

---

<a id="foreverui-ru"></a>
## 🇷🇺 Русский

**ForeverUI** — комплексный фанатский аддон интерфейса для клиента **World of Warcraft 3.3.5a** (сборка `12340`, `## Interface: 30300`, адаптирован под сервер **Nozdor**) в стилистике **WoW: Forever** / **Blizzard** с поддержкой классической и **Retail**-раскладок.

> [!IMPORTANT]
> **Отказ от ответственности:** ForeverUI является **неофициальным фанатским некоммерческим проектом**. Аддон не связан с **Blizzard Entertainment** или администрацией сервера **Nozdor / WoW: Forever**, не спонсируется и не поддерживается ими. Подробнее см. раздел [«Лицензия и отказ от ответственности»](#license-and-disclaimer).

### Скриншоты

![Общий вид интерфейса ForeverUI](screenshots/ui-overview.jpg)

| Режим редактирования HUD | Окно настроек (`/fui`) |
|---|---|
| ![HUD Edit Mode](screenshots/hud-edit-mode.jpg) | ![Окно настроек](screenshots/options.jpg) |

| Дизайнер неймплейтов (`/wfn`) | Фреймы группы и рейда (`/fuigroup`) |
|---|---|
| ![Дизайнер неймплейтов](screenshots/nameplate-designer.jpg) | ![Настройки фреймов группы и рейда](screenshots/group-frames-options.jpg) |

| Настройки кулдаунов (`/fcdm`) | Смайлики чата (54 шт.) | Фреймы группы (превью) |
|---|---|---|
| ![Настройки кулдаунов](screenshots/cooldown-settings.jpg) | ![Смайлики чата](screenshots/chat-smileys.jpg) | ![Фреймы группы](screenshots/group-frames-preview.png) |

### Основные возможности

- **Мастер установки (`/fui install`, `/fui copy`):** пошаговая настройка под роль (Танк, Лекарь, ДД ближнего/дальнего боя), выбор раскладки (Classic / Retail), авто-масштаб, включение модулей и хранение отдельных профилей для каждого персонажа и набора талантов.
- **HUD Edit Mode:** перемещение и масштабирование фреймов, магнитная привязка и стыковка элементов, настройка сетки (число ячеек и рядов) для панелей действий, питомца, тотемов, баффов и дебаффов, расширенные попапы по ПКМ, управление профилями раскладок и скрытие отдельных фреймов.
- **Рамки юнитов, каст-бары и неймплейты (`/wfn`):**
  - Рескин стандартных рамок в бронзовой оправе WoW Forever или в стиле Retail, а также аур на портрете (`PortraitAuras`).
  - Интерактивный **Дизайнер неймплейтов** (`/wfn`) с живой сценой предпросмотра, 3 вариациями стиля (*Современный*, *Скруглённый*, *Классический WoW*), профилями под типы юнитов, PvP DR-трекером, боксом уровня, индикаторами цели/фокуса/добивания и удержанием цели у верхнего края экрана.
  - Стилизация полос заклинаний (включая ширину/высоту и свечение за искрой) и **SwingTimer** (полосы скорости атак MH/OH/Ranged).
- **Скины окон (`/fuiframe`, `/fuiskin`):** оформление игровых окон в стилистике Blizzard / WoW Forever, кнопки шапки и настройка вкладок.
- **Панель ресурсов персонажа (`/fuiprd`):** отображение здоровья, ресурса и маны друида, рун ДК, тотемов, серии приёмов, стаков, проков и баффов под персонажем.
- **Фреймы группы и рейда (`/fuigroup`) + Click-Casting:** кастомные фреймы группы/рейда (с пресетами и аурами, без заражения интерфейса), индикация АФК/готовности/лидера, баннер низкой маны хила (`/fuimana`) и привязка заклинаний на клики и клавиши (встроена в настройки группы/рейда и окно ПКМ Edit Mode).
- **Cooldown Manager (`/fcdm`) и бой:** окно настройки в стиле Blizzard (`CooldownSettingsUI`) с трекерами перезарядок, баффов, полос, напоминаний и авто-ДоТов; счётчик урона/лечения/поглощения/угрозы с детализацией по заклинаниям и выводом в чат, всплывающий текст боя (`/nd`).
- **Сумки, сортировка, лут и профессии:**
  - Единая сумка и банк (`Bags`, `BagAero`) с поиском, уровнем предметов, подсветкой непригодных вещей и списком валют по наведению.
  - Сортировщик сумок, банка и банка гильдии (`/fuisort`) с поддержкой профессиональных и ремесленных сумок.
  - Помощник наложения чар и ювелирного дела (`/fuienchant`), автопродажа хлама у торговца (`/fujunk`), автопринятие/сдача заданий по `Shift + ПКМ` (`/fuiquest`), карточки добычи, счётчики роллов и горячая клавиша взятия добычи.
- **Чат, карта и удобства:** 54 смайлика чата, копирование истории, короткие каналы и окна шёпота (`ChatExtras`), стилизованные облачка сообщений (`/fuibubble`) и анимированные медальоны эмоций (`/fuiemote`), иконки лута в чате, миникарта с метками союзников (`AllyPins`) и панелью аддонов, ID заклинаний в подсказках, быстрый ремап клавиш (`/fuibind` / **Remap**), эффекты курсора, журнал ошибок Lua (`/fuierrors`) и монитор FPS/пинга.

### Установка

1. Скачайте актуальный архив `ForeverUI.zip` со страницы [Releases](https://github.com/Radiant28/ForeverUI/releases).
2. Распакуйте папку `ForeverUI` в каталог игры:
   ```text
   <Папка с WoW>\Interface\AddOns\ForeverUI\
   ```
   Убедитесь, что внутри лежит файл `ForeverUI.toc` (а не вложенная папка `ForeverUI\ForeverUI\`).
3. Перезапустите клиент игры полностью (чтобы клиент 3.3.5a подгрузил все `.tga`/`.blp` текстуры).

### Основные команды чата

| Команда | Назначение |
|---|---|
| `/fui` / `/foreverui` | Открыть окно настроек |
| `/fui install` / `/fui copy` | Запустить мастер настройки / скопировать профиль |
| `/wfn` | Открыть Дизайнер неймплейтов |
| `/fcdm` / `/fcdm test` | Открыть / переключить тест Cooldown Manager |
| `/fuigroup` | Диагностика фреймов группы и рейда |
| `/fuiprd` | Настройки/тест панели ресурсов (`test`, `reset`) |
| `/fuimana` | Диагностика/тест оповещения о мане хила (`test`) |
| `/fuisort` | Сортировка сумок (`bank`, `deposit`, `withdraw`, `guild`, `stop`, `scan`) |
| `/fuienchant` | Помощник наложения чар / просеивания (`reset`) |
| `/fuiquest` | Диагностика автоквестов |
| `/fuichat` / `/fuibubble` / `/fuiemote` | Диагностика/тест чата, облачков и эмоций |
| `/fuibind` | Режим быстрой привязки клавиш к панелям действий |
| `/fuikeys [on\|off]` | Переключить панель подсказок Click-Casting |
| `/fuilayer` | Диагностика слоёв панелей и окон |
| `/fuierrors` | Журнал ошибок Lua со стеками вызовов |
| `/fujunk` | Продать серые предметы |

---

<a id="foreverui-en"></a>
## 🇬🇧 English

**ForeverUI** is a comprehensive fan-made UI suite for **World of Warcraft 3.3.5a** (build `12340`, `## Interface: 30300`, tailored for the **Nozdor** server), styled after **WoW: Forever** and **Blizzard** UI with support for both **Classic** and **Retail** layouts.

> [!IMPORTANT]
> **Disclaimer:** ForeverUI is an **unofficial, non-commercial, fan-made addon**. It is not affiliated with, endorsed by, or sponsored by **Blizzard Entertainment** or the **Nozdor / WoW: Forever** team. See [License & Disclaimer](#license-and-disclaimer) for full legal details.

### Screenshots

![ForeverUI Overview](screenshots/ui-overview.jpg)

| HUD Edit Mode | Options Window (`/fui`) |
|---|---|
| ![HUD Edit Mode](screenshots/hud-edit-mode.jpg) | ![Options Window](screenshots/options.jpg) |

| Nameplate Designer (`/wfn`) | Group & Raid Frames (`/fuigroup`) |
|---|---|
| ![Nameplate Designer](screenshots/nameplate-designer.jpg) | ![Group & Raid Frames Options](screenshots/group-frames-options.jpg) |

| Cooldown Settings (`/fcdm`) | Chat Smileys (54) | Group Frames Preview |
|---|---|---|
| ![Cooldown Settings](screenshots/cooldown-settings.jpg) | ![Chat Smileys](screenshots/chat-smileys.jpg) | ![Group Frames Preview](screenshots/group-frames-preview.png) |

### Key Features

- **Setup Wizard (`/fui install`, `/fui copy`):** Guided configuration by role (Tank, Healer, Melee DPS, Ranged DPS), layout style (Classic / Retail), auto UI scaling, module toggles, and per-character / per-talent-spec profiles.
- **HUD Edit Mode:** Drag-and-scale layout editor with magnetic snapping and docking, custom grid sizing (slots & rows) for action bars, pet/totem bars, buff/debuff grids, right-click popups, layout profile management, and per-frame hiding.
- **Unit Frames, Cast Bars & Nameplates (`/wfn`):**
  - WoW Forever bronze-trimmed or Retail-styled unit frames and portrait auras (`PortraitAuras`).
  - Interactive **Nameplate Designer** (`/wfn`) with live preview stage, 3 style presets (*Modern*, *Rounded*, *Classic WoW*), unit-type profiles, PvP DR tracker, level box shapes, target/focus/execute indicators, and top-edge target pinning.
  - Cast bar customization (width/height, glow trail) and **SwingTimer** (MH/OH/Ranged bronze bars).
- **Window Skins (`/fuiframe`, `/fuiskin`):** Blizzard / WoW Forever window framing, header buttons, and tab styling.
- **Personal Resource Display (`/fuiprd`):** Health, power, druid mana, runes, totems, combo points, stacks, and buff/proc tracking beneath your character.
- **Group & Raid Frames (`/fuigroup`) + Click-Casting:** Custom taint-free party/raid frames with presets, auras, AFK/ready/leader badges, Healer Low Mana banner (`/fuimana`), and click/keybind casting integrated into Group Frames & Edit Mode popups.
- **Cooldown Manager (`/fcdm`) & Combat:** Blizzard-styled `CooldownSettingsUI` with cooldown/buff/bar/reminder trackers and auto-DoTs; Combat Meter (damage, healing, absorbs, threat, spell breakdown, chat reporting) and Floating Combat Text (`/nd`).
- **Bags, Sorting, Loot & Professions:**
  - Unified bags and bank (`Bags`, `BagAero`) with search, item level labels, unusable item tinting, and hover currency drawer.
  - Bag, Bank, and Guild Bank Sorter (`/fuisort`) with profession and custom crafting bag support.
  - Enchanting & Prospecting helper (`/fuienchant`), auto-sell grey items (`/fujunk`), `Shift + Right-Click` quest helper (`/fuiquest`), styled loot cards, roll counters, and quick loot bind key.
- **Chat, Map & Quality of Life:** 54 chat smileys, history copy, short channels and whisper windows (`ChatExtras`), styled chat bubbles (`/fuibubble`) and animated emote medallions (`/fuiemote`), chat loot icons, minimap with ally pins (`AllyPins`) and addon bar, Spell IDs in tooltips, hover keybinder (`/fuibind` / **Remap**), cursor trails, Lua error logger (`/fuierrors`), and FPS/latency monitor.

### Installation

1. Download the latest `ForeverUI.zip` from [Releases](https://github.com/Radiant28/ForeverUI/releases).
2. Extract the `ForeverUI` folder into your WoW AddOns directory:
   ```text
   <WoW Folder>\Interface\AddOns\ForeverUI\
   ```
   Make sure `ForeverUI.toc` is located directly inside `Interface\AddOns\ForeverUI\` (not nested as `ForeverUI\ForeverUI\`).
3. Restart the game client completely after installing or updating so newly added `.tga`/`.blp` textures are loaded by the 3.3.5a client.

---

<a id="license-and-disclaimer"></a>
## ⚖️ Лицензия и отказ от ответственности / License & Disclaimer

### Русский

1. **Фанатский некоммерческий статус:**
   - ForeverUI — это **неофициальная фанатская модификация интерфейса**, созданная исключительно для личного и некоммерческого использования игроками.
   - Проект **не является официальным продуктом** Blizzard Entertainment, Inc. или сервера Nozdor / WoW: Forever.
   - Аддон распространяется **бесплатно**; продажа аддона или включённых ресурсов запрещена.

2. **Лицензия на код ForeverUI (`MIT`):**
   - Оригинальный Lua-код, написанный для ForeverUI, распространяется по стандартной лицензии **MIT** (файл [LICENSE](LICENSE), тег `## X-License: MIT` в `ForeverUI.toc` для совместимости с GitHub и CurseForge).
   - Программное обеспечение предоставляется **«КАК ЕСТЬ» (AS IS)**, без каких-либо гарантий. Автор не несёт ответственности за любые сбои или последствия использования модификации.

3. **Сторонние библиотеки (`Libs/`) и графика:**
   - **Права Blizzard Entertainment:** все оригинальные игровые текстуры, иконки, модели, звуки и торговые марки (*World of Warcraft*, *Wrath of the Lich King* и др.) принадлежат **Blizzard Entertainment, Inc.** и не подпадают под лицензию MIT.
   - **Встроенные библиотеки (`Libs/`):** каждая библиотека распространяется под собственной лицензией (файлы `LICENSE.txt` приложены в соответствующих папках):
     - `LibStub` — **Public Domain**
     - `CallbackHandler-1.0` — **MIT License**
     - `LibTalentQuery-1.0` (Rich Martel) — **LGPL v2.1**
     - `LibGroupTalents-1.0` (Zek) — **GPL v3**
   - **Сторонняя графика и ассеты:** ресурсы **DragonUI** (MIT), **pretty_actionbar**, **CursorUZ**, **MidUI**, **Cell / MattUI / MiirGui**, **SharedMedia** и др. сохраняют права и лицензии своих авторов. Подробности — в [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) и [Art/CREDITS.md](Art/CREDITS.md).
   - По первому обоснованному обращению правообладателя любой спорный ресурс будет незамедлительно удалён из репозитория.

---

### English

1. **Fan-Made & Non-Commercial Status:**
   - ForeverUI is an **unofficial, fan-made, non-commercial UI addon** created strictly for personal and community gameplay use.
   - This project is **not affiliated with, endorsed, sponsored, or approved by** Blizzard Entertainment, Inc. or the Nozdor / WoW: Forever project.
   - This addon is distributed **free of charge**. Selling or monetizing this addon or any bundled assets is strictly prohibited.

2. **ForeverUI Source Code License (`MIT`):**
   - Original Lua code authored for ForeverUI is licensed under the standard **MIT License** (see [LICENSE](LICENSE), and `## X-License: MIT` in `ForeverUI.toc` for GitHub & CurseForge compatibility).
   - THE SOFTWARE IS PROVIDED **"AS IS"**, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY CLAIM, DAMAGES, OR OTHER LIABILITY ARISING FROM THE USE OF THIS ADDON.

3. **Third-Party Libraries (`Libs/`) & Artwork:**
   - **Blizzard Entertainment IP:** *World of Warcraft*, *Wrath of the Lich King*, and all original game artwork, icons, UI textures, and trademarks belong to **Blizzard Entertainment, Inc.** and are not covered by the MIT License.
   - **Embedded Libraries (`Libs/`):** each bundled library retains its original copyright and license (with `LICENSE.txt` included in each library folder):
     - `LibStub` — **Public Domain**
     - `CallbackHandler-1.0` — **MIT License**
     - `LibTalentQuery-1.0` (Rich Martel) — **LGPL v2.1**
     - `LibGroupTalents-1.0` (Zek) — **GPL v3**
   - **Third-Party Artwork:** assets from **DragonUI** (MIT), **pretty_actionbar**, **CursorUZ**, **MidUI**, **Cell / MattUI / MiirGui**, **SharedMedia**, etc. remain under their respective authors' rights and licenses. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [Art/CREDITS.md](Art/CREDITS.md) for full details.
   - If you are a copyright holder and believe any asset should be removed or attributed differently, please open an issue or contact the maintainer and it will be addressed promptly.
