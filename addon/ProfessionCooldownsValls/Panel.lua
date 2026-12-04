local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local panel = {}
addon.Panel = panel

local PANEL_WIDTH = 330
local HEADER_HEIGHT = 42
local ROW_HEIGHT = 44
local ROW_TEXT_HEIGHT = 14
local MAX_VISIBLE_ROWS = 6
local MAX_BODY_HEIGHT = ROW_HEIGHT * MAX_VISIBLE_ROWS + 8
local POCKET_WATCH = "Interface/Icons/INV_Misc_PocketWatch_01"
local DEFAULT_PANEL_SCALE = 0.85
local MIN_PANEL_SCALE = 0.60
local MAX_PANEL_SCALE = 1.30

local function clampPanelScale(scale)
    scale = tonumber(scale) or DEFAULT_PANEL_SCALE
    return math.max(MIN_PANEL_SCALE, math.min(MAX_PANEL_SCALE, scale))
end

local COLORS = {
    background = { 0.035, 0.043, 0.050, 0.97 },
    border = { 0.34, 0.27, 0.19, 0.96 },
    tile = { 0.075, 0.085, 0.092, 0.94 },
    tileHover = { 0.10, 0.15, 0.16, 0.42 },
    gold = { 0.96, 0.77, 0.27 },
    ivory = { 0.91, 0.89, 0.83 },
    muted = { 0.60, 0.64, 0.65 },
    teal = { 0.28, 0.77, 0.74 },
    chip = { 0.055, 0.18, 0.19, 0.96 },
    chipReady = { 0.11, 0.19, 0.17, 0.96 },
}

local function setTextureColor(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
end

local function formatRemaining(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    if seconds <= 0 then
        return "Listo"
    end

    local days = math.floor(seconds / 86400)
    local hours = math.floor((seconds % 86400) / 3600)
    local minutes = math.floor((seconds % 3600) / 60)

    if days > 0 then
        return string.format("%dd %dh %02dm", days, hours, minutes)
    elseif hours > 0 then
        return string.format("%dh %02dm", hours, minutes)
    elseif minutes > 0 then
        return string.format("%dm", minutes)
    end

    return addon:L("duration_under_minute")
end

local function makeFont(parent, layer, template, size, color)
    local text = parent:CreateFontString(nil, layer, template)
    if size and GameFontNormal and type(GameFontNormal.GetFont) == "function" then
        local font, _, flags = GameFontNormal:GetFont()
        if font then
            text:SetFont(font, size, flags)
        end
    end
    if color then
        text:SetTextColor(color[1], color[2], color[3])
    end
    return text
end

local function collectRows(now)
    local rows = {}
    local db = addon:EnsureDB()

    for characterName, record in pairs(db.characters) do
        if type(record) == "table" and type(record.cooldowns) == "table" then
            for _, cooldown in pairs(record.cooldowns) do
                if type(cooldown) == "table" then
                    local expiresAt = tonumber(cooldown.expiresAt)
                    local ready = cooldown.isReady == true or not expiresAt or expiresAt <= now
                    if expiresAt or cooldown.isReady == true then
                        if expiresAt and expiresAt <= now then
                            cooldown.isReady = true
                            cooldown.warningSent = true
                        end
                        rows[#rows + 1] = {
                            characterName = tostring(characterName),
                            cooldown = cooldown,
                            remaining = ready and 0 or math.max(0, expiresAt - now),
                            ready = ready,
                        }
                    end
                end
            end
        end
    end

    table.sort(rows, function(left, right)
        if left.ready ~= right.ready then
            return not left.ready
        end
        if not left.ready and left.remaining ~= right.remaining then
            return left.remaining < right.remaining
        end
        if left.characterName ~= right.characterName then
            return left.characterName < right.characterName
        end
        return tostring(left.cooldown.label or "") < tostring(right.cooldown.label or "")
    end)

    return rows
end

local function hasProfession(professionName)
    local target = addon:CanonicalProfessionName(professionName)
    if target == "" then return false end

    for _, knownName in ipairs(addon:GetKnownProfessions()) do
        if addon:CanonicalProfessionName(knownName) == target then
            return true
        end
    end

    return false
end

local function openProfessionName()
    local frame = _G.ProfessionsFrame
    if not frame or type(frame.IsShown) ~= "function" or not frame:IsShown() then
        return nil
    end

    local api = C_TradeSkillUI
    if type(api) ~= "table" or type(api.GetBaseProfessionInfo) ~= "function" then
        return nil
    end

    local ok, info = pcall(api.GetBaseProfessionInfo)
    if not ok or type(info) ~= "table" then
        return nil
    end

    return info.professionName or info.name or info.profession
end

local function getProfessionSkillLine(professionName)
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return nil
    end

    local ok, first, second, third, fourth, fifth = pcall(GetProfessions)
    if not ok then return nil end

    local target = addon:CanonicalProfessionName(professionName)
    for _, index in pairs({ first, second, third, fourth, fifth }) do
        if type(index) == "number" then
            local info = { pcall(GetProfessionInfo, index) }
            local name = info[1] == true and info[2] or nil
            local skillLineID = info[1] == true and info[8] or nil
            if type(name) == "string" and addon:CanonicalProfessionName(name) == target
                and type(skillLineID) == "number" then
                return skillLineID
            end
        end
    end

    return nil
end

local function printPanelMessage(message)
    local line = "|cff4fc3bdProfession Cooldowns|r: " .. tostring(message)
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage(line)
    elseif type(print) == "function" then
        print(line)
    end
end

local function isInCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local lastCombatHintAt = 0
local function printCombatHint()
    local now = type(GetTime) == "function" and GetTime() or addon:Now()
    if lastCombatHintAt > 0 and now - lastCombatHintAt < 3 then
        return
    end
    lastCombatHintAt = now
    printPanelMessage(addon:L("click_open_combat"))
end

local pendingNavigation
local navigationFrame = CreateFrame("Frame")
navigationFrame:SetSize(1, 1)
navigationFrame:SetPoint("CENTER", UIParent, "CENTER")
navigationFrame:Hide()

local function clearPendingNavigation()
    pendingNavigation = nil
    navigationFrame:SetScript("OnUpdate", nil)
    navigationFrame:UnregisterAllEvents()
    navigationFrame:Hide()
end

local function tryFindPendingRecipe()
    local request = pendingNavigation
    if not request then return false end

    local frame = _G.ProfessionsFrame
    if not frame or type(frame.IsShown) ~= "function" or not frame:IsShown()
        or addon:CanonicalProfessionName(openProfessionName()) ~= request.professionKey then
        return false
    end

    local list = frame.CraftingPage and frame.CraftingPage.RecipeList
    local searchBox = list and list.SearchBox
    if not searchBox or type(searchBox.SetText) ~= "function" then
        return false
    end

    local ok = pcall(searchBox.SetText, searchBox, request.recipeName)
    if ok then
        clearPendingNavigation()
        return true
    end
    return false
end

navigationFrame:SetScript("OnEvent", function(_, event, blockedAddon, functionName)
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local isOurAddon = blockedAddon == addon.folderName
        local blockedName = tostring(functionName or "")
        if isOurAddon and (blockedName == "UNKNOWN()" or blockedName:find("OpenTradeSkill", 1, true)) then
            local request = pendingNavigation
            clearPendingNavigation()
            if request then
                printPanelMessage(addon:L("click_open_failed", request.professionName))
            end
        end
        return
    end

    tryFindPendingRecipe()
end)

local function queueRecipeSearch(rowData, professionName)
    clearPendingNavigation()
    pendingNavigation = {
        characterName = rowData.characterName,
        professionName = professionName,
        professionKey = addon:CanonicalProfessionName(professionName),
        recipeName = rowData.cooldown.craftLabel or rowData.cooldown.label,
        elapsed = 0,
        sinceCheck = 0,
    }
    navigationFrame:RegisterEvent("TRADE_SKILL_SHOW")
    navigationFrame:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
    navigationFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
    navigationFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    navigationFrame:SetScript("OnUpdate", function(_, elapsed)
        local request = pendingNavigation
        if not request then
            clearPendingNavigation()
            return
        end

        request.elapsed = request.elapsed + (tonumber(elapsed) or 0)
        request.sinceCheck = request.sinceCheck + (tonumber(elapsed) or 0)
        if request.sinceCheck >= 0.15 then
            request.sinceCheck = 0
            if tryFindPendingRecipe() then return end
        end
        if request.elapsed >= 4 then
            clearPendingNavigation()
            printPanelMessage(addon:L("click_open_failed", request.professionName))
        end
    end)
    navigationFrame:Show()
end

local function findRecipe(rowData)
    local cooldown = rowData and rowData.cooldown
    if not cooldown or rowData.characterName ~= addon.currentCharacterName then
        return
    end
    if cooldown.isManual == true or not cooldown.recipeID or not hasProfession(cooldown.profession) then
        return
    end

    local currentProfession = addon:CanonicalProfessionName(openProfessionName())
    local targetProfession = addon:CanonicalProfessionName(cooldown.profession)
    local professionName = addon:TranslateProfessionName(cooldown.profession)
    if isInCombat() then
        clearPendingNavigation()
        printCombatHint()
        return
    end

    queueRecipeSearch(rowData, professionName)
    if currentProfession == targetProfession and _G.ProfessionsFrame and _G.ProfessionsFrame:IsShown() then
        tryFindPendingRecipe()
        return
    end

    local loadProfessions = _G.ProfessionsFrame_LoadUI
    if type(loadProfessions) == "function" and not _G.ProfessionsFrame then
        pcall(loadProfessions)
    end
    if not pendingNavigation then return end

    local skillLineID = getProfessionSkillLine(cooldown.profession)
    local api = C_TradeSkillUI
    if not skillLineID or type(api) ~= "table" or type(api.OpenTradeSkill) ~= "function" then
        clearPendingNavigation()
        printPanelMessage(addon:L("click_open_failed", professionName))
        return
    end

    local ok, opened = pcall(api.OpenTradeSkill, skillLineID)
    if not ok or opened == false then
        clearPendingNavigation()
        printPanelMessage(addon:L("click_open_failed", professionName))
        return
    end

    tryFindPendingRecipe()
end

local function createRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(PANEL_WIDTH - 34, ROW_HEIGHT - 2)
    row:EnableMouse(true)
    row:RegisterForClicks("LeftButtonUp")

    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    setTextureColor(row.background, COLORS.tile)

    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.highlight:SetAllPoints()
    setTextureColor(row.highlight, COLORS.tileHover)

    row.iconPlate = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.iconPlate:SetSize(29, 29)
    row.iconPlate:SetPoint("LEFT", row, "LEFT", 7, 0)
    row.iconPlate:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    row.iconPlate:SetBackdropColor(0.035, 0.045, 0.05, 1)
    row.iconPlate:SetBackdropBorderColor(0.23, 0.28, 0.28, 1)

    row.icon = row.iconPlate:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", row.iconPlate, "TOPLEFT", 2, -2)
    row.icon:SetPoint("BOTTOMRIGHT", row.iconPlate, "BOTTOMRIGHT", -2, 2)
    row.icon:SetTexture(POCKET_WATCH)

    row.character = makeFont(row, "OVERLAY", "GameFontNormalSmall", 10, COLORS.ivory)
    row.character:SetPoint("TOPLEFT", row.iconPlate, "TOPRIGHT", 8, 0)
    row.character:SetPoint("RIGHT", row, "RIGHT", -94, 0)
    row.character:SetHeight(ROW_TEXT_HEIGHT)
    row.character:SetJustifyH("LEFT")
    row.character:SetJustifyV("MIDDLE")
    row.character:SetWordWrap(false)

    row.recipe = makeFont(row, "OVERLAY", "GameFontHighlightSmall", 11, COLORS.muted)
    row.recipe:SetPoint("BOTTOMLEFT", row.iconPlate, "BOTTOMRIGHT", 8, 0)
    row.recipe:SetPoint("RIGHT", row, "RIGHT", -94, 0)
    row.recipe:SetHeight(ROW_TEXT_HEIGHT)
    row.recipe:SetJustifyH("LEFT")
    row.recipe:SetJustifyV("MIDDLE")
    row.recipe:SetWordWrap(false)

    row.chip = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.chip:SetSize(84, 22)
    row.chip:SetPoint("RIGHT", row, "RIGHT", -7, 0)
    row.chip:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    row.chip:SetBackdropColor(unpack(COLORS.chip))
    row.chip:SetBackdropBorderColor(0.16, 0.39, 0.38, 0.9)

    row.chipAccent = row.chip:CreateTexture(nil, "ARTWORK")
    row.chipAccent:SetPoint("TOPLEFT", row.chip, "TOPLEFT", 1, -3)
    row.chipAccent:SetPoint("BOTTOMLEFT", row.chip, "BOTTOMLEFT", 1, 3)
    row.chipAccent:SetWidth(2)
    setTextureColor(row.chipAccent, COLORS.teal)

    row.time = makeFont(row.chip, "OVERLAY", "GameFontNormalSmall", 10, COLORS.teal)
    row.time:SetPoint("CENTER", row.chip, "CENTER", 1, 0)
    row.time:SetJustifyH("CENTER")

    row:SetScript("OnEnter", function(self)
        if not self.data or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.data.characterName, 1, 0.84, 0.32)
        GameTooltip:AddLine(tostring(self.data.cooldown.label or "Cooldown"), 0.92, 0.90, 0.84)
        GameTooltip:AddLine(tostring(self.data.cooldown.profession or ""), 0.60, 0.68, 0.69)
        if self.data.characterName == addon.currentCharacterName
            and self.data.cooldown.recipeID
            and hasProfession(self.data.cooldown.profession) then
            local hint = isInCombat() and "row_combat_hint" or "row_click_hint"
            GameTooltip:AddLine(addon:L(hint), 0.53, 0.82, 0.75, true)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    row:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "LeftButton" then
            findRecipe(self.data)
        end
    end)

    return row
end

local function savePanelPosition(frame)
    local frameCenterX, frameCenterY = frame:GetCenter()
    local parentCenterX, parentCenterY = UIParent:GetCenter()
    local frameScale = tonumber(frame:GetScale()) or 1
    local point = "CENTER"
    local relativePoint = "CENTER"
    local x = frameCenterX and parentCenterX and (frameCenterX * frameScale - parentCenterX) or nil
    local y = frameCenterY and parentCenterY and (frameCenterY * frameScale - parentCenterY) or nil

    if type(x) ~= "number" or type(y) ~= "number" then
        local fallbackPoint, _, fallbackRelativePoint, fallbackX, fallbackY = frame:GetPoint(1)
        point = fallbackPoint
        relativePoint = fallbackRelativePoint
        x = tonumber(fallbackX)
        y = tonumber(fallbackY)
        if type(point) ~= "string" or type(relativePoint) ~= "string" or not x or not y then
            point = "TOPLEFT"
            relativePoint = "TOPLEFT"
            x = 18
            y = -96
        end
    end

    -- GetCenter uses the frame's scale. Convert it to UIParent coordinates
    -- before saving offsets, and anchor by center to avoid edge shifts.
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, relativePoint, x, y)

    local db = addon:EnsureDB()
    db.settings.panelPosition = {
        point = point,
        relativePoint = relativePoint,
        x = x,
        y = y,
    }
end

function panel:Create()
    if self.frame then
        return self.frame
    end

    local frame = CreateFrame("Frame", "VallsProfessionCooldownsPanel", UIParent, "BackdropTemplate")
    frame:SetSize(PANEL_WIDTH, 120)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(unpack(COLORS.background))
    frame:SetBackdropBorderColor(unpack(COLORS.border))

    local settings = addon:EnsureDB().settings
    local position = settings.panelPosition or {}
    local point = position.point
    local relativePoint = position.relativePoint
    local positionX = tonumber(position.x)
    local positionY = tonumber(position.y)
    if type(point) == "string" and type(relativePoint) == "string" and positionX and positionY then
        frame:SetPoint(point, UIParent, relativePoint, positionX, positionY)
    else
        -- Backward compatible with panel positions saved by earlier versions.
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", positionX or 18, positionY or -96)
    end
    settings.panelScale = clampPanelScale(settings.panelScale)
    frame:SetScale(settings.panelScale)

    frame.dragHandle = CreateFrame("Frame", nil, frame)
    frame.dragHandle:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    frame.dragHandle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -32, -2)
    frame.dragHandle:SetHeight(HEADER_HEIGHT - 2)
    frame.dragHandle:EnableMouse(true)
    frame.dragHandle:RegisterForDrag("LeftButton")
    frame.dragHandle:SetScript("OnDragStart", function()
        frame:StartMoving()
    end)
    frame.dragHandle:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePanelPosition(frame)
    end)

    frame.title = makeFont(frame, "OVERLAY", "GameFontNormal", 13, COLORS.gold)
    frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 13, -10)
    frame.title:SetPoint("RIGHT", frame, "RIGHT", -38, 0)
    frame.title:SetText(addon:L("panel_title"))
    frame.title:SetJustifyH("LEFT")

    frame.settingsButton = CreateFrame("Button", nil, frame)
    frame.settingsButton:SetSize(24, 24)
    frame.settingsButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -7, -7)
    frame.settingsButton:EnableMouse(true)
    frame.settingsButton:RegisterForClicks("LeftButtonUp")
    frame.settingsButton.icon = frame.settingsButton:CreateTexture(nil, "ARTWORK")
    frame.settingsButton.icon:SetSize(18, 18)
    frame.settingsButton.icon:SetPoint("CENTER", frame.settingsButton, "CENTER", 0, 0)
    frame.settingsButton.icon:SetTexture("Interface/Buttons/UI-OptionsButton")
    frame.settingsButton:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(0.78, 1, 0.96, 1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
            GameTooltip:AddLine(addon:L("settings"), 0.96, 0.77, 0.27)
            GameTooltip:Show()
        end
    end)
    frame.settingsButton:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(1, 1, 1, 1)
        if GameTooltip then GameTooltip:Hide() end
    end)
    frame.settingsButton:SetScript("OnClick", function()
        if addon.Settings then addon.Settings:Toggle(frame) end
    end)

    frame.headerAccent = frame:CreateTexture(nil, "ARTWORK")
    frame.headerAccent:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -(HEADER_HEIGHT - 3))
    frame.headerAccent:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -(HEADER_HEIGHT - 3))
    frame.headerAccent:SetHeight(1)
    setTextureColor(frame.headerAccent, COLORS.teal)

    frame.scroll = CreateFrame("ScrollFrame", nil, frame)
    frame.scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -HEADER_HEIGHT)
    frame.scroll:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -HEADER_HEIGHT)
    frame.scroll:SetHeight(68)
    frame.scroll:EnableMouseWheel(true)
    frame.scroll:SetScript("OnMouseWheel", function(self, delta)
        local maximum = math.max(0, (self.contentHeight or 0) - (self:GetHeight() or 0))
        local current = self:GetVerticalScroll() or 0
        self:SetVerticalScroll(math.max(0, math.min(maximum, current - delta * ROW_HEIGHT)))
    end)

    frame.content = CreateFrame("Frame", nil, frame.scroll)
    frame.content:SetPoint("TOPLEFT", frame.scroll, "TOPLEFT", 0, 0)
    frame.content:SetWidth(PANEL_WIDTH - 24)
    frame.scroll:SetScrollChild(frame.content)

    frame.empty = makeFont(frame.content, "OVERLAY", "GameFontHighlightSmall", 11, COLORS.muted)
    frame.empty:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 8, -12)
    frame.empty:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -8, -12)
    frame.empty:SetJustifyH("LEFT")
    frame.empty:SetJustifyV("TOP")
    frame.empty:SetText(addon:L("empty"))

    self.frame = frame
    self.rows = {}

    if settings.panelHidden == true then
        frame:Hide()
    end

    return frame
end

function panel:Refresh()
    local frame = self.frame or self:Create()
    if not frame then return end

    local rows = collectRows(addon:Now())
    local total = #rows
    local visibleCount = math.min(total, MAX_VISIBLE_ROWS)
    local bodyHeight = total == 0 and 66 or (visibleCount * ROW_HEIGHT + 6)
    bodyHeight = math.min(bodyHeight, MAX_BODY_HEIGHT)

    frame:SetHeight(HEADER_HEIGHT + bodyHeight + 4)
    frame.scroll:SetHeight(bodyHeight)
    frame.content:SetHeight(math.max(bodyHeight, total * ROW_HEIGHT + 6))
    frame.content:SetWidth(PANEL_WIDTH - 24)
    frame.scroll.contentHeight = math.max(bodyHeight, total * ROW_HEIGHT + 6)
    if type(frame.scroll.UpdateScrollChildRect) == "function" then
        frame.scroll:UpdateScrollChildRect()
    end
    frame.scroll:SetVerticalScroll(math.min(frame.scroll:GetVerticalScroll() or 0,
        math.max(0, frame.scroll.contentHeight - bodyHeight)))

    frame.empty:SetShown(total == 0)

    for index, rowData in ipairs(rows) do
        local row = self.rows[index]
        if not row then
            row = createRow(frame.content)
            self.rows[index] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 1, -((index - 1) * ROW_HEIGHT + 2))
        row:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -1, -((index - 1) * ROW_HEIGHT + 2))
        row.data = rowData
        row.character:SetText(rowData.characterName)
        local recipeLabel = tostring(rowData.cooldown.label or "Cooldown")
        if rowData.cooldown.label == "Transmute" and rowData.cooldown.craftLabel then
            recipeLabel = addon:L("transmute")
        end
        row.recipe:SetText(recipeLabel .. "  ·  "
            .. addon:TranslateProfessionName(rowData.cooldown.profession or "Profession"))
        row.icon:SetTexture(rowData.cooldown.icon or POCKET_WATCH)
        row.time:SetText(rowData.ready and addon:L("ready") or formatRemaining(rowData.remaining))
        if rowData.ready then
            row.chip:SetBackdropColor(unpack(COLORS.chipReady))
            row.chip:SetBackdropBorderColor(0.25, 0.39, 0.31, 0.9)
            row.chipAccent:SetVertexColor(0.38, 0.72, 0.53, 1)
            row.time:SetTextColor(0.58, 0.82, 0.64)
            row.character:SetTextColor(unpack(COLORS.muted))
        else
            row.chip:SetBackdropColor(unpack(COLORS.chip))
            row.chip:SetBackdropBorderColor(0.16, 0.39, 0.38, 0.9)
            row.chipAccent:SetVertexColor(unpack(COLORS.teal))
            row.time:SetTextColor(unpack(COLORS.teal))
            row.character:SetTextColor(unpack(COLORS.ivory))
        end
        row:Show()
    end

    for index = total + 1, #self.rows do
        self.rows[index]:Hide()
    end
end

function panel:Toggle()
    local frame = self.frame or self:Create()
    if not frame then return end

    local settings = addon:EnsureDB().settings
    if frame:IsShown() then
        frame:Hide()
        settings.panelHidden = true
    else
        settings.panelHidden = false
        frame:Show()
        self:Refresh()
    end
end

function panel:SetScale(scale)
    local settings = addon:EnsureDB().settings
    settings.panelScale = clampPanelScale(scale)

    local frame = self.frame
    if frame and type(frame.SetScale) == "function" then
        frame:SetScale(settings.panelScale)
    end

    return settings.panelScale
end

function panel:Center()
    local frame = self.frame or self:Create()
    if not frame then return end

    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    savePanelPosition(frame)
end

