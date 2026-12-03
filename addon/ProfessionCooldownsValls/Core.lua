local addonName, addon = ...
addon = addon or _G.VallsProfessionCooldowns or {}
_G.VallsProfessionCooldowns = addon

addon.name = "Profession Cooldowns"
addon.folderName = addonName or "ProfessionCooldownsValls"
addon.VERSION = 1

local DEFAULTS = {
    schemaVersion = 2,
    settings = {
        warningLeadSeconds = 7200,
        readyAlerts = true,
        language = "es",
        panelHidden = false,
        panelScale = 0.85,
        panelPosition = {
            x = 18,
            y = -96,
        },
        minimapAngle = 225,
    },
    characters = {},
    legacyCharacters = {},
}

local function isCharacterRecord(value)
    return type(value) == "table" and type(value.cooldowns) == "table"
end

local function mergeLegacyRecord(legacyCharacters, characterName, source)
    local target = legacyCharacters[characterName]
    if not isCharacterRecord(target) then
        target = {
            cooldowns = {},
            firstSeenAt = source.firstSeenAt,
            lastSeenAt = source.lastSeenAt,
        }
        legacyCharacters[characterName] = target
    end

    for key, cooldown in pairs(source.cooldowns) do
        local current = target.cooldowns[key]
        local currentExpiry = type(current) == "table" and tonumber(current.expiresAt) or nil
        local sourceExpiry = type(cooldown) == "table" and tonumber(cooldown.expiresAt) or nil
        if type(current) ~= "table" or (sourceExpiry and (not currentExpiry or sourceExpiry > currentExpiry)) then
            target.cooldowns[key] = cooldown
        end
    end

    if type(source.firstSeenAt) == "number"
        and (type(target.firstSeenAt) ~= "number" or source.firstSeenAt < target.firstSeenAt) then
        target.firstSeenAt = source.firstSeenAt
    end
    if type(source.lastSeenAt) == "number"
        and (type(target.lastSeenAt) ~= "number" or source.lastSeenAt > target.lastSeenAt) then
        target.lastSeenAt = source.lastSeenAt
    end
end

local function migrateCharacterStorage(db)
    if tonumber(db.schemaVersion) and tonumber(db.schemaVersion) >= 2 then
        return
    end

    local flatCharacters = {}
    local legacyCharacters = type(db.legacyCharacters) == "table" and db.legacyCharacters or {}
    local characters = type(db.characters) == "table" and db.characters or {}

    for key, value in pairs(characters) do
        if isCharacterRecord(value) then
            flatCharacters[key] = value
        elseif type(value) == "table" then
            for characterName, record in pairs(value) do
                if isCharacterRecord(record) then
                    mergeLegacyRecord(legacyCharacters, tostring(characterName), record)
                end
            end
        end
    end

    db.characters = flatCharacters
    db.legacyCharacters = legacyCharacters
    db.schemaVersion = 2
end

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
    migrateCharacterStorage(db)
    applyDefaults(db, DEFAULTS)
    self.db = db
    return db
end

function addon:GetCharacterNames()
    local fullName
    local shortName

    if type(GetUnitName) == "function" then
        local ok, result = pcall(GetUnitName, "player")
        if ok and type(result) == "string" and result:gsub("%s", "") ~= "" then
            fullName = result:gsub("^%s+", ""):gsub("%s+$", "")
        end
    end

    if type(UnitName) == "function" then
        local ok, firstName, surname = pcall(UnitName, "player")
        if ok and type(firstName) == "string" and firstName ~= "" then
            shortName = firstName
            if not fullName then
                if type(surname) == "string" and surname ~= "" then
                    fullName = firstName .. " " .. surname
                else
                    fullName = firstName
                end
            end
        end
    end

    return fullName, shortName or fullName
end

function addon:GetCharacterRecord()
    local db = self:EnsureDB()
    local characterName, shortName = self:GetCharacterNames()

    if type(characterName) ~= "string" or characterName == "" then
        return nil, characterName, shortName
    end

    self.currentCharacterName = characterName
    self.currentCharacterAlias = shortName

    local record = db.characters[characterName]
    if type(record) ~= "table" then
        record = {
            cooldowns = {},
            firstSeenAt = self:Now(),
        }
        db.characters[characterName] = record
    end

    if type(record.cooldowns) ~= "table" then
        record.cooldowns = {}
    end

    record.lastSeenAt = self:Now()
    record.characterName = characterName
    return record, characterName, shortName
end

function addon:MigrateLegacyCooldowns(record, professionName)
    if type(record) ~= "table" or type(record.cooldowns) ~= "table" then
        return 0
    end

    local db = self:EnsureDB()
    local aliases = { self.currentCharacterAlias, self.currentCharacterName }
    local canonicalProfession = self:CanonicalProfessionName(professionName)
    local moved = 0

    for _, alias in ipairs(aliases) do
        local legacy = type(alias) == "string" and db.legacyCharacters[alias] or nil
        if type(legacy) == "table" and type(legacy.cooldowns) == "table" then
            for key, cooldown in pairs(legacy.cooldowns) do
                if type(cooldown) == "table"
                    and self:CanonicalProfessionName(cooldown.profession) == canonicalProfession then
                    local current = record.cooldowns[key]
                    local currentExpiry = type(current) == "table" and tonumber(current.expiresAt) or nil
                    local legacyExpiry = tonumber(cooldown.expiresAt)
                    if type(current) ~= "table" or (legacyExpiry and (not currentExpiry or legacyExpiry > currentExpiry)) then
                        record.cooldowns[key] = cooldown
                    end

                    local adopted = record.cooldowns[key]
                    local now = self:Now()
                    local remaining = tonumber(adopted.expiresAt) and (tonumber(adopted.expiresAt) - now) or nil
                    local lead = tonumber(db.settings.warningLeadSeconds) or 0
                    if remaining and remaining <= 0 then
                        adopted.isReady = true
                        adopted.warningSent = true
                        adopted.readyNoticeSent = true
                    elseif remaining and lead > 0 and remaining <= lead then
                        adopted.warningSent = true
                    end

                    legacy.cooldowns[key] = nil
                    moved = moved + 1
                end
            end

            if next(legacy.cooldowns) == nil then
                db.legacyCharacters[alias] = nil
            end
        end
    end

    return moved
end

function addon:GetKnownProfessions()
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return {}
    end

    local indices = { pcall(GetProfessions) }
    if indices[1] ~= true then
        return {}
    end

    local names = {}
    for _, professionIndex in pairs(indices) do
        if type(professionIndex) == "number" then
            local info = { pcall(GetProfessionInfo, professionIndex) }
            local professionName = info[1] == true and info[2] or nil
            if type(professionName) == "string" and professionName ~= "" then
                names[#names + 1] = professionName
            end
        end
    end
    return names
end

function addon:MigrateKnownLegacyCooldowns(record)
    local moved = self:MigrateLegacyCooldowns(record, "Manual")
    for _, professionName in ipairs(self:GetKnownProfessions()) do
        moved = moved + self:MigrateLegacyCooldowns(record, professionName)
    end
    return moved
end

function addon:GetUnlinkedLegacyCooldownCount()
    local count = 0
    local legacyCharacters = self:EnsureDB().legacyCharacters
    for _, record in pairs(legacyCharacters) do
        if type(record) == "table" and type(record.cooldowns) == "table" then
            for _, cooldown in pairs(record.cooldowns) do
                if type(cooldown) == "table"
                    and (tonumber(cooldown.expiresAt) or cooldown.isReady == true) then
                    count = count + 1
                end
            end
        end
    end
    return count
end

function addon:PruneExpiredMetadata(now)
    local db = self:EnsureDB()
    now = tonumber(now) or self:Now()

    for _, records in ipairs({ db.characters, db.legacyCharacters }) do
        if type(records) == "table" then
            for _, record in pairs(records) do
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
    local record = self:GetCharacterRecord()
    if record then
        self:MigrateKnownLegacyCooldowns(record)
    end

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
