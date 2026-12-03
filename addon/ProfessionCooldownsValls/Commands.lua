local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local commands = {}
addon.Commands = commands

local WARNING_CHECK_INTERVAL = 60
local slashRegistered = false
local sessionActive = false
local elapsedSinceCheck = 0
local warningFrame = CreateFrame("Frame")
warningFrame:SetSize(1, 1)
warningFrame:Hide()

local function trim(value)
    return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function formatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local days = math.floor(seconds / 86400)
    local hours = math.floor((seconds % 86400) / 3600)
    local minutes = math.floor((seconds % 3600) / 60)

    if days > 0 then
        return string.format("%dd %dh %02dm", days, hours, minutes)
    elseif hours > 0 then
        if minutes > 0 then
            return string.format("%dh %02dm", hours, minutes)
        end
        return string.format("%dh", hours)
    elseif minutes > 0 then
        return string.format("%dm", minutes)
    end

    return addon:L("duration_under_minute")
end

local function printMessage(message)
    local line = "|cff4fc3bdProfession Cooldowns|r: " .. tostring(message)
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage(line)
    elseif type(print) == "function" then
        print(line)
    end
end

local function forEachCooldown(callback)
    local db = addon:EnsureDB()
    for characterName, record in pairs(db.characters) do
        if type(record) == "table" and type(record.cooldowns) == "table" then
            for _, cooldown in pairs(record.cooldowns) do
                if type(cooldown) == "table" then
                    callback(cooldown, tostring(characterName))
                end
            end
        end
    end
end

local function parseDuration(value)
    if type(value) ~= "string" then return nil end

    local normalized = string.lower(value):gsub("%s+", "")
    local multipliers = { s = 1, m = 60, h = 3600, d = 86400 }
    local total = 0
    local index = 1
    local parts = 0

    while index <= #normalized do
        local amountText, unit = normalized:sub(index):match("^(%d+)([smhd])")
        if not amountText then
            return nil
        end

        local amount = tonumber(amountText)
        if not amount or amount <= 0 then
            return nil
        end

        total = total + amount * multipliers[unit]
        index = index + #amountText + 1
        parts = parts + 1
    end

    if parts == 0 or total <= 0 then
        return nil
    end
    return total
end

local function splitNameAndDuration(value)
    value = trim(value)
    for index = 1, #value do
        local startsNumber = value:sub(index, index):match("%d") ~= nil
        local startsWord = index == 1 or value:sub(index - 1, index - 1):match("%s") ~= nil
        if startsNumber and startsWord then
            local name = trim(value:sub(1, index - 1))
            local duration = parseDuration(value:sub(index))
            if name ~= "" and duration then
                return name, duration
            end
        end
    end
    return nil, nil
end

local function suppressOfflineWarnings(now)
    local lead = tonumber(addon:EnsureDB().settings.warningLeadSeconds) or 0

    forEachCooldown(function(cooldown)
        local expiresAt = tonumber(cooldown.expiresAt)
        if expiresAt then
            local remaining = expiresAt - now
            local observedAt = tonumber(cooldown.lastObservedAt)
            local observedRemaining = tonumber(cooldown.lastObservedRemaining)
            if observedAt and not observedRemaining then
                observedRemaining = math.max(0, expiresAt - observedAt)
            end

            local crossedWhileOffline = lead > 0 and observedRemaining ~= nil
                and observedRemaining > lead and remaining <= lead
                and observedAt ~= nil and now > observedAt

            if remaining <= 0 then
                cooldown.isReady = true
                cooldown.warningSent = true
                cooldown.readyNoticeSent = true
            elseif crossedWhileOffline then
                -- The absolute end time and prior observation show that the threshold passed offline.
                cooldown.warningSent = true
            elseif lead > 0 and remaining <= lead and cooldown.warningSent ~= true then
                -- A missing prior observation is also treated as a missed offline threshold.
                cooldown.warningSent = true
            end

            cooldown.lastObservedAt = now
            cooldown.lastObservedRemaining = math.max(0, remaining)
        elseif cooldown.isReady == true then
            cooldown.warningSent = true
            cooldown.readyNoticeSent = true
        end
    end)
end

local function checkWarnings()
    if not sessionActive then return end
    if type(IsLoggedIn) == "function" and not IsLoggedIn() then return end

    local now = addon:Now()
    local lead = tonumber(addon:EnsureDB().settings.warningLeadSeconds) or 0

    local changed = false
    forEachCooldown(function(cooldown, characterName)
        local expiresAt = tonumber(cooldown.expiresAt)
        if expiresAt then
            local remaining = expiresAt - now
            if remaining <= 0 then
                if cooldown.readyNoticeSent ~= true then
                    cooldown.readyNoticeSent = true
                    changed = true
                    if addon:EnsureDB().settings.readyAlerts ~= false then
                        local messageKey = cooldown.readyAction == "use"
                            and "use_ready_message" or "craft_ready_message"
                        printMessage(addon:L(messageKey,
                            tostring(cooldown.craftLabel or cooldown.label or "Cooldown"),
                            characterName))
                    end
                end
                if cooldown.isReady ~= true then
                    cooldown.isReady = true
                    changed = true
                end
                cooldown.warningSent = true
            elseif lead > 0 and cooldown.warningSent ~= true and remaining <= lead then
                cooldown.warningSent = true
                changed = true
                printMessage(addon:L("early_warning_message",
                    characterName,
                    formatDuration(remaining),
                    tostring(cooldown.label or "el cooldown")))
            end

            cooldown.lastObservedAt = now
            cooldown.lastObservedRemaining = math.max(0, remaining)
        end
    end)

    local panelFrame = addon.Panel and addon.Panel.frame
    if changed or (panelFrame and panelFrame:IsShown()) then
        addon:RefreshUI()
    end
end

local function startWarningChecks()
    sessionActive = true
    elapsedSinceCheck = 0
    suppressOfflineWarnings(addon:Now())
    warningFrame:Show()
    warningFrame:SetScript("OnUpdate", function(_, elapsed)
        if not sessionActive then return end
        elapsedSinceCheck = elapsedSinceCheck + (tonumber(elapsed) or 0)
        if elapsedSinceCheck >= WARNING_CHECK_INTERVAL then
            elapsedSinceCheck = elapsedSinceCheck % WARNING_CHECK_INTERVAL
            checkWarnings()
        end
    end)
    addon:RefreshUI()
end

local function stopWarningChecks()
    if sessionActive then
        local now = addon:Now()
        forEachCooldown(function(cooldown)
            local expiresAt = tonumber(cooldown.expiresAt)
            if expiresAt then
                cooldown.lastObservedAt = now
                cooldown.lastObservedRemaining = math.max(0, expiresAt - now)
            end
        end)
    end
    sessionActive = false
    elapsedSinceCheck = 0
    warningFrame:SetScript("OnUpdate", nil)
    warningFrame:Hide()
end

local function showHelp()
    printMessage(addon:L("chat_toggle_help"))
    printMessage(addon:L("chat_scale_help"))
    printMessage(addon:L("chat_warn_help"))
    printMessage(addon:L("chat_add_help"))
    printMessage(addon:L("chat_private_notice"))
    printMessage(addon:L("chat_profession_hint"))
end

function commands:Handle(message)
    local command, arguments = tostring(message or ""):match("^(%S+)%s*(.-)%s*$")
    command = string.lower(command or "help")
    arguments = trim(arguments)

    if command == "toggle" then
        if addon.Panel and type(addon.Panel.Toggle) == "function" then
            addon.Panel:Toggle()
            addon:RefreshUI()
        end
        return
    end

    if command == "scale" then
        local settings = addon:EnsureDB().settings
        local currentPercent = math.floor((tonumber(settings.panelScale) or 0.85) * 100 + 0.5)
        local normalized = string.lower(arguments)
        local requestedPercent = tonumber(normalized:gsub("%%", ""))

        if normalized == "" then
            printMessage(addon:L("chat_scale_current", currentPercent))
            return
        elseif normalized == "menos" or normalized == "smaller" or normalized == "down" then
            requestedPercent = currentPercent - 10
        elseif normalized == "mas" or normalized == "más" or normalized == "larger"
            or normalized == "bigger" or normalized == "up" then
            requestedPercent = currentPercent + 10
        end

        if not requestedPercent then
            printMessage(addon:L("chat_scale_usage"))
            return
        end

        requestedPercent = math.floor(requestedPercent + 0.5)
        requestedPercent = math.max(60, math.min(130, requestedPercent))
        local appliedScale = addon.Panel and addon.Panel:SetScale(requestedPercent / 100)
        if appliedScale then
            printMessage(addon:L("chat_scale_applied", math.floor(appliedScale * 100 + 0.5)))
            addon:RefreshUI()
        else
            printMessage(addon:L("chat_scale_failed"))
        end
        return
    end

    if command == "warn" then
        local settings = addon:EnsureDB().settings
        if string.lower(arguments) == "off" then
            settings.warningLeadSeconds = 0
            printMessage(addon:L("chat_warnings_disabled"))
            return
        end

        local duration = parseDuration(arguments)
        if not duration then
            printMessage(addon:L("chat_warn_usage"))
            return
        end

        settings.warningLeadSeconds = duration
        printMessage(addon:L("chat_warn_set", formatDuration(duration)))
        return
    end

    if command == "add" then
        local name, duration = splitNameAndDuration(arguments)
        if not name or not duration then
            printMessage(addon:L("chat_add_usage"))
            return
        end

        if addon.Tracker and addon.Tracker:AddManualTimer(name, duration) then
            printMessage(addon:L("chat_added", name, formatDuration(duration)))
        else
            printMessage(addon:L("chat_add_failed"))
        end
        return
    end

    showHelp()
end

function commands:Register()
    if not slashRegistered then
        SLASH_PROFESSIONCOOLDOWNSVALLS1 = "/profcool"
        SlashCmdList = SlashCmdList or {}
        SlashCmdList.PROFESSIONCOOLDOWNSVALLS = function(message)
            commands:Handle(message)
        end
        slashRegistered = true
    end

    printMessage(addon:L("chat_loaded"))
    local unlinkedTimers = addon:GetUnlinkedLegacyCooldownCount()
    if unlinkedTimers > 0 then
        printMessage(addon:L("chat_legacy_pending", unlinkedTimers))
    end
    startWarningChecks()
end

function commands:OnPlayerLogout()
    stopWarningChecks()
end

