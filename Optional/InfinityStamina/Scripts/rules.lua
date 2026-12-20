-- Pure domain rules for Infinity Stamina & Carry Weight (no UE4SS dependency).

local M = {}

M.MIN_WEIGHT_MULT = 1.0
M.MAX_WEIGHT_MULT = 5.0
M.WEIGHT_STEP = 0.5
M.INFINITE_WEIGHT_VALUE = 999999.0

--- Normalizes a weight multiplier into [1.0, 5.0] snapped to 0.5 increments.
---@param value any
---@return number
function M.normalize_multiplier(value)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        return M.MIN_WEIGHT_MULT
    end
    if n < M.MIN_WEIGHT_MULT then
        n = M.MIN_WEIGHT_MULT
    elseif n > M.MAX_WEIGHT_MULT then
        n = M.MAX_WEIGHT_MULT
    end
    -- Snap to nearest 0.5 step
    local snapped = math.floor(n * 2.0 + 0.5) / 2.0
    if snapped < M.MIN_WEIGHT_MULT then
        snapped = M.MIN_WEIGHT_MULT
    elseif snapped > M.MAX_WEIGHT_MULT then
        snapped = M.MAX_WEIGHT_MULT
    end
    return snapped
end

--- Steps the current multiplier by delta_steps * 0.5, clamped to [1.0, 5.0].
---@param current any
---@param delta_steps number
---@return number
function M.step_multiplier(current, delta_steps)
    local base = M.normalize_multiplier(current)
    local steps = tonumber(delta_steps) or 0
    return M.normalize_multiplier(base + steps * M.WEIGHT_STEP)
end

--- Computes the target max carry weight from the player's original base weight.
---@param base_weight number
---@param cfg table
---@return number
function M.compute_target_max_weight(base_weight, cfg)
    if cfg and cfg.infinite_weight == true then
        return M.INFINITE_WEIGHT_VALUE
    end
    local base = tonumber(base_weight) or 0.0
    local mult = M.normalize_multiplier(cfg and cfg.weight_multiplier)
    return base * mult
end

--- Returns whether the adjustable weight slider/buttons should be enabled.
---@param cfg table|nil
---@return boolean
function M.is_weight_slider_enabled(cfg)
    return not (cfg and cfg.infinite_weight == true)
end

--- Computes the available max stamina respecting survival debuffs (BlockedStamina).
---@param max_stamina number
---@param blocked_stamina number|nil
---@return number
function M.compute_available_max_stamina(max_stamina, blocked_stamina)
    local max_s = tonumber(max_stamina) or 0.0
    local blocked = math.max(0.0, tonumber(blocked_stamina) or 0.0)
    return math.max(0.0, max_s - blocked)
end

--- Determines if stamina needs a refill and returns (should_refill, delta).
---@param current number
---@param max_stamina number
---@param blocked_stamina number|nil
---@param cfg table|nil
---@return boolean, number
function M.should_refill_stamina(current, max_stamina, blocked_stamina, cfg)
    if not (cfg and cfg.infinite_stamina == true) then
        return false, 0.0
    end
    local avail = M.compute_available_max_stamina(max_stamina, blocked_stamina)
    local cur = tonumber(current) or 0.0
    if cur < avail - 0.05 then
        return true, avail - cur
    end
    return false, 0.0
end

return M
