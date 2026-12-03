local _, addon = ...
addon = addon or _G.VallsProfessionCooldowns
if not addon then return end

local STRINGS = {
    es = {
        panel_title = "Profession Cooldowns",
        settings = "Ajustes",
        close = "Cerrar",
        language = "Idioma",
        spanish = "Español",
        english = "English",
        panel_size = "Tamaño del panel",
        early_warning = "Aviso previo",
        ready_alert = "Avisar cuando esté listo",
        on = "Activado",
        off = "Desactivado",
        timer_running_one = "%d temporizador en marcha",
        timers_running = "%d temporizadores en marcha",
        timers_explanation = "Cuenta los timers que siguen bajando, no los personajes. La lista comparte los timers de esta cuenta.",
        shared_account_note = "Timers compartidos entre todos los personajes de esta cuenta.",
        scroll_more = "rueda para ver más",
        empty = "Abre cada profesión una vez con cada personaje. El addon detecta cualquier profesión que el juego exponga, también las que añadas más adelante.",
        ready = "Listo",
        transmute = "Transmutar",
        early_warning_message = "A %s le quedan %s para %s.",
        craft_ready_message = "¡Ya puedes craftear %s con %s!",
        use_ready_message = "¡Ya puedes usar %s con %s!",
        duration_under_minute = "menos de 1m",
        minimap_toggle = "Clic izquierdo: mostrar u ocultar",
        minimap_drag = "Arrastra para mover el botón",
        row_click_hint = "Clic para abrir la profesión y localizar la receta",
        row_combat_hint = "No disponible durante el combate",
        click_open_failed = "No se pudo abrir %s automáticamente. Ábrela con el botón del juego y vuelve a pulsar esta fila.",
        click_open_combat = "Las acciones de recetas se bloquean durante el combate. Prueba al salir de combate.",
        chat_loaded = "cargado. Abre el engranaje del panel para cambiar idioma, tamaño y avisos.",
        chat_legacy_pending = "%d timers antiguos siguen sin asignar. Entra una vez con el personaje correspondiente y abre sus profesiones para compartirlos.",
        chat_toggle_help = "/profcool toggle — mostrar u ocultar el panel",
        chat_scale_help = "/profcool scale <60-130> — cambiar el tamaño del panel",
        chat_warn_help = "/profcool warn 2h — cambiar el aviso previo; usa 'off' para desactivarlo",
        chat_add_help = "/profcool add <nombre> <duración> — añadir un cooldown manual (ej.: add Especial 3d)",
        chat_private_notice = "Los avisos solo aparecen en tu chat local. Duraciones: 30m, 2h o 1d 6h.",
        chat_profession_hint = "Abre cada profesión una vez por personaje; detecta sus recetas con cooldown, también en profesiones nuevas.",
        chat_scale_current = "tamaño actual: %d%%. Usa /profcool scale 60-130.",
        chat_scale_usage = "usa /profcool scale <60-130>, o añade 'menos'/'más' para ajustar 10%.",
        chat_scale_applied = "tamaño del panel ajustado al %d%%.",
        chat_scale_failed = "no se pudo cambiar el tamaño del panel.",
        chat_warnings_disabled = "avisos previos desactivados.",
        chat_warn_usage = "usa /profcool warn <duración|off>, por ejemplo: warn 2h.",
        chat_warn_set = "aviso configurado para %s antes del final.",
        chat_add_usage = "usa /profcool add <nombre> <duración>, por ejemplo: add Especial 3d.",
        chat_added = "añadido %s para este personaje (%s).",
        chat_add_failed = "no se pudo añadir el cooldown; comprueba el nombre y la duración.",
    },
    en = {
        panel_title = "Profession Cooldowns",
        settings = "Settings",
        close = "Close",
        language = "Language",
        spanish = "Español",
        english = "English",
        panel_size = "Panel size",
        early_warning = "Early warning",
        ready_alert = "Alert when ready",
        on = "On",
        off = "Off",
        timer_running_one = "%d timer running",
        timers_running = "%d timers running",
        timers_explanation = "Counts timers still counting down, not characters. The list shares timers across this account.",
        shared_account_note = "Timers are shared across every character on this account.",
        scroll_more = "scroll for more",
        empty = "Open each profession once per character. The addon detects any profession exposed by the game, including ones added later.",
        ready = "Ready",
        transmute = "Transmute",
        early_warning_message = "%s has %s left for %s.",
        craft_ready_message = "%s is ready to craft on %s.",
        use_ready_message = "%s is ready to use on %s.",
        duration_under_minute = "under 1m",
        minimap_toggle = "Left-click: show or hide",
        minimap_drag = "Drag to move the button",
        row_click_hint = "Click to open the profession and find this recipe",
        row_combat_hint = "Unavailable during combat",
        click_open_failed = "Could not open %s automatically. Open it with the game's button, then click this row again.",
        click_open_combat = "Recipe actions are blocked during combat. Try again afterward.",
        chat_loaded = "loaded. Open the panel gear to change language, size and alerts.",
        chat_legacy_pending = "%d old timers are still unlinked. Log into the owning character once and open its professions to share them.",
        chat_toggle_help = "/profcool toggle — show or hide the panel",
        chat_scale_help = "/profcool scale <60-130> — change panel size",
        chat_warn_help = "/profcool warn 2h — change the early warning; use 'off' to disable it",
        chat_add_help = "/profcool add <name> <duration> — add a manual cooldown (e.g. add Special 3d)",
        chat_private_notice = "Alerts only appear in your local chat. Durations: 30m, 2h or 1d 6h.",
        chat_profession_hint = "Open each profession once per character; cooldown recipes are also detected in professions added later.",
        chat_scale_current = "current size: %d%%. Use /profcool scale 60-130.",
        chat_scale_usage = "use /profcool scale <60-130>, or add 'smaller'/'larger' to adjust by 10%.",
        chat_scale_applied = "panel size set to %d%%.",
        chat_scale_failed = "could not change panel size.",
        chat_warnings_disabled = "early warnings disabled.",
        chat_warn_usage = "use /profcool warn <duration|off>, for example: warn 2h.",
        chat_warn_set = "warning set to %s before the cooldown ends.",
        chat_add_usage = "use /profcool add <name> <duration>, for example: add Special 3d.",
        chat_added = "added %s for this character (%s).",
        chat_add_failed = "could not add the cooldown; check the name and duration.",
    },
}

-- These aliases only translate known display names; they do not limit profession scanning.
local PROFESSION_KEYS = {
    ["alchemy"] = "alchemy",
    ["alquimia"] = "alchemy",
    ["blacksmithing"] = "blacksmithing",
    ["herrería"] = "blacksmithing",
    ["herreria"] = "blacksmithing",
    ["cooking"] = "cooking",
    ["cocina"] = "cooking",
    ["enchanting"] = "enchanting",
    ["encantamiento"] = "enchanting",
    ["engineering"] = "engineering",
    ["ingeniería"] = "engineering",
    ["ingenieria"] = "engineering",
    ["fishing"] = "fishing",
    ["pesca"] = "fishing",
    ["herbalism"] = "herbalism",
    ["herboristería"] = "herbalism",
    ["herboristeria"] = "herbalism",
    ["leatherworking"] = "leatherworking",
    ["peletería"] = "leatherworking",
    ["peleteria"] = "leatherworking",
    ["mining"] = "mining",
    ["minería"] = "mining",
    ["mineria"] = "mining",
    ["skinning"] = "skinning",
    ["desuello"] = "skinning",
    ["tailoring"] = "tailoring",
    ["sastrería"] = "tailoring",
    ["sastreria"] = "tailoring",
    ["first aid"] = "first_aid",
    ["primeros auxilios"] = "first_aid",
    ["archaeology"] = "archaeology",
    ["arqueología"] = "archaeology",
    ["arqueologia"] = "archaeology",
    ["inscription"] = "inscription",
    ["inscripción"] = "inscription",
    ["inscripcion"] = "inscription",
}

local PROFESSION_NAMES = {
    es = {
        alchemy = "Alquimia",
        blacksmithing = "Herrería",
        cooking = "Cocina",
        enchanting = "Encantamiento",
        engineering = "Ingeniería",
        fishing = "Pesca",
        herbalism = "Herboristería",
        leatherworking = "Peletería",
        mining = "Minería",
        skinning = "Desuello",
        tailoring = "Sastrería",
        first_aid = "Primeros auxilios",
        archaeology = "Arqueología",
        inscription = "Inscripción",
    },
    en = {
        alchemy = "Alchemy",
        blacksmithing = "Blacksmithing",
        cooking = "Cooking",
        enchanting = "Enchanting",
        engineering = "Engineering",
        fishing = "Fishing",
        herbalism = "Herbalism",
        leatherworking = "Leatherworking",
        mining = "Mining",
        skinning = "Skinning",
        tailoring = "Tailoring",
        first_aid = "First Aid",
        archaeology = "Archaeology",
        inscription = "Inscription",
    },
}

local function getLanguage(self)
    local settings = self:EnsureDB().settings
    return settings.language == "en" and "en" or "es"
end

function addon:L(key, ...)
    local language = getLanguage(self)
    local template = (STRINGS[language] and STRINGS[language][key]) or STRINGS.en[key] or key
    if select("#", ...) > 0 then
        return string.format(template, ...)
    end
    return template
end

function addon:CanonicalProfessionName(name)
    if type(name) ~= "string" then
        return ""
    end
    local normalized = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
    return PROFESSION_KEYS[normalized] or normalized
end

function addon:TranslateProfessionName(name)
    local language = getLanguage(self)
    local canonical = self:CanonicalProfessionName(name)
    return PROFESSION_NAMES[language][canonical] or name or ""
end
