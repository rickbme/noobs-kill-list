-- Noobs Kill List — list window, minimap button, options panel
-- World of Warcraft: Forever (Interface 16001)

local addonName, NS = ...

local ROWS_PER_PAGE = 12
local FRAME_WIDTH = 460
local FRAME_HEIGHT = 520
local ROW_HEIGHT = 26

local ui = {
    initialized = false,
    frame = nil,
    minimapButton = nil,
    settingsCategory = nil,
    page = 1,
    rows = {},
    confirmingClear = false,
}

---------------------------------------------------------------------
-- small helpers

local function entryName(entry)
    local name = entry.name or ""
    local surname = entry.surname or ""
    if surname ~= "" then
        return name .. " " .. surname
    end
    return name
end

local function schedule(delay, func)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, func)
    else
        func()
    end
end

local function makeFontString(parent, point, relativeTo, relativePoint, x, y)
    local fs = parent:CreateFontString(nil, "ARTWORK")
    fs:SetPoint(point, relativeTo, relativePoint, x, y)
    if GameFontHighlightSmall then
        fs:SetFontObject(GameFontHighlightSmall)
    end
    return fs
end

---------------------------------------------------------------------
-- list window

local function refreshList()
    if not ui.frame or not NoobsKillListDB then
        return
    end
    local entries = NoobsKillListDB.entries
    local total = #entries
    local pages = math.max(1, math.ceil(total / ROWS_PER_PAGE))
    if ui.page > pages then
        ui.page = pages
    end
    if ui.page < 1 then
        ui.page = 1
    end

    ui.headerText:SetText(("%d entr%s on the kill list"):format(total, total == 1 and "y" or "ies"))

    local startIndex = (ui.page - 1) * ROWS_PER_PAGE + 1
    for index, row in ipairs(ui.rows) do
        local entry = entries[startIndex + index - 1]
        if entry then
            row:Show()
            row.nameText:SetText(entryName(entry))
            local info = ("%d encounter%s"):format(entry.encounters or 0, ((entry.encounters or 0) == 1) and "" or "s")
            if entry.lastSeen then
                info = info .. " - last seen " .. entry.lastSeen
            end
            if entry.source == "guild" then
                info = info .. " (from guild)"
            end
            row.infoText:SetText(info)
            row.entry = entry
        else
            row:Hide()
            row.entry = nil
        end
    end

    ui.pageText:SetText(("Page %d/%d"):format(ui.page, pages))
    ui.clearText:SetText(ui.confirmingClear and "Really clear? Click again" or "Clear list")
end

function NS:RefreshList()
    refreshList()
end

function NS:ToggleListFrame()
    if not ui.frame then
        return
    end
    if ui.frame:IsShown() then
        ui.frame:Hide()
    else
        refreshList()
        ui.frame:Show()
    end
end

local function createRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_HEIGHT)

    row.nameText = makeFontString(row, "LEFT", row, "LEFT", 4, 0)
    row.nameText:SetWidth(190)

    row.infoText = makeFontString(row, "LEFT", row, "LEFT", 200, 0)
    row.infoText:SetWidth(210)

    local remove = CreateFrame("Button", nil, row)
    remove:SetSize(18, 18)
    remove:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    remove:RegisterForClicks("LeftButtonUp")
    local removeText = remove:CreateFontString(nil, "ARTWORK")
    removeText:SetPoint("CENTER")
    removeText:SetText("X")
    if GameFontHighlightSmall then
        removeText:SetFontObject(GameFontHighlightSmall)
    end
    local removeBg = remove:CreateTexture(nil, "BACKGROUND")
    removeBg:SetPoint("CENTER")
    removeBg:SetSize(16, 16)
    removeBg:SetColorTexture(0.5, 0.15, 0.15, 0.8)
    remove:SetScript("OnClick", function()
        if row.entry then
            local _ok, message = NS:RemovePlayer(entryName(row.entry))
            if message then
                print(message)
            end
            refreshList()
        end
    end)
    row.removeButton = remove
    row.entry = nil
    return row
end

local function createListFrame()
    local frame = CreateFrame("Frame", "NoobsKillListFrame", UIParent)
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    frame:Hide()

    local border = frame:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.55, 0.2, 0.2, 0.9)

    local background = frame:CreateTexture(nil, "ARTWORK")
    background:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    background:SetColorTexture(0.07, 0.07, 0.09, 0.97)

    local title = makeFontString(frame, "TOPLEFT", frame, "TOPLEFT", 12, -10)
    title:SetText("Noobs Kill List")

    ui.headerText = makeFontString(frame, "TOPLEFT", frame, "TOPLEFT", 12, -32)

    for index = 1, ROWS_PER_PAGE do
        local row = createRow(frame)
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -56 - (index - 1) * ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -56 - (index - 1) * ROW_HEIGHT)
        table.insert(ui.rows, row)
    end

    -- pagination (bottom right)
    local prevPage = CreateFrame("Button", nil, frame)
    prevPage:SetSize(60, 24)
    prevPage:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -110, 12)
    prevPage:RegisterForClicks("LeftButtonUp")
    local prevText = prevPage:CreateFontString(nil, "ARTWORK")
    prevText:SetPoint("CENTER")
    prevText:SetText("< Prev")
    if GameFontHighlightSmall then
        prevText:SetFontObject(GameFontHighlightSmall)
    end
    prevPage:SetScript("OnClick", function()
        if ui.page > 1 then
            ui.page = ui.page - 1
            refreshList()
        end
    end)

    ui.pageText = makeFontString(frame, "BOTTOM", frame, "BOTTOM", 0, 20)

    local nextPage = CreateFrame("Button", nil, frame)
    nextPage:SetSize(60, 24)
    nextPage:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
    nextPage:RegisterForClicks("LeftButtonUp")
    local nextText = nextPage:CreateFontString(nil, "ARTWORK")
    nextText:SetPoint("CENTER")
    nextText:SetText("Next >")
    if GameFontHighlightSmall then
        nextText:SetFontObject(GameFontHighlightSmall)
    end
    nextPage:SetScript("OnClick", function()
        local pages = math.max(1, math.ceil(#NoobsKillListDB.entries / ROWS_PER_PAGE))
        if ui.page < pages then
            ui.page = ui.page + 1
            refreshList()
        end
    end)

    -- footer buttons (bottom left)
    local optionsButton = CreateFrame("Button", nil, frame)
    optionsButton:SetSize(90, 24)
    optionsButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 12)
    optionsButton:RegisterForClicks("LeftButtonUp")
    local optionsText = optionsButton:CreateFontString(nil, "ARTWORK")
    optionsText:SetPoint("CENTER")
    optionsText:SetText("Options")
    if GameFontHighlightSmall then
        optionsText:SetFontObject(GameFontHighlightSmall)
    end
    optionsButton:SetScript("OnClick", function()
        frame:Hide()
        NS:OpenOptions()
    end)

    local clearButton = CreateFrame("Button", nil, frame)
    clearButton:SetSize(110, 24)
    clearButton:SetPoint("LEFT", optionsButton, "RIGHT", 8, 0)
    clearButton:RegisterForClicks("LeftButtonUp")
    ui.clearText = clearButton:CreateFontString(nil, "ARTWORK")
    ui.clearText:SetPoint("CENTER")
    ui.clearText:SetText("Clear list")
    if GameFontHighlightSmall then
        ui.clearText:SetFontObject(GameFontHighlightSmall)
    end
    clearButton:SetScript("OnClick", function()
        if not ui.confirmingClear then
            ui.confirmingClear = true
            refreshList()
            schedule(4, function()
                ui.confirmingClear = false
                refreshList()
            end)
        else
            ui.confirmingClear = false
            NS:ClearList()
            ui.page = 1
            refreshList()
        end
    end)

    -- close button (top right)
    local close = CreateFrame("Button", nil, frame)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
    close:RegisterForClicks("LeftButtonUp")
    local closeText = close:CreateFontString(nil, "ARTWORK")
    closeText:SetPoint("CENTER")
    closeText:SetText("X")
    if GameFontHighlightSmall then
        closeText:SetFontObject(GameFontHighlightSmall)
    end
    close:SetScript("OnClick", function()
        frame:Hide()
    end)

    ui.frame = frame
    if UISpecialFrames then
        table.insert(UISpecialFrames, "NoobsKillListFrame")
    end
end

---------------------------------------------------------------------
-- minimap button

local function createMinimapButton()
    if not MinimapCluster then
        return
    end
    local button = CreateFrame("Button", "NoobsKillListMinimapButton", MinimapCluster)
    button:SetSize(24, 24)
    button:SetPoint("BOTTOMLEFT", MinimapCluster, "BOTTOMLEFT", 4, 4)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\AddOns\\NoobsKillList\\Media\\icon.tga")

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.15)

    button:SetScript("OnClick", function(_self, clickedButton)
        if clickedButton == "RightButton" then
            NS:OpenOptions()
        else
            NS:ToggleListFrame()
        end
    end)

    button:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            if GameTooltip.SetText then
                GameTooltip:SetText("Noobs Kill List")
            end
            if GameTooltip.AddLine then
                GameTooltip:AddLine("Left-click: view the kill list", 0.8, 0.8, 0.8)
                GameTooltip:AddLine("Right-click: open options", 0.8, 0.8, 0.8)
            end
            GameTooltip:Show()
        end
    end)

    button:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    ui.minimapButton = button
end

---------------------------------------------------------------------
-- options panel (Esc -> Options -> AddOns -> Noobs Kill List)

local OPTION_DEFS = {
    { key = "notifyChat", var = "NOOBSKILLLIST_NOTIFY_CHAT", label = "Chat warnings when a listed player is spotted" },
    { key = "notifySound", var = "NOOBSKILLLIST_NOTIFY_SOUND", label = "Play a sound with the warning" },
    { key = "notifyOnTarget", var = "NOOBSKILLLIST_NOTIFY_TARGET", label = "Also notify when you target a listed player" },
    { key = "rightClickMenu", var = "NOOBSKILLLIST_RIGHTCLICK_MENU", label = "Menu on right-click of the target portrait" },
    { key = "plusButton", var = "NOOBSKILLLIST_PLUS_BUTTON", label = "Add/remove button on the target frame" },
    { key = "guildSync", var = "NOOBSKILLLIST_GUILD_SYNC", label = "Share the list with guildmates using this addon" },
}

local function registerOptions()
    if not (Settings and Settings.RegisterVerticalLayoutCategory
        and Settings.RegisterProxySetting and Settings.CreateCheckbox) then
        return
    end
    local ok = pcall(function()
        local defaultTrue = (Settings.Default and Settings.Default.True) or true
        local category = Settings.RegisterVerticalLayoutCategory("Noobs Kill List")
        for _, def in ipairs(OPTION_DEFS) do
            local setting = Settings.RegisterProxySetting(
                category, def.var, Settings.VarType.Boolean, def.label, defaultTrue,
                function()
                    return NoobsKillListDB.options[def.key]
                end,
                function(value)
                    NoobsKillListDB.options[def.key] = value
                end)
            Settings.CreateCheckbox(category, setting)
        end
        Settings.RegisterAddOnCategory(category)
        ui.settingsCategory = category
    end)
    if not ok then
        ui.settingsCategory = nil
    end
end

function NS:OpenOptions()
    if ui.settingsCategory and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(ui.settingsCategory:GetID())
    else
        print("Open options under Esc -> Options -> AddOns -> Noobs Kill List.")
    end
end

---------------------------------------------------------------------
-- initialization

local function tryInit()
    if ui.initialized then
        return
    end
    if not (NoobsKillListDB and NoobsKillListDB.entries and NoobsKillListDB.options) then
        return
    end
    ui.initialized = true
    createListFrame()
    createMinimapButton()
    registerOptions()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_self, event, ...)
    if event == "ADDON_LOADED" then
        local loadedAddon = ...
        if loadedAddon ~= addonName then
            return
        end
        tryInit()
    elseif event == "PLAYER_ENTERING_WORLD" then
        tryInit()
    end
end)