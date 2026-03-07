local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")

local SmartSettings = {}

local settings_path = DataStorage:getSettingsDir() .. "/smartcollections_settings.lua"
local allowed_rebuild_policies = {
    daily = true,
    metadata = true,
    both = true,
    manual = true,
}

function SmartSettings:_open()
    return LuaSettings:open(settings_path)
end

-- Returns a map: { [colname] = true/false, ... }
function SmartSettings:get_enabled_columns_map()
    local store = self:_open()
    local raw = store:readSetting("enabled_custom_columns") or {}
    local map = {}
    -- Accept both map and array shapes.
    for k, v in pairs(raw) do
        if type(k) == "string" and v then
            map[k] = true
        elseif type(k) == "number" and type(v) == "string" then
            map[v] = true
        end
    end
    return map
end

function SmartSettings:set_enabled_columns_map(map)
    local store = self:_open()
    store:saveSetting("enabled_custom_columns", map or {})
    store:flush()
end

function SmartSettings:get_rebuild_policy()
    local store = self:_open()
    local policy = store:readSetting("rebuild_policy")
    if type(policy) ~= "string" or not allowed_rebuild_policies[policy] then
        return "both"
    end
    return policy
end

function SmartSettings:set_rebuild_policy(policy)
    if type(policy) ~= "string" or not allowed_rebuild_policies[policy] then
        return
    end
    local store = self:_open()
    store:saveSetting("rebuild_policy", policy)
    store:flush()
end

function SmartSettings:get_rebuild_state()
    local store = self:_open()
    return {
        last_rebuild_day = store:readSetting("last_rebuild_day"),
        last_source_fingerprint = store:readSetting("last_source_fingerprint"),
        last_rebuild_time = store:readSetting("last_rebuild_time"),
    }
end

function SmartSettings:save_rebuild_state(state)
    local store = self:_open()
    for key, value in pairs(state or {}) do
        store:saveSetting(key, value)
    end
    store:flush()
end

return SmartSettings
