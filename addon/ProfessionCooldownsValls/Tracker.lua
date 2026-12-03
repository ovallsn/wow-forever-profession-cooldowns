local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local tracker = {}
addon.Tracker = tracker

local MANUAL_ICON = "Interface/Icons/INV_Misc_PocketWatch_01"
local SCAN_BATCH_SIZE = 32
-- Item cooldowns are separate from profession recipes; this is not a profession allowlist.
local ITEM_COOLDOWNS = {
    [15846] = {
        label = "Salt Shaker",
        profession = "Leatherworking",
    },
}
local pendingScan = false
local pendingCraftScan = false
local pendingItemCooldownScan = false
local professionOpen = false
local professionClosed = false
local sourceChanging = false
local professionGeneration = 0
local scanInProgress = false
local rescanRequested = false
local rescanFromCraft = false

local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        return false
    end

    return pcall(fn, ...)
end

local function safeLower(value)
    if type(value) ~= "string" then
        return ""
    end
    return string.lower(value)
end

local function containsSecretValue(...)
    if type(issecretvalue) ~= "function" then
        return false
    end

    for index = 1, select("#", ...) do
        local value = select(index, ...)
        local ok, isSecret = safeCall(issecretvalue, value)
        if ok and isSecret == true then
            return true
        end
    end

    return false
end

local function getProfessionInfo(api)
    if type(api.GetBaseProfessionInfo) ~= "function" then
        return nil, nil, nil
    end

    local ok, info = safeCall(api.GetBaseProfessionInfo)
    if not ok or type(info) ~= "table" then
        return nil, nil, nil
    end
    if containsSecretValue(info.professionName, info.name, info.profession,
        info.professionID, info.skillLineID, info.professionSkillLineID,
        info.icon, info.iconID, info.iconFileID, info.texture) then
        return nil, nil, nil
    end

    local skillLineID = info.skillLineID or info.professionSkillLineID or info.professionID
    local name = info.professionName or info.name
    local icon = info.icon or info.iconID or info.iconFileID or info.texture

    if type(name) ~= "string" and skillLineID and type(api.GetTradeSkillDisplayName) == "function" then
        local nameOk, displayName = safeCall(api.GetTradeSkillDisplayName, skillLineID)
        if nameOk and not containsSecretValue(displayName) and type(displayName) == "string" then
            name = displayName
        end
    end

    if icon == nil and skillLineID and type(api.GetTradeSkillTexture) == "function" then
        local iconOk, texture = safeCall(api.GetTradeSkillTexture, skillLineID)
        if iconOk and not containsSecretValue(texture) then
            icon = texture
        end
    end

    return type(name) == "string" and name or nil, icon, skillLineID, info.profession
end

local function getRecipeInfo(api, recipeID)
    local ok, info = safeCall(api.GetRecipeInfo, recipeID)
    if not ok or type(info) ~= "table" then
        return nil
    end
    if containsSecretValue(info.learned, info.name, info.icon, info.iconID, info.iconFileID) then
        return nil
    end
    return info
end

local function getRecipeIcon(api, recipeID, recipeInfo, professionIcon)
    local icon = recipeInfo.icon or recipeInfo.iconID or recipeInfo.iconFileID
    if icon ~= nil then
        return icon
    end

    if type(api.GetRecipeOutputItemData) == "function" then
        local ok, output = safeCall(api.GetRecipeOutputItemData, recipeID)
        if ok and type(output) == "table" then
            if containsSecretValue(output.icon, output.iconID, output.iconFileID) then
                return professionIcon or MANUAL_ICON
            end
            icon = output.icon or output.iconID or output.iconFileID
            if icon ~= nil then
                return icon
            end
        end
    end

    return professionIcon or MANUAL_ICON
end

local function recipeKeyAndLabel(professionName, recipeName, recipeID, professionType)
    local normalizedProfession = safeLower(professionName)
    local normalizedRecipe = safeLower(recipeName)
    local professionEnum = Enum and Enum.Profession
    local alchemyEnum = professionEnum and professionEnum.Alchemy
    local isAlchemy = normalizedProfession == "alchemy" or normalizedProfession == "alquimia"
        or (alchemyEnum ~= nil and professionType == alchemyEnum)
        or (type(professionType) == "number" and professionType == 3)

    if isAlchemy and normalizedRecipe:match("^%s*transmut") then
        return "alchemy:transmute", "Transmute"
    end

    return "recipe:" .. tostring(recipeID), recipeName
end

local function updateCooldown(record, key, recipeID, label, craftLabel, professionName, icon, secondsLeft,
    isDaily, charges, maxCharges, fromCraft, now)
    local cooldowns = record.cooldowns
    local cooldown = cooldowns[key]
    local lead = tonumber(addon.db.settings.warningLeadSeconds) or 7200

    if type(secondsLeft) == "number" and secondsLeft > 0 then
        local expiresAt = now + secondsLeft
        local previousExpiry = cooldown and tonumber(cooldown.expiresAt) or nil
        local isNewTimer = not cooldown
            or cooldown.isReady == true
            or not previousExpiry
            or expiresAt > previousExpiry + 60

        cooldown = cooldown or {}
        if isNewTimer then
            cooldown.warningSent = not fromCraft and secondsLeft <= lead
            cooldown.readyNoticeSent = false
        elseif cooldown.warningSent == nil then
            cooldown.warningSent = false
        end
        if cooldown.readyNoticeSent == nil then
            cooldown.readyNoticeSent = false
        end

        cooldown.key = key
        cooldown.recipeID = recipeID
        cooldown.label = label
        cooldown.craftLabel = craftLabel or cooldown.craftLabel or label
        cooldown.profession = professionName
        cooldown.icon = icon
        cooldown.expiresAt = expiresAt
        cooldown.lastObservedAt = now
        cooldown.lastObservedRemaining = secondsLeft
        cooldown.isDaily = isDaily == true
        cooldown.charges = type(charges) == "number" and charges or nil
        cooldown.maxCharges = type(maxCharges) == "number" and maxCharges or nil
        cooldown.isManual = false
        cooldown.isReady = false
        cooldowns[key] = cooldown
        return true
    end

    if type(maxCharges) == "number" and maxCharges > 0 then
        local previousExpiry = cooldown and tonumber(cooldown.expiresAt) or nil
        local wasActive = cooldown and cooldown.readyNoticeSent ~= true and previousExpiry ~= nil
        cooldown = cooldown or {}
        cooldown.key = key
        cooldown.recipeID = recipeID
        cooldown.label = label
        cooldown.craftLabel = craftLabel or cooldown.craftLabel or label
        cooldown.profession = professionName
        cooldown.icon = icon
        cooldown.expiresAt = wasActive and math.min(previousExpiry, now) or nil
        cooldown.lastObservedAt = now
        cooldown.lastObservedRemaining = 0
        cooldown.isDaily = isDaily == true
        cooldown.charges = type(charges) == "number" and charges or maxCharges
        cooldown.maxCharges = maxCharges
        cooldown.warningSent = true
        if not wasActive then
            cooldown.readyNoticeSent = true
        elseif cooldown.readyNoticeSent == nil then
            cooldown.readyNoticeSent = false
        end
        cooldown.isManual = false
        cooldown.isReady = true
        cooldowns[key] = cooldown
        return true
    end

    return false
end

local function getItemIcon(itemID)
    local api = C_Item
    if type(api) == "table" and type(api.GetItemIconByID) == "function" then
        local ok, icon = safeCall(api.GetItemIconByID, itemID)
        if ok and not containsSecretValue(icon) and icon ~= nil then
            return icon
        end
    end

    return MANUAL_ICON
end

local function remainingItemCooldown(startTime, duration, enabled, localNow)
    if containsSecretValue(startTime, duration, enabled)
        or type(startTime) ~= "number" or type(duration) ~= "number"
        or duration <= 0 or enabled == false or enabled == 0 then
        return nil
    end

    local remaining = startTime + duration - localNow
    if remaining > 0 then
        return remaining
    end
    return nil
end

local function readItemCooldown(itemID)
    local api = C_Container
    if type(api) ~= "table" then
        return nil
    end

    local nowOK, localNow = safeCall(GetTime)
    if not nowOK or type(localNow) ~= "number" or containsSecretValue(localNow) then
        return nil
    end

    if type(api.GetItemCooldown) == "function" then
        local ok, startTime, duration, enabled = safeCall(api.GetItemCooldown, itemID)
        if ok then
            local remaining = remainingItemCooldown(startTime, duration, enabled, localNow)
            if remaining then
                return remaining
            end
        end
    end

    local itemAPI = C_Item
    if type(itemAPI) == "table" and type(itemAPI.GetItemCooldown) == "function" then
        local ok, startTime, duration, enabled = safeCall(itemAPI.GetItemCooldown, itemID)
        if ok then
            local remaining = remainingItemCooldown(startTime, duration, enabled, localNow)
            if remaining then
                return remaining
            end
        end
    end

    if type(api.GetContainerNumSlots) ~= "function"
        or type(api.GetContainerItemID) ~= "function"
        or type(api.GetContainerItemCooldown) ~= "function" then
        return nil
    end

    local bagCount = tonumber(NUM_BAG_SLOTS) or 4
    for bagIndex = 0, bagCount do
        local slotsOK, slotCount = safeCall(api.GetContainerNumSlots, bagIndex)
        if slotsOK and type(slotCount) == "number" and not containsSecretValue(slotCount) then
            for slotIndex = 1, slotCount do
                local itemOK, foundItemID = safeCall(api.GetContainerItemID, bagIndex, slotIndex)
                if itemOK and not containsSecretValue(foundItemID) and tonumber(foundItemID) == itemID then
                    local cooldownOK, startTime, duration, enabled =
                        safeCall(api.GetContainerItemCooldown, bagIndex, slotIndex)
                    if cooldownOK then
                        local remaining = remainingItemCooldown(startTime, duration, enabled, localNow)
                        if remaining then
                            return remaining
                        end
                    end
                end
            end
        end
    end

    return nil
end

function tracker:ScanItemCooldowns()
    local record = addon:GetCharacterRecord()
    if not record then
        return false
    end

    local changed = false
    for itemID, item in pairs(ITEM_COOLDOWNS) do
        local remaining = readItemCooldown(itemID)
        if remaining then
            local key = "item:" .. tostring(itemID)
            if updateCooldown(record, key, nil, item.label, item.label, item.profession,
                getItemIcon(itemID), remaining, false, nil, nil, false, addon:Now()) then
                local cooldown = record.cooldowns[key]
                cooldown.itemID = itemID
                cooldown.isItemCooldown = true
                cooldown.readyAction = "use"
                changed = true
            end
        end
    end

    if changed then
        addon:RefreshUI()
    end
    return changed
end

function tracker:OnPlayerLogin()
    local scan = function()
        tracker:ScanItemCooldowns()
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.5, scan)
    else
        scan()
    end
end

local function removeStaleLearnedRows(record, professionName, learnedRecipeIDs, hasLearnedTransmute)
    local normalizedProfession = safeLower(professionName)

    for key, cooldown in pairs(record.cooldowns) do
        if type(cooldown) == "table" and cooldown.isManual ~= true
            and safeLower(cooldown.profession) == normalizedProfession then
            if key == "alchemy:transmute" then
                if not hasLearnedTransmute then
                    record.cooldowns[key] = nil
                end
            elseif cooldown.recipeID and not learnedRecipeIDs[cooldown.recipeID] then
                record.cooldowns[key] = nil
            end
        end
    end
end

function tracker:ScanOpenProfession(fromCraft)
    local api = C_TradeSkillUI
    if type(api) ~= "table"
        or type(api.GetAllRecipeIDs) ~= "function"
        or type(api.GetRecipeInfo) ~= "function"
        or type(api.GetRecipeCooldown) ~= "function" then
        return false
    end

    if scanInProgress then
        rescanRequested = true
        rescanFromCraft = rescanFromCraft or fromCraft == true
        return true
    end

    local generation = professionGeneration
    local function isScanCurrent()
        if generation ~= professionGeneration or sourceChanging then
            return false
        end
        if professionClosed and not professionOpen then
            return false
        end
        if not professionOpen and type(api.IsTradeSkillReady) ~= "function" then
            return false
        end

        local function readBoolean(methodName)
            if type(api[methodName]) ~= "function" then
                return true, nil
            end
            local ok, value = safeCall(api[methodName])
            if not ok or containsSecretValue(value) then
                return false, nil
            end
            return true, value
        end

        local ok, isReady = readBoolean("IsTradeSkillReady")
        if not ok or (type(api.IsTradeSkillReady) == "function" and isReady ~= true) then
            return false
        end

        local isChanging
        ok, isChanging = readBoolean("IsDataSourceChanging")
        if not ok or isChanging == true then
            return false
        end

        local isNPC
        ok, isNPC = readBoolean("IsNPCCrafting")
        if not ok or isNPC == true then
            return false
        end

        local isLinked
        ok, isLinked = readBoolean("IsTradeSkillLinked")
        if not ok or isLinked == true then
            return false
        end

        local isGuild
        ok, isGuild = readBoolean("IsTradeSkillGuild")
        if not ok or isGuild == true then
            return false
        end

        return true
    end

    if not isScanCurrent() then
        return false
    end

    local professionName, professionIcon, _, professionType = getProfessionInfo(api)
    if type(professionName) ~= "string" or professionName:gsub("%s", "") == "" then
        return false
    end

    -- Read the active profession from the game API instead of maintaining a profession list.
    local recipesOK, recipeIDs = safeCall(api.GetAllRecipeIDs)
    if not recipesOK or type(recipeIDs) ~= "table" or #recipeIDs == 0 then
        return false
    end

    local record = addon:GetCharacterRecord()
    if not record then
        return false
    end
    addon:MigrateLegacyCooldowns(record, professionName)

    local scan = {
        api = api,
        generation = generation,
        professionName = professionName,
        professionIcon = professionIcon,
        professionType = professionType,
        recipeIDs = recipeIDs,
        recipeIndex = 1,
        record = record,
        now = addon:Now(),
        fromCraft = fromCraft == true,
        learnedRecipeIDs = {},
        hasLearnedTransmute = false,
        transmuteActiveCooldown = nil,
        transmuteReadyCooldown = nil,
        completeScan = true,
    }
    scanInProgress = true

    local function processRecipe(recipeID)
        if containsSecretValue(recipeID) then
            scan.completeScan = false
            return
        end

        local recipeInfo = getRecipeInfo(api, recipeID)
        if not recipeInfo then
            scan.completeScan = false
            return
        end

        if recipeInfo.learned == false then
            return
        elseif recipeInfo.learned ~= true then
            scan.completeScan = false
            return
        end

        scan.learnedRecipeIDs[recipeID] = true
        local recipeName = type(recipeInfo.name) == "string" and recipeInfo.name or tostring(recipeID)
        local key, label = recipeKeyAndLabel(professionName, recipeName, recipeID, professionType)
        if key == "alchemy:transmute" then
            scan.hasLearnedTransmute = true
        end

        local cooldownOK, secondsLeft, isDaily, charges, maxCharges =
            safeCall(api.GetRecipeCooldown, recipeID)
        if not cooldownOK or containsSecretValue(secondsLeft, isDaily, charges, maxCharges) then
            scan.completeScan = false
            return
        end

        local cooldownCapable = (type(secondsLeft) == "number" and secondsLeft > 0)
            or (type(maxCharges) == "number" and maxCharges > 0)
        if not cooldownCapable then
            return
        end

        local observedAt = addon:Now()
        local icon = getRecipeIcon(api, recipeID, recipeInfo, professionIcon)
        if key == "alchemy:transmute" then
            local candidate = {
                recipeID = recipeID,
                label = label,
                craftLabel = recipeName,
                icon = icon,
                secondsLeft = secondsLeft,
                isDaily = isDaily,
                charges = charges,
                maxCharges = maxCharges,
                observedAt = observedAt,
            }
            if type(secondsLeft) == "number" and secondsLeft > 0 then
                if not scan.transmuteActiveCooldown
                    or secondsLeft > scan.transmuteActiveCooldown.secondsLeft then
                    scan.transmuteActiveCooldown = candidate
                end
            elseif not scan.transmuteReadyCooldown then
                scan.transmuteReadyCooldown = candidate
            end
        else
            updateCooldown(record, key, recipeID, label, recipeName, professionName, icon,
                secondsLeft, isDaily, charges, maxCharges, scan.fromCraft, observedAt)
        end
    end

    local function finishScan(allowCommit)
        if allowCommit and isScanCurrent() then
            local transmuteCooldown = scan.transmuteActiveCooldown
            if not transmuteCooldown and scan.completeScan then
                local existingTransmute = record.cooldowns["alchemy:transmute"]
                local existingExpiry = type(existingTransmute) == "table"
                    and tonumber(existingTransmute.expiresAt) or nil
                local now = addon:Now()
                if not existingExpiry or existingExpiry <= now or existingTransmute.isReady == true then
                    transmuteCooldown = scan.transmuteReadyCooldown
                end
            end
            if transmuteCooldown then
                updateCooldown(record, "alchemy:transmute", transmuteCooldown.recipeID,
                    transmuteCooldown.label, transmuteCooldown.craftLabel, professionName,
                    transmuteCooldown.icon, transmuteCooldown.secondsLeft, transmuteCooldown.isDaily,
                    transmuteCooldown.charges, transmuteCooldown.maxCharges, scan.fromCraft,
                    transmuteCooldown.observedAt or addon:Now())
            end

            if scan.completeScan then
                removeStaleLearnedRows(record, professionName,
                    scan.learnedRecipeIDs, scan.hasLearnedTransmute)
            end
        end

        scanInProgress = false
        addon:RefreshUI()

        if rescanRequested then
            local requestedFromCraft = rescanFromCraft
            rescanRequested = false
            rescanFromCraft = false
            local retryScan = function()
                tracker:ScanOpenProfession(requestedFromCraft)
            end
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.2, retryScan)
            else
                retryScan()
            end
        end
    end

    local function processChunk()
        if not isScanCurrent() then
            finishScan(false)
            return
        end

        scan.now = addon:Now()
        local processed = 0
        while scan.recipeIndex <= #recipeIDs and processed < SCAN_BATCH_SIZE do
            processRecipe(recipeIDs[scan.recipeIndex])
            scan.recipeIndex = scan.recipeIndex + 1
            processed = processed + 1
        end

        if scan.recipeIndex <= #recipeIDs then
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.01, processChunk)
            else
                processChunk()
            end
        else
            finishScan(true)
        end
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.01, processChunk)
    else
        processChunk()
    end
    return true
end

function tracker:RefreshCurrentCharacter()
    self:ScanOpenProfession(false)
end

function tracker:AddManualTimer(name, durationSeconds)
    if type(name) ~= "string" or name:gsub("%s", "") == "" then
        return false
    end

    durationSeconds = tonumber(durationSeconds)
    if not durationSeconds or durationSeconds <= 0 then
        return false
    end

    local record = addon:GetCharacterRecord()
    if not record then
        return false
    end

    local normalizedName = safeLower(name):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    local key = "manual:" .. normalizedName
    local now = addon:Now()

    record.cooldowns[key] = {
        key = key,
        label = name,
        craftLabel = name,
        profession = "Manual",
        icon = MANUAL_ICON,
        expiresAt = now + durationSeconds,
        lastObservedAt = now,
        lastObservedRemaining = durationSeconds,
        warningSent = false,
        readyNoticeSent = false,
        isManual = true,
        isReady = false,
    }

    addon:RefreshUI()
    return true
end

local function queueScan(fromCraft)
    pendingCraftScan = pendingCraftScan or fromCraft == true
    if pendingScan then
        return
    end

    pendingScan = true
    local function runScan()
        local wasCrafted = pendingCraftScan
        pendingScan = false
        pendingCraftScan = false
        tracker:ScanOpenProfession(wasCrafted)
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.2, runScan)
    else
        runScan()
    end
end

local function queueItemCooldownScan()
    if pendingItemCooldownScan then
        return
    end

    pendingItemCooldownScan = true
    local function runScan()
        pendingItemCooldownScan = false
        tracker:ScanItemCooldowns()
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.2, runScan)
    else
        runScan()
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("TRADE_SKILL_SHOW")
eventFrame:RegisterEvent("TRADE_SKILL_CLOSE")
eventFrame:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGING")
eventFrame:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
eventFrame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
eventFrame:RegisterEvent("TRADE_SKILL_ITEM_CRAFTED_RESULT")
eventFrame:RegisterEvent("BAG_UPDATE")
eventFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE" or event == "BAG_UPDATE_COOLDOWN" then
        queueItemCooldownScan()
        return
    elseif event == "TRADE_SKILL_CLOSE" then
        professionOpen = false
        professionClosed = true
        sourceChanging = false
        professionGeneration = professionGeneration + 1
        return
    elseif event == "TRADE_SKILL_DATA_SOURCE_CHANGING" then
        sourceChanging = true
        professionGeneration = professionGeneration + 1
        return
    elseif event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
        sourceChanging = false
        professionGeneration = professionGeneration + 1
        queueScan(false)
    elseif event == "TRADE_SKILL_SHOW" then
        professionOpen = true
        professionClosed = false
        sourceChanging = false
        professionGeneration = professionGeneration + 1
        queueScan(false)
    elseif event == "TRADE_SKILL_ITEM_CRAFTED_RESULT" then
        queueScan(true)
    else
        queueScan(false)
    end
end)
