local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local minimap = {}
addon.Minimap = minimap

local BUTTON_SIZE = 31
local ICON_SIZE = 20
local EDGE_GAP = 4
local ICON = "Interface\\AddOns\\ProfessionCooldownsValls\\Icon.tga"
local TRACKING_BORDER = "Interface\\Minimap\\MiniMap-TrackingBorder"
local MINIMAP_BACKGROUND = "Interface\\Minimap\\UI-Minimap-Background"

local function normalizedAngle(angle)
    angle = tonumber(angle) or 225
    return angle % 360
end

local function positionButton(button, angle)
    if not Minimap then return end
    angle = normalizedAngle(angle)
    local radians = math.rad(angle)
    local width, height = Minimap:GetSize()
    local diameter = math.min(tonumber(width) or 0, tonumber(height) or 0)
    local orbitRadius = diameter / 2 + BUTTON_SIZE / 2 + EDGE_GAP
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(radians) * orbitRadius,
        math.sin(radians) * orbitRadius)
end

local function angleFromCursor()
    if not Minimap or type(GetCursorPosition) ~= "function" then
        return nil
    end

    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    if not cursorX or not cursorY or not centerX or not centerY or not scale or scale == 0 then
        return nil
    end

    local x = cursorX / scale - centerX
    local y = cursorY / scale - centerY
    local atan2 = math.atan2 or function(vertical, horizontal)
        return math.atan(vertical / horizontal)
    end
    return normalizedAngle(math.deg(atan2(y, x)))
end

function minimap:Create()
    if self.button then
        return self.button
    end
    if not Minimap then return nil end

    local button = CreateFrame("Button", "VallsProfessionCooldownsMinimapButton", Minimap)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("HIGH")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    button:SetClampedToScreen(true)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetSize(ICON_SIZE, ICON_SIZE)
    button.background:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    button.background:SetTexture(MINIMAP_BACKGROUND)

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON_SIZE, ICON_SIZE)
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    button.icon:SetTexCoord(0, 1, 0, 1)
    button.icon:SetTexture(ICON)

    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetSize(53, 53)
    button.border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    button.border:SetTexture(TRACKING_BORDER)

    button:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(addon:L("panel_title"), 0.96, 0.77, 0.27)
            GameTooltip:AddLine(addon:L("minimap_toggle"), 0.91, 0.89, 0.82)
            GameTooltip:AddLine(addon:L("minimap_drag"), 0.60, 0.64, 0.65)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip then GameTooltip:Hide() end
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if self.suppressClick then
            self.suppressClick = false
            return
        end
        if mouseButton == "LeftButton" and addon.Panel then
            addon.Panel:Toggle()
            addon:RefreshUI()
        end
    end)
    button:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self.suppressClick = true
        self:SetScript("OnUpdate", function(frame)
            local angle = angleFromCursor()
            if angle then
                frame.dragAngle = angle
                positionButton(frame, angle)
            end
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.isDragging = false
        local angle = self.dragAngle or normalizedAngle(addon:EnsureDB().settings.minimapAngle)
        addon:EnsureDB().settings.minimapAngle = angle
        positionButton(self, angle)
        if self.suppressClick and C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0.25, function()
                self.suppressClick = false
            end)
        else
            self.suppressClick = false
        end
    end)

    self.button = button
    if not self.minimapResizeHooked and type(Minimap.HookScript) == "function" then
        Minimap:HookScript("OnSizeChanged", function()
            if self.button then
                positionButton(self.button, addon:EnsureDB().settings.minimapAngle)
            end
        end)
        self.minimapResizeHooked = true
    end
    positionButton(button, addon:EnsureDB().settings.minimapAngle)
    return button
end

