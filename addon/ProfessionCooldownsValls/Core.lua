local addonName, addon = ...
addon = addon or _G.VallsProfessionCooldowns or {}
_G.VallsProfessionCooldowns = addon

addon.name = "Profession Cooldowns"
addon.folderName = addonName or "ProfessionCooldownsValls"
addon.VERSION = 1

local DEFAULTS = {
    schemaVersion = 1,
    settings = {
        warningLeadSeconds = 7200,
        panelHidden = false,
        panelScale = 0.85,
        panelPosition = {
            x = 18,
            y = -96,
        },
        minimapAngle = 225,
    },
    characters = {},
}

local function applyDefaults(target, defaults)
    for key, defaultValue in pairs(defaults) do
        if type(defaultValue) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            applyDefaults(target[key], defaultValue)
        elseif target[key] == nil then
            target[key] = defaultValue
        end
    end
end

function addon:Now()
    if type(GetServerTime) == "function" then
        local ok, timestamp = pcall(GetServerTime)
        if ok and type(timestamp) == "number" then
            return timestamp
        end
    end

    if type(time) == "function" then
        return time()
    end

    return 0
end

function addon:EnsureDB()
    if type(_G.VallsProfessionCooldownsDB) ~= "table" then
        _G.VallsProfessionCooldownsDB = {}
    end

    local db = _G.VallsProfessionCooldownsDB
    applyDefaults(db, DEFAULTS)
    self.db = db
    return db
end

function addon:GetCharacterRecord()
    local db = self:EnsureDB()
    local characterName = type(UnitName) == "function" and UnitName("player") or nil
    local realmName = type(GetRealmName) == "function" and GetRealmName() or nil

    if type(characterName) ~= "string" or characterName == "" then
        return nil, realmName, characterName
    end
    if type(realmName) ~= "string" or realmName == "" then
        realmName = "Unknown Realm"
    end

    local realmRecords = db.characters[realmName]
    if type(realmRecords) ~= "table" then
        realmRecords = {}
        db.characters[realmName] = realmRecords
    end

    local record = realmRecords[characterName]
    if type(record) ~= "table" then
        record = {
            cooldowns = {},
            firstSeenAt = self:Now(),
        }
        realmRecords[characterName] = record
    end

    if type(record.cooldowns) ~= "table" then
        record.cooldowns = {}
    end

    record.lastSeenAt = self:Now()
    return record, realmName, characterName
end

function addon:PruneExpiredMetadata(now)
    local db = self:EnsureDB()
    now = tonumber(now) or self:Now()

    for _, realmRecords in pairs(db.characters) do
        if type(realmRecords) == "table" then
            for _, record in pairs(realmRecords) do
                if type(record) == "table" and type(record.cooldowns) == "table" then
                    for _, cooldown in pairs(record.cooldowns) do
                        if type(cooldown) == "table"
                            and type(cooldown.expiresAt) == "number"
                            and cooldown.expiresAt <= now then
                            cooldown.isReady = true
                            cooldown.warningSent = true
                            cooldown.lastObservedAt = nil
                            cooldown.lastObservedRemaining = nil
                        end
                    end
                end
            end
        end
    end
end

function addon:RefreshUI()
    if self.Panel and type(self.Panel.Refresh) == "function" then
        self.Panel:Refresh()
    end
end

function addon:OnPlayerLogin()
    self:EnsureDB()
    self:PruneExpiredMetadata(self:Now())
    self:GetCharacterRecord()

    if self.Tracker and type(self.Tracker.OnPlayerLogin) == "function" then
        self.Tracker:OnPlayerLogin()
    end

    if self.Panel and type(self.Panel.Create) == "function" then
        self.Panel:Create()
        self.Panel:Refresh()
    end

    if self.Minimap and type(self.Minimap.Create) == "function" then
        self.Minimap:Create()
    end

    if self.Commands and type(self.Commands.Register) == "function" then
        self.Commands:Register()
    end
end

function addon:OnPlayerLogout()
    if self.Commands and type(self.Commands.OnPlayerLogout) == "function" then
        self.Commands:OnPlayerLogout()
    end

    if self.Tracker and type(self.Tracker.OnPlayerLogout) == "function" then
        self.Tracker:OnPlayerLogout()
    end

    local record = self:GetCharacterRecord()
    if record then
        record.lastSeenAt = self:Now()
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:SetScript("OnEvent", function(_, event, eventAddonName)
    if event == "ADDON_LOADED" then
        if eventAddonName == addon.folderName then
            addon:EnsureDB()
        end
    elseif event == "PLAYER_LOGIN" then
        addon:OnPlayerLogin()
    elseif event == "PLAYER_LOGOUT" then
        addon:OnPlayerLogout()
    end
end)
