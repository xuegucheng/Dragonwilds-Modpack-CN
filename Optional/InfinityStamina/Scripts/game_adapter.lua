-- UE4SS Game Adapter for Infinity Stamina & Carry Weight (/Script/Dominion).
-- Always checks IsValid() before indexing any UObject/component to prevent native crashes.

local rules = require("rules")

local M = {}

-- Cached original attribute baselines per player object key.
-- baselines[key] = {
--     player = <UObject>,
--     orig_max_carry_weight = number|nil,
--     orig_stamina_cost_mult = number|nil,
--     orig_sprint_drain = number|nil,
-- }
local baselines = {}
local hidden_hud_widgets = {}
local hooks_registered = false

local VIS_VISIBLE = 0
local VIS_COLLAPSED = 1

local function log_debug(cfg, msg)
    if cfg and cfg.debug_log then
        print("[InfinityStamina] " .. tostring(msg))
    end
end

local function is_valid_obj(obj)
    if obj == nil then
        return false
    end
    local ok, valid = pcall(function()
        return obj:IsValid()
    end)
    return ok and valid == true
end

local function get_obj_key(obj)
    local ok, key = pcall(function()
        if obj.GetAddress then
            return tostring(obj:GetAddress())
        end
        return tostring(obj:GetFullName())
    end)
    if ok and key then
        return key
    end
    return tostring(obj)
end

local function has_authority(actor)
    if not is_valid_obj(actor) then
        return false
    end
    local ok, auth = pcall(function()
        if actor.HasAuthority then
            return actor:HasAuthority()
        end
        return actor.Role == 3
    end)
    if ok then
        return auth == true
    end
    return false
end

local function to_lua_str(val)
    if val == nil then
        return ""
    end
    local ok, s = pcall(function()
        if type(val) == "userdata" and val.ToString then
            return val:ToString()
        end
        return tostring(val)
    end)
    if ok and type(s) == "string" then
        return s:match("^%s*(.-)%s*$") or ""
    end
    return ""
end

--- Reads the currently loaded world's name from UPersistenceSubsystem.WorldSaveSettings.
---@return string|nil
function M.get_active_world_name()
    local ok_ps, ps = pcall(FindFirstOf, "PersistenceSubsystem")
    if not ok_ps or not is_valid_obj(ps) then
        return nil
    end
    local ok_ws, ws = pcall(function()
        return ps.WorldSaveSettings
    end)
    if not ok_ws or ws == nil then
        return nil
    end
    local world_name = ""
    pcall(function()
        world_name = to_lua_str(ws.WorldName)
        if world_name == "" then
            world_name = to_lua_str(ws.WorldSlotName)
        end
    end)
    if world_name == "" then
        return nil
    end
    return world_name
end

--- Finds all authoritative ADominionPlayerCharacter instances (Solo or Host co-op).
---@return table
function M.get_target_players()
    local result = {}
    local ok, all_players = pcall(FindAllOf, "DominionPlayerCharacter")
    if not ok or type(all_players) ~= "table" then
        return result
    end
    for _, player in ipairs(all_players) do
        if is_valid_obj(player) and has_authority(player) then
            table.insert(result, player)
        end
    end
    return result
end

--- Finds a UFloatAttribute inside AttributesComponent.FloatAttributes matching class_name.
---@param attr_comp userdata
---@param class_name string
---@return userdata|nil, number|nil
local function find_float_attribute(attr_comp, class_name)
    if not is_valid_obj(attr_comp) then
        return nil, nil
    end

    local ok_arr, float_attrs = pcall(function()
        return attr_comp.FloatAttributes
    end)
    if not ok_arr or float_attrs == nil then
        return nil, nil
    end

    local found_attr = nil
    local found_idx = nil

    local ok_iter = pcall(function()
        if float_attrs.ForEach then
            float_attrs:ForEach(function(index, elem)
                if found_attr ~= nil then
                    return
                end
                local attr = nil
                pcall(function()
                    attr = elem:get()
                end)
                if not is_valid_obj(attr) then
                    attr = elem
                end
                if is_valid_obj(attr) then
                    local ok_cls, cls = pcall(function()
                        return attr:GetClass()
                    end)
                    if ok_cls and is_valid_obj(cls) then
                        local name_str = tostring(cls:GetFName():ToString())
                        if name_str == class_name or name_str:find(class_name, 1, true) then
                            found_attr = attr
                            found_idx = index
                        end
                    end
                end
            end)
        else
            for i = 1, #float_attrs do
                local attr = float_attrs[i]
                if is_valid_obj(attr) then
                    local ok_cls, cls = pcall(function()
                        return attr:GetClass()
                    end)
                    if ok_cls and is_valid_obj(cls) then
                        local name_str = tostring(cls:GetFName():ToString())
                        if name_str == class_name or name_str:find(class_name, 1, true) then
                            found_attr = attr
                            found_idx = i
                            break
                        end
                    end
                end
            end
        end
    end)

    if not ok_iter then
        return nil, nil
    end
    return found_attr, found_idx
end

local function ensure_baseline(player)
    local key = get_obj_key(player)
    if not baselines[key] then
        baselines[key] = {
            player = player,
            orig_max_carry_weight = nil,
            orig_stamina_cost_mult = nil,
            orig_sprint_drain = nil,
        }
    else
        baselines[key].player = player
    end
    return baselines[key]
end

local function prune_baselines()
    for key, entry in pairs(baselines) do
        if not is_valid_obj(entry.player) then
            baselines[key] = nil
        end
    end
end

local function set_float_attr_value(attr_comp, attr, idx, new_value)
    if not is_valid_obj(attr_comp) or not is_valid_obj(attr) then
        return false
    end
    local ok = pcall(function()
        attr.BaseValue = new_value
        if idx ~= nil and attr_comp.AttributeValues ~= nil then
            pcall(function()
                if attr_comp.AttributeValues[idx] ~= nil then
                    attr_comp.AttributeValues[idx] = new_value
                end
            end)
        end
        if attr_comp.OnAttributeChanged then
            attr_comp:OnAttributeChanged(attr)
        end
    end)
    return ok
end

--- Applies stamina rules to a single authoritative player.
---@param player userdata
---@param cfg table
function M.apply_stamina(player, cfg)
    if not is_valid_obj(player) then
        return
    end
    local base = ensure_baseline(player)

    local ok_comps, attr_comp, stam_comp, ge_comp = pcall(function()
        return player.AttributesComponent, player.StaminaComponent, player.GameplayEffectsComponent
    end)
    if not ok_comps then
        return
    end

    -- 1. Zero or restore stamina cost/drain attributes
    if is_valid_obj(attr_comp) then
        local cost_attr, cost_idx = find_float_attribute(attr_comp, "StaminaCostMultiplier")
        if is_valid_obj(cost_attr) then
            if base.orig_stamina_cost_mult == nil then
                base.orig_stamina_cost_mult = cost_attr.BaseValue
            end
            local target_cost = cfg.infinite_stamina and 0.0 or base.orig_stamina_cost_mult
            if math.abs((cost_attr.BaseValue or 0) - target_cost) > 1e-4 then
                set_float_attr_value(attr_comp, cost_attr, cost_idx, target_cost)
                print(string.format("[InfinityStamina] StaminaCostMultiplier: %.2f -> %.2f", base.orig_stamina_cost_mult or -1, target_cost))
            end
        end

        local drain_attr, drain_idx = find_float_attribute(attr_comp, "StaminaSprintDrainAttribute")
        if is_valid_obj(drain_attr) then
            if base.orig_sprint_drain == nil then
                base.orig_sprint_drain = drain_attr.BaseValue
            end
            local target_drain = cfg.infinite_stamina and 0.0 or base.orig_sprint_drain
            if math.abs((drain_attr.BaseValue or 0) - target_drain) > 1e-4 then
                set_float_attr_value(attr_comp, drain_attr, drain_idx, target_drain)
            end
        end
    end

    -- 2. Refill stamina up to MaxStamina - BlockedStamina (respecting survival debuffs) & clear Exhaustion
    if cfg.infinite_stamina and is_valid_obj(stam_comp) then
        pcall(function()
            local cur = stam_comp:GetStamina()
            local max_s = stam_comp:GetMaxStamina()
            local blocked = stam_comp:GetBlockedStamina()
            local need_refill, delta = rules.should_refill_stamina(cur, max_s, blocked, cfg)
            if need_refill and delta > 0.0 then
                stam_comp:IncreaseStamina(delta)
            end

            if stam_comp:IsExhausted() and is_valid_obj(ge_comp) then
                local exhaust_ge = stam_comp.ExhaustGE
                if exhaust_ge ~= nil then
                    ge_comp:BP_RemoveAllGameplayEffectsWithData(exhaust_ge)
                end
            end
        end)
    end
end

--- Applies carry weight rules to a single authoritative player.
---@param player userdata
---@param cfg table
function M.apply_weight(player, cfg)
    if not is_valid_obj(player) then
        return
    end
    local base = ensure_baseline(player)

    local ok_comps, attr_comp, enc_comp, ge_comp = pcall(function()
        return player.AttributesComponent, player.PlayerEncumbranceComponent, player.GameplayEffectsComponent
    end)
    if not ok_comps then
        return
    end

    if is_valid_obj(attr_comp) then
        local weight_attr, weight_idx = find_float_attribute(attr_comp, "MaxCarryWeightAttribute")
        if is_valid_obj(weight_attr) then
            if base.orig_max_carry_weight == nil then
                base.orig_max_carry_weight = weight_attr.BaseValue
            end
            local target = rules.compute_target_max_weight(base.orig_max_carry_weight, cfg)
            if math.abs((weight_attr.BaseValue or 0) - target) > 1e-3 then
                set_float_attr_value(attr_comp, weight_attr, weight_idx, target)
                if is_valid_obj(enc_comp) then
                    pcall(function()
                        enc_comp:HandleMaxCarryWeightAttributeChanged(target)
                        local cur_w = enc_comp:GetCurrentCarryWeight()
                        enc_comp:UpdateEncumberedStatus(cur_w, target)
                    end)
                end
                local reported = -1
                if is_valid_obj(enc_comp) then
                    pcall(function()
                        reported = enc_comp:GetMaxCarryWeight()
                    end)
                end
                print(string.format(
                    "[InfinityStamina] MaxCarryWeight: orig=%.1f target=%.1f GetMaxCarryWeight()=%.1f",
                    base.orig_max_carry_weight or -1,
                    target,
                    reported
                ))
            end
        end
    end

    if cfg.infinite_weight and is_valid_obj(enc_comp) and is_valid_obj(ge_comp) then
        pcall(function()
            local penalty = enc_comp.EncumberedPenalty
            if penalty ~= nil then
                ge_comp:BP_RemoveAllGameplayEffectsWithData(penalty)
            end
        end)
    end
end

local function set_widget_hidden(w, should_hide)
    if not is_valid_obj(w) then
        return
    end
    local key = get_obj_key(w)
    if should_hide then
        pcall(function()
            w:SetVisibility(VIS_COLLAPSED)
            w:SetRenderOpacity(0.0)
            w:SetRenderScale({ X = 0.0, Y = 0.0 })
        end)
        hidden_hud_widgets[key] = w
    elseif hidden_hud_widgets[key] ~= nil then
        pcall(function()
            w:SetRenderScale({ X = 1.0, Y = 1.0 })
            w:SetRenderOpacity(1.0)
            w:SetVisibility(VIS_VISIBLE)
        end)
        hidden_hud_widgets[key] = nil
    end
end

local function apply_class_visibility(class_name, should_hide)
    local ok, widgets = pcall(FindAllOf, class_name)
    if not ok or type(widgets) ~= "table" then
        return
    end
    for _, w in ipairs(widgets) do
        set_widget_hidden(w, should_hide)
    end
end

--- Hides or restores StaminaBarBase, WeightBarBase, and Stamina regen text HUD widgets.
---@param cfg table
function M.apply_hud_visibility(cfg)
    for key, w in pairs(hidden_hud_widgets) do
        if not is_valid_obj(w) then
            hidden_hud_widgets[key] = nil
        end
    end
    local should_hide = (cfg and cfg.hide_hud_bars == true) or false
    apply_class_visibility("StaminaBarBase", should_hide)
    apply_class_visibility("WeightBarBase", should_hide)

    local ok_wb, wb_list = pcall(FindAllOf, "WeightBarBase")
    if ok_wb and type(wb_list) == "table" then
        for _, wb in ipairs(wb_list) do
            if is_valid_obj(wb) then
                pcall(function()
                    set_widget_hidden(wb.WeightBar, should_hide)
                    set_widget_hidden(wb.WeightText, should_hide)
                end)
            end
        end
    end

    local ok_vitals, vitals_list = pcall(FindAllOf, "PlayerVitalsWidget")
    if ok_vitals and type(vitals_list) == "table" then
        for _, vitals in ipairs(vitals_list) do
            if is_valid_obj(vitals) then
                pcall(function()
                    set_widget_hidden(vitals.StaminaBar, should_hide)
                    set_widget_hidden(vitals.StaminaRegenValue, should_hide)
                    set_widget_hidden(vitals.StaminaPerSecondValue, should_hide)
                    set_widget_hidden(vitals.StaminaRegenBackground, should_hide)
                end)
            end
        end
    end
end

--- Applies both stamina and weight rules to all authoritative players.
---@param cfg table
function M.apply_all(cfg)
    prune_baselines()
    local players = M.get_target_players()
    for _, player in ipairs(players) do
        M.apply_stamina(player, cfg)
        M.apply_weight(player, cfg)
    end
    M.apply_hud_visibility(cfg)
end

--- Registers UE4SS hooks for instant stamina protection, late-joiners, and revives.
---@param get_cfg function
function M.register_hooks(get_cfg)
    if hooks_registered then
        return
    end
    hooks_registered = true

    -- Block stamina decreases at the source
    pcall(RegisterHook, "/Script/Dominion.StaminaComponent:DecreaseStamina", function(self_param, amount_param)
        local cfg = get_cfg()
        if not cfg or not cfg.infinite_stamina then
            return
        end
        local stam_comp = self_param:get()
        if not is_valid_obj(stam_comp) then
            return
        end
        local ok_owner, owner = pcall(function()
            return stam_comp.PlayerCharacter
        end)
        if ok_owner and is_valid_obj(owner) and has_authority(owner) then
            pcall(function()
                amount_param:set(0.0)
            end)
        end
    end)

    -- Refill immediately if any direct GE bypasses DecreaseStamina
    pcall(RegisterHook, "/Script/Dominion.StaminaComponent:StaminaChanged", function(self_param, _new_val_param)
        local cfg = get_cfg()
        if not cfg or not cfg.infinite_stamina then
            return
        end
        local stam_comp = self_param:get()
        if not is_valid_obj(stam_comp) then
            return
        end
        local ok_owner, owner = pcall(function()
            return stam_comp.PlayerCharacter
        end)
        if ok_owner and is_valid_obj(owner) and has_authority(owner) then
            M.apply_stamina(owner, cfg)
        end
    end)

    -- Re-apply after player revive
    pcall(RegisterHook, "/Script/Dominion.StaminaComponent:Multicast_Revive", function(_self_param)
        ExecuteWithDelay(500, function()
            ExecuteInGameThread(function()
                M.apply_all(get_cfg())
            end)
        end)
    end)

    pcall(RegisterHook, "/Script/Dominion.DominionAttributesComponent:OnOwnerRevived", function(_self_param)
        ExecuteWithDelay(500, function()
            ExecuteInGameThread(function()
                M.apply_all(get_cfg())
            end)
        end)
    end)

    -- Apply to newly spawned / late-joining co-op players
    pcall(NotifyOnNewObject, "/Script/Dominion.DominionPlayerCharacter", function(_new_player)
        ExecuteWithDelay(1000, function()
            ExecuteInGameThread(function()
                M.apply_all(get_cfg())
            end)
        end)
    end)

    -- Re-apply after a world finishes loading
    pcall(RegisterHook, "/Script/Dominion.PersistenceSubsystem:PostLoadWorldState", function(_self_param, _slot_param, _ok_param)
        ExecuteWithDelay(1000, function()
            ExecuteInGameThread(function()
                M.apply_all(get_cfg())
            end)
        end)
    end)

    -- Instant HUD hiding hooks to prevent weight bar flash & stamina regen text reappearing
    local function hide_weight_hook(self_param)
        local cfg = get_cfg()
        if cfg and cfg.hide_hud_bars then
            set_widget_hidden(self_param:get(), true)
        end
    end
    pcall(RegisterHook, "/Script/Dominion.WeightBarBase:UpdateInfo", hide_weight_hook)
    pcall(RegisterHook, "/Script/Dominion.WeightBarBase:UpdateCurrentValue", hide_weight_hook)
    pcall(RegisterHook, "/Script/Dominion.WeightBarBase:UpdateMaxValue", hide_weight_hook)

    pcall(NotifyOnNewObject, "/Script/Dominion.WeightBarBase", function(new_w)
        local cfg = get_cfg()
        if cfg and cfg.hide_hud_bars then
            set_widget_hidden(new_w, true)
            pcall(function()
                set_widget_hidden(new_w.WeightBar, true)
                set_widget_hidden(new_w.WeightText, true)
            end)
        end
    end)

    pcall(NotifyOnNewObject, "/Script/Dominion.StaminaBarBase", function(new_w)
        local cfg = get_cfg()
        if cfg and cfg.hide_hud_bars then
            set_widget_hidden(new_w, true)
        end
    end)

    pcall(NotifyOnNewObject, "/Script/Dominion.PlayerVitalsWidget", function(_new_w)
        local cfg = get_cfg()
        if cfg and cfg.hide_hud_bars then
            M.apply_hud_visibility(cfg)
        end
    end)

    local function refresh_hud_hook(_self_param)
        local cfg = get_cfg()
        if cfg and cfg.hide_hud_bars then
            M.apply_hud_visibility(cfg)
        end
    end
    pcall(RegisterHook, "/Script/Dominion.PlayerVitalsWidget:HandleOnWidgetRequestedOpen", refresh_hud_hook)
    pcall(RegisterHook, "/Script/Dominion.PlayerVitalsWidget:HandleOnWidgetRequestedClose", refresh_hud_hook)
end

return M
