-- Noobs Kill List
-- World of Warcraft: Forever (Interface 16001)
--
-- Keeps a list of players you want to remember. When one of them appears on
-- your nameplates or you target them, you get a chat warning and a sound.
--
-- Add players by right-clicking their portrait (target frame), clicking the
-- small button on the target frame, or with /nkl add.

local addonName, NS = ...

local DATE_FORMAT = "!%Y-%m-%d %H:%M"

local DEFAULT_OPTIONS = {
    notifyChat = true,        -- chat warning when a listed player is seen
    notifySound = true,       -- sound with the warning
    notifyOnTarget = true,    -- also count/notify when you target them
    rightClickMenu = true,    -- open our menu on right-click of target frame
    plusButton = true,        -- show the small add/remove button on target frame
    guildSync = true,         -- auto-share list with guildmates running this addon
    renotifySeconds = 30,     -- minimum gap between warnings for same player
    maxEntries = 200,         -- list capacity
}

local DB = nil -- SavedVariables, set on ADDON_LOADED

local runtime = {
    byName = {},       -- normalized "name surname" -> entry
    byGuid = {},       -- GUID -> entry
    lastNotified = {}, -- normalized name -> GetTime() of last warning
    targetHooked = false,
    plusFrame = nil,
    syncAnnounced = false,
    incoming = {},     -- syncID -> { total, received, parts } for chunk reassembly
}

---------------------------------------------------------------------
-- helpers

local function isSecret(value)
    if issecretvalue then
        return issecretvalue(value)
    end
    return false
end

local function trim(text)
    return (text:gsub("^%s*(.-)%s*$", "%1"))
end

local function normalizeName(name, surname)
    local full = trim((name or "") .. " " .. (surname or ""))
    full = full:gsub("%s+", " ")
    return full:lower()
end

local function displayName(entry)
    local name = entry.name or ""
    local surname = entry.surname or ""
    if surname ~= "" then
        return name .. " " .. surname
    end
    return name
end

local function safeUnitName(unit)
    if not unit then
        return nil
    end
    local ok, name, surname = pcall(UnitName, unit)
    if not ok or isSecret(name) then
        return nil
    end
    return name, surname or ""
end

local function safeUnitGUID(unit)
    if not unit then
        return nil
    end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or isSecret(guid) then
        return nil
    end
    return guid
end

local function isPlayerUnit(unit)
    local ok, result = pcall(UnitIsPlayer, unit)
    return (ok and result) and true or false
end

local function isSelfUnit(unit)
    if unit == "player" then
        return true
    end
    if UnitIsUnit then
        local ok, result = pcall(UnitIsUnit, unit, "player")
        return (ok and result) and true or false
    end
    return false
end

local function chat(message)
    print("|cffcc4444Noobs Kill List:|r " .. message)
end

local function nowStamp()
    if date then
        return date(DATE_FORMAT)
    end
    return "?"
end

---------------------------------------------------------------------
-- database

local ensureSyncID -- forward declaration; real definition in the guild sync section

local function rebuildIndex()
    runtime.byName = {}
    runtime.byGuid = {}
    for _, entry in ipairs(DB.entries) do
        runtime.byName[normalizeName(entry.name, entry.surname)] = entry
        if entry.guid then
            runtime.byGuid[entry.guid] = entry
        end
    end
end

local function initDB()
    NoobsKillListDB = NoobsKillListDB or {}
    DB = NoobsKillListDB
    if type(DB.entries) ~= "table" then
        DB.entries = {}
    end
    if type(DB.options) ~= "table" then
        DB.options = {}
    end
    for key, value in pairs(DEFAULT_OPTIONS) do
        if DB.options[key] == nil then
            DB.options[key] = value
        end
    end
    rebuildIndex()
    ensureSyncID()
end

---------------------------------------------------------------------
-- list operations

function NS:AddPlayer(unit)
    if not DB then
        return false, "Addons are still loading; try again in a moment."
    end
    if not isPlayerUnit(unit) then
        return false, "That unit is not a player."
    end
    if isSelfUnit(unit) then
        return false, "You cannot add yourself to your own kill list."
    end

    local name, surname = safeUnitName(unit)
    if not name then
        return false, "The player's name is hidden right now (restricted context). Try again outside combat or outside an instance."
    end

    local key = normalizeName(name, surname)
    if runtime.byName[key] then
        return false, displayName({ name = name, surname = surname }) .. " is already on your list."
    end
    if #DB.entries >= DB.options.maxEntries then
        return false, ("The list is full (%d entries). Remove some entries first."):format(DB.options.maxEntries)
    end

    local entry = {
        name = name,
        surname = surname,
        guid = safeUnitGUID(unit),
        added = nowStamp(),
        encounters = 0,
        lastSeen = nil,
    }
    table.insert(DB.entries, entry)
    runtime.byName[key] = entry
    if entry.guid then
        runtime.byGuid[entry.guid] = entry
    end

    if DB.options.guildSync then
        NS:SendEntrySync(entry)
    end

    return true, ("Added %s to the kill list."):format(displayName(entry))
end

function NS:RemovePlayer(query)
    if not DB then
        return false, "Addons are still loading; try again in a moment."
    end
    query = trim((query or ""):lower())
    if query == "" then
        return false, "Who should I remove? Use /nkl remove <name>."
    end

    for index, entry in ipairs(DB.entries) do
        local key = normalizeName(entry.name, entry.surname)
        if key == query or key:find(query, 1, true) then
            table.remove(DB.entries, index)
            runtime.byName[key] = nil
            if entry.guid then
                runtime.byGuid[entry.guid] = nil
            end
            return true, ("Removed %s from the kill list."):format(displayName(entry))
        end
    end
    return false, ("No list entry matches '%s'."):format(query)
end

function NS:ClearList()
    if not DB then
        return
    end
    local count = #DB.entries
    DB.entries = {}
    rebuildIndex()
    runtime.lastNotified = {}
    chat(("Cleared the kill list (%d entries removed)."):format(count))
end

function NS:PrintList()
    if not DB then
        return
    end
    if #DB.entries == 0 then
        chat("Your kill list is empty. Right-click an enemy player's portrait, or use /nkl add while they are targeted.")
        return
    end
    chat(("%d entr%s on the kill list:"):format(#DB.entries, (#DB.entries == 1) and "y" or "ies"))
    for index, entry in ipairs(DB.entries) do
        local line = ("%d. %s - %d encounter%s"):format(
            index, displayName(entry), entry.encounters or 0,
            ((entry.encounters or 0) == 1) and "" or "s")
        if entry.lastSeen then
            line = line .. ", last seen " .. entry.lastSeen
        end
        if entry.source == "guild" then
            line = line .. " (from guild)"
        end
        if entry.added then
            line = line .. " (added " .. entry.added .. ")"
        end
        print("  " .. line)
    end
end

---------------------------------------------------------------------
-- encounter detection

function NS:OnEncounter(entry, source)
    entry.encounters = (entry.encounters or 0) + 1
    entry.lastSeen = nowStamp()

    local key = normalizeName(entry.name, entry.surname)
    local last = runtime.lastNotified[key]
    local cooldown = DB.options.renotifySeconds or 30
    if last and (GetTime() - last) < cooldown then
        return
    end
    runtime.lastNotified[key] = GetTime()

    if DB.options.notifyChat then
        chat(("%s spotted! (%s) Encounter #%d."):format(displayName(entry), source, entry.encounters))
    end
    if DB.options.notifySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
end

local function checkUnit(unit, source)
    if not DB or not unit then
        return
    end
    if not isPlayerUnit(unit) then
        return
    end
    -- Names can be secret in some Forever contexts; if we cannot read the
    -- name we cannot match, so stay silent rather than risk an error.
    local name, surname = safeUnitName(unit)
    if not name then
        return
    end

    local entry = runtime.byName[normalizeName(name, surname)]
    if not entry then
        local guid = safeUnitGUID(unit)
        if guid then
            entry = runtime.byGuid[guid]
        end
    end
    if entry then
        NS:OnEncounter(entry, source)
    end
end

---------------------------------------------------------------------
-- guild sync
--
-- Shares list entries with guildmates who also run this addon, using the
-- GUILD addon-message channel. Union-only merge: peers' entries are added
-- (marked "from guild"), but nothing is ever deleted by a sync.
-- Only name + surname + GUID are shared; encounter counts stay local.

local SYNC_PREFIX = "NKL"
local SYNC_VERSION = "NKL1"
local MAX_CHUNK_DATA = 190   -- keep total payload well under the 255-byte limit
local SYNC_CHUNK_DELAY = 0.35

local function schedule(delay, func)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, func)
    else
        func()
    end
end

ensureSyncID = function()
    if DB.syncID and type(DB.syncID) == "string" and #DB.syncID == 6 then
        return DB.syncID
    end
    local charset = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    local parts = {}
    for _ = 1, 6 do
        local idx = math.random(1, #charset)
        parts[#parts + 1] = charset:sub(idx, idx)
    end
    DB.syncID = table.concat(parts)
    return DB.syncID
end

local function registerPrefix()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, SYNC_PREFIX)
    end
end

local function sendAddon(payload)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
        return false
    end
    local result = C_ChatInfo.SendAddonMessage(SYNC_PREFIX, payload, "GUILD")
    -- SendAddonMessageResult: 0 = Success, 3 = AddonMessageThrottle, 8 = ChannelThrottle
    if result == 3 or result == 8 then
        schedule(1.5, function()
            if C_ChatInfo and C_ChatInfo.SendAddonMessage then
                C_ChatInfo.SendAddonMessage(SYNC_PREFIX, payload, "GUILD")
            end
        end)
    end
    return result == 0
end

local function serializeEntry(entry)
    return (entry.name or "") .. "," .. (entry.surname or "") .. "," .. (entry.guid or "")
end

local function serializeEntries(entries)
    local parts = {}
    for _, entry in ipairs(entries) do
        parts[#parts + 1] = serializeEntry(entry)
    end
    return table.concat(parts, ";")
end

local function sendSyncPayload(data)
    local syncID = ensureSyncID()
    local chunks = {}
    if data == "" then
        chunks[1] = ""
    else
        local start = 1
        while start <= #data do
            local stop = math.min(start + MAX_CHUNK_DATA - 1, #data)
            chunks[#chunks + 1] = data:sub(start, stop)
            start = stop + 1
        end
    end
    local total = #chunks
    for index, chunk in ipairs(chunks) do
        local payload = SYNC_VERSION .. "|" .. syncID .. "|SYNC|" .. index .. "|" .. total .. "|" .. chunk
        if index == 1 then
            sendAddon(payload)
        else
            schedule((index - 1) * SYNC_CHUNK_DELAY, function() sendAddon(payload) end)
        end
    end
end

function NS:SendFullSync()
    if not DB or not DB.options.guildSync then
        return
    end
    sendSyncPayload(serializeEntries(DB.entries))
end

function NS:SendEntrySync(entry)
    if not DB or not DB.options.guildSync then
        return
    end
    sendSyncPayload(serializeEntry(entry))
end

local function announcePresence()
    local syncID = ensureSyncID()
    sendAddon(SYNC_VERSION .. "|" .. syncID .. "|HELLO|1|1|")
    schedule(2, function() NS:SendFullSync() end)
end

local function mergeSyncedEntries(data)
    if not DB or data == "" then
        return 0
    end
    local added = 0
    for serialized in data:gmatch("[^;]+") do
        local name, surname, guid = serialized:match("^([^,]*),([^,]*),(.*)$")
        if name and name ~= "" then
            local key = normalizeName(name, surname)
            if not runtime.byName[key] then
                local entry = {
                    name = name,
                    surname = surname or "",
                    guid = (guid ~= "" and guid) or nil,
                    added = nowStamp(),
                    encounters = 0,
                    lastSeen = nil,
                    source = "guild",
                }
                table.insert(DB.entries, entry)
                runtime.byName[key] = entry
                if entry.guid then
                    runtime.byGuid[entry.guid] = entry
                end
                added = added + 1
            end
        end
    end
    return added
end

local function handleSyncMessage(syncID, index, total, chunk)
    local session = runtime.incoming[syncID]
    if not session then
        session = { total = tonumber(total) or 0, received = 0, parts = {} }
        runtime.incoming[syncID] = session
    end
    local number = tonumber(index)
    if session.total == 0 then
        session.total = tonumber(total) or 0
    end
    if number and number >= 1 and number <= session.total and not session.parts[number] then
        session.parts[number] = chunk
        session.received = session.received + 1
    end
    if session.total > 0 and session.received >= session.total then
        runtime.incoming[syncID] = nil
        local added = mergeSyncedEntries(table.concat(session.parts, ""))
        if added > 0 then
            chat(("Guild sync: added %d entr%s from guildmates."):format(added, added == 1 and "y" or "ies"))
        end
    end
end

local function onAddonMessage(prefix, text)
    if prefix ~= SYNC_PREFIX or not DB or type(text) ~= "string" then
        return
    end
    local version, syncID, msgType, index, total, chunk =
        text:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
    if version ~= SYNC_VERSION or syncID == nil or syncID == "" or syncID == DB.syncID then
        return
    end
    if msgType == "SYNC" then
        handleSyncMessage(syncID, index, total, chunk or "")
    elseif msgType == "HELLO" then
        -- A guildmate came online: share our list with them, staggered so a
        -- busy guild does not produce a message storm.
        schedule(math.random() * 2, function() NS:SendFullSync() end)
    end
end

---------------------------------------------------------------------
-- UI: right-click menu on the target frame

local function showTargetMenu(unit)
    if not isPlayerUnit(unit) then
        return
    end
    local name, surname = safeUnitName(unit)
    if not name then
        return
    end

    local entryInfo = { name = name, surname = surname }
    local shownName = displayName(entryInfo)
    local key = normalizeName(name, surname)
    local onList = runtime.byName[key] ~= nil

    if not MenuUtil or not MenuUtil.CreateContextMenu then
        return
    end

    MenuUtil.CreateContextMenu(nil, function(_owner, rootDescription)
        rootDescription:CreateTitle("Noobs Kill List")
        if onList then
            rootDescription:CreateButton("Remove " .. shownName .. " from list", function()
                local _ok, message = NS:RemovePlayer(key)
                chat(message)
            end)
        else
            rootDescription:CreateButton("Add " .. shownName .. " to kill list", function()
                local _ok, message = NS:AddPlayer(unit)
                chat(message)
            end)
        end
        rootDescription:CreateButton("Show kill list", function()
            NS:PrintList()
        end)
    end)
end

local function hookTargetFrame()
    if runtime.targetHooked then
        return
    end
    local frame = _G["TargetFrame"]
    if not frame or not frame.HookScript then
        return
    end
    runtime.targetHooked = true
    frame:HookScript("OnClick", function(self, button)
        if button ~= "RightButton" then
            return
        end
        if not DB or not DB.options.rightClickMenu then
            return
        end
        local unit = self.unit or "target"
        showTargetMenu(unit)
    end)
end

---------------------------------------------------------------------
-- UI: small add/remove button on the target frame

local function refreshPlusButton()
    local frame = runtime.plusFrame
    if not frame then
        return
    end
    local show = false
    if DB and DB.options.plusButton and UnitExists and UnitExists("target") then
        if isPlayerUnit("target") and not isSelfUnit("target") then
            show = true
        end
    end
    frame:SetShown(show)
end

local function createPlusButton()
    local frame = CreateFrame("Button", "NoobsKillListPlusButton", UIParent)
    frame:SetSize(18, 18)

    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.1, 0.1, 0.12, 0.85)

    local border = frame:CreateTexture(nil, "BORDER")
    border:SetAllPoints()
    border:SetColorTexture(0.8, 0.25, 0.25, 0.9)

    local plus = frame:CreateTexture(nil, "ARTWORK")
    plus:SetPoint("CENTER")
    plus:SetSize(10, 2)
    plus:SetColorTexture(0.95, 0.95, 0.95, 1)

    local plusVertical = frame:CreateTexture(nil, "ARTWORK")
    plusVertical:SetPoint("CENTER")
    plusVertical:SetSize(2, 10)
    plusVertical:SetColorTexture(0.95, 0.95, 0.95, 1)

    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", function(_self, button)
        if not DB then
            return
        end
        if button == "RightButton" then
            local name, surname = safeUnitName("target")
            if name then
                local _ok, message = NS:RemovePlayer(normalizeName(name, surname))
                chat(message)
            end
        else
            local _ok, message = NS:AddPlayer("target")
            chat(message)
        end
        refreshPlusButton()
    end)

    local anchor = _G["TargetFrame"]
    local portrait = anchor and anchor.TargetFrameContainer and anchor.TargetFrameContainer.Portrait
    if portrait then
        frame:SetPoint("BOTTOMRIGHT", portrait, "TOPRIGHT", 2, -2)
    else
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 240, -120)
    end
    frame:Hide()
    runtime.plusFrame = frame
end

---------------------------------------------------------------------
-- slash commands

local function showHelp()
    chat("Commands:")
    print("  /nkl add - add your current target to the kill list")
    print("  /nkl remove <name> - remove a list entry (partial name ok)")
    print("  /nkl list - show the kill list")
    print("  /nkl clear - remove every entry")
    print("  /nkl chat on|off - toggle chat warnings")
    print("  /nkl sound on|off - toggle the warning sound")
    print("  /nkl target on|off - notify when you target a listed player")
    print("  /nkl rightclick on|off - menu on right-click of the target portrait")
    print("  /nkl plusbutton on|off - the small add/remove button on the target frame")
    print("  /nkl guild on|off - share the list with guildmates running this addon")
    print("  /nkl options - open the addon options panel")
end

local function setOption(name, value)
    if value == "on" or value == "1" or value == "true" then
        DB.options[name] = true
        chat(name .. " enabled.")
    elseif value == "off" or value == "0" or value == "false" then
        DB.options[name] = false
        chat(name .. " disabled.")
    else
        chat(name .. " is " .. tostring(DB.options[name]) .. ". Use: on or off.")
    end
end

SLASH_NOOBSKILLIST1 = "/nkl"
SLASH_NOOBSKILLIST2 = "/killlist"

SlashCmdList["NOOBSKILLIST"] = function(input)
    if not DB then
        return
    end
    local command, rest = (input or ""):match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()
    rest = rest or ""

    if command == "" then
        showHelp()
    elseif command == "add" then
        local _ok, message = NS:AddPlayer("target")
        chat(message)
    elseif command == "remove" then
        local _ok, message = NS:RemovePlayer(rest)
        chat(message)
    elseif command == "list" then
        if NS.ToggleListFrame then
            NS.ToggleListFrame()
        else
            NS:PrintList()
        end
    elseif command == "clear" then
        NS:ClearList()
    elseif command == "chat" then
        setOption("notifyChat", rest:lower())
    elseif command == "sound" then
        setOption("notifySound", rest:lower())
    elseif command == "target" then
        setOption("notifyOnTarget", rest:lower())
    elseif command == "rightclick" then
        setOption("rightClickMenu", rest:lower())
    elseif command == "plusbutton" then
        setOption("plusButton", rest:lower())
        refreshPlusButton()
    elseif command == "guild" then
        local wasEnabled = DB.options.guildSync
        setOption("guildSync", rest:lower())
        if rest:lower() == "on" and not wasEnabled then
            announcePresence()
        end
    elseif command == "options" then
        if NS.OpenOptions then
            NS.OpenOptions()
        else
            chat("Open options under Esc -> Options -> AddOns -> Noobs Kill List.")
        end
    elseif command == "renotify" then
        local seconds = tonumber(rest)
        if seconds and seconds >= 0 then
            DB.options.renotifySeconds = seconds
            chat(("Renotify cooldown set to %d seconds."):format(seconds))
        else
            chat(("Renotify cooldown is %d seconds. Usage: /nkl renotify <seconds>"):format(DB.options.renotifySeconds or 30))
        end
    else
        chat("Unknown command '" .. command .. "'. Try /nkl for help.")
    end
end

---------------------------------------------------------------------
-- event frame

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("CHAT_MSG_ADDON")

events:SetScript("OnEvent", function(_self, event, ...)
    if event == "ADDON_LOADED" then
        local loadedAddon = ...
        if loadedAddon ~= addonName then
            return
        end
        initDB()
        createPlusButton()
        hookTargetFrame()
    elseif event == "PLAYER_ENTERING_WORLD" then
        if DB then
            refreshPlusButton()
            if DB.options.guildSync and not runtime.syncAnnounced then
                runtime.syncAnnounced = true
                registerPrefix()
                announcePresence()
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if not DB then
            return
        end
        refreshPlusButton()
        if DB.options.notifyOnTarget then
            checkUnit("target", "targeted")
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if not DB then
            return
        end
        local nameplateToken = ...
        checkUnit(nameplateToken, "sighted")
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text = ...
        onAddonMessage(prefix, text)
    end
end)