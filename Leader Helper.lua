script_name("Leader Helper")
script_author("Pascal Jeans")

local imgui = require 'mimgui'
local ffi = require 'ffi'
local ini = require 'inicfg'
local encoding = require 'encoding'
local lfs = require 'lfs'
local sampev = require 'samp.events'

local SCRIPT_VERSION = "1.0.0"
local UPDATE_URL_SCRIPT = "https://raw.githubusercontent.com/pascaljeans/Leader-Helper/refs/heads/main/Leader%20Helper.lua"

local updateAvailable    = ffi.new('bool[1]', false)
local updateRemoteVer    = ""
local updateContent      = ""

lastUpdateVersion = nil 
encoding.default = 'CP1251'
local u8 = encoding.UTF8

local SCRIPT_PATH = thisScript().path
local TEMP_SCRIPT = os.getenv("TEMP") .. "\\lh_update.tmp"

local function readFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function fileExists(path)
    local f = io.open(path, "r")
    if f then f:close(); return true end
    return false
end

local function versionNewer(remote, local_)
    local function parse(v)
        local t = {}
        for n in tostring(v):gmatch("%d+") do t[#t+1] = tonumber(n) end
        return t
    end
    local r, l = parse(remote), parse(local_)
    for i = 1, math.max(#r, #l) do
        local a, b = r[i] or 0, l[i] or 0
        if a > b then return true end
        if a < b then return false end
    end
    return false
end

local function checkUpdate()
    if fileExists(TEMP_SCRIPT) then os.remove(TEMP_SCRIPT) end

    downloadUrlToFile(UPDATE_URL_SCRIPT, TEMP_SCRIPT)
    wait(3000)

    if not fileExists(TEMP_SCRIPT) then
        return false, "Не удалось скачать скрипт"
    end

    local content = readFile(TEMP_SCRIPT)
    if not content or #content < 100 then
        os.remove(TEMP_SCRIPT)
        return false, "Скачанный файл повреждён"
    end

    local remoteVer = content:match('local%s+SCRIPT_VERSION%s*=%s*"([%d%.]+)"')
    if not remoteVer then
        os.remove(TEMP_SCRIPT)
        return false, "В скачанном файле нет SCRIPT_VERSION"
    end

    if not versionNewer(remoteVer, SCRIPT_VERSION) then
        os.remove(TEMP_SCRIPT)
        return false, nil
    end

    updateRemoteVer = remoteVer
    updateContent = content
    updateAvailable[0] = true

    return true, remoteVer
end

local function applyUpdate()
    if not updateContent or #updateContent < 100 then return end
    
    updateAvailable[0] = false

    os.remove(SCRIPT_PATH)
    local ok = os.rename(TEMP_SCRIPT, SCRIPT_PATH)
    if not ok then
        local f = io.open(SCRIPT_PATH, "w")
        if f then f:write(updateContent); f:close(); ok = true end
        if ok then os.remove(TEMP_SCRIPT) end
    end

    if ok then
        sampAddChatMessage(u8:decode("{6495ED}[Leader Helper] {00FF7F}Обновлено до версии " .. updateRemoteVer .. "!"), -1)
        
        lua_thread.create(function()
            wait(1000) 
            thisScript():reload()
        end)
    else
        sampAddChatMessage(u8:decode("{FF4444}[Leader Helper] Не удалось заменить файл скрипта"), -1)
    end
end

ffi.cdef[[
    typedef struct _SYSTEMTIME {
        unsigned short wYear;
        unsigned short wMonth;
        unsigned short wDayOfWeek;
        unsigned short wDay;
        unsigned short wHour;
        unsigned short wMinute;
        unsigned short wSecond;
        unsigned short wMilliseconds;
    } SYSTEMTIME;

    void GetLocalTime(SYSTEMTIME* lpSystemTime);
    int CreateDirectoryW(const wchar_t* lpPathName, void* lpSecurityAttributes);
    int MoveFileW(const wchar_t* lpExistingFileName, const wchar_t* lpNewFileName);
    int MultiByteToWideChar(unsigned int CodePage, unsigned long dwFlags, const char* lpMultiByteStr, int cbMultiByte, wchar_t* lpWideCharStr, int cchWideChar);
    int WideCharToMultiByte(unsigned int CodePage, unsigned long dwFlags, const wchar_t* lpWideCharStr, int cchWideChar, char* lpMultiByteStr, int cbMultiByte, const char* lpDefaultChar, int* lpUsedDefaultChar);
    unsigned int GetLastError(void);
]]

local function getWinTime()
    local st = ffi.new("SYSTEMTIME")
    ffi.C.GetLocalTime(st)
    return {
        year = tonumber(st.wYear),
        month = tonumber(st.wMonth),
        day = tonumber(st.wDay),
        wday = tonumber(st.wDayOfWeek) + 1,
        hour = tonumber(st.wHour),
        min = tonumber(st.wMinute),
        sec = tonumber(st.wSecond)
    }
end

local function getFormattedDate()
    local t = getWinTime()
    return string.format("%04d-%02d-%02d %02d:%02d", t.year, t.month, t.day, t.hour, t.min)
end

local function utf8ToAnsi(s)
    local str = tostring(s or "")
    if #str == 0 then return "" end
    local wlen = ffi.C.MultiByteToWideChar(65001, 0, str, #str, nil, 0)
    if wlen <= 0 then return str end
    local wbuf = ffi.new("wchar_t[?]", wlen + 1)
    ffi.C.MultiByteToWideChar(65001, 0, str, #str, wbuf, wlen)
    local alen = ffi.C.WideCharToMultiByte(1251, 0, wbuf, wlen, nil, 0, nil, nil)
    if alen <= 0 then return str end
    local abuf = ffi.new("char[?]", alen + 1)
    ffi.C.WideCharToMultiByte(1251, 0, wbuf, wlen, abuf, alen, nil, nil)
    local out = ffi.string(abuf, alen)
    wbuf = nil; abuf = nil
    return out
end

local function ansiToUtf8(s)
    local str = tostring(s or "")
    if #str == 0 then return "" end
    local wlen = ffi.C.MultiByteToWideChar(1251, 0, str, #str, nil, 0)
    if wlen <= 0 then return str end
    local wbuf = ffi.new("wchar_t[?]", wlen + 1)
    ffi.C.MultiByteToWideChar(1251, 0, str, #str, wbuf, wlen)
    local ulen = ffi.C.WideCharToMultiByte(65001, 0, wbuf, wlen, nil, 0, nil, nil)
    if ulen <= 0 then return str end
    local ubuf = ffi.new("char[?]", ulen + 1)
    ffi.C.WideCharToMultiByte(65001, 0, wbuf, wlen, ubuf, ulen, nil, nil)
    local out = ffi.string(ubuf, ulen)
    wbuf = nil; ubuf = nil
    return out
end

local function toWide(ansiStr)
    local s = tostring(ansiStr or "")
    local len = #s
    if len == 0 then return nil end
    local wlen = ffi.C.MultiByteToWideChar(1251, 0, s, len, nil, 0)
    if wlen <= 0 then return nil end
    local wbuf = ffi.new("wchar_t[?]", wlen + 1)
    local r = ffi.C.MultiByteToWideChar(1251, 0, s, len, wbuf, wlen)
    if r <= 0 then return nil end
    return wbuf
end

local CONFIG_FILE = "LeaderHelper.ini"
local EXPORT_SEP  = "~|~"

                                                              
                                                                         
local function repairIniFile()
    local scriptDir = SCRIPT_PATH:match("^(.*)[/\\][^/\\]+$")
    if not scriptDir then return end
    local path = scriptDir .. "\\config\\" .. CONFIG_FILE
    local f = io.open(path, "rb")
    if not f then return end
    local raw = f:read("*a") or ""
    f:close()
    local out, previous = {}, nil
    for line in (raw .. "\n"):gmatch("(.-)\r?\n") do
        local trimmed = line:match("^%s*(.-)%s*$") or line
        if trimmed == "" or trimmed:match("^%[.*%]$") or trimmed:match("^[;#]") or trimmed:find("=", 1, true) then
            out[#out + 1] = line
            if trimmed ~= "" and not trimmed:match("^%[.*%]$") and not trimmed:match("^[;#]") and trimmed:find("=", 1, true) then
                previous = #out
            else
                previous = nil
            end
        elseif previous then
            out[previous] = out[previous] .. "\\n" .. trimmed
        else
                                                                            
        end
    end
    local repaired = table.concat(out, "\r\n") .. "\r\n"
    if repaired ~= raw then
        local wf = io.open(path, "wb")
        if wf then wf:write(repaired); wf:close() end
    end
end
repairIniFile()

local function encodeForIni(text)
    if text == nil then return "" end
    local s = tostring(text)
    s = s:gsub("\\", "\\\\")
    s = s:gsub("\r\n", "\\n")
    s = s:gsub("\n", "\\n")
    s = s:gsub("\r", "")
    return s
end

local function decodeFromIni(text)
    if text == nil then return "" end
    local s = tostring(text)
    local out, i, len = {}, 1, #s
    while i <= len do
        local c = s:sub(i, i)
        if c == "\\" and i < len then
            local nc = s:sub(i + 1, i + 1)
            if nc == "n" then out[#out + 1] = "\n"; i = i + 2
            elseif nc == "\\" then out[#out + 1] = "\\"; i = i + 2
            else out[#out + 1] = c; i = i + 1 end
        else out[#out + 1] = c; i = i + 1 end
    end
    return table.concat(out)
end

local function trim(s)
    s = tostring(s or "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function getCommands(text)
    local r = {}
    local s = tostring(text or ""):gsub("\r", "") .. "\n"
    local pos = 1
    while true do
        local nl = s:find("\n", pos, true)
        if not nl then break end
        local line = trim(s:sub(pos, nl - 1))
        if line ~= "" then r[#r + 1] = line end
        pos = nl + 1
    end
    return r
end

local function validTime(h, m, s)
    return h and m and s and h >= 0 and h <= 23 and m >= 0 and m <= 59
        and s >= 0 and s <= 59 and h == math.floor(h)
        and m == math.floor(m) and s == math.floor(s)
end

local function validNumber(v, mn, mx)
    local n = tonumber(v)
    return n and n >= mn and n <= mx
end

local function isEnabled(v)
    return v == true or v == "true" or v == "1"
end

local function settingsValid(p)
    if type(p) ~= "table" then return false end
    local rawCmds = p.commands
    if type(rawCmds) ~= "string" then return false end
    local ct = decodeFromIni(rawCmds)
    return #getCommands(ct) > 0
        and (not isEnabled(p.useSchedule) or validTime(tonumber(p.hour), tonumber(p.min), tonumber(p.sec)))
        and validNumber(p.delay, 0, 3600) and validNumber(p.timeAfter, 1, 10000)
        and validNumber(p.screenshotAfter, 1, 10000) and validNumber(p.screenshotDelay, 100, 3600)
end

local function notify(kind, msg)
    local p = "{6495ED}[Leader Helper] "
    if kind == "success" then p = p .. "{00FF7F}:true: {FFFFFF}"
    elseif kind == "error" then p = p .. "{FF4444}:no_entry: {FFFFFF}"
    elseif kind == "info" then p = p .. "{FFD700}:u1f4a0: {FFFFFF}" end
    sampAddChatMessage(u8:decode(p .. msg), -1)
end

local DEFAULT_PROFILE_TEMPLATE = {
    name            = "Новый профиль",
    commands        = "",
    hour            = "12",
    min             = "00",
    sec             = "00",
    useSchedule     = "false",
    delay           = "3",
    useTime         = "true",
    timeAfter       = "3",
    useScreenshot   = "true",
    screenshotAfter = "3",
    screenshotDelay = "100",
    screenshotFolder = "Собеседование",
    triggerCommand  = "",
    triggerArgs     = "",
    enabled         = "false",
    use_count       = "0",
    last_used       = "",
    created         = ""
}

local function defaultProfile(name)
    local p = {}
    for k, v in pairs(DEFAULT_PROFILE_TEMPLATE) do
        p[k] = v
    end
    p.name = name or "Новый профиль"
    p.created = "" 
    return p
end

local cfg = ini.load({
    profiles = { count = "1", selected = "1" },
    profile1 = defaultProfile("Основной")
}, CONFIG_FILE)

if not cfg.profiles then cfg.profiles = { count = "1", selected = "1" } end
cfg.profiles.count    = tonumber(cfg.profiles.count) or 1
cfg.profiles.selected = tonumber(cfg.profiles.selected) or 1

if cfg.timer and cfg.timer.commands ~= nil then
    local old = cfg.timer
    local first = cfg.profile1 or defaultProfile("Основной")
    local def = defaultProfile("Основной")
    for k, v in pairs(def) do
        if old[k] ~= nil then first[k] = tostring(old[k])
        elseif first[k] == nil then first[k] = v end
    end
    first.name = first.name or "Основной"
    cfg.profile1 = first; cfg.timer = nil
    ini.save(cfg, CONFIG_FILE)
end

local function getProfile(index)
    local key = "profile" .. tostring(index)
    if not cfg[key] then 
        cfg[key] = defaultProfile("Профиль " .. tostring(index)) 
    end
    local p = cfg[key]
    for f, dv in pairs(DEFAULT_PROFILE_TEMPLATE) do
        if p[f] == nil then 
            p[f] = dv 
        else 
            p[f] = tostring(p[f]) 
        end
    end
    return p
end

local selectedProfile = cfg.profiles.selected
local activeCfg = getProfile(selectedProfile)

cfg.customActions = cfg.customActions or { count = "0" }
cfg.customActions.count = tonumber(cfg.customActions.count) or 0

local function getCustomAction(index)
    local key = "customAction" .. tostring(index)
    if not cfg[key] then
        cfg[key] = {
            name = "Моё действие",
            rp = "/me выполнил действие",
            command = "/example {id}"
        }
    end
    return cfg[key]
end

for i = 1, cfg.customActions.count do
    getCustomAction(i)
end

-- Новый формат: самостоятельные бинды вместо профилей.
cfg.binds = cfg.binds or { count = "0" }
cfg.binds.count = tonumber(cfg.binds.count) or 0
if cfg.binds.count == 0 then
    for i = 1, (tonumber(cfg.profiles and cfg.profiles.count) or 0) do
        local old = cfg["profile" .. tostring(i)]
        if old and trim(tostring(old.triggerCommand or "")) ~= "" then
            cfg.binds.count = cfg.binds.count + 1
            cfg["bind" .. tostring(cfg.binds.count)] = {
                name = tostring(old.name or ("Бинд " .. cfg.binds.count)),
                triggerCommand = tostring(old.triggerCommand or ""),
                triggerArgs = tostring(old.triggerArgs or ""),
                commands = tostring(old.commands or ""),
                delay = tostring(old.delay or "3"),
                useTime = tostring(old.useTime or "false"),
                timeAfter = tostring(old.timeAfter or "3"),
                useScreenshot = tostring(old.useScreenshot or "false"),
                screenshotAfter = tostring(old.screenshotAfter or "3"),
                screenshotDelay = tostring(old.screenshotDelay or "100"),
                screenshotFolder = tostring(old.screenshotFolder or "Собеседование"),
                use_count = tostring(old.use_count or "0")
            }
        end
    end
end

local function getBind(index)
    return cfg["bind" .. tostring(index)]
end

                                         
cfg.general = cfg.general or {}
local FACTIONS = {
    {"Правительство", "[Пра-во]"}, {"ФБР", "[ФБР]"},
    {"Тюрьма строгого режима ЛВ", "[ТСР]"}, {"Полиция ЛС", "[ЛСПД]"},
    {"Полиция СФ", "[СФПД]"}, {"Полиция ЛВ", "[ЛВПД]"},
    {"Департамент шерифа РК", "[РКШД]"}, {"Армия ЛС", "[ЛСа]"},
    {"Армия СФ", "[СФа]"}, {"Больница ЛС", "[ЛСМЦ]"},
    {"Больница СФ", "[СФМЦ]"}, {"Больница ЛВ", "[ЛВМЦ]"},
    {"Больница Джефферсона", "[ДФМЦ]"}, {"Пожарный Департамент", "[ФД]"},
    {"Радиоцентр ЛС", "[СМИ ЛС]"}, {"Радиоцентр СФ", "[СМИ СФ]"},
    {"Радиоцентр ЛВ", "[СМИ ЛВ]"}, {"Гос. центр лицензирования", "[ГЦЛ]"},
    {"Страховая компания", "[СтК]"}
}
local factionNames, factionTags = {}, {}
local factionOrganizations = {
    "Правительстве штата",
    "Федеральном бюро расследований",
    "Тюрьме строгого режима Лас-Вентураса",
    "Полиции г. Лос-Сантос",
    "Полиции г. Сан-Фиерро",
    "Полиции г. Лас-Вентурас",
    "Департаменте шерифа Ред-Каунти",
    "Армии г. Лос-Сантос",
    "Армии г. Сан-Фиерро",
    "Больнице г. Лос-Сантос",
    "Больнице г. Сан-Фиерро",
    "Больнице г. Лас-Вентурас",
    "Больнице Джефферсона",
    "Пожарном департаменте",
    "Радиоцентре г. Лос-Сантос",
    "Радиоцентре г. Сан-Фиерро",
    "Радиоцентре г. Лас-Вентурас",
    "Государственном центре лицензирования",
    "Страховой компании"
}
for i, f in ipairs(FACTIONS) do factionNames[i], factionTags[i] = f[1], f[2] end
cfg.general.faction = tonumber(cfg.general.faction)
cfg.general.tag = cfg.general.faction and (factionTags[cfg.general.faction] or "") or ""
cfg.general.autoStats = "false"
                                                                     
                                                   
cfg.general.setupComplete = cfg.general.setupComplete == "true" and "true" or "false"
cfg.interview = cfg.interview or {}
cfg.interview.minute = tonumber(cfg.interview.minute) or 0
cfg.interview.hour = tonumber(cfg.interview.hour) or 12
cfg.interview.booked = cfg.interview.booked or "false"
cfg.interview.enabled = "false"
cfg.interview.delay = 1000
cfg.interview.useTime = cfg.interview.useTime == nil and "true" or tostring(cfg.interview.useTime)
cfg.interview.text = cfg.interview.text or table.concat({
    "/d {tag} - [Всем]: Занимаю государственную волну, просьба не перебивать!",
    "/gov {tag}: Доброго времени суток, уважаемые жители нашего штата!",
    "/gov {tag}: Сейчас проходит собеседование в {organization}",
    "/gov {tag}: Для вступления вам нужно иметь полный пакет документов и приехать к нам в холл.",
    "/d {tag} - [Всем]: Освобождаю государственную волну, спасибо что не перебивали."
}, "\n")
                                                                 
                                                                             
if tostring(cfg.interview.text):find("[\r\n]") then
    cfg.interview.text = encodeForIni(cfg.interview.text)
end
local interviewBuffer = ffi.new("char[4096]")
local detectedNick = tostring(cfg.general.characterNick or "Не определён")
local detectedFaction = cfg.general.faction and (factionNames[cfg.general.faction] or "Не определена") or "Не выбрана"
local detectedStatsText = cfg.general.statsText and decodeFromIni(tostring(cfg.general.statsText)) or "Статистика ещё не загружена."
local detectedFactionIndex = nil
local interviewRunning = false
local lastInterviewKey = nil
local interviewBookedKey = nil
local showBinderTimeOptions = false
local showUiCustomization = false
local statsCapture = false
local statsLines = {}
local statsRequestPending = false
local statsRequestActive = false
local statsRequestStarted = 0
local statsSetupFlow = false
local setupStatus = "Нужно определить фракцию персонажа."
                                                                                        
local showMenu
local setupOpen = ffi.new("bool[1]", false)
local factionNoticeOpen = ffi.new("bool[1]", false)
local interviewStatus = "Ожидание"
local function saveGeneral()
    cfg.general.tag = cfg.general.faction and (factionTags[cfg.general.faction] or "") or ""
    cfg.interview.minute = tonumber(cfg.interview.minute) or 0
    cfg.interview.hour = tonumber(cfg.interview.hour) or 12
    cfg.interview.delay = 1000
    cfg.interview.text = encodeForIni(ffi.string(interviewBuffer))
    cfg.general.statsText = encodeForIni(detectedStatsText)
    cfg.general.characterNick = detectedNick
    ini.save(cfg, CONFIG_FILE)
end
local function utf8Lower(value)
    local result = tostring(value or "")
    local pairsMap = {
        {"А","а"},{"Б","б"},{"В","в"},{"Г","г"},{"Д","д"},{"Е","е"},{"Ё","ё"},
        {"Ж","ж"},{"З","з"},{"И","и"},{"Й","й"},{"К","к"},{"Л","л"},{"М","м"},
        {"Н","н"},{"О","о"},{"П","п"},{"Р","р"},{"С","с"},{"Т","т"},{"У","у"},
        {"Ф","ф"},{"Х","х"},{"Ц","ц"},{"Ч","ч"},{"Ш","ш"},{"Щ","щ"},{"Ъ","ъ"},
        {"Ы","ы"},{"Ь","ь"},{"Э","э"},{"Ю","ю"},{"Я","я"}
    }
    for _, pair in ipairs(pairsMap) do
        result = result:gsub(pair[1], pair[2])
    end
    return result:lower()
end

local function factionFromStats(text)
    local raw = tostring(text or "")
    local converted = ansiToUtf8(raw)
    local source = converted:gsub("{%x%x%x%x%x%x}", ""):gsub("\r", "")
    local organizationLine = source:match("[^\r\n]*[Оо]рганизация:[^\r\n]*")
    local organization = organizationLine and organizationLine:match("%[([^%]]+)%]")
    if not organization and organizationLine then
        organization = organizationLine:match("[Оо]рганизация:%s*(.-)%s*$")
    end
    if not organization then return nil end
    organization = trim(organization)
    local org = utf8Lower(organization)
    local exact = {
        ["правительство"] = 1, ["правительство ls"] = 1, ["правительство лс"] = 1,
        ["фбр"] = 2, ["fbi"] = 2,
        ["тюрьма строгого режима lv"] = 3, ["тюрьма строгого режима лв"] = 3,
        ["полиция лс"] = 4, ["полиция ls"] = 4,
        ["полиция сф"] = 5, ["полиция sf"] = 5,
        ["полиция лв"] = 6, ["полиция lv"] = 6,
        ["областная полиция"] = 7, ["департамент шерифа рк"] = 7,
        ["армия лс"] = 8, ["армия ls"] = 8,
        ["армия сф"] = 9, ["армия sf"] = 9,
        ["больница лс"] = 10, ["больница ls"] = 10,
        ["больница сф"] = 11, ["больница sf"] = 11,
        ["больница лв"] = 12, ["больница lv"] = 12,
        ["больница jefferson"] = 13, ["больница джефферсон"] = 13,
        ["пожарный департамент"] = 14,
        ["tv студия"] = 15, ["tv студия лс"] = 15, ["tv студия ls"] = 15,
        ["tv студия сф"] = 16, ["tv студия sf"] = 16,
        ["tv студия лв"] = 17, ["tv студия lv"] = 17,
        ["центр лицензирования"] = 18, ["гос. центр лицензирования"] = 18,
        ["страховая компания"] = 19
    }
    local idx = exact[org]
    if idx then return idx, factionNames[idx], organization end
    return nil, nil, organization
end
local function requestStats()
                                                       
                                                                       
    if statsRequestPending or statsRequestActive then return end
    statsRequestPending = true
end

local function finishStatsRequest()
    statsCapture = false
    statsRequestActive = false

    local all = table.concat(statsLines, "\n")
    detectedStatsText = ansiToUtf8(all):gsub("{%x%x%x%x%x%x}", "")
    local idx, name = factionFromStats(all)
    if idx then
        detectedFactionIndex, detectedFaction = idx, name
        cfg.general.faction = idx
        cfg.general.tag = factionTags[idx] or ""
        cfg.general.setupComplete = "true"
        setupStatus = "Фракция определена: " .. name
        notify("success", "Фракция определена: " .. name .. " " .. factionTags[idx])
        if statsSetupFlow then
            setupOpen[0] = false
            showMenu[0] = true
        end
    else
        setupStatus = "Не удалось получить текст статистики."
        notify("info", "Не удалось прочитать фракцию из /stats.")
    end
    statsSetupFlow = false
    -- Окно первичной проверки закрывается после завершения чтения /stats,
    -- независимо от того, удалось ли распознать фракцию.
    factionNoticeOpen[0] = false

    local statsUtf8 = ansiToUtf8(all):gsub("{%x%x%x%x%x%x}", "")
    local statsName = statsUtf8:match("[Ии]мя:%s*%[?([%w_]+)")
    if statsName and statsName ~= "" and cfg.general.nickManual ~= "true" then detectedNick = statsName end
    cfg.general.statsText = encodeForIni(detectedStatsText)
    cfg.general.characterNick = detectedNick
    ini.save(cfg, CONFIG_FILE)
end
local takeScreenshot

local function startInterview()
    if not cfg.general.faction or not factionTags[tonumber(cfg.general.faction)] then
        notify("error", "Сначала выбери фракцию в главном меню. Собеседование не отправлено.")
        return
    end
    if interviewRunning then notify("error", "Собеседование уже выполняется!"); return end
    local lines = getCommands(ffi.string(interviewBuffer))
    if #lines == 0 then notify("error", "Добавь сообщения собеседования!"); return end
    local tag = cfg.general.tag or ""
    local factionIndex = tonumber(cfg.general.faction) or 0
    local org = factionOrganizations[factionIndex] or "нашей организации"
    interviewRunning = true
    interviewStatus = "Отправка сообщений..."
    lua_thread.create(function()
        local ok, err = pcall(function()
            for i, line in ipairs(lines) do
                line = line:gsub("{tag}", tag):gsub("{organization}", org):gsub("{nick}", detectedNick)
                sampSendChat(u8:decode(line))
                if i < #lines then wait(1000) end
            end
            if isEnabled(cfg.interview.useTime) then
                wait(300)
                sampSendChat("/time")
                wait(500)
                takeScreenshot("Собеседование")
            end
        end)
        interviewRunning = false
        interviewStatus = ok and "Завершено" or ("Ошибка: " .. tostring(err))
        if ok then
            notify("success", "Собеседование отправлено.")
            cfg.interview.booked = "false"
            cfg.interview.bookedAt = ""
            ini.save(cfg, CONFIG_FILE)
        else notify("error", interviewStatus) end
    end)
end


local pendingInviteEvidence = false
local radialOpen = ffi.new("bool[1]", false)
local radialPlayerId = 0
local radialMode = "menu"
local radialAction = nil
local radialBusy = false
local radialCustomIndex = 0

local radialReason = ffi.new("char[256]")
local radialRank = ffi.new("char[16]")
local radialDuration = ffi.new("char[32]")

local customName = ffi.new("char[128]")
local customRp = ffi.new("char[1024]")
local customCommand = ffi.new("char[512]")

local function radialNotify(message)
    sampAddChatMessage(
        u8:decode("{6495ED}[Leader Helper] {FFFFFF}" .. message),
        -1
    )
end

local function sendRadialChat(text)
    sampSendChat(u8:decode(text))
end

local function replaceActionValues(text, values)
    text = tostring(text or "")
    for key, value in pairs(values) do
        text = text:gsub("{" .. key .. "}", function()
            return tostring(value or "")
        end)
    end
    return text
end

local function getRadialValues()
    return {
        id = tostring(radialPlayerId),
        reason = trim(ffi.string(radialReason)),
        rank = trim(ffi.string(radialRank)),
        time = trim(ffi.string(radialDuration))
    }
end

local function closeRadial()
    radialOpen[0] = false
    radialMode = "menu"
    radialAction = nil
    radialCustomIndex = 0
end


local function runRadialAction(rpLines, command, values, evidenceMode)
    if radialBusy then
        radialNotify("Дождись завершения предыдущего действия!")
        return
    end

    if not command or trim(command) == "" then
        radialNotify("Команда не указана!")
        return
    end

    local finalCommand = replaceActionValues(command, values)
    local lines = getCommands(rpLines)

    if #lines == 0 then
        radialNotify("Добавь RP-отыгровку!")
        return
    end

    radialBusy = true
    closeRadial()

    lua_thread.create(function()
        local ok, err = pcall(function()
        end)
        local success, err = true, nil

        for _, line in ipairs(lines) do
            local okSend, e = pcall(function()
                sendRadialChat(replaceActionValues(line, values))
            end)
            if not okSend then success = false; err = e; break end
            wait(1000)
        end

        if success then
            if evidenceMode == "invite" then
                pendingInviteEvidence = true
            end

            local okSend, e = pcall(function()
                sendRadialChat(finalCommand)
            end)
            if not okSend then success = false; err = e end
            wait(1000)

            if success and evidenceMode == "after" then
                local okTime, e2 = pcall(function() sampSendChat("/time") end)
                if not okTime then success = false; err = e2 end
                wait(500)
                takeScreenshot("Инвайты")
            end
        end

        radialBusy = false
        if not success then
            radialNotify("Ошибка действия: " .. tostring(err))
        end
    end)
end


local function openRadialAction(action)
    if radialBusy then
        radialNotify("Подожди завершения предыдущего действия!")
        return
    end

    radialAction = action
    radialMode = "form"

    ffi.fill(radialReason, ffi.sizeof(radialReason))
    ffi.fill(radialRank, ffi.sizeof(radialRank))
    ffi.fill(radialDuration, ffi.sizeof(radialDuration))
end

local function saveCustomRadialAction()
    local name = trim(ffi.string(customName))
    local rp = trim(ffi.string(customRp))
    local command = trim(ffi.string(customCommand))

    if name == "" or rp == "" or command == "" then
        radialNotify("Заполни название, RP-отыгровку и команду!")
        return
    end

    local count = cfg.customActions.count + 1
    cfg.customActions.count = count

    cfg["customAction" .. count] = {
        name = name,
        rp = encodeForIni(rp),
        command = encodeForIni(command)
    }

    ini.save(cfg, CONFIG_FILE)

    ffi.fill(customName, ffi.sizeof(customName))
    ffi.fill(customRp, ffi.sizeof(customRp))
    ffi.fill(customCommand, ffi.sizeof(customCommand))

    radialMode = "menu"
    radialNotify("Добавлено действие: " .. name)
end


local function confirmRadialAction()
    local values = getRadialValues()
    local id = values.id
    local reason = values.reason
    local rank = values.rank
    local duration = values.time

    if radialAction == "invite" then
        runRadialAction(
            "/me достал документы и подготовил заявление о вступлении в организацию.\n" ..
            "/do Документы готовы к оформлению.",
            "/invite " .. id,
            values,
            "invite"
        )

    elseif radialAction == "rank" then
        if not validNumber(rank, 1, 100) then
            radialNotify("Укажи корректный номер ранга!")
            return
        end

        runRadialAction(
            "/me открыл личное дело сотрудника и внёс изменения в документы\n" ..
            "/do Изменения в личном деле сотрудника внесены.",
            "/giverank " .. id .. " " .. rank,
            values,
            "after"
        )

    elseif radialAction == "fwarn" then
        if reason == "" then
            radialNotify("Укажи причину выговора!")
            return
        end

        runRadialAction(
            "/me открыл дисциплинарное дело сотрудника\n" ..
            "/do Дисциплинарное дело открыто.\n" ..
            "/me внёс информацию о нарушении в документы.",
            "/fwarn " .. id .. " " .. reason,
            values,
            "after"
        )

    elseif radialAction == "uninvite" then
        if reason == "" then
            radialNotify("Укажи причину увольнения!")
            return
        end

        runRadialAction(
            "/me открыл личное дело сотрудника.\n" ..
            "/do Личное дело сотрудника открыто.\n" ..
            "/me подготовил документы об увольнении.",
            "/uninvite " .. id .. " " .. reason,
            values,
            "after"
        )

    elseif radialAction == "fmute" then
        if duration == "" or not validNumber(duration, 1, 100000) then
            radialNotify("Укажи корректный срок мута!")
            return
        end

        if reason == "" then
            radialNotify("Укажи причину мута!")
            return
        end

        runRadialAction(
            "/me открыл журнал дисциплины организации.\n" ..
            "/do Журнал дисциплины открыт.\n" ..
            "/me внёс запись о нарушении правил радиосвязи.",
            "/fmute " .. id .. " " .. duration .. " " .. reason,
            values,
            "after"
        )

    elseif radialAction == "custom" then
        local action = radialCustomIndex > 0
            and getCustomAction(radialCustomIndex)

        if not action then
            radialNotify("Пользовательское действие не найдено!")
            return
        end

        runRadialAction(
            decodeFromIni(action.rp),
            decodeFromIni(action.command),
            values
        )
    end
end

local function lerp(a, b, t) return a + (b - a) * math.min(math.max(t, 0), 1) end

local function rgba(r, g, b, a)
    return bit.bor(bit.lshift(math.floor((a or 1) * 255 + 0.5), 24),
        bit.lshift(math.floor(b * 255 + 0.5), 16),
        bit.lshift(math.floor(g * 255 + 0.5), 8),
        math.floor(r * 255 + 0.5))
end

local function hsvRgb(h, s, v)
    local i = math.floor(h * 6); local f = h * 6 - i
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    i = i % 6
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p
    elseif i == 2 then return p, v, t elseif i == 3 then return p, q, v
    elseif i == 4 then return t, p, v else return v, p, q end
end

math.randomseed(os.time())
local particles = {}
for i = 1, 25 do
    particles[i] = {
        x = math.random() * 620, y = math.random() * 800,
        vx = (math.random() - 0.5) * 0.3, vy = -0.15 - math.random() * 0.3,
        size = 1.0 + math.random() * 1.5, alpha = 0.04 + math.random() * 0.10,
        phase = math.random() * 6.28
    }
end
local tabIndicatorX = -1
local tabIndicatorW = 0
local tabIndicatorLastTime = os.clock()
local sidebarIndicatorY = -1
local sidebarIndicatorLastTime = os.clock()

showMenu                = ffi.new('bool[1]', false)
local currentTab         = 1
local sequenceRunning    = false
local lastSentKey        = nil
local profileToDelete    = 0

local bufCommands        = ffi.new('char[4096]')
local bufHour            = ffi.new('char[8]')
local bufMin             = ffi.new('char[8]')
local bufSec             = ffi.new('char[8]')
local bufDelay           = ffi.new('char[16]')
local bufTimeAfter       = ffi.new('char[16]')
local bufScreenshotAfter = ffi.new('char[16]')
local bufScreenshotDelay = ffi.new('char[16]')
local bufScreenshotFolder = ffi.new('char[128]')
local bufProfileName     = ffi.new('char[128]')
local bufCurrentProfile  = ffi.new('char[128]')
local bufRenameName      = ffi.new('char[128]')
local bufExportStr       = ffi.new('char[8192]')
local bufImportStr       = ffi.new('char[8192]')
local checkTime          = ffi.new('bool[1]', false)
local checkSchedule      = ffi.new('bool[1]', false)
local checkScreenshot    = ffi.new('bool[1]', false)

local myFont = nil

local function setBuffer(buf, val)
    ffi.fill(buf, ffi.sizeof(buf))
    local s = tostring(val or ""); local mx = ffi.sizeof(buf) - 1
    if #s > mx then s = s:sub(1, mx) end; ffi.copy(buf, s, #s)
end

local function loadBuffers()
    setBuffer(bufCommands, decodeFromIni(activeCfg.commands))
    setBuffer(bufHour, activeCfg.hour); setBuffer(bufMin, activeCfg.min)
    setBuffer(bufSec, activeCfg.sec);   setBuffer(bufDelay, activeCfg.delay)
    setBuffer(bufTimeAfter, activeCfg.timeAfter)
    setBuffer(bufScreenshotAfter, activeCfg.screenshotAfter)
    setBuffer(bufScreenshotDelay, activeCfg.screenshotDelay)
    setBuffer(bufScreenshotFolder, activeCfg.screenshotFolder or "Собеседование")
    checkTime[0] = isEnabled(activeCfg.useTime)
    checkSchedule[0] = isEnabled(activeCfg.useSchedule)
    checkScreenshot[0] = isEnabled(activeCfg.useScreenshot)
    setBuffer(bufCurrentProfile, activeCfg.name or "")
    setBuffer(bufProfileName, "")
end

loadBuffers()
setBuffer(interviewBuffer, decodeFromIni(cfg.interview.text))
                                                                                
ini.save(cfg, CONFIG_FILE)

local function storeCurrentProfile()
    activeCfg.commands        = encodeForIni(ffi.string(bufCommands))
    activeCfg.triggerCommand  = trim(tostring(activeCfg.triggerCommand or ""))
    activeCfg.triggerArgs     = tostring(activeCfg.triggerArgs or "")
    activeCfg.hour            = ffi.string(bufHour)
    activeCfg.min             = ffi.string(bufMin)
    activeCfg.sec             = ffi.string(bufSec)
    activeCfg.delay           = ffi.string(bufDelay)
    activeCfg.useTime         = tostring(checkTime[0])
    activeCfg.useSchedule     = tostring(checkSchedule[0])
    activeCfg.timeAfter       = ffi.string(bufTimeAfter)
    activeCfg.useScreenshot   = tostring(checkScreenshot[0])
    activeCfg.screenshotAfter = ffi.string(bufScreenshotAfter)
    activeCfg.screenshotDelay = ffi.string(bufScreenshotDelay)
    local sF = trim(ffi.string(bufScreenshotFolder))
    if sF == "" then sF = "Скриншоты" end
    activeCfg.screenshotFolder = sF
    cfg.profiles.selected     = selectedProfile
    ini.save(cfg, CONFIG_FILE)
end

local function selectProfile(index)
    if index < 1 or index > cfg.profiles.count or index == selectedProfile then return end
    storeCurrentProfile()
    selectedProfile = index; cfg.profiles.selected = index
    activeCfg = getProfile(index); loadBuffers()
    lastSentKey = nil; ini.save(cfg, CONFIG_FILE)
    notify("success", "Выбран: " .. tostring(activeCfg.name))
end

local function createProfile()
    local name = trim(ffi.string(bufProfileName))
    if name == "" then name = "Профиль " .. tostring(cfg.profiles.count + 1) end
    storeCurrentProfile()
    local idx = cfg.profiles.count + 1; cfg.profiles.count = idx
    cfg["profile" .. tostring(idx)] = defaultProfile(name)
    cfg["profile" .. tostring(idx)].created = getFormattedDate()
    selectedProfile = idx; cfg.profiles.selected = idx
    activeCfg = getProfile(idx); loadBuffers()
    lastSentKey = nil; ini.save(cfg, CONFIG_FILE)
    notify("success", "Создан: " .. name)
end

local function deleteProfile(index)
    if cfg.profiles.count <= 1 then
        notify("error", "Нельзя удалить последний профиль!"); return
    end
    local name = getProfile(index).name
    for i = index, cfg.profiles.count - 1 do
        cfg["profile" .. tostring(i)] = cfg["profile" .. tostring(i + 1)]
    end
    cfg["profile" .. tostring(cfg.profiles.count)] = nil
    cfg.profiles.count = cfg.profiles.count - 1
    if selectedProfile >= index and selectedProfile > 1 then
        selectedProfile = selectedProfile - 1
    end
    if selectedProfile > cfg.profiles.count then
        selectedProfile = cfg.profiles.count
    end
    cfg.profiles.selected = selectedProfile
    activeCfg = getProfile(selectedProfile); loadBuffers()
    lastSentKey = nil; ini.save(cfg, CONFIG_FILE)
    notify("success", "Удалён: " .. name)
end

local function renameProfile(index, newName)
    getProfile(index).name = newName
    if index == selectedProfile then setBuffer(bufCurrentProfile, newName) end
    ini.save(cfg, CONFIG_FILE)
    notify("success", "Переименован: " .. newName)
end

local function duplicateProfile(index)
    local src = getProfile(index)
    local idx = cfg.profiles.count + 1; cfg.profiles.count = idx
    local np = {}; for k, v in pairs(src) do np[k] = v end
    np.name = src.name .. " (копия)"
    np.use_count = "0"; np.last_used = ""
    np.created = getFormattedDate()
    cfg["profile" .. tostring(idx)] = np
    storeCurrentProfile()
    selectedProfile = idx; cfg.profiles.selected = idx
    activeCfg = getProfile(idx); loadBuffers()
    lastSentKey = nil; ini.save(cfg, CONFIG_FILE)
    notify("success", "Клонирован: " .. np.name)
end

local function swapProfiles(a, b)
    if a < 1 or a > cfg.profiles.count or b < 1 or b > cfg.profiles.count then return end
    storeCurrentProfile()
    local kA, kB = "profile" .. tostring(a), "profile" .. tostring(b)
    cfg[kA], cfg[kB] = cfg[kB], cfg[kA]
    if selectedProfile == a then selectedProfile = b
    elseif selectedProfile == b then selectedProfile = a end
    cfg.profiles.selected = selectedProfile
    activeCfg = getProfile(selectedProfile); loadBuffers()
    ini.save(cfg, CONFIG_FILE)
    notify("success", "Профили переставлены!")
end

local function toggleProfile(index)
    local p = getProfile(index)
    local was = isEnabled(p.enabled)
    p.enabled = was and "false" or "true"
    ini.save(cfg, CONFIG_FILE)
    notify(was and "info" or "success",
        (was and "Деактивирован: " or "Активирован: ") .. p.name)
end

local function exportProfileStr(index)
    local p = getProfile(index)
    return table.concat({
        "LSP", p.name or "", p.commands or "",
        p.hour or "12", p.min or "00", p.sec or "00",
        p.delay or "3", p.useTime or "true", p.timeAfter or "3",
        p.useScreenshot or "true", p.screenshotAfter or "3",
        p.screenshotDelay or "100", p.screenshotFolder or "Собеседование",
        p.triggerCommand or "", p.triggerArgs or "", p.useSchedule or "false"
    }, EXPORT_SEP)
end

local function importProfileStr(str)
    local parts = {}; local pos = 1
    while true do
        local s, e = str:find(EXPORT_SEP, pos, true)
        if not s then parts[#parts + 1] = str:sub(pos); break end
        parts[#parts + 1] = str:sub(pos, s - 1); pos = e + 1
    end
    if parts[1] ~= "LSP" or #parts < 12 then
        notify("error", "Неверный формат! Строка должна начинаться с LSP")
        return false
    end
    storeCurrentProfile()
    local np = defaultProfile(parts[2])
    np.commands = parts[3];  np.hour = parts[4]
    np.min = parts[5];      np.sec = parts[6]
    np.delay = parts[7];    np.useTime = parts[8]
    np.timeAfter = parts[9]; np.useScreenshot = parts[10]
    np.screenshotAfter = parts[11]; np.screenshotDelay = parts[12]
    if parts[13] and parts[13] ~= "" then np.screenshotFolder = parts[13] end
    np.triggerCommand = parts[14] or ""
    np.triggerArgs = parts[15] or ""
    np.useSchedule = parts[16] or "false"
    np.created = getFormattedDate()
    local idx = cfg.profiles.count + 1; cfg.profiles.count = idx
    cfg["profile" .. tostring(idx)] = np
    selectedProfile = idx; cfg.profiles.selected = idx
    activeCfg = getProfile(idx); loadBuffers()
    lastSentKey = nil; ini.save(cfg, CONFIG_FILE)
    notify("success", "Импортирован: " .. np.name)
    return true
end

cfg.ui = cfg.ui or { accent = "Синий", compact = "false" }
cfg.ui.r = tonumber(cfg.ui.r) or 0.13
cfg.ui.g = tonumber(cfg.ui.g) or 0.26
cfg.ui.b = tonumber(cfg.ui.b) or 0.46
imgui.OnInitialize(function()
    myFont = nil
    local s = imgui.GetStyle()
    s.WindowRounding = 18.0;  s.FrameRounding = 9.0
    s.ChildRounding = 16.0;   s.PopupRounding = 14.0
    s.ScrollbarRounding = 10.0; s.GrabRounding = 10.0
    s.WindowBorderSize = 0;  s.FrameBorderSize = 0; s.PopupBorderSize = 0; s.ChildBorderSize = 0
    s.WindowPadding = imgui.ImVec2(22, 20)
    s.FramePadding  = imgui.ImVec2(13, 10)
    s.ItemSpacing   = imgui.ImVec2(10, 10)
    s.ItemInnerSpacing = imgui.ImVec2(8, 7)

    s.Colors[imgui.Col.WindowBg]      = imgui.ImVec4(0.035, 0.045, 0.070, 0.985)
    s.Colors[imgui.Col.TitleBg]       = imgui.ImVec4(0.045, 0.055, 0.085, 0.98)
    s.Colors[imgui.Col.TitleBgActive] = imgui.ImVec4(0.065, 0.080, 0.120, 0.98)
    s.Colors[imgui.Col.FrameBg]        = imgui.ImVec4(0.075, 0.095, 0.145, 0.96)
    s.Colors[imgui.Col.FrameBgHovered] = imgui.ImVec4(0.115, 0.155, 0.235, 1.00)
    s.Colors[imgui.Col.FrameBgActive]  = imgui.ImVec4(0.145, 0.195, 0.295, 1.00)
    s.Colors[imgui.Col.Text]           = imgui.ImVec4(0.88, 0.92, 0.98, 1.00)
    s.Colors[imgui.Col.TextDisabled]   = imgui.ImVec4(0.48, 0.55, 0.67, 1.00)
    s.Colors[imgui.Col.Border]         = imgui.ImVec4(0.20, 0.31, 0.47, 0.0)
    s.Colors[imgui.Col.Separator]      = imgui.ImVec4(0.20, 0.35, 0.54, 0.58)
    s.Colors[imgui.Col.SeparatorHovered] = imgui.ImVec4(0.30, 0.58, 0.88, 0.78)
    s.Colors[imgui.Col.SeparatorActive]  = imgui.ImVec4(0.34, 0.64, 0.98, 1.00)
    s.Colors[imgui.Col.Button]         = imgui.ImVec4(0.15, 0.31, 0.53, 0.96)
    s.Colors[imgui.Col.ButtonHovered] = imgui.ImVec4(0.21, 0.43, 0.70, 1.00)
    s.Colors[imgui.Col.ButtonActive]  = imgui.ImVec4(0.10, 0.24, 0.42, 1.00)
    s.Colors[imgui.Col.Header]         = imgui.ImVec4(0.13, 0.27, 0.46, 0.70)
    s.Colors[imgui.Col.HeaderHovered] = imgui.ImVec4(0.19, 0.38, 0.61, 0.86)
    s.Colors[imgui.Col.HeaderActive]  = imgui.ImVec4(0.16, 0.34, 0.57, 1.00)
    s.Colors[imgui.Col.CheckMark]     = imgui.ImVec4(0.42, 0.76, 1.00, 1.00)
    s.Colors[imgui.Col.SliderGrab]    = imgui.ImVec4(0.30, 0.57, 0.86, 1.00)
    s.Colors[imgui.Col.SliderGrabActive] = imgui.ImVec4(0.43, 0.72, 1.00, 1.00)
    s.Colors[imgui.Col.ScrollbarBg]   = imgui.ImVec4(0.025, 0.035, 0.055, 0.80)
    s.Colors[imgui.Col.ScrollbarGrab] = imgui.ImVec4(0.18, 0.29, 0.44, 0.90)
    s.Colors[imgui.Col.ScrollbarGrabHovered] = imgui.ImVec4(0.25, 0.42, 0.62, 1.00)
    s.Colors[imgui.Col.ScrollbarGrabActive] = imgui.ImVec4(0.31, 0.52, 0.76, 1.00)
    s.Colors[imgui.Col.PopupBg]        = imgui.ImVec4(0.045, 0.060, 0.090, 0.99)
    s.Colors[imgui.Col.ChildBg]        = imgui.ImVec4(0.055, 0.070, 0.105, 0.94)
    s.GrabMinSize = 14.0
    s.IndentSpacing = 22.0
    local accent = {0.13, 0.26, 0.46}
    if cfg.ui.accent == "Фиолетовый" then accent = {0.34, 0.18, 0.52}
    elseif cfg.ui.accent == "Зелёный" then accent = {0.12, 0.38, 0.27}
    elseif cfg.ui.accent == "Оранжевый" then accent = {0.48, 0.25, 0.10} end
    s.Colors[imgui.Col.Button]        = imgui.ImVec4(accent[1], accent[2], accent[3], 0.88)
    s.Colors[imgui.Col.ButtonHovered] = imgui.ImVec4(math.min(1, accent[1] + 0.10), math.min(1, accent[2] + 0.12), math.min(1, accent[3] + 0.14), 0.96)
    s.Colors[imgui.Col.ButtonActive]  = imgui.ImVec4(math.max(0, accent[1] - 0.04), math.max(0, accent[2] - 0.04), math.max(0, accent[3] - 0.04), 1.00)
    s.Colors[imgui.Col.Separator]     = imgui.ImVec4(0.18, 0.24, 0.34, 0.35)
    s.Colors[imgui.Col.CheckMark]     = imgui.ImVec4(0.35, 0.72, 1.0, 1.0)
    s.Colors[imgui.Col.PopupBg]       = imgui.ImVec4(0.055, 0.070, 0.105, 0.96)
    s.Colors[imgui.Col.Header]        = imgui.ImVec4(0.11, 0.21, 0.36, 0.55)
    s.Colors[imgui.Col.HeaderHovered] = imgui.ImVec4(0.17, 0.31, 0.51, 0.70)
    s.Colors[imgui.Col.HeaderActive]  = imgui.ImVec4(0.14, 0.27, 0.45, 0.80)
    s.Colors[imgui.Col.ScrollbarBg]          = imgui.ImVec4(0.035, 0.045, 0.070, 0.50)
    s.Colors[imgui.Col.ScrollbarGrab]        = imgui.ImVec4(0.17, 0.27, 0.40, 0.55)
    s.Colors[imgui.Col.ScrollbarGrabHovered] = imgui.ImVec4(0.23, 0.37, 0.55, 0.70)
    s.Colors[imgui.Col.ScrollbarGrabActive]  = imgui.ImVec4(0.30, 0.45, 0.65, 0.85)
    s.Colors[imgui.Col.Text]         = imgui.ImVec4(0.90, 0.92, 0.95, 1.0)
    s.Colors[imgui.Col.TextDisabled] = imgui.ImVec4(0.42, 0.48, 0.56, 1.0)
    s.Colors[imgui.Col.ResizeGrip]        = imgui.ImVec4(0.18, 0.33, 0.52, 0.25)
    s.Colors[imgui.Col.ResizeGripHovered] = imgui.ImVec4(0.28, 0.48, 0.72, 0.50)
    s.Colors[imgui.Col.ResizeGripActive]  = imgui.ImVec4(0.33, 0.55, 0.78, 0.70)
end)

local function saveSettings()
    local commands = ffi.string(bufCommands)
    local h, m, s = tonumber(ffi.string(bufHour)), tonumber(ffi.string(bufMin)), tonumber(ffi.string(bufSec))
    local delay = tonumber(ffi.string(bufDelay))
    local tA = tonumber(ffi.string(bufTimeAfter))
    local sA = tonumber(ffi.string(bufScreenshotAfter))
    local sD = tonumber(ffi.string(bufScreenshotDelay))
    local cl = getCommands(commands)
    if #cl == 0 then notify("error", "Добавь хотя бы одну команду!"); return false end
    if not validTime(h, m, s) then notify("error", "Неверное время!"); return false end
    if not validNumber(delay, 0, 3600) then notify("error", "Задержка: 0-3600!"); return false end
    if not validNumber(tA, 1, 10000) then notify("error", "Неверное кол-во для /time!"); return false end
    if not validNumber(sA, 1, 10000) then notify("error", "Неверное кол-во для скриншота!"); return false end
    if not validNumber(sD, 100, 3600) then notify("error", "Задержка скриншота: мин 100!"); return false end
    activeCfg.commands = encodeForIni(commands)
    activeCfg.hour = tostring(h); activeCfg.min = tostring(m); activeCfg.sec = tostring(s)
    activeCfg.delay = tostring(delay)
    activeCfg.useTime = tostring(checkTime[0]); activeCfg.timeAfter = tostring(tA)
    activeCfg.useScreenshot = tostring(checkScreenshot[0])
    activeCfg.screenshotAfter = tostring(sA); activeCfg.screenshotDelay = tostring(sD)
    activeCfg.enabled = "true"; cfg.profiles.selected = selectedProfile
    lastSentKey = nil; ini.save(cfg, CONFIG_FILE)
    notify("success", "Сохранено! Команд: " .. #cl); return true
end

local function getDocumentsPath()
    local userProfile = os.getenv("USERPROFILE")
    if userProfile then return userProfile .. "\\Documents" end
    local homeDrive = os.getenv("HOMEDRIVE")
    local homePath = os.getenv("HOMEPATH")
    if homeDrive and homePath then return homeDrive .. homePath .. "\\Documents" end
    return nil
end

local function ensureDirectory(pathAnsi)
    pathAnsi = pathAnsi:gsub("/", "\\")
    local drive, rest = pathAnsi:match("^([A-Za-z]:\\)(.*)")
    if not drive then return false end
    local cur = drive
    local pos = 1
    while true do
        local slash = rest:find("\\", pos, true)
        local part = slash and rest:sub(pos, slash - 1) or rest:sub(pos)
        if part ~= "" then
            cur = cur .. part
            local w = toWide(cur)
            if w then ffi.C.CreateDirectoryW(w, nil) end
            cur = cur .. "\\"
        end
        if not slash then break end
        pos = slash + 1
    end
    return true
end

local function sanitizeFolderName(name)
    local s = tostring(name or ""):gsub('[%\\%/%:%*%?%"%<%>%|]', "_")
    s = trim(s)
    if s == "" then s = "Скриншоты" end
    return s
end

local function getDateFolderNameUtf8()
    local t = getWinTime()

    local days = {
        "Воскресенье", "Понедельник", "Вторник",
        "Среда", "Четверг", "Пятница", "Суббота"
    }

    local months = {
        "Января", "Февраля", "Марта", "Апреля",
        "Мая", "Июня", "Июля", "Августа",
        "Сентября", "Октября", "Ноября", "Декабря"
    }

    local dayName = days[t.wday] or "День"
    local monthName = months[t.month] or tostring(t.month)

    return string.format(
        "%s - %02d %s",
        dayName,
        t.day,
        monthName
    )
end

local screensBusy = false

local function getGameIncomingScreenshots()
    if screensBusy then return {} end
    screensBusy = true
    local ok, result = pcall(function()
        local docs = getDocumentsPath()
        if not docs then return {} end
        local searchBases = {
            docs .. "\\GTA San Andreas User Files\\SAMP\\arizona\\screens",
            docs .. "\\GTA San Andreas User Files\\SAMP\\screens"
        }
        local incoming = {}
        for _, baseDir in ipairs(searchBases) do
            if lfs.attributes(baseDir) then
                for entry in lfs.dir(baseDir) do
                    if entry ~= "." and entry ~= ".." then
                        local fullPath = baseDir .. "\\" .. entry
                        local attr = lfs.attributes(fullPath)
                        if attr then
                            local firstChar = entry:sub(1, 1)
                            local isDateDir = (firstChar >= "0" and firstChar <= "9")
                            if attr.mode == "directory" and isDateDir then
                                for f in lfs.dir(fullPath) do
                                    if f ~= "." and f ~= ".." then
                                        local fLower = f:lower()
                                        if fLower:sub(-4) == ".jpg" or fLower:sub(-4) == ".png" then
                                            local fp = fullPath .. "\\" .. f
                                            local fattr = lfs.attributes(fp)
                                            if fattr then
                                                incoming[#incoming + 1] = { path = fp, name = f, time = fattr.modification, size = fattr.size }
                                            end
                                        end
                                    end
                                end
                            elseif attr.mode == "file" then
                                local lower = entry:lower()
                                if lower:sub(-4) == ".jpg" or lower:sub(-4) == ".png" then
                                    incoming[#incoming + 1] = { path = fullPath, name = entry, time = attr.modification, size = attr.size }
                                end
                            end
                        end
                    end
                end
            end
        end
        table.sort(incoming, function(a, b) return a.time > b.time end)
        return incoming
    end)
    screensBusy = false
    if ok then return result else return {} end
end

local function organizeScreenshot(customFolderUtf8)
    local docs = getDocumentsPath()
    if not docs then notify("error", "Не найден путь к Документам"); return end
    local baseScreens = docs .. "\\GTA San Andreas User Files\\SAMP\\arizona\\screens"
    if not lfs.attributes(baseScreens) then
        baseScreens = docs .. "\\GTA San Andreas User Files\\SAMP\\screens"
    end
    if not lfs.attributes(baseScreens) then
        notify("error", "Не найдена папка screens игры")
        return
    end

    local fNameUtf8 = sanitizeFolderName(customFolderUtf8 or "Собеседование")
    local dNameUtf8 = getDateFolderNameUtf8()
    local fNameAnsi = utf8ToAnsi(fNameUtf8)
    local dNameAnsi = utf8ToAnsi(dNameUtf8)
    local targetDirAnsi = baseScreens .. "\\" .. fNameAnsi .. "\\" .. dNameAnsi
    ensureDirectory(targetDirAnsi)

    local initialScreens = getGameIncomingScreenshots()
    local initialPath = initialScreens[1] and initialScreens[1].path or nil

    local foundPath, foundName = nil, nil
    for attempt = 1, 25 do
        wait(400)
        local top = getGameIncomingScreenshots()[1]
        if top and top.path ~= initialPath and (top.size or 0) > 0 then
            local prevSize = top.size
            wait(400)
            local again = getGameIncomingScreenshots()[1]
            if again and again.path == top.path and (again.size or 0) == prevSize and prevSize > 0 then
                foundPath, foundName = again.path, again.name
                break
            end
        end
    end

    if not foundPath then
        notify("error", "Скриншот не найден или не сохранился")
        return
    end

    local newPathAnsi = targetDirAnsi .. "\\" .. foundName
    if foundPath == newPathAnsi then return end

    wait(300)

    local srcW = toWide(foundPath)
    local dstW = toWide(newPathAnsi)
    if not srcW or not dstW then
        notify("error", "Не удалось конвертировать путь (CP1251)")
        return
    end
    if ffi.C.MoveFileW(srcW, dstW) ~= 0 then
        notify("info", "Скрин сохранен: " .. fNameUtf8 .. " -> " .. dNameUtf8)
    else
        local err = tonumber(ffi.C.GetLastError()) or 0
        notify("error", string.format("Не удалось перенести скриншот (WinAPI error %d)", err))
    end
end

local screenshotInProgress = false

takeScreenshot = function(customFolderUtf8)
    if not setVirtualKeyDown then notify("error", "Нет setVirtualKeyDown!"); return end
    if screenshotInProgress then
        notify("info", "Скриншот уже выполняется, подождите...")
        return
    end
    screenshotInProgress = true
    setVirtualKeyDown(0x77, true); wait(100); setVirtualKeyDown(0x77, false)
    organizeScreenshot(customFolderUtf8)
    screenshotInProgress = false
end

                                                                                 
                                                                                
local function captureStatsText(value)
    if not statsCapture or value == nil then return end
    local text = tostring(value)
    if text ~= "" then statsLines[#statsLines + 1] = text end
end

function sampev.onShowTextDraw(id, data)
                                                                         
end

function sampev.onTextDrawSetString(id, text)
                                                                   
end

function sampev.onShowDialog(dialogId, dialogType, title, button1, button2, text)
    if statsCapture then
        local dialogTitle = tostring(title or "")
        local dialogText = tostring(text or "")
        local normalizedTitle = utf8Lower(ansiToUtf8(dialogTitle))
        local normalizedText = utf8Lower(ansiToUtf8(dialogText))
        if (normalizedTitle:find("основная статистика", 1, true)
            or normalizedTitle:find("статистика игрока", 1, true))
            and normalizedText:find("организация:", 1, true) then
            statsLines = {dialogText}
        end
    end
end

function sampev.onServerMessage(color, text)
                                                                                   
    if not pendingInviteEvidence then
        return
    end

    local message = tostring(text or "")
    local acceptedText = u8:decode("Приветствуем нового члена нашей организации")

    if message:find(acceptedText, 1, true) then
        pendingInviteEvidence = false

        lua_thread.create(function()
            wait(100)
            sampSendChat("/time")
            wait(500)
            takeScreenshot("Инвайты")
            radialNotify("Игрок принял приглашение! /time и скриншот выполнены.")
        end)
    end
end

local function runSequence(profile)
    if sequenceRunning then return end
    sequenceRunning = true
    profile = profile or activeCfg
    local cmds = getCommands(decodeFromIni(tostring(profile.commands or "")))
    local delay = tonumber(profile.delay) or 3
    local uT, tA = isEnabled(profile.useTime), tonumber(profile.timeAfter) or 1
    local uS = isEnabled(profile.useScreenshot)
    local sA = tonumber(profile.screenshotAfter) or 1
    local sD = math.max(100, tonumber(profile.screenshotDelay) or 100)
    local sF = profile.screenshotFolder or "Собеседование"
    local mc, ts, sd = 0, false, false

    for i, cmd in ipairs(cmds) do
        sampSendChat(u8:decode(cmd)); mc = mc + 1
        if uT and not ts and mc >= tA then
            wait(100); sampSendChat("/time"); ts = true
        end
        if uS and not sd and mc >= sA and (not uT or ts) then
            wait(sD); takeScreenshot(sF); sd = true
        end
        if i < #cmds then wait(math.floor(delay * 1000)) end
    end

    if uT and not ts then wait(100); sampSendChat("/time") end
    if uS and not sd then wait(sD); takeScreenshot(sF) end

    if profile.bindIndex then
        local savedBind = getBind(profile.bindIndex)
        if savedBind then savedBind.use_count = tostring((tonumber(savedBind.use_count) or 0) + 1) end
    else
        profile.use_count = tostring((tonumber(profile.use_count) or 0) + 1)
    end
    ini.save(cfg, CONFIG_FILE)
    sequenceRunning = false
end

local function getAccent()
    return tonumber(cfg.ui.r) or 0.13, tonumber(cfg.ui.g) or 0.26, tonumber(cfg.ui.b) or 0.46
end
-- Небольшая общая пульсация акцентного цвета связывает кнопки, иконки и подсветку.
local function accentPulse()
    return 0.012 + 0.012 * (0.5 + 0.5 * math.sin(os.clock() * 1.65))
end
local function accentColor(alpha, lift)
    local r, g, b = getAccent()
    lift = (lift or 0) + accentPulse()
    return rgba(math.min(1, r + lift), math.min(1, g + lift), math.min(1, b + lift), alpha or 1)
end
-- TextColored in this mimgui build requires ImVec4, while draw-list colors use packed ImU32.
local function accentVec4(alpha, lift)
    local r, g, b = getAccent()
    lift = (lift or 0) + accentPulse()
    return imgui.ImVec4(math.min(1, r + lift), math.min(1, g + lift), math.min(1, b + lift), alpha or 1)
end
local function animateLastItem(key)
    -- Без прямоугольной рамки поверх кнопки: подсветка задаётся только цветом
    -- ButtonHovered, поэтому не появляется квадратный контур при наведении.
end
local function drawAnimBg()
    -- Единая цельная подложка: базовый цвет совпадает с WindowBg,
    -- а мягкий градиент рисуется внутри неё, не создавая отдельных полос.
    local dl = imgui.GetWindowDrawList()
    local wp, ws = imgui.GetWindowPos(), imgui.GetWindowSize()
    local t = os.clock()
    local r, g, b = getAccent()
    local pulse = 0.5 + 0.5 * math.sin(t * 0.42)
    local left, top = wp.x, wp.y
    local right, bottom = wp.x + ws.x, wp.y + ws.y
    local radius = 18.0

    -- Нейтральная тёмная база слегка окрашена выбранным акцентом.
    local baseR = 0.026 + r * 0.030
    local baseG = 0.032 + g * 0.030
    local baseB = 0.048 + b * 0.034
    dl:AddRectFilled(imgui.ImVec2(left, top), imgui.ImVec2(right, bottom),
        rgba(baseR, baseG, baseB, 1.0), radius)

    -- Нежный диагональный цветовой переход. Поля оставлены внутри базы,
    -- поэтому у скруглений и по краям не проступает чужой тёмный фон.
    local shift = math.sin(t * 0.20) * 0.035
    local x1, y1 = left + 7, top + 7
    local x2, y2 = right - 7, bottom - 7
    local c1 = rgba(0.030 + r * (0.075 + shift), 0.037 + g * (0.075 + shift), 0.055 + b * (0.080 + shift), 1)
    local c2 = rgba(0.024 + r * 0.040, 0.031 + g * 0.040, 0.048 + b * 0.045, 1)
    local c3 = rgba(0.030 + r * 0.095, 0.037 + g * 0.095, 0.055 + b * 0.100, 1)
    local c4 = rgba(0.026 + r * 0.052, 0.033 + g * 0.052, 0.050 + b * 0.058, 1)
    dl:AddRectFilledMultiColor(imgui.ImVec2(x1, y1), imgui.ImVec2(x2, y2), c1, c2, c3, c4)

    -- Медленно движущееся широкое свечение, без ярких цветных прямоугольников.
    local glowX = left + ws.x * (0.22 + 0.12 * math.sin(t * 0.16))
    dl:AddRectFilled(imgui.ImVec2(glowX, top + 10),
        imgui.ImVec2(glowX + ws.x * 0.34, bottom - 10),
        rgba(0.045 + r * 0.035, 0.052 + g * 0.035, 0.070 + b * 0.040, 0.10 + pulse * 0.035), 16.0)

    -- Тонкий световой проход по всему окну.
    local sweepX = left + ((t * 18) % (math.max(1, ws.x) + 180)) - 90
    dl:AddLine(imgui.ImVec2(sweepX, top + 8), imgui.ImVec2(sweepX + 125, bottom - 8),
        accentColor(0.045 + pulse * 0.025, 0.10), 2.0)
end

local cardSerial = 0
function cardBegin(title, subtitle, height)
    cardSerial = cardSerial + 1
    local dl = imgui.GetWindowDrawList()
    dl:ChannelsSplit(2)
    dl:ChannelsSetCurrent(1)
    imgui.BeginGroup()
    imgui.Dummy(imgui.ImVec2(1, 6))
    imgui.Indent(12)
    if title and title ~= "" then
        local ar, ag, ab = getAccent()
        imgui.SetWindowFontScale(1.10)
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(math.min(1, ar + 0.35), math.min(1, ag + 0.35), math.min(1, ab + 0.35), 1))
        imgui.Text(tostring(title))
        imgui.PopStyleColor()
        imgui.SetWindowFontScale(1.0)
        if subtitle and subtitle ~= "" then
            imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.62, 0.68, 0.78, 1))
            imgui.TextWrapped(tostring(subtitle))
            imgui.PopStyleColor()
        end
        imgui.Dummy(imgui.ImVec2(1, 4))
    end
end

function cardEnd()
    imgui.Unindent(12)
    imgui.Dummy(imgui.ImVec2(1, 8))
    imgui.EndGroup()
    local pmin = imgui.GetItemRectMin()
    local pmax = imgui.GetItemRectMax()
    local cardRight = math.max(pmax.x, pmin.x + imgui.GetContentRegionAvail().x)
    local dl = imgui.GetWindowDrawList()
    local r, g, b = getAccent()
    dl:ChannelsSetCurrent(0)
    dl:AddRectFilled(
        imgui.ImVec2(pmin.x, pmin.y),
        imgui.ImVec2(cardRight, pmax.y),
        rgba(0.045 + r * 0.08, 0.055 + g * 0.08, 0.082 + b * 0.09, 0.78),
        10.0, 15
    )
    dl:AddRect(
        imgui.ImVec2(pmin.x, pmin.y),
        imgui.ImVec2(cardRight, pmax.y),
        rgba(r, g, b, 0.28),
        10.0, 15, 1.0
    )
    dl:ChannelsMerge()
    imgui.Dummy(imgui.ImVec2(1, 6))
end

local function gradSep()
    imgui.Dummy(imgui.ImVec2(1, 8))
end

local function secTitle(text)
    local dl = imgui.GetWindowDrawList()
    local p = imgui.GetCursorScreenPos()
    local availW = imgui.GetContentRegionAvail().x
    local ar, ag, ab = getAccent()
    dl:AddRectFilled(imgui.ImVec2(p.x, p.y + 3), imgui.ImVec2(p.x + 5, p.y + 21), rgba(ar, ag, ab, 1.0), 2.5)
    imgui.SetCursorPosX(imgui.GetCursorPosX() + 12)
    imgui.SetWindowFontScale(1.18)
    imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.95, 0.97, 1.0, 1))
    imgui.Text(tostring(text))
    imgui.PopStyleColor()
    imgui.SetWindowFontScale(1.0)
    local line = imgui.GetCursorScreenPos()
    dl:AddRectFilledMultiColor(
        imgui.ImVec2(p.x, line.y + 3),
        imgui.ImVec2(p.x + math.max(120, availW), line.y + 4.5),
        rgba(ar, ag, ab, 0.65), rgba(ar, ag, ab, 0.05),
        rgba(ar, ag, ab, 0.05), rgba(ar, ag, ab, 0.65)
    )
    imgui.Dummy(imgui.ImVec2(1, 10))
end

function metricCard(label, value, hint, width)
    local dl = imgui.GetWindowDrawList()
    local ar, ag, ab = getAccent()
    dl:ChannelsSplit(2)
    dl:ChannelsSetCurrent(1)
    imgui.BeginGroup()
    imgui.Dummy(imgui.ImVec2(1, 6))
    imgui.Indent(16)
    imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(math.min(1, ar + 0.38), math.min(1, ag + 0.38), math.min(1, ab + 0.38), 1))
    imgui.Text(tostring(label))
    imgui.PopStyleColor()
    imgui.SetWindowFontScale(1.35)
    imgui.TextWrapped(tostring(value))
    imgui.SetWindowFontScale(1.0)
    if hint and hint ~= "" then
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.65, 0.72, 0.82, 1))
        imgui.TextDisabled(tostring(hint))
        imgui.PopStyleColor()
    end
    imgui.Unindent(16)
    imgui.Dummy(imgui.ImVec2(1, 8))
    imgui.EndGroup()
    local pmin = imgui.GetItemRectMin()
    local pmax = imgui.GetItemRectMax()
    local availW = imgui.GetContentRegionAvail().x
    local cardRight = math.max(pmax.x, pmin.x + availW)
    dl:ChannelsSetCurrent(0)
    dl:AddRectFilledMultiColor(
        imgui.ImVec2(pmin.x, pmin.y),
        imgui.ImVec2(cardRight, pmax.y),
        rgba(0.05 + ar * 0.16, 0.06 + ag * 0.16, 0.10 + ab * 0.18, 0.90),
        rgba(0.03 + ar * 0.06, 0.04 + ag * 0.06, 0.06 + ab * 0.08, 0.80),
        rgba(0.03 + ar * 0.06, 0.04 + ag * 0.06, 0.06 + ab * 0.08, 0.80),
        rgba(0.05 + ar * 0.16, 0.06 + ag * 0.16, 0.10 + ab * 0.18, 0.90)
    )
    dl:AddRectFilled(imgui.ImVec2(pmin.x, pmin.y + 4), imgui.ImVec2(pmin.x + 4, pmax.y - 4), rgba(ar, ag, ab, 1.0), 2.0)
    dl:AddRect(imgui.ImVec2(pmin.x, pmin.y), imgui.ImVec2(cardRight, pmax.y), rgba(ar, ag, ab, 0.32), 10.0, 15, 1.0)
    dl:ChannelsMerge()
    imgui.Dummy(imgui.ImVec2(1, 8))
end

local function drawActionIcon(dl, kind, x, y, col)
    local function line(x1,y1,x2,y2,w) dl:AddLine(imgui.ImVec2(x1,y1),imgui.ImVec2(x2,y2),col,w or 1.8) end
    if kind == "save" then
        dl:AddRect(imgui.ImVec2(x-7,y-7),imgui.ImVec2(x+7,y+7),col,2,0,1.7)
        dl:AddRectFilled(imgui.ImVec2(x-4,y-7),imgui.ImVec2(x+3,y-2),col,1)
        dl:AddRect(imgui.ImVec2(x-4,y+1),imgui.ImVec2(x+4,y+6),col,1,0,1.4)
    elseif kind == "back" then
        line(x+6,y,x-6,y,2); line(x-6,y,x,y-6,2); line(x-6,y,x,y+6,2)
    elseif kind == "sync" then
        dl:AddCircle(imgui.ImVec2(x,y),6,col,20,1.8)
        line(x+2,y-7,x+7,y-7,1.8); line(x+7,y-7,x+7,y-2,1.8)
    elseif kind == "delete" then
        line(x-6,y-5,x+6,y-5,1.8); line(x-3,y-7,x+3,y-7,1.8)
        dl:AddRect(imgui.ImVec2(x-5,y-4),imgui.ImVec2(x+5,y+7),col,1,0,1.7)
        line(x-2,y-1,x-2,y+4,1.3); line(x+2,y-1,x+2,y+4,1.3)
    elseif kind == "edit" then
        line(x-6,y+6,x+5,y-5,3); line(x+4,y-6,x+7,y-3,2)
        line(x-7,y+7,x-3,y+6,1.5)
    elseif kind == "add" then
        line(x-6,y,x+6,y,2.2); line(x,y-6,x,y+6,2.2)
    elseif kind == "close" then
        line(x-5,y-5,x+5,y+5,2); line(x+5,y-5,x-5,y+5,2)
    elseif kind == "download" then
        line(x,y-7,x,y+3,2); line(x-4,y-1,x,y+4,2); line(x+4,y-1,x,y+4,2)
        line(x-6,y+7,x+6,y+7,1.8)
    elseif kind == "upload" then
        line(x,y+6,x,y-4,2); line(x-4,y,x,y-5,2); line(x+4,y,x,y-5,2)
        line(x-6,y+7,x+6,y+7,1.8)
    else
        dl:AddCircle(imgui.ImVec2(x,y),5.5,col,18,1.8)
        dl:AddCircleFilled(imgui.ImVec2(x,y),1.8,col,12)
    end
end

local function buttonIconKind(text)
    local u = tostring(text):upper()
    local code = u:match("^%[([^%]]+)%]")
    if code then
        if code == "SAVE" then return "save" end
        if code == "BACK" or code == "LATER" then return "back" end
        if code == "SYNC" or code == "UP" then return "sync" end
        if code == "X" then return "close" end
        if code == "DEL" or code == "DELETE" then return "delete" end
        if code == "EDIT" then return "edit" end
        if code == "IMPORT" or code == "DOWN" then return "download" end
        if code == "EXPORT" then return "upload" end
        if code == "+" or code == "ADD" or code == "CREATE" then return "add" end
        return "action"
    end
    if u:find("СОХРАН") or u:find("SAVE") then return "save" end
    if u:find("ОТМЕН") or u:find("НАЗАД") then return "back" end
    if u:find("УДАЛ") or u:find("ОЧИСТ") then return "delete" end
    if u:find("ДОБАВ") or u:find("СОЗДАТ") or u:find("ЗАБИТЬ") then return "add" end
    if u:find("ОБНОВ") or u:find("ОПРЕДЕЛИТ") then return "sync" end
    return "action"
end

local function styledButton(text, size, color, hover, active)
    local rawText = tostring(text)
    local code = rawText:match("^%[[^%]]+%]%s*")
    local displayText = code and rawText:gsub("^%[[^%]]+%]%s*", "", 1) or rawText
    local kind = buttonIconKind(rawText)
    local w = size and size.x or 0
    local h = size and size.y or 36
    if w <= 0 then w = imgui.GetContentRegionAvail().x end
    if h <= 0 then h = 36 end

    local r, g, b = getAccent()
    local function clamp(v) return math.max(0, math.min(1, v)) end
    local btnCol = color or imgui.ImVec4(clamp(r * 0.78 + 0.035), clamp(g * 0.78 + 0.035), clamp(b * 0.78 + 0.035), 1)
    local hovCol = hover or imgui.ImVec4(clamp(r * 0.94 + 0.06), clamp(g * 0.94 + 0.06), clamp(b * 0.94 + 0.06), 1)
    local actCol = active or imgui.ImVec4(clamp(r * 0.65), clamp(g * 0.65), clamp(b * 0.65), 1)

    imgui.PushStyleColor(imgui.Col.Button, btnCol)
    imgui.PushStyleColor(imgui.Col.ButtonHovered, hovCol)
    imgui.PushStyleColor(imgui.Col.ButtonActive, actCol)
    local clicked = imgui.Button("   " .. displayText, imgui.ImVec2(w, h))
    local pmin = imgui.GetItemRectMin()
    local pmax = imgui.GetItemRectMax()
    local dl = imgui.GetWindowDrawList()
    dl:AddRect(pmin, pmax, rgba(1, 1, 1, imgui.IsItemHovered() and 0.20 or 0.08), 6.0, 15, 1.0)
    drawActionIcon(dl, kind, pmin.x + 17, (pmin.y + pmax.y) * 0.5, rgba(0.95, 0.97, 1.0, 1))
    imgui.PopStyleColor(3)
    return clicked
end

local function accBtn(text, size, variant)
    local r, g, b = getAccent()
    local function clamp(v) return math.max(0, math.min(1, v)) end
    return styledButton(text, size,
        imgui.ImVec4(clamp(r * 0.78 + 0.035), clamp(g * 0.78 + 0.035), clamp(b * 0.78 + 0.035), 0.96),
        imgui.ImVec4(clamp(r * 0.94 + 0.06), clamp(g * 0.94 + 0.06), clamp(b * 0.94 + 0.06), 1.0),
        imgui.ImVec4(clamp(r * 0.65), clamp(g * 0.65), clamp(b * 0.65), 1.0))
end

local function redBtn(text, size)
    return styledButton(text, size,
        imgui.ImVec4(0.68, 0.16, 0.20, 0.94),
        imgui.ImVec4(0.84, 0.22, 0.27, 1.0),
        imgui.ImVec4(0.52, 0.11, 0.14, 1.0))
end

local function greenBtn(text, size)
    return styledButton(text, size,
        imgui.ImVec4(0.14, 0.54, 0.34, 0.94),
        imgui.ImVec4(0.18, 0.68, 0.43, 1.0),
        imgui.ImVec4(0.10, 0.42, 0.26, 1.0))
end

local function grayBtn(text, size)
    return styledButton(text, size,
        imgui.ImVec4(0.18, 0.21, 0.27, 0.94),
        imgui.ImVec4(0.25, 0.29, 0.37, 1.0),
        imgui.ImVec4(0.13, 0.15, 0.20, 1.0))
end

local function drawTabIcon(dl, idx, x, y, active)
    -- Векторные иконки сохраняют один нейтральный цвет при любом состоянии кнопки.
    local col = rgba(0.72, 0.78, 0.88, 1)
    local function line(x1, y1, x2, y2, thick) dl:AddLine(imgui.ImVec2(x1,y1), imgui.ImVec2(x2,y2), col, thick or 1.8) end
    if idx == 1 then -- дом
        line(x-8,y, x,y-7, 2); line(x,y-7, x+8,y, 2)
        dl:AddRect(imgui.ImVec2(x-6,y), imgui.ImVec2(x+6,y+8), col, 1.5, 0, 1.8)
        line(x-1,y+8,x-1,y+3,1.5); line(x+2,y+8,x+2,y+3,1.5)
    elseif idx == 2 then -- binder / документ
        dl:AddRect(imgui.ImVec2(x-7,y-8), imgui.ImVec2(x+7,y+8), col, 2, 0, 1.8)
        line(x-3,y-3,x+4,y-3,1.5); line(x-3,y+1,x+4,y+1,1.5); line(x-3,y+5,x+2,y+5,1.5)
        line(x-9,y-5,x-9,y+5,1.5)
    elseif idx == 3 then -- собеседование
        dl:AddCircle(imgui.ImVec2(x,y-4), 3.2, col, 16, 1.8)
        dl:AddCircle(imgui.ImVec2(x-6,y-1), 2.0, col, 12, 1.5)
        dl:AddCircle(imgui.ImVec2(x+6,y-1), 2.0, col, 12, 1.5)
        line(x-6,y+7,x-5,y+4,1.8); line(x-5,y+4,x,y+2,1.8); line(x,y+2,x+5,y+4,1.8); line(x+5,y+4,x+6,y+7,1.8)
        line(x-10,y+6,x-8,y+3,1.4); line(x+8,y+3,x+10,y+6,1.4)
    else -- настройки / шестерёнка
        dl:AddCircle(imgui.ImVec2(x,y), 6.0, col, 20, 1.8)
        dl:AddCircle(imgui.ImVec2(x,y), 2.2, col, 16, 1.6)
        for a=0,7 do
            local ang=a*math.pi/4
            line(x+math.cos(ang)*7.5,y+math.sin(ang)*7.5,x+math.cos(ang)*9.5,y+math.sin(ang)*9.5,1.8)
        end
    end
end

local function drawTabBar()
    local labels = {"Главная", "Биндер", "Собеседование", "Настройки"}
    local widths = {112, 104, 170, 128}
    local avail = imgui.GetContentRegionAvail()
    local gap = 10
    local total = widths[1] + widths[2] + widths[3] + widths[4] + gap * 3
    local scale = math.min(1, math.max(0.70, (avail.x - 8) / total))
    local dl = imgui.GetWindowDrawList()
    local targetX, targetW, targetY = nil, nil, nil
    for idx, label in ipairs(labels) do
        if idx > 1 then imgui.SameLine(0, gap * scale) end
        local selected = idx == currentTab
        local before = imgui.GetCursorScreenPos()
        local w = widths[idx] * scale
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
        imgui.PushStyleColor(imgui.Col.ButtonHovered, accentVec4(0.13, 0.08))
        imgui.PushStyleColor(imgui.Col.ButtonActive, accentVec4(0.19, 0.06))
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.92, 0.94, 0.97, 1))
        if imgui.Button("       " .. label, imgui.ImVec2(w, 31)) then currentTab = idx end
        imgui.PopStyleColor(4)
        drawTabIcon(dl, idx, before.x + 17, before.y + 15, selected)
        if selected then targetX, targetW, targetY = before.x + 3, w - 6, before.y + 29 end
    end
    if targetX then
        local now = os.clock()
        local dt = math.min(0.05, math.max(0, now - (tabIndicatorLastTime or now)))
        tabIndicatorLastTime = now
        local blend = 1 - math.exp(-dt * 15)
        if tabIndicatorX < 0 then tabIndicatorX, tabIndicatorW = targetX, targetW end
        tabIndicatorX = tabIndicatorX + (targetX - tabIndicatorX) * blend
        tabIndicatorW = tabIndicatorW + (targetW - tabIndicatorW) * blend
        dl:AddLine(imgui.ImVec2(tabIndicatorX, targetY), imgui.ImVec2(tabIndicatorX + tabIndicatorW, targetY), accentColor(0.16, 0.30), 5.0)
        dl:AddLine(imgui.ImVec2(tabIndicatorX, targetY), imgui.ImVec2(tabIndicatorX + tabIndicatorW, targetY), accentColor(0.94, 0.22), 2.0)
    end
    imgui.Dummy(imgui.ImVec2(1, 0))
end

local bindEditorOpen = false
local editingBindIndex = 0
local selectedBindIndex = 0
local bindNameBuf = ffi.new("char[128]")
local bindTriggerBuf = ffi.new("char[128]")
local bindArgsBuf = ffi.new("char[256]")
local bindActionsBuf = ffi.new("char[4096]")
local bindDelayBuf = ffi.new("char[16]")
local bindTimeAfterBuf = ffi.new("char[16]")
local bindScreenshotAfterBuf = ffi.new("char[16]")
local bindScreenshotDelayBuf = ffi.new("char[16]")
local bindScreenshotFolderBuf = ffi.new("char[128]")
local bindUseTime = ffi.new("bool[1]", false)
local bindUseScreenshot = ffi.new("bool[1]", false)
local bindDeleteIndex = 0
local bindDeletePopupPending = false
local registerBindCommand

local function openBindEditor(index)
    editingBindIndex = index or 0
    local b = editingBindIndex > 0 and getBind(editingBindIndex) or nil
    setBuffer(bindNameBuf, b and b.name or "")
    setBuffer(bindTriggerBuf, b and ("/" .. tostring(b.triggerCommand or "")) or "/")
    setBuffer(bindArgsBuf, b and b.triggerArgs or "")
    setBuffer(bindActionsBuf, b and decodeFromIni(b.commands or "") or "")
    setBuffer(bindDelayBuf, b and b.delay or "3")
    setBuffer(bindTimeAfterBuf, b and b.timeAfter or "3")
    setBuffer(bindScreenshotAfterBuf, b and b.screenshotAfter or "3")
    setBuffer(bindScreenshotDelayBuf, b and b.screenshotDelay or "100")
    setBuffer(bindScreenshotFolderBuf, b and b.screenshotFolder or "Собеседование")
    bindUseTime[0] = b and isEnabled(b.useTime) or false
    bindUseScreenshot[0] = b and isEnabled(b.useScreenshot) or false
    bindEditorOpen = true
end

local function saveBindFromEditor()
    local name = trim(ffi.string(bindNameBuf))
    local trigger = trim(ffi.string(bindTriggerBuf)):gsub("^/", "")
    local args = trim(ffi.string(bindArgsBuf))
    local actions = trim(ffi.string(bindActionsBuf))
    local delay = tonumber(ffi.string(bindDelayBuf))
    local timeAfter = tonumber(ffi.string(bindTimeAfterBuf))
    local screenshotAfter = tonumber(ffi.string(bindScreenshotAfterBuf))
    local screenshotDelay = tonumber(ffi.string(bindScreenshotDelayBuf))
    if name == "" or trigger == "" or not trigger:match("^[%w_]+$")
        or trigger:lower() == "lh" or trigger:lower() == "ltools" then
        notify("error", "Укажи название и свободную корректную команду бинда (например, /mybind).")
        return false
    end
    for i = 1, cfg.binds.count do
        local other = getBind(i)
        if i ~= editingBindIndex and other and trim(tostring(other.triggerCommand or "")):gsub("^/", "") == trigger then
            notify("error", "Такая команда вызова уже используется другим биндом.")
            return false
        end
    end
    if #getCommands(actions) == 0 then notify("error", "Добавь хотя бы одно действие!"); return false end
    if not validNumber(delay, 0, 3600) then notify("error", "Задержка должна быть от 0 до 3600 секунд."); return false end
    if not validNumber(timeAfter, 1, 10000) or not validNumber(screenshotAfter, 1, 10000)
        or not validNumber(screenshotDelay, 100, 3600) then
        notify("error", "Проверь параметры /time и скриншота."); return false
    end
    local index = editingBindIndex
    if index == 0 then
        index = cfg.binds.count + 1
        cfg.binds.count = index
    end
    local old = getBind(index)
    if old and sampUnregisterChatCommand then
        local oldCommand = trim(tostring(old.triggerCommand or "")):gsub("^/", "")
        if oldCommand ~= "" then pcall(sampUnregisterChatCommand, oldCommand) end
    end
    cfg["bind" .. tostring(index)] = {
        name = name, triggerCommand = trigger, triggerArgs = args,
        commands = encodeForIni(actions), delay = tostring(delay),
        useTime = tostring(bindUseTime[0]), timeAfter = tostring(timeAfter),
        useScreenshot = tostring(bindUseScreenshot[0]), screenshotAfter = tostring(screenshotAfter),
        screenshotDelay = tostring(screenshotDelay),
        screenshotFolder = trim(ffi.string(bindScreenshotFolderBuf)) ~= "" and trim(ffi.string(bindScreenshotFolderBuf)) or "Собеседование",
        use_count = old and tostring(old.use_count or "0") or "0"
    }
    ini.save(cfg, CONFIG_FILE)
    if registerBindCommand then registerBindCommand(index) end
    selectedBindIndex = index
    bindEditorOpen = false
    notify("success", (editingBindIndex == 0 and "Создан бинд: " or "Изменён бинд: ") .. name)
    return true
end

local function deleteBind(index)
    index = tonumber(index)
    if not index or index < 1 or index > cfg.binds.count then
        notify("error", "Не удалось удалить бинд: неверный индекс.")
        return false
    end
    local removed = getBind(index)
    if not removed then return false end

    -- Сначала снимаем ВСЕ зарегистрированные команды, затем сдвигаем записи
    -- и заново создаём обработчики: callback каждого бинда хранит свой индекс.
    if sampUnregisterChatCommand then
        for i = 1, cfg.binds.count do
            local old = getBind(i)
            local command = old and trim(tostring(old.triggerCommand or "")):gsub("^/", "") or ""
            if command ~= "" then pcall(sampUnregisterChatCommand, command) end
        end
    end
    for i = index, cfg.binds.count - 1 do
        cfg["bind" .. tostring(i)] = cfg["bind" .. tostring(i + 1)]
    end
    cfg["bind" .. tostring(cfg.binds.count)] = nil
    cfg.binds.count = math.max(0, cfg.binds.count - 1)

    if selectedBindIndex == index then selectedBindIndex = 0
    elseif selectedBindIndex > index then selectedBindIndex = selectedBindIndex - 1 end
    if editingBindIndex == index then bindEditorOpen = false; editingBindIndex = 0
    elseif editingBindIndex > index then editingBindIndex = editingBindIndex - 1 end

    ini.save(cfg, CONFIG_FILE)
    if registerBindCommand then
        for i = 1, cfg.binds.count do registerBindCommand(i) end
    end
    notify("success", "Бинд «" .. tostring(removed.name or "") .. "» удалён.")
    return true
end

local LH_UI = {}

local function drawEditorTab()
    cardBegin("СТАТИСТИКА БИНДЕРА", "Твои персональные команды быстрого вызова.", 82)
    imgui.SetWindowFontScale(1.55)
    imgui.Text(tostring(cfg.binds.count))
    imgui.SetWindowFontScale(1.0)
    imgui.SameLine()
    imgui.TextDisabled("СОЗДАНО КОМАНД")
    cardEnd()
    local contentWidth = imgui.GetContentRegionAvail().x
    -- Summary card is rendered above; keep the list focused on actual commands.
    local createWidth = imgui.GetContentRegionAvail().x
    if accBtn("[+]  СОЗДАТЬ НОВУЮ КОМАНДУ (БИНД)", imgui.ImVec2(createWidth, 42), 0) then openBindEditor(0) end
    gradSep()
    secTitle("МОИ БИНДЫ")
    if not LH_UI.bindSearchBuf then
        LH_UI.bindSearchBuf = ffi.new("char[64]", "")
    end
    imgui.SetNextItemWidth(-1)
    imgui.InputTextWithHint("##bind_search", "Поиск бинда по названию или /команде...", LH_UI.bindSearchBuf, 64)
    local bindFilter = trim(ffi.string(LH_UI.bindSearchBuf)):lower()
    if cfg.binds.count == 0 then
        imgui.TextDisabled("У вас пока нет сохранённых биндов. Нажмите кнопку выше, чтобы создать первый.")
    end
    for i = 1, cfg.binds.count do
        local b = getBind(i)
        if b then
            local bName = tostring(b.name or ""):lower()
            local bCmd = tostring(b.triggerCommand or ""):lower()
            local matches = (bindFilter == "") or bName:find(bindFilter, 1, true) or bCmd:find(bindFilter, 1, true)
            if matches then
            local isSelected = selectedBindIndex == i
            local bindLabel = string.format("%s   /%s##bind_%d", tostring(b.name), tostring(b.triggerCommand), i)
            -- Ширина строки вычисляется от доступной ширины списка; кнопки не вылезают за край.
            local rowWidth = imgui.GetContentRegionAvail().x
            local actionWidth, removeWidth = 94, 76
            local labelWidth = math.max(90, rowWidth - actionWidth - removeWidth - 18)
            if imgui.Selectable(bindLabel, isSelected, 0, imgui.ImVec2(labelWidth, 29)) then
                selectedBindIndex = i
            end
            imgui.SameLine(0, 5)
            if accBtn("Изменить##edit_bind_" .. tostring(i), imgui.ImVec2(actionWidth, 29), 0) then
                openBindEditor(i)
            end
            imgui.SameLine(0, 5)
            if redBtn("Удалить##remove_bind_" .. tostring(i), imgui.ImVec2(removeWidth, 29)) then
                bindDeleteIndex = i
                bindDeletePopupPending = true
            end
            end
        end
    end
    if selectedBindIndex > 0 and getBind(selectedBindIndex) then
        local b = getBind(selectedBindIndex)
        imgui.Text("Вызов: /" .. tostring(b.triggerCommand) .. (trim(tostring(b.triggerArgs or "")) ~= "" and (" " .. tostring(b.triggerArgs)) or " [аргументы]"))
        imgui.Text("Действий: " .. tostring(#getCommands(decodeFromIni(b.commands or ""))) .. " | Задержка: " .. tostring(b.delay) .. " сек.")
    end
    -- Popup открываем уже в родительском окне: раньше OpenPopup вызывался
    -- внутри BeginChild, а BeginPopup — снаружи, из-за разных ID-стеков.
    if bindDeletePopupPending then
        imgui.OpenPopup("delete_bind_confirm_modal")
        bindDeletePopupPending = false
    end
    if imgui.BeginPopupModal("delete_bind_confirm_modal", nil, imgui.WindowFlags.AlwaysAutoResize) then
        local deleting = getBind(bindDeleteIndex)
        imgui.TextWrapped("Удалить бинд «" .. tostring(deleting and deleting.name or "неизвестно") .. "»?\nЭто действие нельзя отменить.")
        imgui.Spacing()
        if redBtn("[X]  УДАЛИТЬ##confirm_bind_delete", imgui.ImVec2(155, 36)) then
            deleteBind(bindDeleteIndex)
            bindDeleteIndex = 0
            imgui.CloseCurrentPopup()
        end
        imgui.SameLine()
        if grayBtn("[BACK]  ОТМЕНА##cancel_bind_delete", imgui.ImVec2(135, 36)) then
            bindDeleteIndex = 0
            imgui.CloseCurrentPopup()
        end
        imgui.EndPopup()
    end

end


local function drawBindEditorPopup()
    -- Используем обычное отдельное окно вместо BeginPopupModal:
    -- в некоторых сборках mimgui popup, открытый из дочерней вкладки,
    -- теряет ID-контекст и кнопка выглядит нажатой, но окно не появляется.
    if not bindEditorOpen then return end

    local sw, sh = getScreenResolution()
    imgui.SetNextWindowSize(imgui.ImVec2(680, 700), imgui.Cond.FirstUseEver)
    imgui.SetNextWindowPos(imgui.ImVec2(sw * 0.5, sh * 0.5),
        imgui.Cond.Appearing, imgui.ImVec2(0.5, 0.5))

    local visible = imgui.Begin("Редактор бинда###bind_editor_window", nil,
        imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoResize + imgui.WindowFlags.NoCollapse)
    if visible then
        local dl = imgui.GetWindowDrawList()
        local wp, ws = imgui.GetWindowPos(), imgui.GetWindowSize()
        local ar, ag, ab = getAccent()
        dl:AddRectFilled(wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
            rgba(0.024 + ar * 0.16, 0.028 + ag * 0.16, 0.042 + ab * 0.18, 0.97), 14.0, 15)
        dl:AddRect(wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
            rgba(ar, ag, ab, 0.35), 14.0, 15, 1.2)

        imgui.SetCursorPos(imgui.ImVec2(18, 14))
        imgui.Text(editingBindIndex == 0 and "СОЗДАНИЕ НОВОГО БИНДА" or "РЕДАКТИРОВАНИЕ БИНДА")

        local popupWidth = imgui.GetWindowSize().x
        imgui.SetCursorPos(imgui.ImVec2(popupWidth - 44, 8))
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.20, 0.08, 0.12, 0.95))
        imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.78, 0.20, 0.25, 1))
        imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.58, 0.12, 0.17, 1))
        local closePos = imgui.GetCursorScreenPos()
        local closeEditor = imgui.Button("##bind_editor_close", imgui.ImVec2(28, 28))
        local closeDl = imgui.GetWindowDrawList()
        closeDl:AddLine(imgui.ImVec2(closePos.x + 9, closePos.y + 9), imgui.ImVec2(closePos.x + 19, closePos.y + 19), 0xFFECECF5, 2)
        closeDl:AddLine(imgui.ImVec2(closePos.x + 19, closePos.y + 9), imgui.ImVec2(closePos.x + 9, closePos.y + 19), 0xFFECECF5, 2)
        imgui.PopStyleColor(3)
        if closeEditor then bindEditorOpen = false end

        imgui.SetCursorPos(imgui.ImVec2(16, 46))
        imgui.BeginChild("##bind_editor_body", imgui.ImVec2(-16, -62), true)
        imgui.Text("Название команды")
        imgui.SetNextItemWidth(-1); imgui.InputText("##bind_name", bindNameBuf, ffi.sizeof(bindNameBuf))
        imgui.Spacing()
        imgui.Text("Команда вызова (например /mybind)")
        imgui.SetNextItemWidth(-1); imgui.InputText("##bind_trigger", bindTriggerBuf, ffi.sizeof(bindTriggerBuf))
        imgui.Spacing()
        imgui.Text("Аргументы (необязательно; доступны {args} и {id})")
        imgui.SetNextItemWidth(-1); imgui.InputText("##bind_args", bindArgsBuf, ffi.sizeof(bindArgsBuf))
        imgui.Spacing()
        imgui.Text("Действия при вызове — одна команда на строку")
        imgui.SetNextItemWidth(-1); imgui.InputTextMultiline("##bind_actions", bindActionsBuf, ffi.sizeof(bindActionsBuf), imgui.ImVec2(-1, 150))
        imgui.Spacing()
        imgui.Text("Задержка между командами, сек.")
        imgui.SetNextItemWidth(130); imgui.InputText("##bind_delay", bindDelayBuf, ffi.sizeof(bindDelayBuf))
        imgui.Separator()
        imgui.Checkbox("Отправлять /time", bindUseTime)
        imgui.SameLine(260); imgui.Text("После строки №")
        imgui.SameLine(); imgui.SetNextItemWidth(90); imgui.InputText("##bind_time_after", bindTimeAfterBuf, ffi.sizeof(bindTimeAfterBuf))
        imgui.Spacing()
        imgui.Checkbox("Сделать скриншот", bindUseScreenshot)
        imgui.Text("Скриншот: строка № / задержка (мс)")
        imgui.SetNextItemWidth(110); imgui.InputText("##bind_screen_after", bindScreenshotAfterBuf, ffi.sizeof(bindScreenshotAfterBuf))
        imgui.SameLine(); imgui.SetNextItemWidth(120); imgui.InputText("##bind_screen_delay", bindScreenshotDelayBuf, ffi.sizeof(bindScreenshotDelayBuf))
        imgui.Text("Папка скриншотов")
        imgui.SetNextItemWidth(-1); imgui.InputText("##bind_screen_folder", bindScreenshotFolderBuf, ffi.sizeof(bindScreenshotFolderBuf))
        imgui.EndChild()

        imgui.SetCursorPos(imgui.ImVec2(16, imgui.GetWindowSize().y - 48))
        if greenBtn(editingBindIndex == 0 and "СОЗДАТЬ БИНД" or "СОХРАНИТЬ ИЗМЕНЕНИЯ", imgui.ImVec2(310, 36)) then
            if saveBindFromEditor() then bindEditorOpen = false end
        end
        imgui.SameLine(0, 12)
        if grayBtn("ОТМЕНА", imgui.ImVec2(170, 36)) then bindEditorOpen = false end
    end
    imgui.End()
end

local function drawInterviewTab()
    cardBegin("РАСПИСАНИЕ", "", 154)
    local hour = tonumber(cfg.interview.hour) or 12
    local minuteItems = {"00", "10", "20", "30", "40", "50"}
    local currentMinute = math.floor((tonumber(cfg.interview.minute) or 0) / 10) + 1
    imgui.Text("Время объявления")
    imgui.PushItemWidth(105)
    if imgui.BeginCombo("##interviewhour", string.format("%02d", hour)) then
        for h = 0, 23 do
            local label = string.format("%02d", h)
            if imgui.Selectable(label, h == hour) then cfg.interview.hour = h; ini.save(cfg, CONFIG_FILE) end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.Text(":")
    imgui.SameLine()
    imgui.PushItemWidth(105)
    if imgui.BeginCombo("##interviewminute", minuteItems[currentMinute] or "00") then
        for i, value in ipairs(minuteItems) do
            if imgui.Selectable(value, i == currentMinute) then cfg.interview.minute = (i - 1) * 10; ini.save(cfg, CONFIG_FILE) end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.SameLine()
    if isEnabled(cfg.interview.booked) then
        imgui.TextColored(imgui.ImVec4(0.35, 0.85, 0.60, 1), "СОБЕСЕДОВАНИЕ ЗАБИТО")
    else
        imgui.TextDisabled("НЕ ЗАБИТО")
    end
    if isEnabled(cfg.interview.booked) then
        imgui.Text("Запланировано на " .. tostring(cfg.interview.bookedAt or ""))
        if redBtn("[X]  СНЯТЬ СОБЕСЕДОВАНИЕ", imgui.ImVec2(230, 36)) then
            cfg.interview.booked = "false"; cfg.interview.bookedAt = ""; ini.save(cfg, CONFIG_FILE)
            notify("info", "Собеседование снято.")
        end
    else
        if greenBtn("[+]  ЗАБИТЬ СОБЕСЕДОВАНИЕ", imgui.ImVec2(250, 36)) then
            cfg.interview.booked = "true"
            cfg.interview.bookedHour = tonumber(cfg.interview.hour) or 12
            cfg.interview.bookedMinute = tonumber(cfg.interview.minute) or 0
            cfg.interview.bookedAt = string.format("%02d:%02d", cfg.interview.bookedHour, cfg.interview.bookedMinute)
            ini.save(cfg, CONFIG_FILE)
            notify("success", "Собеседование забито на " .. cfg.interview.bookedAt .. ".")
        end
    end
    cardEnd()

    cardBegin("ДОПОЛНИТЕЛЬНО", "", 82)
    local useTime = ffi.new("bool[1]", isEnabled(cfg.interview.useTime))
    if imgui.Checkbox("Отправлять /time после собеседования", useTime) then
        cfg.interview.useTime = tostring(useTime[0]); ini.save(cfg, CONFIG_FILE)
    end
    imgui.TextDisabled("Фракционный тег: " .. tostring(cfg.general.tag ~= "" and cfg.general.tag or "не установлен"))
    cardEnd()

    cardBegin("СЦЕНАРИЙ", "", 0)
    local interviewWidth = imgui.GetContentRegionAvail().x
    imgui.PushItemWidth(interviewWidth)
    imgui.InputTextMultiline("##lhinterviewtext", interviewBuffer, ffi.sizeof(interviewBuffer), imgui.ImVec2(interviewWidth, 142))
    imgui.PopItemWidth()
    if accBtn("[SAVE]  СОХРАНИТЬ СЦЕНАРИЙ", imgui.ImVec2(-1, 39), 0) then
        saveGeneral()
        cfg.interview.useTime = tostring(useTime[0])
        ini.save(cfg, CONFIG_FILE)
        notify("success", "Сценарий собеседования сохранён.")
    end
    cardEnd()
end

local function drawMainTab()
    local faction = tonumber(cfg.general.faction) or 0
    local factionName = factionNames[faction] or "Фракция не выбрана"
    local factionTag = cfg.general.tag ~= "" and cfg.general.tag or "—"
    imgui.Dummy(imgui.ImVec2(1, 4))
    metricCard("П Е Р С О Н А Ж", detectedNick, factionName)

    cardBegin("ФРАКЦИЯ И ТЕГ", "Выбери свою организацию для автоматического тега в /gov и /lmenu.", 0)
    local current = tonumber(cfg.general.faction) or 0
    imgui.PushItemWidth(-1)
    if imgui.BeginCombo("##mainfactionselect", factionNames[current] or "Выбери свою фракцию") then
        for i, name in ipairs(factionNames) do
            if imgui.Selectable(name, i == current) then
                cfg.general.faction = i
                cfg.general.tag = factionTags[i]
                cfg.general.setupComplete = "true"
                detectedFactionIndex, detectedFaction = i, name
                ini.save(cfg, CONFIG_FILE)
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.Text("Текущий тег:")
    imgui.SameLine()
    imgui.TextColored(accentVec4(1, 0.10), factionTag)
    cardEnd()

    cardBegin("НИКНЕЙМ ПЕРСОНАЖА", "Используется в отыгровках и шаблонах.", 0)
    if not LH_UI.manualNickBuf then
        LH_UI.manualNickBuf = ffi.new("char[64]", tostring(cfg.general.characterNick or detectedNick or ""))
    end
    imgui.PushItemWidth(-1)
    if imgui.InputText("##manualnick", LH_UI.manualNickBuf, 64) then cfg.general.characterNick = ffi.string(LH_UI.manualNickBuf) end
    imgui.PopItemWidth()
    if accBtn("[SAVE]  СОХРАНИТЬ НИК", imgui.ImVec2(205, 36), 0) then
        local n = trim(ffi.string(LH_UI.manualNickBuf))
        if n ~= "" then
            detectedNick = n; cfg.general.characterNick = n; cfg.general.nickManual = "true"
            ini.save(cfg, CONFIG_FILE); notify("success", "Ник сохранён: " .. n)
        end
    end
    cardEnd()

    cardBegin("БЫСТРЫЕ ДЕЙСТВИЯ", "Мгновенный вызов основных команд лидера.", 0)
    local qw = math.max(120, (imgui.GetContentRegionAvail().x - 16) / 2)
    if accBtn("/members — Состав онлайн", imgui.ImVec2(qw, 36), 0) then
        sampSendChat("/members")
    end
    imgui.SameLine(0, 8)
    if accBtn("/lmenu — Меню лидера", imgui.ImVec2(qw, 36), 0) then
        sampSendChat("/lmenu")
    end
    if accBtn("/time — Точное время", imgui.ImVec2(qw, 36), 0) then
        sampSendChat("/time")
    end
    imgui.SameLine(0, 8)
    if accBtn("/stats — Статистика", imgui.ImVec2(qw, 36), 0) then
        sampSendChat("/stats")
    end
    cardEnd()
end

local function drawSettingsTab()
    cfg.ui = cfg.ui or { accent = "Синий" }
    cfg.ui.r = tonumber(cfg.ui.r) or 0.13
    cfg.ui.g = tonumber(cfg.ui.g) or 0.26
    cfg.ui.b = tonumber(cfg.ui.b) or 0.46

    cardBegin("АКЦЕНТНЫЙ ЦВЕТ", "Цвет влияет на навигацию, кнопки, индикаторы и декоративные элементы.", 132)
    local colorBuf = ffi.new("float[3]", {cfg.ui.r, cfg.ui.g, cfg.ui.b})
    if imgui.ColorEdit3("Цвет интерфейса##customaccent", colorBuf) then
        cfg.ui.r, cfg.ui.g, cfg.ui.b = tonumber(colorBuf[0]), tonumber(colorBuf[1]), tonumber(colorBuf[2])
        ini.save(cfg, CONFIG_FILE)
    end
    imgui.SameLine()
    imgui.TextColored(accentVec4(1, 0.12), "LIVE PREVIEW")
    cardEnd()

    cardBegin("ПОВЕДЕНИЕ ИНТЕРФЕЙСА", "Изменения внешнего вида применяются сразу, без перезапуска скрипта.", 62)
    cardEnd()

    cardBegin("ИНФОРМАЦИЯ ОБ АККАУНТЕ", "Обнови данные персонажа и автоматически определи фракцию через статистику аккаунта.", 96)
    if accBtn((statsRequestActive or statsRequestPending) and "[WAIT]  ОЖИДАНИЕ /STATS..." or "[SYNC]  ОБНОВИТЬ ИНФОРМАЦИЮ /STATS", imgui.ImVec2(-1, 39), 0) then
        if not statsRequestActive and not statsRequestPending then
            statsSetupFlow = false
            setupStatus = "Запрашиваю статистику аккаунта..."
            requestStats()
        end
    end
    if statsRequestActive or statsRequestPending then
        imgui.TextDisabled("Ожидание ответа сервера...")
    else
        imgui.TextDisabled("Текущая фракция: " .. tostring(factionNames[tonumber(cfg.general.faction) or 0] or "Не определена"))
    end
    cardEnd()

    cardBegin("СОХРАНЕНИЕ", "Сохрани общие параметры персонажа и интерфейса.", 83)
    if accBtn("[SAVE]  СОХРАНИТЬ НАСТРОЙКИ", imgui.ImVec2(-1, 39), 1) then
        saveGeneral()
        notify("success", "Общие настройки сохранены.")
    end
    cardEnd()

    cardBegin("ОБНОВЛЕНИЯ И ВЕРСИЯ", "Текущая версия скрипта: v" .. tostring(SCRIPT_VERSION), 0)
    if accBtn("[SYNC]  ПРОВЕРИТЬ ОБНОВЛЕНИЯ", imgui.ImVec2(-1, 38), 0) then
        notify("info", "Проверяю наличие обновлений...")
        lua_thread.create(function()
            local updated, ver = checkUpdate()
            if updated then
                notify("success", "Найдено обновление v" .. tostring(ver) .. "!")
            elseif ver then
                notify("error", tostring(ver))
            else
                notify("info", "У вас установлена актуальная версия.")
            end
        end)
    end
    cardEnd()
end

function LH_UI.applyTheme()
    local style = imgui.GetStyle()
    local C = imgui.Col
    local r, g, b = getAccent()
    local function cl(v) return math.max(0, math.min(1, v)) end
    r, g, b = cl(r), cl(g), cl(b)
    -- Display-only accent tinting across the entire interface.
    local sr, sg, sb = cl(r * 0.68 + 0.02), cl(g * 0.68 + 0.02), cl(b * 0.68 + 0.02)
    local hr, hg, hb = cl(sr + 0.10), cl(sg + 0.10), cl(sb + 0.10)
    local dr, dg, db = cl(sr * 0.60), cl(sg * 0.60), cl(sb * 0.60)

    style.WindowRounding = 16
    style.ChildRounding = 10
    style.PopupRounding = 10
    style.FrameRounding = 8
    style.GrabRounding = 8
    style.ScrollbarRounding = 8
    style.WindowBorderSize = 0
    style.ChildBorderSize = 0
    style.FrameBorderSize = 0
    style.WindowPadding = imgui.ImVec2(0, 0)
    style.FramePadding = imgui.ImVec2(10, 7)
    style.ItemSpacing = imgui.ImVec2(8, 7)
    style.ItemInnerSpacing = imgui.ImVec2(7, 5)

    style.Colors[C.WindowBg] = imgui.ImVec4(0, 0, 0, 0)
    style.Colors[C.ChildBg] = imgui.ImVec4(0, 0, 0, 0)
    style.Colors[C.PopupBg] = imgui.ImVec4(0.025 + sr * 0.25, 0.030 + sg * 0.25, 0.043 + sb * 0.25, 0.99)
    style.Colors[C.FrameBg] = imgui.ImVec4(0.035 + sr * 0.36, 0.041 + sg * 0.36, 0.056 + sb * 0.36, 1)
    style.Colors[C.FrameBgHovered] = imgui.ImVec4(cl(0.07 + r * 0.16), cl(0.09 + g * 0.16), cl(0.13 + b * 0.16), 1)
    style.Colors[C.FrameBgActive] = imgui.ImVec4(cl(0.08 + r * 0.22), cl(0.10 + g * 0.22), cl(0.15 + b * 0.22), 1)
    style.Colors[C.Button] = imgui.ImVec4(r, g, b, 0.94)
    style.Colors[C.ButtonHovered] = imgui.ImVec4(hr, hg, hb, 1)
    style.Colors[C.ButtonActive] = imgui.ImVec4(dr, dg, db, 1)
    style.Colors[C.Header] = imgui.ImVec4(r, g, b, 0.75)
    style.Colors[C.HeaderHovered] = imgui.ImVec4(hr, hg, hb, 0.95)
    style.Colors[C.HeaderActive] = imgui.ImVec4(dr, dg, db, 1)
    local uniformText = imgui.ImVec4(0.92, 0.94, 0.97, 1)
    style.Colors[C.Text] = uniformText
    style.Colors[C.TextDisabled] = uniformText
    style.Colors[C.CheckMark] = imgui.ImVec4(hr, hg, hb, 1)
    style.Colors[C.SliderGrab] = imgui.ImVec4(hr, hg, hb, 1)
    style.Colors[C.SliderGrabActive] = imgui.ImVec4(cl(r + 0.28), cl(g + 0.28), cl(b + 0.28), 1)
    style.Colors[C.Separator] = imgui.ImVec4(hr, hg, hb, 0.24)
    style.Colors[C.ScrollbarBg] = imgui.ImVec4(0.012, 0.019, 0.034, 0.8)
    style.Colors[C.ScrollbarGrab] = imgui.ImVec4(dr, dg, db, 0.95)
    style.Colors[C.ScrollbarGrabHovered] = imgui.ImVec4(hr, hg, hb, 1)
    return sr, sg, sb
end

function LH_UI.drawLogo(dl, cx, cy, r, g, b)
    -- Vector shield + crown crest (SVG-style)
    dl:AddCircleFilled(imgui.ImVec2(cx, cy), 17, rgba(r, g, b, 0.18), 24)
    dl:AddCircle(imgui.ImVec2(cx, cy), 17, rgba(r, g, b, 0.65), 24, 1.5)
    -- Shield body
    dl:AddTriangleFilled(
        imgui.ImVec2(cx - 9, cy - 7),
        imgui.ImVec2(cx + 9, cy - 7),
        imgui.ImVec2(cx, cy + 11),
        rgba(r, g, b, 0.92)
    )
    -- Crown / star accent inside shield
    dl:AddTriangleFilled(
        imgui.ImVec2(cx - 5, cy - 2),
        imgui.ImVec2(cx + 5, cy - 2),
        imgui.ImVec2(cx, cy - 8),
        rgba(1, 1, 1, 0.95)
    )
    dl:AddCircleFilled(imgui.ImVec2(cx, cy + 1), 2.2, rgba(1, 1, 1, 0.95), 12)
end

function LH_UI.drawMenu()
    local C = imgui.Col
    local function cl(v) return math.max(0, math.min(1, v)) end
    local sr, sg, sb = LH_UI.applyTheme()

    if myFont then imgui.PushFont(myFont) end
    local sw, sh = getScreenResolution()
    local winW = math.min(1080, math.max(820, sw - 24))
    local winH = math.min(700, math.max(540, sh - 20))
    imgui.SetNextWindowSize(imgui.ImVec2(winW, winH), imgui.Cond.Always)
    imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    local winFlags = imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar +
        imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoScrollbar +
        imgui.WindowFlags.NoScrollWithMouse
    if imgui.WindowFlags.NoBackground then
        winFlags = winFlags + imgui.WindowFlags.NoBackground
    end
    imgui.Begin("Leader Helper", showMenu, winFlags)

    local dl = imgui.GetWindowDrawList()
    local wp, ws = imgui.GetWindowPos(), imgui.GetWindowSize()
    local right, bottom = wp.x + ws.x, wp.y + ws.y
    local ar, ag, ab = getAccent()

    -- Full window rounded dark-glass background
    local t = os.clock()
    local pulse = 0.5 + 0.5 * math.sin(t * 0.85)
    dl:AddRectFilled(
        wp,
        imgui.ImVec2(right, bottom),
        rgba(0.024 + sr * 0.36, 0.028 + sg * 0.36, 0.042 + sb * 0.36, 0.97),
        16.0
    )
    dl:AddRect(
        wp,
        imgui.ImVec2(right, bottom),
        rgba(ar, ag, ab, 0.28),
        16.0, 15, 1.2
    )

    -- Animated background glow & floating particles
    local orbX = wp.x + ws.x * (0.55 + 0.22 * math.sin(t * 0.35))
    local orbY = wp.y + ws.y * (0.45 + 0.20 * math.cos(t * 0.28))
    dl:AddCircleFilled(imgui.ImVec2(orbX, orbY), 190, rgba(ar, ag, ab, 0.05 + pulse * 0.04), 48)
    dl:AddCircleFilled(imgui.ImVec2(orbX, orbY), 110, rgba(ar, ag, ab, 0.06 + pulse * 0.04), 40)
    for pi = 1, #particles do
        local pt = particles[pi]
        pt.x = pt.x + pt.vx
        pt.y = pt.y + pt.vy
        if pt.x < 0 then pt.x = ws.x elseif pt.x > ws.x then pt.x = 0 end
        if pt.y < 0 then pt.y = ws.y elseif pt.y > ws.y then pt.y = 0 end
        local px, py = wp.x + (pt.x % math.max(1, ws.x)), wp.y + (pt.y % math.max(1, ws.y))
        local pc = rgba(ar, ag, ab, math.min(0.65, pt.alpha + 0.22))
        dl:AddCircleFilled(imgui.ImVec2(px, py), 1.8, pc, 8)
    end

    -- Left Sidebar (214px) - clean border without dark box
    local sidebarW = 214
    dl:AddLine(
        imgui.ImVec2(wp.x + sidebarW, wp.y + 14),
        imgui.ImVec2(wp.x + sidebarW, bottom - 14),
        rgba(ar, ag, ab, 0.22),
        1.0
    )

    -- Brand header with vector logo in sidebar
    LH_UI.drawLogo(dl, wp.x + 38, wp.y + 39, ar, ag, ab)
    imgui.SetCursorPos(imgui.ImVec2(64, 22))
    imgui.PushStyleColor(C.Text, imgui.ImVec4(0.95, 0.97, 1.0, 1))
    imgui.Text("LEADER HELPER")
    imgui.PopStyleColor()
    imgui.SetCursorPos(imgui.ImVec2(64, 41))
    imgui.PushStyleColor(C.Text, imgui.ImVec4(math.min(1, ar + 0.35), math.min(1, ag + 0.35), math.min(1, ab + 0.35), 1))
    imgui.Text("v" .. tostring(SCRIPT_VERSION))
    imgui.PopStyleColor()

    dl:AddLine(imgui.ImVec2(wp.x + 22, wp.y + 68), imgui.ImVec2(wp.x + sidebarW - 12, wp.y + 68), rgba(ar, ag, ab, 0.22), 1.0)

    -- Vertical navigation items
    local navLabels = {"Главная", "Биндер", "Собеседование", "Настройки"}
    for idx, label in ipairs(navLabels) do
        local isSel = (currentTab == idx)
        local btnY = 82 + (idx - 1) * 44
        imgui.SetCursorPos(imgui.ImVec2(20, btnY))
        local p = imgui.GetCursorScreenPos()
        if isSel then
            dl:AddRectFilled(imgui.ImVec2(p.x, p.y), imgui.ImVec2(p.x + sidebarW - 30, p.y + 36), rgba(ar, ag, ab, 0.24), 8.0)
            dl:AddRectFilled(imgui.ImVec2(p.x, p.y + 6), imgui.ImVec2(p.x + 3.5, p.y + 30), rgba(ar, ag, ab, 1.0), 2.0)
        end
        imgui.PushStyleColor(C.Button, imgui.ImVec4(0, 0, 0, 0))
        imgui.PushStyleColor(C.ButtonHovered, imgui.ImVec4(ar, ag, ab, 0.16))
        imgui.PushStyleColor(C.ButtonActive, imgui.ImVec4(ar, ag, ab, 0.28))
        imgui.PushStyleColor(C.Text, isSel and imgui.ImVec4(0.98, 0.99, 1.0, 1) or imgui.ImVec4(0.75, 0.80, 0.88, 1))
        if imgui.Button("        " .. label .. "##nav_" .. idx, imgui.ImVec2(sidebarW - 30, 36)) then
            currentTab = idx
        end
        imgui.PopStyleColor(4)
        drawTabIcon(dl, idx, p.x + 19, p.y + 18, isSel)
    end

    -- Bottom profile badge in sidebar (clean border, no dark box)
    local badgeY = bottom - 74
    dl:AddRect(imgui.ImVec2(wp.x + 20, badgeY), imgui.ImVec2(wp.x + sidebarW - 10, bottom - 20), rgba(ar, ag, ab, 0.24), 10.0, 15, 1.0)
    imgui.SetCursorPos(imgui.ImVec2(30, ws.y - 66))
    imgui.Text(tostring(detectedNick or "Не определён"))
    imgui.SetCursorPos(imgui.ImVec2(30, ws.y - 46))
    imgui.PushStyleColor(C.Text, imgui.ImVec4(math.min(1, ar + 0.35), math.min(1, ag + 0.35), math.min(1, ab + 0.35), 1))
    imgui.Text("Тег: " .. tostring((cfg.general.tag and cfg.general.tag ~= "") and cfg.general.tag or "—"))
    imgui.PopStyleColor()

    -- Top Header Bar on the right (clean, no dark box)
    local contentX = sidebarW + 14
    local contentW = ws.x - contentX - 14
    local headerTitles = {"ОБЗОР ПЕРСОНАЖА", "БИБЛИОТЕКА КОМАНД", "ЦЕНТР СОБЕСЕДОВАНИЙ", "ПЕРСОНАЛИЗАЦИЯ"}
    dl:AddRectFilled(imgui.ImVec2(wp.x + contentX + 14, wp.y + 18), imgui.ImVec2(wp.x + contentX + 18, wp.y + 40), rgba(ar, ag, ab, 1.0), 2.0)
    imgui.SetCursorPos(imgui.ImVec2(contentX + 26, 19))
    imgui.SetWindowFontScale(1.30)
    imgui.PushStyleColor(C.Text, imgui.ImVec4(0.96, 0.98, 1.0, 1))
    imgui.Text(headerTitles[currentTab] or "ОБЗОР ПЕРСОНАЖА")
    imgui.PopStyleColor()
    imgui.SetWindowFontScale(1.0)
    dl:AddRectFilledMultiColor(
        imgui.ImVec2(wp.x + contentX + 14, wp.y + 47),
        imgui.ImVec2(wp.x + contentX + contentW - 54, wp.y + 48.5),
        rgba(ar, ag, ab, 0.75), rgba(ar, ag, ab, 0.05),
        rgba(ar, ag, ab, 0.05), rgba(ar, ag, ab, 0.75)
    )

    -- Close button in top header
    imgui.SetCursorPos(imgui.ImVec2(ws.x - 50, 19))
    imgui.PushStyleColor(C.Button, imgui.ImVec4(0.20, 0.08, 0.12, 0.85))
    imgui.PushStyleColor(C.ButtonHovered, imgui.ImVec4(0.78, 0.20, 0.25, 1))
    imgui.PushStyleColor(C.ButtonActive, imgui.ImVec4(0.58, 0.12, 0.17, 1))
    local mainClosePos = imgui.GetCursorScreenPos()
    if imgui.Button("##leader_helper_close", imgui.ImVec2(28, 28)) then showMenu[0] = false end
    dl:AddLine(imgui.ImVec2(mainClosePos.x + 9, mainClosePos.y + 9), imgui.ImVec2(mainClosePos.x + 19, mainClosePos.y + 19), 0xFFECECF5, 2)
    dl:AddLine(imgui.ImVec2(mainClosePos.x + 19, mainClosePos.y + 9), imgui.ImVec2(mainClosePos.x + 9, mainClosePos.y + 19), 0xFFECECF5, 2)
    imgui.PopStyleColor(3)

    -- Right scrollable content area
    imgui.SetCursorPos(imgui.ImVec2(contentX, 66))
    local workspaceSize = imgui.ImVec2(contentW, ws.y - 78)
    imgui.BeginChild("##leader_helper_workspace", workspaceSize, false, 0)
    cardSerial = 0
    if currentTab == 1 then drawMainTab()
    elseif currentTab == 2 then drawEditorTab()
    elseif currentTab == 3 then drawInterviewTab()
    else drawSettingsTab() end

    imgui.EndChild()

    -- Modal editor lives at the root window level, not inside the clipped workspace child.
    drawBindEditorPopup()

    imgui.End()
    if myFont then imgui.PopFont() end
end

function LH_UI.drawSetupWindow()
    if not setupOpen[0] then return end
    if myFont then imgui.PushFont(myFont) end

    local sw, sh = getScreenResolution()
    imgui.SetNextWindowSize(imgui.ImVec2(500, 300), imgui.Cond.Always)
    imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
    local flags = imgui.WindowFlags.NoResize + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoCollapse
    imgui.Begin("Первоначальная настройка Leader Helper", setupOpen, flags)

    imgui.Text("ПЕРЕД НАЧАЛОМ РАБОТЫ НУЖНО НАСТРОИТЬ ФРАКЦИЮ")
    imgui.Separator()
    imgui.Spacing()

    if statsRequestActive or statsRequestPending then
        imgui.Text("Ожидание ответа /stats...")
    end
    imgui.TextWrapped(setupStatus)
    imgui.Spacing()

    if accBtn((statsRequestActive or statsRequestPending) and "[WAIT]  ОЖИДАНИЕ..." or "[AUTO]  Настроить автоматически через /stats", imgui.ImVec2(460, 44), 0) then
        if not statsRequestActive and not statsRequestPending then
            statsSetupFlow = true
            setupStatus = "Отправляю /stats и анализирую ответ..."
            requestStats()
        end
    end

    if grayBtn("[X]  ЗАКРЫТЬ", imgui.ImVec2(460, 38)) then
        setupOpen[0] = false
    end

    imgui.End()
    if myFont then imgui.PopFont() end
end

function LH_UI.drawFactionNoticeWindow()
    if not factionNoticeOpen[0] then return end
    local sw, sh = getScreenResolution()
    imgui.SetNextWindowSize(imgui.ImVec2(500, 230), imgui.Cond.Always)
    imgui.SetNextWindowPos(imgui.ImVec2(sw * 0.5, sh * 0.5), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
    local flags = imgui.WindowFlags.NoResize + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoCollapse
    imgui.Begin("Требуется настройка аккаунта###lh_faction_notice", factionNoticeOpen, flags)
    imgui.TextWrapped("Фракция персонажа ещё не определена.")
    imgui.Spacing()
    imgui.TextWrapped("Нажмите кнопку ниже: скрипт автоматически введёт /stats, прочитает статистику аккаунта и попробует определить вашу фракцию. После проверки это окно закроется.")
    imgui.Spacing()
    if accBtn((statsRequestActive or statsRequestPending) and "ОЖИДАНИЕ ОТВЕТА /STATS..." or "ПРОВЕРИТЬ АККАУНТ (/STATS)", imgui.ImVec2(-1, 48), 0) then
        if not statsRequestActive and not statsRequestPending then
            statsSetupFlow = true
            setupStatus = "Отправляю /stats и анализирую ответ..."
            requestStats()
        end
    end
    if statsRequestActive or statsRequestPending then
        imgui.TextDisabled("Ожидаю ответ сервера. Окно закроется после проверки.")
    end
    imgui.End()
end

function LH_UI.drawUpdateWindow()
    if not updateAvailable[0] then return end

    if myFont then imgui.PushFont(myFont) end

    local sw, sh = getScreenResolution()
    imgui.SetNextWindowSize(imgui.ImVec2(460, 260), imgui.Cond.Always)
    imgui.SetNextWindowPos(
        imgui.ImVec2(sw / 2, sh / 2),
        imgui.Cond.Always,
        imgui.ImVec2(0.5, 0.5)
    )

    local flags =
        imgui.WindowFlags.NoTitleBar +
        imgui.WindowFlags.NoResize +
        imgui.WindowFlags.NoMove +
        imgui.WindowFlags.NoCollapse

    imgui.Begin("##UpdateWindow", updateAvailable, flags)

    local dl = imgui.GetWindowDrawList()
    local wp = imgui.GetWindowPos()
    local ws = imgui.GetWindowSize()
    dl:AddRectFilledMultiColor(
        imgui.ImVec2(wp.x, wp.y),
        imgui.ImVec2(wp.x + ws.x, wp.y + 4),
        rgba(0.25, 0.55, 0.95, 0.95),
        rgba(0.45, 0.75, 1.0, 0.95),
        rgba(0.45, 0.75, 1.0, 0.35),
        rgba(0.25, 0.55, 0.95, 0.35)
    )
    dl:AddRect(
        imgui.ImVec2(wp.x + 1, wp.y + 1),
        imgui.ImVec2(wp.x + ws.x - 1, wp.y + ws.y - 1),
        rgba(0.25, 0.55, 0.95, 0.85), 12.0
    )

    imgui.SetCursorPos(imgui.ImVec2(20, 18))
    imgui.Text("ДОСТУПНО ОБНОВЛЕНИЕ")

    imgui.SetCursorPos(imgui.ImVec2(20, 55))
    imgui.Text("Текущая версия: " .. SCRIPT_VERSION)
    imgui.SetCursorPos(imgui.ImVec2(20, 80))
    imgui.Text("Новая версия: " .. updateRemoteVer)

    imgui.SetCursorPos(imgui.ImVec2(20, 115))
    imgui.TextWrapped("Обновить скрипт сейчас?")

    imgui.SetCursorPos(imgui.ImVec2(20, 200))
    if greenBtn("[UP]  ОБНОВИТЬ", imgui.ImVec2(200, 40)) then
        applyUpdate()
    end
    imgui.SameLine()
    if grayBtn("[LATER]  ПОЗЖЕ", imgui.ImVec2(200, 40)) then
        updateAvailable[0] = false
        if fileExists(TEMP_SCRIPT) then os.remove(TEMP_SCRIPT) end
    end

    imgui.End()
    if myFont then imgui.PopFont() end
end

function radialButton(label, x, y, width, height)
    imgui.SetCursorPos(imgui.ImVec2(x, y))
    return accBtn("[>]  " .. tostring(label), imgui.ImVec2(width, height), 0)
end

function LH_UI.drawRadialMenu()
    local sw, sh = getScreenResolution()

    local isMenu = radialMode == "menu"
    local isCustom = radialMode == "custom"

    local windowW = isMenu and 520 or (isCustom and 480 or 390)
    local windowH = isMenu and 520 or (isCustom and 430 or 280)

    imgui.SetNextWindowSize(imgui.ImVec2(windowW, windowH), imgui.Cond.Always)
    imgui.SetNextWindowPos(
        imgui.ImVec2(sw / 2, sh / 2),
        imgui.Cond.Always,
        imgui.ImVec2(0.5, 0.5)
    )

    local flags =
        imgui.WindowFlags.NoTitleBar +
        imgui.WindowFlags.NoResize +
        imgui.WindowFlags.NoMove +
        imgui.WindowFlags.NoCollapse

    if isMenu then
        if imgui.WindowFlags.NoBackground then
            flags = flags + imgui.WindowFlags.NoBackground
        end
        if imgui.SetNextWindowBgAlpha then
            imgui.SetNextWindowBgAlpha(0.0)
        end
    end

    imgui.Begin("##LeaderHelperRadial", radialOpen, flags)

    if isMenu then
        local dl = imgui.GetWindowDrawList()
        local wp = imgui.GetWindowPos()

        local cx = wp.x + 260
        local cy = wp.y + 260
        local ringRadius = 185
        local centerRadius = 75

        local ar, ag, ab = getAccent()
        dl:AddCircle(imgui.ImVec2(cx, cy), ringRadius + 8, rgba(ar, ag, ab, 0.18), 90, 6)
        dl:AddCircle(imgui.ImVec2(cx, cy), ringRadius, rgba(ar, ag, ab, 0.65), 90, 2)

        dl:AddCircleFilled(imgui.ImVec2(cx, cy), centerRadius, rgba(0.040 + ar * 0.06, 0.050 + ag * 0.06, 0.080 + ab * 0.08, 0.98), 90)
        dl:AddCircle(imgui.ImVec2(cx, cy), centerRadius, rgba(ar, ag, ab, 0.95), 90, 2.2)
        dl:AddCircle(imgui.ImVec2(cx, cy), centerRadius - 6, rgba(1, 1, 1, 0.12), 90, 1.0)

        local titleText = "LEADER"
        local idText = "ID: " .. tostring(radialPlayerId)
        local tw1 = imgui.CalcTextSize(titleText).x
        local tw2 = imgui.CalcTextSize(idText).x
        imgui.SetCursorPos(imgui.ImVec2(260 - tw1 * 0.5, 240))
        imgui.Text(titleText)

        imgui.SetCursorPos(imgui.ImVec2(260 - tw2 * 0.5, 265))
        imgui.Text(idText)

        local actions = {
            { name = "ИНВАЙТ", key = "invite" },
            { name = "РАНГ", key = "rank" },
            { name = "ВЫГОВОР", key = "fwarn" },
            { name = "УВОЛИТЬ", key = "uninvite" },
            { name = "МУТ РАЦИИ", key = "fmute" }
        }

        for i = 1, cfg.customActions.count do
            local custom = getCustomAction(i)
            actions[#actions + 1] = {
                name = custom.name,
                key = "custom",
                index = i
            }
        end

        local count = #actions
        local buttonW = 110
        local buttonH = 42

        for i, action in ipairs(actions) do
            local angle = -math.pi / 2 + ((i - 1) * 2 * math.pi / count)
            local x = 260 + math.cos(angle) * ringRadius - buttonW / 2
            local y = 260 + math.sin(angle) * ringRadius - buttonH / 2

            if radialButton(action.name, x, y, buttonW, buttonH) then
                radialCustomIndex = action.index or 0
                openRadialAction(action.key)
            end
        end

        if radialButton("+ ДЕЙСТВИЕ", 195, 445, 130, 35) then
            radialMode = "custom"
        end

        if radialButton("X", 470, 10, 40, 30) then
            closeRadial()
        end

    elseif radialMode == "form" then
        imgui.SetCursorPos(imgui.ImVec2(20, 20))
        imgui.Text("ДЕЙСТВИЕ С ИГРОКОМ")

        imgui.SetCursorPos(imgui.ImVec2(20, 48))
        imgui.Text("ID игрока: " .. tostring(radialPlayerId))

        if radialAction == "rank" then
            imgui.SetCursorPos(imgui.ImVec2(20, 85))
            imgui.Text("Введите номер нового ранга:")
            imgui.SetCursorPos(imgui.ImVec2(20, 112))
            imgui.SetNextItemWidth(340)
            imgui.InputText("##radialrank", radialRank, 16)

        elseif radialAction == "fwarn" or radialAction == "uninvite" then
            imgui.SetCursorPos(imgui.ImVec2(20, 85))
            imgui.Text("Укажите причину:")
            imgui.SetCursorPos(imgui.ImVec2(20, 112))
            imgui.SetNextItemWidth(340)
            imgui.InputText("##radialreason", radialReason, 256)

        elseif radialAction == "fmute" then
            imgui.SetCursorPos(imgui.ImVec2(20, 80))
            imgui.Text("Срок мута:")
            imgui.SetCursorPos(imgui.ImVec2(20, 105))
            imgui.SetNextItemWidth(340)
            imgui.InputText("##radialduration", radialDuration, 32)

            imgui.SetCursorPos(imgui.ImVec2(20, 145))
            imgui.Text("Причина:")
            imgui.SetCursorPos(imgui.ImVec2(20, 170))
            imgui.SetNextItemWidth(340)
            imgui.InputText("##radialreason", radialReason, 256)

        elseif radialAction == "custom" then
            imgui.SetCursorPos(imgui.ImVec2(20, 85))
            imgui.Text("Пользовательское действие")
            imgui.SetCursorPos(imgui.ImVec2(20, 112))
            imgui.Text("ID игрока: " .. tostring(radialPlayerId))
        end

        if radialButton("ВЫПОЛНИТЬ", 20, 225, 155, 35) then
            confirmRadialAction()
        end

        if radialButton("НАЗАД", 210, 225, 155, 35) then
            radialMode = "menu"
        end

    elseif isCustom then
        imgui.SetCursorPos(imgui.ImVec2(20, 15))
        imgui.Text("СОЗДАНИЕ СВОЕГО ДЕЙСТВИЯ")

        imgui.SetCursorPos(imgui.ImVec2(20, 48))
        imgui.Text("Название кнопки:")

        imgui.SetCursorPos(imgui.ImVec2(20, 70))
        imgui.SetNextItemWidth(430)
        imgui.InputText("##customname", customName, 128)

        imgui.SetCursorPos(imgui.ImVec2(20, 105))
        imgui.Text("RP-отыгровка (каждая строка отдельно):")

        imgui.SetCursorPos(imgui.ImVec2(20, 130))
        imgui.InputTextMultiline(
            "##customrp",
            customRp,
            ffi.sizeof(customRp),
            imgui.ImVec2(430, 110)
        )

        imgui.SetCursorPos(imgui.ImVec2(20, 250))
        imgui.Text("Игровая команда:")

        imgui.SetCursorPos(imgui.ImVec2(20, 275))
        imgui.SetNextItemWidth(430)
        imgui.InputText("##customcommand", customCommand, 512)

        imgui.SetCursorPos(imgui.ImVec2(20, 315))
        imgui.Text("{id} {reason} {rank} {time}")

        if radialButton("СОХРАНИТЬ", 20, 365, 200, 35) then
            saveCustomRadialAction()
        end

        if radialButton("НАЗАД", 250, 365, 200, 35) then
            radialMode = "menu"
        end
    end

    imgui.End()
end

imgui.OnFrame(
    function()
        return showMenu[0] or radialOpen[0] or updateAvailable[0] or factionNoticeOpen[0] or setupOpen[0]
    end,
    function()
        LH_UI.applyTheme()
        if updateAvailable[0] then
            LH_UI.drawUpdateWindow()
        end
        if factionNoticeOpen[0] then
            LH_UI.drawFactionNoticeWindow()
        end
        if setupOpen[0] then
            LH_UI.drawSetupWindow()
        end
        if radialOpen[0] then
            LH_UI.drawRadialMenu()
        elseif showMenu[0] then
            LH_UI.drawMenu()
        end
    end
)

function main()
    repeat wait(0) until isSampAvailable()

    if lastUpdateVersion then
        sampAddChatMessage(u8:decode("{6495ED}[Leader Helper] {00FF7F}Скрипт успешно обновлён до версии " .. lastUpdateVersion), -1)
        lastUpdateVersion = nil
    else
        notify("success", "Скрипт запущен! /ltools — меню")
    end
    
    lua_thread.create(function()
        wait(2000)
        local updated, ver = checkUpdate()
        if updated then
            sampAddChatMessage(
                u8:decode("{6495ED}[Leader Helper] {FFD700}Доступно обновление " .. tostring(ver)),
                -1
            )
        end
    end)

    sampRegisterChatCommand("ltools", function()
        if radialOpen[0] then
            closeRadial()
        end

        if setupOpen[0] then
            setupOpen[0] = false
            return
        end

        local factionIndex = tonumber(cfg.general.faction) or 0
        local factionKnown = factionIndex > 0 and factionTags[factionIndex] ~= nil
        if not factionKnown then
            showMenu[0] = false
            factionNoticeOpen[0] = true
            return
        end
        factionNoticeOpen[0] = false
        showMenu[0] = not showMenu[0]
    end)

                                                                  
    registerBindCommand = function(bindIndex)
        local bind = getBind(bindIndex)
        if not bind then return end
        local commandName = trim(tostring(bind.triggerCommand or "")):gsub("^/", "")
        if commandName == "" or not commandName:match("^[%w_]+$") then return end
        if sampUnregisterChatCommand then pcall(sampUnregisterChatCommand, commandName) end
        sampRegisterChatCommand(commandName, function(param)
            local selected = getBind(bindIndex)
            if not selected then return end
            if sequenceRunning then notify("error", "Дождись завершения текущего бинда."); return end
            local supplied = trim(tostring(param or ""))
            local playerId = supplied:match("^(%d+)") or supplied
            local argTemplate = tostring(selected.triggerArgs or "")
            if trim(argTemplate) == "" then argTemplate = supplied end
            argTemplate = argTemplate:gsub("{args}", function() return supplied end)
                :gsub("{id}", function() return playerId end)
            local runBind = {}
            for k, v in pairs(selected) do runBind[k] = v end
            runBind.bindIndex = bindIndex
            runBind.commands = encodeForIni(decodeFromIni(tostring(selected.commands or ""))
                :gsub("{args}", function() return argTemplate end)
                :gsub("{id}", function() return playerId end))
            lua_thread.create(function() runSequence(runBind) end)
        end)
    end
    for bindIndex = 1, cfg.binds.count do registerBindCommand(bindIndex) end

    sampRegisterChatCommand("linv", function(param)
        local id = tonumber(trim(param or ""))

        if not id or id < 0 or id > 1000 or id ~= math.floor(id) then
            radialNotify("Использование: /linv [ID игрока]")
            return
        end

        if radialBusy then
            radialNotify("Сейчас выполняется другое действие!")
            return
        end

        radialPlayerId = id
        runRadialAction(
            "/me достал документы и подготовил заявление о вступлении в организацию.\n" ..
            "/do Документы готовы к оформлению.",
            "/invite " .. tostring(id),
            { id = tostring(id), reason = "", rank = "", time = "" },
            "invite"
        )
    end)

        local lastErrorAt = 0

    while true do
        wait(100)

        if statsRequestPending and not statsRequestActive then
            statsRequestPending = false
            statsRequestActive = true
            statsCapture = true
            statsLines = {}
            statsRequestStarted = os.clock()
            sampSendChat("/stats")
        end

        if statsRequestActive and (os.clock() - statsRequestStarted) >= 4.0 then
            finishStatsRequest()
        end

        local interviewNow = os.date("*t")
        if isEnabled(cfg.interview.booked) and not interviewRunning
            and interviewNow.hour == (tonumber(cfg.interview.bookedHour) or tonumber(cfg.interview.hour) or 12)
            and interviewNow.min == (tonumber(cfg.interview.bookedMinute) or tonumber(cfg.interview.minute) or 0)
            and interviewNow.sec <= 2 then
            local ikey = os.date("%Y%m%d") .. string.format("%02d:%02d", interviewNow.hour, interviewNow.min)
            if lastInterviewKey ~= ikey then lastInterviewKey = ikey; saveGeneral(); startInterview() end
        end

    end
end
