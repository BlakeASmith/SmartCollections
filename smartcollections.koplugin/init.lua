local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("gettext")
local Dispatcher = require("dispatcher")

local FilterUI = require("filterui")
local MetaIndex = require("metadataindex")
local ResultsView = require("resultsview")
local SmartManager = require("smartmanager")
local SmartSettings = require("smartsettings")

local Plugin = {
    name = "Smart Collections",
    version = "0.1",
    description = "Advanced metadata filtering + auto-updating shelves",
}

-- Expose a Dispatcher action so Smart Collections can be bound
-- to gestures/hotkeys without modifying KOReader core files.
Dispatcher:registerAction("smartcollections_filter", {
    category = "none",
    event = "SmartCollectionsOpen",
    title = _("Smart Collections filter"),
    general = true,
    filemanager = true,
})

Dispatcher:registerAction("smartcollections_settings", {
    category = "none",
    event = "SmartCollectionsSettingsOpen",
    title = _("Smart Collections settings"),
    general = true,
    filemanager = true,
})

Dispatcher:registerAction("smartcollections_rebuild", {
    category = "none",
    event = "SmartCollectionsRebuild",
    title = _("Smart Collections refresh"),
    general = true,
    filemanager = true,
})

local function today_key()
    return os.date("%Y-%m-%d")
end

local function source_supports_change_detection(fp)
    return type(fp) == "string"
        and (fp:sub(1, 7) == "manual|" or fp:sub(1, 8) == "calibre|" or fp:sub(1, 14) == "calibre_cache|")
end

local function should_check_day(policy)
    return policy == "daily" or policy == "both"
end

local function should_check_metadata(policy)
    return policy == "metadata" or policy == "both"
end

function Plugin:init()
    print("[SmartCollections] init.lua init() running")
    self.menu_item = {
        text = _("Smart Collections"),
    }

    -- Optional debug helper: show discovered Calibre custom columns.
    self.debug_item = {
        text = _("Smart Collections: show custom columns"),
    }
    -- Settings entry: choose which custom columns are filterable.
    self.settings_item = {
        text = _("Smart Collections: settings"),
    }
    self.refresh_item = {
        text = _("Smart Collections: refresh now"),
    }
end

-- Entry point from the FileManager UI.
function Plugin:run(ui)
    FilterUI:open(function(filters)
        MetaIndex:invalidate()
        local books = MetaIndex:filterBooks(filters or {})
        ResultsView:show(books, filters or {})
    end, nil, nil)
end

-- Rebuild all smart collections by re-running their saved filters.
function Plugin:rebuildSmartCollections(opts)
    opts = opts or {}
    local defs = SmartManager:get_definitions()
    if not defs or next(defs) == nil then
        return { rebuilt = 0, total = 0 }
    end

    local source_fp = opts.source_fingerprint or MetaIndex:getSourceFingerprint() or "none"
    local rebuilt = 0
    local total = 0

    MetaIndex:invalidate()
    for name, def in pairs(defs) do
        total = total + 1
        local ok, books = pcall(function()
            return MetaIndex:filterBooks(def.filters or {})
        end)
        if ok and books and #books > 0 then
            local paths = {}
            for _, book in ipairs(books) do
                if book.path then
                    table.insert(paths, book.path)
                end
            end
            if #paths > 0 then
                SmartManager:save_static_collection(name, paths)
                SmartManager:save_smart_definition(name, def.filters or {}, paths)
                rebuilt = rebuilt + 1
            end
        end
    end

    SmartSettings:save_rebuild_state({
        last_rebuild_day = today_key(),
        last_source_fingerprint = source_fp,
        last_rebuild_time = os.time(),
    })

    return { rebuilt = rebuilt, total = total }
end

function Plugin:maybeRebuildSmartCollections(opts)
    opts = opts or {}
    local force = opts.force == true
    local interactive = opts.interactive == true

    local defs = SmartManager:get_definitions()
    if not defs or next(defs) == nil then
        if interactive then
            UIManager:show(InfoMessage:new{
                text = _("Smart Collections: no saved smart collections."),
            })
        end
        return false, "no_definitions"
    end

    local policy = SmartSettings:get_rebuild_policy()
    if not force and policy == "manual" then
        if interactive then
            UIManager:show(InfoMessage:new{
                text = _("Smart Collections: automatic rebuild is disabled (manual only)."),
            })
        end
        return false, "manual_policy"
    end

    local state = SmartSettings:get_rebuild_state()
    local source_fp = MetaIndex:getSourceFingerprint() or "none"
    local due_to_day = should_check_day(policy) and state.last_rebuild_day ~= today_key()
    local due_to_source = should_check_metadata(policy)
        and source_supports_change_detection(source_fp)
        and state.last_source_fingerprint ~= source_fp

    if force or due_to_day or due_to_source then
        local result = self:rebuildSmartCollections({
            source_fingerprint = source_fp,
        })
        if interactive then
            UIManager:show(InfoMessage:new{
                text = string.format(
                    _("Smart Collections: rebuild complete (%d/%d)."),
                    result.rebuilt or 0,
                    result.total or 0
                ),
            })
        end
        return true, force and "manual" or (due_to_source and "source_changed" or "daily")
    end

    if interactive then
        UIManager:show(InfoMessage:new{
            text = _("Smart Collections: already up to date."),
        })
    end
    return false, "up_to_date"
end

function Plugin:showCustomColumns()
    MetaIndex:invalidate()
    local cols = MetaIndex:getCustomColumns() or {}
    local lines = {}
    for i, col in ipairs(cols) do
        local label = col.name or "?"
        if col.hierarchical then
            label = label .. " (" .. _("hierarchical") .. ")"
        end
        if col.numeric then
            label = label .. " (" .. _("numeric") .. ")"
        end
        table.insert(lines, label)
    end
    local msg
    if #lines == 0 then
        msg = MetaIndex:getNoCustomColumnsMessage()
    else
        msg = _("Calibre custom columns detected:\n") .. table.concat(lines, "\n")
        msg = msg .. "\n\n" .. MetaIndex:getMetadataDiagnosticsMessage()
    end
    UIManager:show(InfoMessage:new{
        text = msg,
    })
end

function Plugin:openSettings()
    local ok, SettingsUI = pcall(require, "settingsui")
    if not ok or not SettingsUI or type(SettingsUI.open) ~= "function" then
        UIManager:show(InfoMessage:new{
            text = _("Smart Collections: settings UI not available."),
        })
        return
    end
    SettingsUI:open()
end

return Plugin
