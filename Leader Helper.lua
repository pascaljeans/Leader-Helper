script_name("Leader Helper")
script_author("Pascal Jeans")

local imgui = require 'mimgui'
local ffi = require 'ffi'
local ini = require 'inicfg'
local encoding = require 'encoding'
local lfs = require 'lfs'
local sampev = require 'samp.events'

local SCRIPT_VERSION = "0.9.2"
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
    s.WindowRounding = 14.0;  s.FrameRounding = 8.0
    s.ChildRounding = 10.0;   s.PopupRounding = 10.0
    s.ScrollbarRounding = 8.0; s.GrabRounding = 8.0
    s.WindowBorderSize = 0.0;  s.FrameBorderSize = 0.0; s.PopupBorderSize = 0.0
    s.WindowPadding = imgui.ImVec2(18, 16)
    s.FramePadding  = imgui.ImVec2(10, 8)
    s.ItemSpacing   = imgui.ImVec2(9, 8)
    s.ItemInnerSpacing = imgui.ImVec2(6, 6)

    s.Colors[imgui.Col.WindowBg]      = imgui.ImVec4(0.055, 0.065, 0.095, 0.94)
    s.Colors[imgui.Col.TitleBg]       = imgui.ImVec4(0.045, 0.055, 0.085, 0.98)
    s.Colors[imgui.Col.TitleBgActive] = imgui.ImVec4(0.065, 0.080, 0.120, 0.98)
    s.Colors[imgui.Col.FrameBg]        = imgui.ImVec4(0.075, 0.095, 0.145, 0.70)
    s.Colors[imgui.Col.FrameBgHovered] = imgui.ImVec4(0.115, 0.155, 0.235, 0.80)
    s.Colors[imgui.Col.FrameBgActive]  = imgui.ImVec4(0.145, 0.195, 0.295, 0.90)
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

local function drawAnimBg()
                                                                               
end
local function gradSep()
    imgui.Spacing()
    imgui.Separator()
    imgui.Spacing()
end
local function secTitle(text)
    -- ImGui window font scaling is local to this draw call; reset immediately
    -- so only section headings are enlarged.
    imgui.SetWindowFontScale(1.22)
    imgui.TextColored(imgui.ImVec4(0.45, 0.72, 1.0, 1.0), tostring(text))
    imgui.SetWindowFontScale(1.0)
end
local function accBtn(text, size, variant)
    return imgui.Button(tostring(text), size)
end
local function redBtn(text, size)
    return imgui.Button(tostring(text), size)
end
local function greenBtn(text, size)
    return imgui.Button(tostring(text), size)
end
local function grayBtn(text, size)
    return imgui.Button(tostring(text), size)
end
local function drawTabBar()
    local names = {"Главное меню", "Биндер", "Собеседование", "Настройки"}
    for idx, name in ipairs(names) do
        if idx > 1 then imgui.SameLine() end
        local selected = (idx == currentTab)
        if selected then
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.32, 0.52, 1.0))
        end
        if imgui.Button(name, imgui.ImVec2(190, 38)) then currentTab = idx end
        if selected then imgui.PopStyleColor() end
    end
    imgui.Separator()
end
local function drawStatusDot(running)
    imgui.Text(running and "[●]" or "[○]")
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
    local b = getBind(index)
    if not b then return end
    if sampUnregisterChatCommand then
        for i = 1, cfg.binds.count do
            local old = getBind(i)
            local oldCommand = old and trim(tostring(old.triggerCommand or "")):gsub("^/", "") or ""
            if oldCommand ~= "" then pcall(sampUnregisterChatCommand, oldCommand) end
        end
    end
    for i = index, cfg.binds.count - 1 do cfg["bind" .. tostring(i)] = cfg["bind" .. tostring(i + 1)] end
    cfg["bind" .. tostring(cfg.binds.count)] = nil
    cfg.binds.count = math.max(0, cfg.binds.count - 1)
    if selectedBindIndex == index then selectedBindIndex = 0
    elseif selectedBindIndex > index then selectedBindIndex = selectedBindIndex - 1 end
    if registerBindCommand then
        for i = 1, cfg.binds.count do registerBindCommand(i) end
    end
    ini.save(cfg, CONFIG_FILE)
    notify("success", "Бинд удалён.")
end

local function drawEditorTab()
    secTitle("КОМАНДЫ И БИНДЫ")
    imgui.TextWrapped("Создай отдельный бинд: задай его название, команду вызова, аргументы и последовательность действий. После сохранения он сразу доступен в чате.")
    imgui.Spacing()
    if accBtn("+ СОЗДАТЬ НОВУЮ КОМАНДУ (БИНД)", imgui.ImVec2(800, 42), 0) then openBindEditor(0) end
    gradSep()
    secTitle("МОИ БИНДЫ")
    imgui.BeginChild("##bind_list", imgui.ImVec2(800, 360), true)
    if cfg.binds.count == 0 then
        imgui.TextWrapped("Пока нет созданных биндов. Нажми «Создать новую команду (бинд)».")
    end
    for i = 1, cfg.binds.count do
        local b = getBind(i)
        if b then
            local isSelected = selectedBindIndex == i
            local bindLabel = string.format("%s   /%s##bind_%d", tostring(b.name), tostring(b.triggerCommand), i)
            -- Ограничиваем ширину строки, чтобы кнопки оставались внутри списка и получали клики.
            if imgui.Selectable(bindLabel, isSelected, 0, imgui.ImVec2(490, 28)) then
                selectedBindIndex = i
            end
            imgui.SameLine()
            if imgui.Button("Изменить##edit_bind_" .. tostring(i), imgui.ImVec2(100, 26)) then
                openBindEditor(i)
            end
            imgui.SameLine()
            if imgui.Button("Удалить##remove_bind_" .. tostring(i), imgui.ImVec2(85, 26)) then
                bindDeleteIndex = i
                imgui.OpenPopup("delete_bind_popup")
            end
        end
    end
    imgui.EndChild()
    if selectedBindIndex > 0 and getBind(selectedBindIndex) then
        local b = getBind(selectedBindIndex)
        imgui.Text("Вызов: /" .. tostring(b.triggerCommand) .. (trim(tostring(b.triggerArgs or "")) ~= "" and (" " .. tostring(b.triggerArgs)) or " [аргументы]"))
        imgui.Text("Действий: " .. tostring(#getCommands(decodeFromIni(b.commands or ""))) .. " | Задержка: " .. tostring(b.delay) .. " сек.")
    end
    if imgui.BeginPopup("delete_bind_popup") then
        imgui.Text("Удалить выбранный бинд?")
        if imgui.Button("Удалить", imgui.ImVec2(120, 30)) then deleteBind(bindDeleteIndex); imgui.CloseCurrentPopup() end
        imgui.SameLine()
        if imgui.Button("Отмена", imgui.ImVec2(120, 30)) then imgui.CloseCurrentPopup() end
        imgui.EndPopup()
    end
    if bindEditorOpen then
        imgui.OpenPopup("bind_editor_popup")
        bindEditorOpen = false
    end
    if imgui.BeginPopupModal("bind_editor_popup", nil, imgui.WindowFlags.AlwaysAutoResize) then
        imgui.Text(editingBindIndex == 0 and "СОЗДАНИЕ НОВОГО БИНДА" or "РЕДАКТИРОВАНИЕ БИНДА")
        imgui.Text("Название команды:")
        imgui.SetNextItemWidth(520); imgui.InputText("##bind_name", bindNameBuf, ffi.sizeof(bindNameBuf))
        imgui.Text("Команда вызова (например /mybind):")
        imgui.SetNextItemWidth(520); imgui.InputText("##bind_trigger", bindTriggerBuf, ffi.sizeof(bindTriggerBuf))
        imgui.Text("Шаблон аргументов (необязательно; доступны {args} и {id}):")
        imgui.SetNextItemWidth(520); imgui.InputText("##bind_args", bindArgsBuf, ffi.sizeof(bindArgsBuf))
        imgui.Text("Действия при вызове команды — по одному на строку:")
        imgui.SetNextItemWidth(520); imgui.InputTextMultiline("##bind_actions", bindActionsBuf, ffi.sizeof(bindActionsBuf), imgui.ImVec2(520, 150))
        imgui.Text("Задержка между действиями (сек.):")
        imgui.SetNextItemWidth(120); imgui.InputText("##bind_delay", bindDelayBuf, ffi.sizeof(bindDelayBuf))
        imgui.Checkbox("Отправлять /time", bindUseTime)
        imgui.SameLine(); imgui.Text("После строки №")
        imgui.SameLine(); imgui.SetNextItemWidth(65); imgui.InputText("##bind_time_after", bindTimeAfterBuf, ffi.sizeof(bindTimeAfterBuf))
        imgui.Checkbox("Сделать скриншот", bindUseScreenshot)
        imgui.Text("После строки № / задержка (мс):")
        imgui.SetNextItemWidth(65); imgui.InputText("##bind_screen_after", bindScreenshotAfterBuf, ffi.sizeof(bindScreenshotAfterBuf))
        imgui.SameLine(); imgui.SetNextItemWidth(75); imgui.InputText("##bind_screen_delay", bindScreenshotDelayBuf, ffi.sizeof(bindScreenshotDelayBuf))
        imgui.Text("Папка скриншотов:")
        imgui.SetNextItemWidth(300); imgui.InputText("##bind_screen_folder", bindScreenshotFolderBuf, ffi.sizeof(bindScreenshotFolderBuf))
        if imgui.Button(editingBindIndex == 0 and "СОЗДАТЬ БИНД" or "СОХРАНИТЬ ИЗМЕНЕНИЯ", imgui.ImVec2(250, 34)) then
            if saveBindFromEditor() then imgui.CloseCurrentPopup() end
        end
        imgui.SameLine()
        if imgui.Button("ОТМЕНА", imgui.ImVec2(150, 34)) then imgui.CloseCurrentPopup() end
        imgui.EndPopup()
    end
end

local function drawInterviewTab()
    secTitle("АВТОМАТИЧЕСКОЕ СОБЕСЕДОВАНИЕ")
    imgui.Text("Фракционный тег: " .. tostring(cfg.general.tag ~= "" and cfg.general.tag or "Не установлен"))

    gradSep()
    imgui.Text("Забронировать одно собеседование на выбранное время:")
    local hour = tonumber(cfg.interview.hour) or 12
    imgui.PushItemWidth(100)
    if imgui.BeginCombo("##interviewhour", string.format("%02d", hour)) then
        for h = 0, 23 do
            local label = string.format("%02d", h)
            if imgui.Selectable(label, h == hour) then cfg.interview.hour = h; ini.save(cfg, CONFIG_FILE) end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth(); imgui.SameLine(); imgui.Text(":"); imgui.SameLine()
    local minuteItems = {"00", "10", "20", "30", "40", "50"}
    local currentMinute = math.floor((tonumber(cfg.interview.minute) or 0) / 10) + 1
    imgui.PushItemWidth(100)
    if imgui.BeginCombo("##interviewminute", minuteItems[currentMinute] or "00") then
        for i, value in ipairs(minuteItems) do
            if imgui.Selectable(value, i == currentMinute) then cfg.interview.minute = (i - 1) * 10; ini.save(cfg, CONFIG_FILE) end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    if isEnabled(cfg.interview.booked) then
        imgui.TextColored(imgui.ImVec4(0.35, 0.9, 0.55, 1), "Забито собеседование на " .. tostring(cfg.interview.bookedAt or ""))
        if redBtn("ОТМЕНИТЬ ЗАБИВ", imgui.ImVec2(265, 36)) then cfg.interview.booked = "false"; cfg.interview.bookedAt = ""; ini.save(cfg, CONFIG_FILE); notify("info", "Забив собеседования отменён.") end
    else
        if greenBtn("ЗАБИТЬ СОБЕСЕДОВАНИЕ", imgui.ImVec2(265, 36)) then
            cfg.interview.booked = "true"
            cfg.interview.bookedHour = tonumber(cfg.interview.hour) or 12
            cfg.interview.bookedMinute = tonumber(cfg.interview.minute) or 0
            cfg.interview.bookedAt = string.format("%02d:%02d", cfg.interview.bookedHour, cfg.interview.bookedMinute)
            ini.save(cfg, CONFIG_FILE); notify("success", "Собеседование забито на " .. cfg.interview.bookedAt .. " и будет отправлено один раз.")
        end
    end
    local useTime = ffi.new("bool[1]", isEnabled(cfg.interview.useTime))
    if imgui.Checkbox("Отправлять /time после собеседования", useTime) then
        cfg.interview.useTime = tostring(useTime[0])
    end
    gradSep()
    imgui.Text("Шаблон сообщений. Переменные: {tag}, {organization}, {nick}")
    imgui.PushItemWidth(800)
    imgui.InputTextMultiline("##lhinterviewtext", interviewBuffer, ffi.sizeof(interviewBuffer), imgui.ImVec2(800, 210))
    imgui.PopItemWidth()
    if accBtn("СОХРАНИТЬ СЦЕНАРИЙ", imgui.ImVec2(265, 38), 0) then
        saveGeneral()
        cfg.interview.useTime = tostring(useTime[0])
        ini.save(cfg, CONFIG_FILE)
        notify("success", "Сценарий собеседования сохранён.")
    end
end

local function drawMainTab()
    secTitle("ГЛАВНОЕ МЕНЮ — ДАННЫЕ ПЕРСОНАЖА")
    imgui.Text("ВЫБОР ФРАКЦИИ И ФРАКЦИОННОГО ТЕГА")
    local current = tonumber(cfg.general.faction) or 0
    imgui.PushItemWidth(740)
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
    imgui.Text("Тег: " .. (cfg.general.tag ~= "" and cfg.general.tag or "Не установлен — сообщения с тегом заблокированы"))
    imgui.Separator()
    imgui.Text("Ник персонажа: " .. tostring(detectedNick))
    imgui.Text("Фракция: " .. tostring(detectedFaction) .. "  |  Тег: " .. tostring(cfg.general.tag ~= "" and cfg.general.tag or "Не установлен"))
    imgui.Text("Введи ник вручную, если нужно заменить определённый:")
    local manualNick = ffi.new("char[64]", tostring(cfg.general.characterNick or detectedNick or ""))
    imgui.PushItemWidth(300)
    if imgui.InputText("##manualnick", manualNick, 64) then cfg.general.characterNick = ffi.string(manualNick) end
    imgui.PopItemWidth()
    if accBtn("СОХРАНИТЬ НИК", imgui.ImVec2(200, 34), 0) then
        local n = trim(ffi.string(manualNick)); if n ~= "" then detectedNick = n; cfg.general.characterNick = n; cfg.general.nickManual = "true"; ini.save(cfg, CONFIG_FILE); notify("success", "Ник сохранён: " .. n) end
    end
    -- Кнопка обновления занимает отдельную строку: прежняя ширина 800 px
    -- вместе с кнопкой сохранения ника выходила за правую границу окна.
    if accBtn("ОПРЕДЕЛИТЬ / ОБНОВИТЬ ДАННЫЕ", imgui.ImVec2(800, 38), 1) then requestStats() end
    gradSep()
    if imgui.CollapsingHeader("ПОЛНЫЕ ДАННЫЕ ИЗ /STATS") then
        imgui.BeginChild("##characterstats", imgui.ImVec2(810, 300), true)
        for line in (detectedStatsText .. "\n"):gmatch("(.-)\n") do
            if trim(line) ~= "" then imgui.TextWrapped(line) end
        end
        imgui.EndChild()
    end
end

local function drawSettingsTab()
    secTitle("ОБЩИЕ НАСТРОЙКИ LEADER HELPER")
    gradSep()
    gradSep()
    secTitle("ИНТЕРФЕЙС И УПРАВЛЕНИЕ")
    cfg.ui = cfg.ui or { accent = "Синий", compact = "false" }
cfg.ui.r = tonumber(cfg.ui.r) or 0.13
cfg.ui.g = tonumber(cfg.ui.g) or 0.26
cfg.ui.b = tonumber(cfg.ui.b) or 0.46
    imgui.Text("Цвет интерфейса — выбери оттенок в палитре:")
    local colorBuf = ffi.new("float[3]", {cfg.ui.r, cfg.ui.g, cfg.ui.b})
    if imgui.ColorEdit3("##customaccent", colorBuf) then
        cfg.ui.r, cfg.ui.g, cfg.ui.b = tonumber(colorBuf[0]), tonumber(colorBuf[1]), tonumber(colorBuf[2])
        ini.save(cfg, CONFIG_FILE)
    end
    local compact = ffi.new("bool[1]", isEnabled(cfg.ui.compact))
    if imgui.Checkbox("Компактный интерфейс", compact) then cfg.ui.compact = tostring(compact[0]); ini.save(cfg, CONFIG_FILE) end
    imgui.Text("Версия: " .. SCRIPT_VERSION)
    gradSep()
    if accBtn("СОХРАНИТЬ ОБЩИЕ НАСТРОЙКИ", imgui.ImVec2(800, 40), 1) then
        saveGeneral()
        notify("success", "Общие настройки сохранены.")
    end
end

local function drawMenu()
    local style = imgui.GetStyle()
    local r, g, b = cfg.ui.r or 0.13, cfg.ui.g or 0.26, cfg.ui.b or 0.46
    style.Colors[imgui.Col.Button] = imgui.ImVec4(r, g, b, 0.88)
    style.Colors[imgui.Col.ButtonHovered] = imgui.ImVec4(math.min(1, r + 0.12), math.min(1, g + 0.12), math.min(1, b + 0.12), 0.96)
    style.Colors[imgui.Col.ButtonActive] = imgui.ImVec4(math.max(0, r - 0.04), math.max(0, g - 0.04), math.max(0, b - 0.04), 1.0)
    style.Colors[imgui.Col.Header] = imgui.ImVec4(r, g, b, 0.48)
    style.Colors[imgui.Col.HeaderHovered] = imgui.ImVec4(math.min(1, r + 0.10), math.min(1, g + 0.10), math.min(1, b + 0.10), 0.72)
    style.Colors[imgui.Col.HeaderActive] = imgui.ImVec4(r, g, b, 0.82)
    style.Colors[imgui.Col.CheckMark] = imgui.ImVec4(r, g, b, 1.0)
    if myFont then imgui.PushFont(myFont) end
    local compactUi = cfg.ui and isEnabled(cfg.ui.compact)
    imgui.SetNextWindowSize(imgui.ImVec2(860, compactUi and 720 or 900), imgui.Cond.Always)
    imgui.Begin("Leader Helper", showMenu, imgui.WindowFlags.NoResize)

    drawAnimBg()
    drawTabBar()

    if currentTab == 1 then drawMainTab()
    elseif currentTab == 2 then
        drawEditorTab()
    elseif currentTab == 3 then drawInterviewTab()
    else drawSettingsTab() end

    imgui.End()
    if myFont then imgui.PopFont() end
end

local function drawSetupWindow()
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

    if imgui.Button((statsRequestActive or statsRequestPending) and "ОЖИДАНИЕ..." or "Настроить автоматически через /stats", imgui.ImVec2(460, 42)) then
        if not statsRequestActive and not statsRequestPending then
            statsSetupFlow = true
            setupStatus = "Отправляю /stats и анализирую ответ..."
            requestStats()
        end
    end

    if imgui.Button("ЗАКРЫТЬ", imgui.ImVec2(460, 34)) then
        setupOpen[0] = false
    end

    imgui.End()
    if myFont then imgui.PopFont() end
end

local function drawUpdateWindow()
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
    imgui.TextColored(imgui.ImVec4(0.55, 0.85, 1.0, 1.0), "ДОСТУПНО ОБНОВЛЕНИЕ")

    imgui.SetCursorPos(imgui.ImVec2(20, 55))
    imgui.Text("Текущая версия: " .. SCRIPT_VERSION)
    imgui.SetCursorPos(imgui.ImVec2(20, 80))
    imgui.TextColored(
        imgui.ImVec4(0.3, 1.0, 0.5, 1.0),
        "Новая версия: " .. updateRemoteVer
    )

    imgui.SetCursorPos(imgui.ImVec2(20, 115))
    imgui.TextWrapped("Обновить скрипт сейчас?")

    imgui.SetCursorPos(imgui.ImVec2(20, 200))
    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.12, 0.45, 0.20, 0.90))
    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.18, 0.55, 0.28, 0.95))
    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.08, 0.38, 0.15, 1.0))
    if imgui.Button("ОБНОВИТЬ", imgui.ImVec2(200, 38)) then
        applyUpdate()
    end
    imgui.PopStyleColor(3)

    imgui.SameLine()

    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.30, 0.30, 0.30, 0.75))
    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.40, 0.40, 0.40, 0.85))
    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.25, 0.25, 0.25, 1.0))
    if imgui.Button("ПОЗЖЕ", imgui.ImVec2(200, 38)) then
        updateAvailable[0] = false
        if fileExists(TEMP_SCRIPT) then os.remove(TEMP_SCRIPT) end
    end
    imgui.PopStyleColor(3)

    imgui.End()
    if myFont then imgui.PopFont() end
end

local function radialButton(label, x, y, width, height)
    imgui.SetCursorPos(imgui.ImVec2(x, y))
    return imgui.Button(tostring(label), imgui.ImVec2(width, height))
end

local function drawRadialMenu()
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

        dl:AddCircle(imgui.ImVec2(cx, cy), ringRadius, rgba(0.25, 0.55, 0.95, 0.55), 90, 2)

        dl:AddCircleFilled(imgui.ImVec2(cx, cy), centerRadius, rgba(0.055, 0.085, 0.14, 0.98), 90)
        dl:AddCircle(imgui.ImVec2(cx, cy), centerRadius, rgba(0.25, 0.55, 0.95, 0.9), 90, 2)

        imgui.SetCursorPos(imgui.ImVec2(215, 240))
        imgui.Text("LEADER")

        imgui.SetCursorPos(imgui.ImVec2(221, 265))
        imgui.Text("ID: " .. tostring(radialPlayerId))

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
        return showMenu[0] or radialOpen[0] or updateAvailable[0]
    end,
    function()
        if updateAvailable[0] then
            drawUpdateWindow()
        end
        if radialOpen[0] then
            drawRadialMenu()
        elseif showMenu[0] then
            drawMenu()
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

        showMenu[0] = not showMenu[0]
        if showMenu[0] and cfg.general.setupComplete ~= "true" then currentTab = 1 end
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

    sampRegisterChatCommand("lh", function(param)
        local id = tonumber(trim(param or ""))

        if not id or id < 0 or id > 1000 or id ~= math.floor(id) then
            radialNotify("Использование: /lh [ID игрока]")
            return
        end

        if radialBusy then
            radialNotify("Сейчас выполняется другое действие!")
            return
        end

        showMenu[0] = false
        setupOpen[0] = false

        radialPlayerId = id
        radialMode = "menu"
        radialOpen[0] = true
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
