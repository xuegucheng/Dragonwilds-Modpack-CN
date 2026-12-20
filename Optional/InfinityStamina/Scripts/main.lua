-- Entrypoint for Infinity Stamina & Carry Weight UE4SS mod (Per-World Settings).

local config_store = require("config_store")
local game_adapter = require("game_adapter")
local ui_menu = require("ui_menu")

local function get_mod_root_dir()
    local src = debug.getinfo(1, "S").source
    if type(src) == "string" and src:sub(1, 1) == "@" then
        src = src:sub(2)
    end
    local scripts_dir = src:match("^(.*)[/\\][^/\\]+$") or "."
    local mod_dir = scripts_dir:gsub("[/\\]Scripts$", "")
    return mod_dir
end

local CONFIG_PATH = get_mod_root_dir() .. "\\config.lua"
local store, existed = config_store.load_file(CONFIG_PATH)
config_store.save_file(CONFIG_PATH, store)

local last_logged_world = nil

local function get_world_cfg(world_name)
    local cfg = config_store.get_world_cfg(store, world_name)
    cfg.debug_log = store.debug_log
    return cfg
end

local function on_world_cfg_changed(world_name, world_cfg)
    if config_store.set_world_cfg(store, world_name, world_cfg) then
        config_store.save_file(CONFIG_PATH, store)
        local saved = get_world_cfg(world_name)
        print(string.format(
            "[InfinityStamina] Salvo para '%s': StaminaInf=%s | PesoInf=%s | Mult=%.1fx | HideHUD=%s",
            world_name,
            tostring(saved.infinite_stamina),
            tostring(saved.infinite_weight),
            saved.weight_multiplier,
            tostring(saved.hide_hud_bars)
        ))
        if world_name == game_adapter.get_active_world_name() then
            ExecuteInGameThread(function()
                game_adapter.apply_all(saved)
            end)
        end
    end
end

local function get_active_cfg()
    local world_name = game_adapter.get_active_world_name()
    return get_world_cfg(world_name), world_name
end

-- Inject per-world controls into Advanced World Settings screen
ui_menu.start(get_world_cfg, on_world_cfg_changed)

-- Register UE4SS hooks and start periodic sync loop (250 ms) in game thread
game_adapter.register_hooks(function()
    local cfg = get_active_cfg()
    return cfg
end)

LoopInGameThreadWithDelay(250, function()
    local cfg, world_name = get_active_cfg()
    if world_name and world_name ~= last_logged_world then
        last_logged_world = world_name
        print(string.format(
            "[InfinityStamina] Mundo ativo: '%s' | StaminaInf=%s | PesoInf=%s | Mult=%.1fx | HideHUD=%s",
            world_name,
            tostring(cfg.infinite_stamina),
            tostring(cfg.infinite_weight),
            cfg.weight_multiplier,
            tostring(cfg.hide_hud_bars)
        ))
    elseif not world_name then
        last_logged_world = nil
    end
    game_adapter.apply_all(cfg)
end)

print("[InfinityStamina] Carregado! Configure por mundo em Configuracoes Avancadas do Mundo.")
