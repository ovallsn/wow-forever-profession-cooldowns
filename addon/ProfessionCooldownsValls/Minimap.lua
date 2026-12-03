local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local minimap = {}
addon.Minimap = minimap

local BUTTON_SIZE = 32
local ICON_SIZE = 18
local ORBIT_RADIUS = 80
local ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local function normalizedAngle(angle)
    angle = tonumber(angle) or 225
    return angle % 360
end

local function positionButton(button, angle)
    if not Minimap then return end
    angle = normalizedAngle(angle)
    local radians = math.rad(angle)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(radians) * ORBIT_RADIUS,
        math.sin(radians) * ORBIT_RADIUS)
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
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON_SIZE, ICON_SIZE)
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.icon:SetTexture(ICON)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    button.rim = button:CreateTexture(nil, "OVERLAY")
    button.rim:SetAllPoints(button)
    button.rim:SetTexture("Interface/Minimap/MiniMap-TrackingBorder")

    button:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(0.78, 1, 0.96, 1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Profession Cooldowns", 0.96, 0.77, 0.27)
            GameTooltip:AddLine("Clic izquierdo: mostrar u ocultar", 0.91, 0.89, 0.82)
            GameTooltip:AddLine("Arrastra para mover el botón", 0.60, 0.64, 0.65)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(1, 1, 1, 1)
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
    positionButton(button, addon:EnsureDB().settings.minimapAngle)
    return button
end

