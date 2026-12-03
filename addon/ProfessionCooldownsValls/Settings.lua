local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local settings = {}
addon.Settings = settings

local WIDTH = 324
local HEIGHT = 260
local SCALE_STEP = 5
local WARNING_STEP = 1800
local MAX_WARNING = 14400

local COLORS = {
    background = { 0.035, 0.043, 0.050, 0.98 },
    border = { 0.34, 0.27, 0.19, 0.96 },
    button = { 0.075, 0.085, 0.092, 0.98 },
    buttonHover = { 0.10, 0.15, 0.16, 1 },
    gold = { 0.96, 0.77, 0.27 },
    ivory = { 0.91, 0.89, 0.83 },
    muted = { 0.60, 0.64, 0.65 },
    teal = { 0.28, 0.77, 0.74 },
}

local function setTextureColor(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
end

local function makeFont(parent, template, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    if size and GameFontNormal and type(GameFontNormal.GetFont) == "function" then
        local font, _, flags = GameFontNormal:GetFont()
        if font then text:SetFont(font, size, flags) end
    end
    if color then text:SetTextColor(color[1], color[2], color[3]) end
    return text
end

local function createButton(parent, width, height, label)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, height)
    button:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    button:SetBackdropColor(unpack(COLORS.button))
    button:SetBackdropBorderColor(0.23, 0.28, 0.28, 1)

    button.text = makeFont(button, "GameFontHighlightSmall", 11, COLORS.ivory)
    button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.text:SetText(label or "")

    button:SetScript("OnEnter", function(self)
        self:SetBackdropColor(unpack(COLORS.buttonHover))
        self:SetBackdropBorderColor(unpack(COLORS.teal))
    end)
    button:SetScript("OnLeave", function(self)
        if self.selected then
            self:SetBackdropColor(0.055, 0.18, 0.19, 0.98)
            self:SetBackdropBorderColor(unpack(COLORS.teal))
            self.text:SetTextColor(unpack(COLORS.teal))
        else
            self:SetBackdropColor(unpack(COLORS.button))
            self:SetBackdropBorderColor(0.23, 0.28, 0.28, 1)
            self.text:SetTextColor(unpack(COLORS.ivory))
        end
    end)

    return button
end

local function setButtonSelected(button, selected)
    button.selected = selected == true
    if button.selected then
        button:SetBackdropColor(0.055, 0.18, 0.19, 0.98)
        button:SetBackdropBorderColor(unpack(COLORS.teal))
        button.text:SetTextColor(unpack(COLORS.teal))
    else
        button:SetBackdropColor(unpack(COLORS.button))
        button:SetBackdropBorderColor(0.23, 0.28, 0.28, 1)
        button.text:SetTextColor(unpack(COLORS.ivory))
    end
end

local function formatWarning(seconds, language)
    seconds = math.max(0, tonumber(seconds) or 0)
    if seconds == 0 then
        return language == "en" and "Off" or "Desactivado"
    end

    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    if hours > 0 and minutes > 0 then
        return string.format("%dh %dm", hours, minutes)
    elseif hours > 0 then
        return string.format("%dh", hours)
    end
    return string.format("%dm", minutes)
end

local function createDivider(parent, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -y)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, -y)
    line:SetHeight(1)
    setTextureColor(line, { 0.22, 0.27, 0.28, 0.75 })
end

function settings:Create()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "VallsProfessionCooldownsSettings", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(unpack(COLORS.background))
    frame:SetBackdropBorderColor(unpack(COLORS.border))

    frame.title = makeFont(frame, "GameFontNormal", 13, COLORS.gold)
    frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -13)

    frame.close = createButton(frame, 22, 22, "x")
    frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
    if GameFontNormal and type(GameFontNormal.GetFont) == "function" then
        frame.close.text:SetFont(GameFontNormal:GetFont())
    end
    frame.close:SetScript("OnClick", function()
        frame:Hide()
    end)
    frame.close:SetScript("OnEnter", function(self)
        self:SetBackdropColor(unpack(COLORS.buttonHover))
        self:SetBackdropBorderColor(unpack(COLORS.teal))
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(addon:L("close"), 0.91, 0.89, 0.82)
            GameTooltip:Show()
        end
    end)
    frame.close:SetScript("OnLeave", function(self)
        self:SetBackdropColor(unpack(COLORS.button))
        self:SetBackdropBorderColor(0.23, 0.28, 0.28, 1)
        if GameTooltip then GameTooltip:Hide() end
    end)

    createDivider(frame, 44)

    frame.languageLabel = makeFont(frame, "GameFontHighlightSmall", 11, COLORS.ivory)
    frame.languageLabel:SetPoint("LEFT", frame, "TOPLEFT", 16, -66)

    frame.spanish = createButton(frame, 68, 25, addon:L("spanish"))
    frame.spanish:SetPoint("RIGHT", frame, "TOPRIGHT", -94, -66)
    frame.spanish:SetScript("OnClick", function()
        addon:EnsureDB().settings.language = "es"
        settings:Refresh()
        addon:RefreshUI()
    end)

    frame.english = createButton(frame, 68, 25, addon:L("english"))
    frame.english:SetPoint("RIGHT", frame, "TOPRIGHT", -16, -66)
    frame.english:SetScript("OnClick", function()
        addon:EnsureDB().settings.language = "en"
        settings:Refresh()
        addon:RefreshUI()
    end)

    createDivider(frame, 90)

    frame.scaleLabel = makeFont(frame, "GameFontHighlightSmall", 11, COLORS.ivory)
    frame.scaleLabel:SetPoint("LEFT", frame, "TOPLEFT", 16, -112)

    frame.scaleDown = createButton(frame, 24, 24, "-")
    frame.scaleDown:SetPoint("RIGHT", frame, "TOPRIGHT", -96, -112)
    frame.scaleDown:SetScript("OnClick", function()
        local current = tonumber(addon:EnsureDB().settings.panelScale) or 0.85
        addon.Panel:SetScale(math.max(0.60, current - SCALE_STEP / 100))
        settings:Refresh()
        addon:RefreshUI()
    end)

    frame.scaleValue = makeFont(frame, "GameFontNormalSmall", 11, COLORS.teal)
    frame.scaleValue:SetPoint("RIGHT", frame, "TOPRIGHT", -48, -112)
    frame.scaleValue:SetWidth(40)
    frame.scaleValue:SetJustifyH("CENTER")

    frame.scaleUp = createButton(frame, 24, 24, "+")
    frame.scaleUp:SetPoint("RIGHT", frame, "TOPRIGHT", -16, -112)
    frame.scaleUp:SetScript("OnClick", function()
        local current = tonumber(addon:EnsureDB().settings.panelScale) or 0.85
        addon.Panel:SetScale(math.min(1.30, current + SCALE_STEP / 100))
        settings:Refresh()
        addon:RefreshUI()
    end)

    createDivider(frame, 134)

    frame.warningLabel = makeFont(frame, "GameFontHighlightSmall", 11, COLORS.ivory)
    frame.warningLabel:SetPoint("LEFT", frame, "TOPLEFT", 16, -156)

    frame.warningDown = createButton(frame, 24, 24, "-")
    frame.warningDown:SetPoint("RIGHT", frame, "TOPRIGHT", -104, -156)
    frame.warningDown:SetScript("OnClick", function()
        local current = tonumber(addon:EnsureDB().settings.warningLeadSeconds) or 7200
        addon:EnsureDB().settings.warningLeadSeconds = math.max(0, current - WARNING_STEP)
        settings:Refresh()
    end)

    frame.warningValue = makeFont(frame, "GameFontNormalSmall", 10, COLORS.teal)
    frame.warningValue:SetPoint("RIGHT", frame, "TOPRIGHT", -44, -156)
    frame.warningValue:SetWidth(56)
    frame.warningValue:SetJustifyH("CENTER")

    frame.warningUp = createButton(frame, 24, 24, "+")
    frame.warningUp:SetPoint("RIGHT", frame, "TOPRIGHT", -16, -156)
    frame.warningUp:SetScript("OnClick", function()
        local current = tonumber(addon:EnsureDB().settings.warningLeadSeconds) or 7200
        addon:EnsureDB().settings.warningLeadSeconds = math.min(MAX_WARNING, current + WARNING_STEP)
        settings:Refresh()
    end)

    createDivider(frame, 178)

    frame.readyLabel = makeFont(frame, "GameFontHighlightSmall", 11, COLORS.ivory)
    frame.readyLabel:SetPoint("LEFT", frame, "TOPLEFT", 16, -200)
    frame.readyToggle = createButton(frame, 96, 25, "")
    frame.readyToggle:SetPoint("RIGHT", frame, "TOPRIGHT", -16, -200)
    frame.readyToggle:SetScript("OnClick", function()
        local settingsData = addon:EnsureDB().settings
        settingsData.readyAlerts = settingsData.readyAlerts ~= true
        settings:Refresh()
    end)

    createDivider(frame, 222)

    frame.shareNote = makeFont(frame, "GameFontHighlightSmall", 9, COLORS.muted)
    frame.shareNote:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 12)
    frame.shareNote:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 12)
    frame.shareNote:SetJustifyH("LEFT")

    frame:Hide()
    self.frame = frame
    self:Refresh()
    return frame
end

function settings:Refresh()
    local frame = self.frame or self:Create()
    if not frame then return end

    local data = addon:EnsureDB().settings
    local language = data.language == "en" and "en" or "es"
    frame.title:SetText(addon:L("settings"))
    frame.languageLabel:SetText(addon:L("language"))
    frame.spanish.text:SetText(addon:L("spanish"))
    frame.english.text:SetText(addon:L("english"))
    setButtonSelected(frame.spanish, language == "es")
    setButtonSelected(frame.english, language == "en")

    frame.scaleLabel:SetText(addon:L("panel_size"))
    local scale = math.max(0.60, math.min(1.30, tonumber(data.panelScale) or 0.85))
    frame.scaleValue:SetText(string.format("%d%%", math.floor(scale * 100 + 0.5)))

    frame.warningLabel:SetText(addon:L("early_warning"))
    local warning = math.max(0, math.min(MAX_WARNING, tonumber(data.warningLeadSeconds) or 7200))
    frame.warningValue:SetText(formatWarning(warning, language))

    frame.readyLabel:SetText(addon:L("ready_alert"))
    frame.shareNote:SetText(addon:L("shared_account_note"))
    local readyAlerts = data.readyAlerts ~= false
    frame.readyToggle.text:SetText(addon:L(readyAlerts and "on" or "off"))
    setButtonSelected(frame.readyToggle, readyAlerts)
end

function settings:Toggle(relativeTo)
    local frame = self.frame or self:Create()
    if not frame then return end

    if frame:IsShown() then
        frame:Hide()
        return
    end

    frame:ClearAllPoints()
    local anchor = relativeTo or (addon.Panel and addon.Panel.frame)
    if anchor then
        frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    self:Refresh()
    frame:Show()
    frame:Raise()
end
