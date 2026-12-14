local _, ui = ...
local L = ui.L

ui.RegisterOptions("chat", {
    title = L("Окна чата", "Chat windows"),
    description = L("Автоматические вкладки «Группа/Рейд», «Добыча» и «Гильдия». /fuichat — что показывает каждая вкладка.",
        "Automatic Party/Raid, Loot and Guild tabs. /fuichat lists what every tab shows."),
    icon = "Interface\\Icons\\INV_Letter_15",
    group = "social", order = 10,
    enable = "chatManage",
    apply = function() if ui.Chat then ui.Chat.Apply() end end,
    sections = {
        { options = {
            { "toggle", "chatManage", L("Управлять вкладками чата", "Manage chat tabs"), default = true,
                tooltip = L("Уже созданные вкладки не удаляются при выключении.", "Existing tabs stay when turned off.") },
        } },
        { title = L("Вкладки", "Tabs"), options = {
            { "toggle", "chatGeneralClean", L("«Общий» без группы, рейда и добычи", "General without party, raid and loot"),
                default = true, tooltip = L("Эти сообщения остаются во вкладках «Группа/Рейд» и «Добыча».",
                    "These messages stay in the Party/Raid and Loot tabs.") },
            { "toggle", "chatKeepChannels", L("Не терять каналы в «Общем»", "Keep channels in General"),
                default = true, tooltip = L("Канал, в котором вы состоите, но который не показывает ни одна вкладка, "
                    .. "возвращается в «Общий» (после входа, /reload и загрузочного экрана). Канал, убранный вами "
                    .. "в настройках вкладки «Общий», не возвращается.",
                    "A channel you are in that no tab shows goes back to General (after login, /reload and loading "
                    .. "screens). A channel you untick in the General tab settings stays out.") },
            { "toggle", "chatGroupWindow", L("Группа/Рейд", "Party/Raid"), default = true },
            { "toggle", "chatGuildWindow", L("Гильдия", "Guild"), default = true },
            { "toggle", "chatLootWindow", L("Добыча", "Loot"), default = true },
            { "toggle", "chatLootRollsOnly", L("Во вкладке «Добыча» только броски", "Loot tab shows rolls only"),
                default = false, depends = "chatLootWindow" },
            { "toggle", "chatLootMoney", L("Золото с добычи, если сервер о нём не пишет", "Looted money when the server is silent"),
                default = true, depends = "chatLootWindow",
                tooltip = L("Аддон сам пишет во вкладку «Добыча», сколько денег пришло при открытом окне добычи.",
                    "The addon writes the money gained with the loot window open to the Loot tab.") },
        } },
    },
})

ui.RegisterOptions("loot", {
    title = L("Окно добычи", "Loot window"),
    hidden = true,
    description = L("Вид окна добычи и анимация появления и исчезновения.", "Loot window look and reveal and fade animation."),
    icon = "Interface\\Icons\\INV_Misc_Bag_10_Green",
    group = "items", order = 40,
    sections = {
        { title = L("Вид", "Look"), apply = function() if ui.Loot then ui.Loot.Apply() end end, options = {
            { "toggle", "lootForeverFrame", L("Рамка окна WoW Forever", "WoW Forever window frame"), default = true,
                tooltip = L("Бронзовая рамка, каменный фон, кнопка закрытия и оправа иконок в стиле WoW Forever. Выкл. — рамка клиента.",
                    "Bronze frame, stone background, close button and icon rims in WoW Forever style. Off: the client's frame.") },
            { "toggle", "lootForeverCards", L("Карточки предметов WoW Forever", "WoW Forever item cards"), default = true,
                tooltip = L("Фон, обводка и подсветка строк добычи из текстур WoW Forever. Выкл. — карточки клиента.",
                    "Background, outline and highlight of loot rows from WoW Forever textures. Off: the client's cards.") },
            { "toggle", "lootQualityBorder", L("Обводка цветом качества", "Outline in quality colour"), default = true,
                depends = "lootForeverCards" },
        } },
        { title = L("Подтверждение", "Confirmation"), options = {
            { "toggle", "lootBindSpace", L("Пробел подтверждает «станет персональным»", "Space confirms “becomes soulbound”"),
                default = true, width = "full",
                apply = function() if ui.LootBindKey then ui.LootBindKey.Apply() end end,
                tooltip = L("Пока открыто окно «Предмет станет персональным, если вы его поднимете», Пробел нажимает «ОК». "
                    .. "На кнопке написано «Space». В бою не действует.",
                    "While the “item becomes soulbound if you pick it up” dialog is open, Space presses “OK”. The button "
                    .. "reads “Space”. Not in combat.") },
        } },
        { title = L("Анимация", "Animation"), options = {
            { "range", "lootFadeDuration", L("Длительность", "Duration"), min = 0.15, max = 1.5, step = 0.05, default = 0.3,
                suffix = L(" с", " s") },
            { "range", "lootFlyDistance", L("Дальность вылета предмета", "Item fly-out distance"), min = 0, max = 300,
                step = 5, default = 100, suffix = " px" },
        } },
    },
})

ui.RegisterOptions("chaticons", {
    title = L("Иконки в чате", "Chat icons"),
    hidden = true,
    description = L("Иконка предмета перед ссылкой в чате и в сообщениях о добыче.",
        "Item icon in front of item links in chat and loot messages."),
    icon = "Interface\\Icons\\INV_Misc_Gem_01",
    group = "social", order = 20,
    enable = "chatLootIcons",
    sections = {
        { options = {
            { "toggle", "chatLootIcons", L("Иконки предметов в чате", "Item icons in chat"), default = true,
                tooltip = L("Действует на новые сообщения.", "Applies to new messages.") },
            { "range", "chatLootIconSize", L("Размер иконки", "Icon size"), min = 10, max = 32, step = 1,
                default = 15, suffix = " px" },
        } },
    },
})

-- Chat window extras (ChatExtras.lua).
local function CE() return ui.ChatExtras end
local function applyExtras() if CE() then CE().Apply() end end
local function sounds()
    if ui.Suite and ui.Suite.SoundItems then return ui.Suite.SoundItems() end
    return { { "", L("Без звука", "None") }, { "TellMessage", L("Шёпот", "Whisper") } }
end
-- A chosen sound plays once, so it can be heard right in the settings.
local function preview(_, value)
    if CE() and type(value) == "string" and value ~= "" then CE().PlayAlert(value) end
end

ui.RegisterOptions("chatextras", {
    title = L("Удобства чата", "Chat extras"),
    description = L("Ссылки, цвет ников, смайлики, время, копирование и звуки окна чата. Действует на новые сообщения. "
        .. "/fuicopy — текст текущей вкладки, /fuichat — проверка.",
        "Links, name colours, smileys, time, copying and sounds of the chat window. Applies to new messages. "
        .. "/fuicopy shows the current tab text, /fuichat checks."),
    icon = "Interface\\Icons\\INV_Misc_Note_02",
    group = "social", order = 15,
    enable = "chatExtras",
    apply = applyExtras,
    sections = {
        { options = {
            { "toggle", "chatExtras", L("Удобства чата", "Chat extras"), default = true, width = "full",
                tooltip = L("Выключено — чат как у клиента: без времени, ссылок, смайликов и звуков ForeverUI.",
                    "Off: the client's chat, without the ForeverUI time, links, smileys and sounds.") },
        } },
        { title = L("Сообщения", "Messages"), options = {
            { "toggle", "chatTime", L("Время сообщения [ЧЧ:ММ]", "Message time [HH:MM]"), default = true,
                tooltip = L("Серое время перед строкой. Щелчок по нему — строка для копирования. Время клиента "
                    .. "на это время выключается и возвращается, когда пункт выключен.",
                    "Grey time in front of the line. Click it to copy the line. The client's own time is off "
                    .. "meanwhile and comes back when this is off.") },
            { "toggle", "chatClassNames", L("Ники в цвет класса", "Names in class colour"), default = true,
                tooltip = L("Имя отправителя во всех каналах. Класс берётся из сообщения или из кэша неймплейтов.",
                    "The sender's name in every channel. The class comes from the message or the nameplate cache.") },
            { "toggle", "chatLinks", L("Ссылки кликабельные", "Clickable links"), default = true,
                tooltip = L("Сайты, Discord, IP. Браузер из игры не открыть: щелчок копирует ссылку в буфер обмена, "
                    .. "если клиент умеет, иначе открывает окошко с выделенной ссылкой (Ctrl+C).",
                    "Sites, Discord, IP addresses. The game cannot open a browser: a click copies the link to the "
                    .. "clipboard when the client can, otherwise it shows it selected for Ctrl+C.") },
            { "toggle", "chatShortChannels", L("Короткие названия каналов", "Short channel names"), default = true,
                tooltip = L("[2. Торговля - Город] → [2. Торг], [Гильдия] → [Г].",
                    "[2. Trade - City] → [2. Trade], [Guild] → [G].") },
            { "toggle", "chatMention", L("Подсветка своего имени", "Highlight your name"), default = true,
                tooltip = L("Ваше имя в чужом сообщении выделяется жёлтым. Звук — в разделе «Звуки».",
                    "Your name in another player's message turns yellow. The sound is under Sounds.") },
        } },
        { title = L("Смайлики", "Smileys"), options = {
            { "toggle", "chatSmileys", L("Смайлики картинками", "Smileys as pictures"), default = true,
                tooltip = L(":) ) ))) :D D xD :( (( ;) :P :O :|| :/ / :'( :* <3 8-) >:( >:) ^^ o_O. Жесты: :like: (y) :dislike: (n) "
                    .. ":ok: :v: :wave: o/ \\o/ :clap: :pray: :muscle: :salute: o7 :fp: :deal: (и по-русски: :лайк: :дизлайк: "
                    .. ":ок: :мир: :привет: :браво: :спасибо: :сила: :честь: :фейспалм: :рукопожатие:). Код стоит отдельно "
                    .. "или после слова. Не трогаются «https://», «12:30», «1)» в списке и скобка, закрывающая «(».",
                    ":) ) ))) :D D xD :( (( ;) :P :O :|| :/ / :'( :* <3 8-) >:( >:) ^^ o_O. Hands: :like: (y) :dislike: (n) :ok: "
                    .. ":v: :wave: o/ \\o/ :clap: :pray: :muscle: :salute: o7 :fp: :deal:. A code stands alone or "
                    .. "after a word. \"https://\", \"12:30\", \"1)\" of a list and a bracket closing \"(\" are left alone.") },
            { "range", "chatSmileyLine", L("Размер смайлика в чате", "Smiley size in the chat"),
                min = 0, max = 40, step = 1, default = 20, suffix = " px", depends = "chatSmileys",
                tooltip = L("0 — по высоте текста. Смайлик крупнее текста делает свою строку выше: время и ник этой "
                    .. "строки могут заходить на строку выше.",
                    "0: the text height. A smiley taller than the text makes its line taller: the time and name of "
                    .. "that line can ride over the line above.") },
            { "toggle", "chatSmileyBubbles", L("Смайлики в облачках над плашками", "Smileys in bubbles above plates"),
                default = true, depends = "chatSmileys" },
            { "range", "chatSmileySize", L("Размер смайлика в облачках", "Smiley size in bubbles"), min = 0, max = 48,
                step = 1, default = 28, suffix = " px", depends = "chatSmileyBubbles",
                tooltip = L("0 — по высоте текста. Размер в чате — «Размер смайлика в чате».",
                    "0: the text height. The chat size is \"Smiley size in the chat\".") },
            { "toggle", "chatSmileyPicker", L("Кнопка выбора смайликов", "Smiley picker button"), default = true,
                depends = "chatSmileys", tooltip = L("Отдельная кнопка-смайлик под стрелкой в конец чата, слева от "
                    .. "поля ввода (можно перенести в режиме редактирования). Щелчок по смайлику в панели ставит его "
                    .. "код в строку ввода.",
                    "A standalone smiley button under the scroll-to-bottom arrow, left of the input box (movable in "
                    .. "Edit Mode). A click on a smiley in the panel types its code into the input line.") },
        } },
        { title = L("Копирование и ввод", "Copying and input"), options = {
            { "toggle", "chatCopyButton", L("Кнопка копирования в углу чата", "Copy button in the chat corner"),
                default = true, tooltip = L("Видна при наведении на окно чата. Ещё пункт «Скопировать текст» "
                    .. "в меню вкладки (ПКМ) и команда /fuicopy.", "Shown while the mouse is over the chat. "
                    .. "Also \"Copy text\" in the tab menu (right click) and /fuicopy.") },
            { "toggle", "chatInputArrows", L("История ввода стрелками", "Input history on the arrow keys"),
                default = true, tooltip = L("Вверх и вниз в поле ввода листают отправленные сообщения без Alt.",
                    "Up and down in the input box browse the sent messages without Alt.") },
            { "toggle", "chatHistory", L("История чата после /reload", "Chat history after /reload"), default = true,
                tooltip = L("Последние сообщения вкладок возвращаются после /reload и входа, приглушённо. "
                    .. "Хранятся по персонажу на этом компьютере.", "The last messages of the tabs come back "
                    .. "after /reload and login, dimmed. Kept per character on this computer.") },
            { "range", "chatHistoryLines", L("Строк на вкладку", "Lines per tab"), min = 10, max = 200, step = 10,
                default = 50, depends = "chatHistory" },
        } },
        { title = L("Звуки", "Sounds"), options = {
            { "select", "chatSoundWhisper", L("Шёпот", "Whisper"), default = "TellMessage", values = sounds,
                apply = preview, tooltip = L("Играет всегда, и в бою. Звук клиента на шёпот при этом не играет.",
                    "Always plays, in combat too. The client's whisper sound is muted meanwhile.") },
            { "select", "chatSoundParty", L("Группа", "Party"), default = "MapPing", values = sounds, apply = preview,
                tooltip = L("Не в бою, не чаще раза в 3 с.", "Out of combat, at most once in 3 s.") },
            { "select", "chatSoundRaid", L("Рейд", "Raid"), default = "MapPing", values = sounds, apply = preview,
                tooltip = L("Не в бою, не чаще раза в 3 с.", "Out of combat, at most once in 3 s.") },
            { "select", "chatSoundMention", L("Ваше имя в чате", "Your name in chat"), default = "igQuestListComplete",
                values = sounds, apply = preview, depends = "chatMention",
                tooltip = L("Не в бою. Вместо звука группы или рейда, если в сообщении ваше имя.",
                    "Out of combat. Instead of the party or raid sound when the message has your name.") },
            { "toggle", "chatFlashWhisper", L("Мигать значком игры при шёпоте", "Flash the game icon on a whisper"),
                default = true, hidden = function() return not (CE() and CE().CanFlash()) end,
                tooltip = L("Значок на панели задач Windows мигает, если игра не в фокусе.",
                    "The Windows taskbar icon flashes while the game is not focused.") },
        } },
    },
})
