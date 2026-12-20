-- Per-world config persistence and sanitization for Infinity Stamina & Carry Weight.

local ok_rules, rules = pcall(require, "domain.rules")
if not ok_rules then
    rules = require("rules")
end

local M = {}

M.WORLD_DEFAULTS = {
    infinite_stamina = false,
    infinite_weight = false,
    weight_multiplier = 1.0,
    hide_hud_bars = false,
}

M.STORE_DEFAULTS = {
    debug_log = false,
    worlds = {},
}

--- Normalizes a world name key; returns nil if empty or invalid.
---@param name any
---@return string|nil
function M.normalize_world_key(name)
    if type(name) ~= "string" then
        return nil
    end
    local trimmed = name:match("^%s*(.-)%s*$")
    if trimmed == "" then
        return nil
    end
    return trimmed
end

--- Returns a sanitized copy of a single world's config.
---@param raw table|nil
---@return table
function M.sanitize_world_cfg(raw)
    local src = type(raw) == "table" and raw or {}

    local inf_stamina = M.WORLD_DEFAULTS.infinite_stamina
    if type(src.infinite_stamina) == "boolean" then
        inf_stamina = src.infinite_stamina
    end

    local inf_weight = M.WORLD_DEFAULTS.infinite_weight
    if type(src.infinite_weight) == "boolean" then
        inf_weight = src.infinite_weight
    end

    local weight_mult = rules.normalize_multiplier(src.weight_multiplier)

    local hide_hud = M.WORLD_DEFAULTS.hide_hud_bars
    if type(src.hide_hud_bars) == "boolean" then
        hide_hud = src.hide_hud_bars
    end

    return {
        infinite_stamina = inf_stamina,
        infinite_weight = inf_weight,
        weight_multiplier = weight_mult,
        hide_hud_bars = hide_hud,
    }
end

--- Returns a sanitized copy of the full store.
---@param raw table|nil
---@return table
function M.sanitize_store(raw)
    local src = type(raw) == "table" and raw or {}

    local debug_log = M.STORE_DEFAULTS.debug_log
    if type(src.debug_log) == "boolean" then
        debug_log = src.debug_log
    end

    local worlds = {}
    if type(src.worlds) == "table" then
        for k, v in pairs(src.worlds) do
            local key = M.normalize_world_key(k)
            if key and type(v) == "table" then
                worlds[key] = M.sanitize_world_cfg(v)
            end
        end
    end

    return {
        debug_log = debug_log,
        worlds = worlds,
    }
end

--- Gets the sanitized config for a specific world (or defaults if not found).
---@param store table|nil
---@param world_name string|nil
---@return table
function M.get_world_cfg(store, world_name)
    local key = M.normalize_world_key(world_name)
    if key and type(store) == "table" and type(store.worlds) == "table" and type(store.worlds[key]) == "table" then
        return M.sanitize_world_cfg(store.worlds[key])
    end
    return M.sanitize_world_cfg(nil)
end

--- Sets a world's config inside the store. Returns true if world_name was valid.
---@param store table
---@param world_name string|nil
---@param world_cfg table
---@return boolean
function M.set_world_cfg(store, world_name, world_cfg)
    local key = M.normalize_world_key(world_name)
    if not key or type(store) ~= "table" then
        return false
    end
    if type(store.worlds) ~= "table" then
        store.worlds = {}
    end
    store.worlds[key] = M.sanitize_world_cfg(world_cfg)
    return true
end

--- Serializes the store into a deterministic, human-readable Lua file.
---@param store table
---@return string
function M.serialize(store)
    local clean = M.sanitize_store(store)
    local keys = {}
    for k in pairs(clean.worlds) do
        table.insert(keys, k)
    end
    table.sort(keys)

    local lines = {
        "-- Configuracao por mundo do mod Infinity Stamina & Peso",
        "-- Salvo automaticamente pela tela de Configuracoes Avancadas do Mundo.",
        "return {",
        string.format("    debug_log = %s,", tostring(clean.debug_log)),
        "    worlds = {",
    }

    for _, k in ipairs(keys) do
        local w = clean.worlds[k]
        table.insert(lines, string.format("        [%q] = {", k))
        table.insert(lines, string.format("            infinite_stamina = %s,", tostring(w.infinite_stamina)))
        table.insert(lines, string.format("            infinite_weight = %s,", tostring(w.infinite_weight)))
        table.insert(lines, string.format("            weight_multiplier = %.1f,", w.weight_multiplier))
        table.insert(lines, string.format("            hide_hud_bars = %s,", tostring(w.hide_hud_bars)))
        table.insert(lines, "        },")
    end

    table.insert(lines, "    },")
    table.insert(lines, "}")
    table.insert(lines, "")
    return table.concat(lines, "\n")
end

--- Loads the store from a Lua file in an empty sandbox, falling back to defaults if missing or invalid.
---@param path string
---@return table, boolean
function M.load_file(path)
    if type(path) ~= "string" or path == "" then
        return M.sanitize_store(nil), false
    end

    local f = io.open(path, "r")
    if not f then
        return M.sanitize_store(nil), false
    end
    local content = f:read("*a")
    f:close()

    if type(content) ~= "string" or content == "" then
        return M.sanitize_store(nil), false
    end

    local chunk = load(content, "@config.lua", "t", {})
    if not chunk then
        return M.sanitize_store(nil), false
    end

    local ok_exec, result = pcall(chunk)
    if not ok_exec or type(result) ~= "table" then
        return M.sanitize_store(nil), false
    end

    return M.sanitize_store(result), true
end

--- Saves the store to a Lua file.
---@param path string
---@param store table
---@return boolean, string|nil
function M.save_file(path, store)
    if type(path) ~= "string" or path == "" then
        return false, "invalid path"
    end
    local f, open_err = io.open(path, "w")
    if not f then
        return false, open_err
    end
    local ok_write, write_err = f:write(M.serialize(store))
    f:close()
    if not ok_write then
        return false, write_err
    end
    return true, nil
end

return M
