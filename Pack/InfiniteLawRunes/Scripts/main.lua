-- Infinite Law Runes - RuneScape: Dragonwilds (UE4SS Lua mod)
--
-- Keeps your Law Runes (and optionally other runes) topped up to a target count, so teleport spells
-- (Home Teleport, Recall, Personal Chest, Trunk Totem, Surge) and lodestone teleports always have
-- enough. Solo worlds and worlds you host only: it does nothing in a world you joined.
--
-- Game names used here, and where each one was verified (not run by this mod's author in-game):
--   Rune item assets  /Game/Gameplay/Items/Resources/Magic/ITEM_Rune_<Law|Air|Astral|Earth|Essence|Fire|Nature|Water>
--                                                    (Station Feeder 1.9.0 icon table, itemicons.lua)
--   DominionPlayerController, :IsLocalController(), :HasAuthority()      (Ashfall Creative 0.1.1)
--   <controller>.InventoryComponent    main backpack inventory           (Ashfall Creative 0.1.1)
--   <controller>.BP_Components_Inventory  player inventory               (Station Feeder 1.9.0)
--   InventoryComponent:GetNumItemsByData / CanAddItemByData / AddItemByData(data, n, 1.0, {})
--                                                    (Station Feeder, Ashfall Creative)
--   Runes live on the "InventoryRunes" page of the player's inventory component (RuneSchema docs,
--   Bigger Inventory example), not a separate component, so AddItemByData on the player inventory
--   is expected to land them in the Rune pouch. THAT ROUTING IS NOT VERIFIED; the mod checks the
--   count after every add and logs what happened.
-- Every game call is wrapped in pcall, and each lookup falls back and logs if a name is wrong.

local VERSION = "1.0.0"
local TAG = "[InfiniteLawRunes] "
local function log(msg) print(TAG .. tostring(msg) .. "\n") end

local RUNE_DIR = "/Game/Gameplay/Items/Resources/Magic/"
local RUNE_NAMES = { law = "Law", air = "Air", astral = "Astral", earth = "Earth", essence = "Essence",
                     fire = "Fire", nature = "Nature", water = "Water" }
local RUNE_ORDER = { "law", "air", "astral", "earth", "essence", "fire", "nature", "water" }
local STACK_MAX = 9999

local cfg = {
    Enabled = true,
    TargetCount = 500,
    Runes = "law",
    TickMs = 1000,
    Verbose = false,
    PlayerControllerClass = "DominionPlayerController",
}

-- Helpers ------------------------------------------------------------------------------------------

local function valid(o)
    if not o then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function full(o)
    local ok, n = pcall(function() return o:GetFullName() end)
    return ok and tostring(n) or "?"
end

local function classChain(o)
    local names, cls = {}, nil
    pcall(function() cls = o:GetClass() end)
    for _ = 1, 12 do
        if not valid(cls) then break end
        local n = "?"
        pcall(function() n = cls:GetFName():ToString() end)
        names[#names + 1] = n
        if n == "Object" then break end
        local sup = nil
        pcall(function() sup = cls:GetSuperStruct() end)
        cls = sup
    end
    return names
end

local function isA(o, wanted)
    for _, n in ipairs(classChain(o)) do if n == wanted then return true end end
    return false
end

-- Config -------------------------------------------------------------------------------------------

local function modRoot()
    local src = (debug.getinfo(1, "S").source or ""):gsub("^@", "")
    local dir = src:match("^(.*)[/\\][^/\\]*$")
    if not dir then return nil end
    return (dir:match("^(.*)[/\\][^/\\]*$"))
end

local wanted = {}   -- ordered list of rune keys

local function parseRunes()
    wanted = {}
    local seen = {}
    local text = tostring(cfg.Runes or ""):lower()
    if text:find("all", 1, true) then
        for _, k in ipairs(RUNE_ORDER) do wanted[#wanted + 1] = k end
        return
    end
    for tok in text:gmatch("[^,;%s]+") do
        tok = tok:gsub(" rune$", "")
        if RUNE_NAMES[tok] then
            if not seen[tok] then seen[tok] = true; wanted[#wanted + 1] = tok end
        else
            log("unknown rune '" .. tok .. "' in Runes ignored (known: law, air, astral, earth, essence, fire, nature, water)")
        end
    end
    if #wanted == 0 then wanted = { "law" }; log("Runes list was empty; using law") end
end

local function loadConfig()
    local root = modRoot()
    if not root then log("could not find the mod folder; using defaults"); parseRunes(); return end
    local path = root .. "\\config.txt"
    local f = io.open(path, "r")
    if not f then path = root .. "/config.txt"; f = io.open(path, "r") end
    if not f then log("no config.txt; using defaults"); parseRunes(); return end
    for line in f:lines() do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local k, v = line:match("^([%w_]+)%s*=%s*(.-)%s*$")
            if k and cfg[k] ~= nil then
                if type(cfg[k]) == "boolean" then
                    cfg[k] = (v:lower() == "true" or v == "1")
                elseif type(cfg[k]) == "number" then
                    local n = tonumber(v)
                    if n then cfg[k] = n else log("bad number for " .. k .. ": " .. v) end
                else
                    cfg[k] = v
                end
            elseif k then
                log("unknown setting ignored: " .. k)
            end
        end
    end
    f:close()
    cfg.TickMs = math.max(250, math.floor(cfg.TickMs))
    cfg.TargetCount = math.max(1, math.min(STACK_MAX, math.floor(cfg.TargetCount)))
    parseRunes()
    log("config loaded from " .. path .. " (target " .. cfg.TargetCount .. ", runes: " .. table.concat(wanted, ",") .. ")")
end

-- Game lookups -------------------------------------------------------------------------------------

local cachedPC = nil
local function localPC()
    if valid(cachedPC) then return cachedPC end
    cachedPC = nil
    local ok, all = pcall(FindAllOf, cfg.PlayerControllerClass)
    if not ok or not all then ok, all = pcall(FindAllOf, "PlayerController") end
    if not ok or not all then return nil end
    for _, pc in ipairs(all) do
        local okL, isLocal = pcall(function() return pc:IsLocalController() end)
        local name = full(pc)
        if valid(pc) and okL and isLocal and not name:find("Default__", 1, true)
            and not name:find("MainMenu", 1, true) then
            cachedPC = pc
            return pc
        end
    end
    return nil
end

-- true = solo or host, false = joined someone else's world, nil = unknown yet (menu / loading).
local function weOwnTheWorld()
    local pc = localPC()
    if not pc then return nil end
    local ok, auth = pcall(function() return pc:HasAuthority() end)
    if not ok or type(auth) ~= "boolean" then return nil end
    return auth
end

-- Player inventory candidates, best first. The same component may be reachable by both names, so
-- they are de-duplicated by full name.
local INV_PROPS = { "InventoryComponent", "BP_Components_Inventory" }
local function inventories(pc)
    local out, seen = {}, {}
    for _, prop in ipairs(INV_PROPS) do
        local inv = nil
        pcall(function() inv = pc[prop] end)
        if valid(inv) and isA(inv, "InventoryComponent") then
            local key = full(inv)
            if not seen[key] then seen[key] = true; out[#out + 1] = { inv = inv, prop = prop } end
        end
    end
    return out
end

local items = {}     -- rune key -> ItemData
local function runeData(key)
    if valid(items[key]) then return items[key] end
    items[key] = nil
    local path = RUNE_DIR .. "ITEM_Rune_" .. RUNE_NAMES[key] .. ".ITEM_Rune_" .. RUNE_NAMES[key]
    local d = nil
    pcall(function() d = StaticFindObject(path) end)
    if not valid(d) then
        pcall(function() LoadAsset(path:match("^([^%.]+)")) end)
        pcall(function() d = StaticFindObject(path) end)
    end
    if not valid(d) then
        -- Last resort: any loaded ItemData whose name ends with the rune's asset name.
        local needle = ("item_rune_" .. RUNE_NAMES[key]):lower()
        local ok, all = pcall(FindAllOf, "ItemData")
        if ok and all then
            for _, o in ipairs(all) do
                if valid(o) then
                    local n = full(o):lower()
                    if n:find(needle, 1, true) and not n:find("default__", 1, true)
                        and not n:find(needle .. "_", 1, true) then d = o; break end
                end
            end
        end
    end
    if valid(d) then
        items[key] = d
        log("rune item found: " .. full(d))
        return d
    end
    return nil
end

-- Top-up -------------------------------------------------------------------------------------------

local told = {}
local function once(key, msg)
    if told[key] then return end
    told[key] = true
    log(msg)
end

local goodProp = nil   -- the inventory property an add was last verified on

local function countIn(inv, data)
    local n = nil
    pcall(function() n = inv:GetNumItemsByData(data) end)
    return type(n) == "number" and n or nil
end

local function topUpRune(pc, key)
    local data = runeData(key)
    if not data then once("noitem" .. key, RUNE_NAMES[key] .. " Rune item is not loaded yet; will retry"); return end
    local invs = inventories(pc)
    if #invs == 0 then once("noinv", "no player inventory found (tried " .. table.concat(INV_PROPS, ", ") .. "); will retry"); return end
    -- Try the inventory that worked last time first.
    if goodProp then
        table.sort(invs, function(a, b) return (a.prop == goodProp) and (b.prop ~= goodProp) end)
    end
    for _, e in ipairs(invs) do
        local have = countIn(e.inv, data)
        if have == nil then
            once("nocount" .. e.prop .. key, "could not read " .. RUNE_NAMES[key] .. " Rune count on " .. e.prop .. "; trying the next inventory")
        elseif have >= cfg.TargetCount then
            return    -- already stocked
        else
            local need = cfg.TargetCount - have
            local can = false
            pcall(function() can = e.inv:CanAddItemByData(data, need) end)
            if can ~= true then
                -- All-or-nothing check failed; try whatever fits.
                local space = nil
                pcall(function() space = e.inv:GetSpaceAvailableForItemByData(data) end)
                if type(space) == "number" and space >= 1 then
                    need = math.min(need, math.floor(space))
                    pcall(function() can = e.inv:CanAddItemByData(data, need) end)
                end
            end
            if can ~= true then
                if cfg.Verbose then log(e.prop .. " says it cannot take " .. need .. " " .. RUNE_NAMES[key] .. " Runes right now") end
            else
                local ok, err = pcall(function() e.inv:AddItemByData(data, need, 1.0, {}) end)
                local after = countIn(e.inv, data)
                if not ok then
                    once("adderr" .. e.prop .. key, "AddItemByData failed on " .. e.prop .. ": " .. tostring(err))
                elseif after == nil or after <= have then
                    once("noadd" .. e.prop .. key, "asked " .. e.prop .. " for " .. need .. " " .. RUNE_NAMES[key] ..
                        " Runes but the count did not change (before " .. have .. ", after " .. tostring(after) ..
                        "); trying the next inventory")
                else
                    goodProp = e.prop
                    if cfg.Verbose or not told["filled" .. key] then
                        told["filled" .. key] = true
                        log("topped up " .. RUNE_NAMES[key] .. " Rune: " .. have .. " -> " .. after .. " (" .. e.prop .. ")")
                    end
                    return
                end
            end
        end
    end
end

local errors, disabledByErrors = 0, false
local function tick()
    if not cfg.Enabled or disabledByErrors then return end
    local own = weOwnTheWorld()
    if own == false then
        once("joined", "this is a world you joined, not one you host; doing nothing here")
        return
    end
    if own == nil then return end
    told["joined"] = nil
    local pc = localPC()
    for _, key in ipairs(wanted) do topUpRune(pc, key) end
end

local function safeTick()
    local ok, err = pcall(tick)
    if not ok then
        errors = errors + 1
        if errors <= 3 then log("tick error: " .. tostring(err)) end
        if errors >= 25 then disabledByErrors = true; log("too many errors; off for this session") end
    end
end

-- Ctrl+F5: dump what the mod sees, for finding the right names in-game ------------------------------

local function dump()
    log("---- dump (v" .. VERSION .. ") ----")
    local pc = localPC()
    log("enabled=" .. tostring(cfg.Enabled) .. " ownWorld=" .. tostring(weOwnTheWorld()) ..
        " target=" .. cfg.TargetCount .. " runes=" .. table.concat(wanted, ",") .. " addWorkedOn=" .. tostring(goodProp))
    log("player controller: " .. (pc and full(pc) or "none"))
    if not pc then log("---- end dump ----"); return end
    for _, key in ipairs(RUNE_ORDER) do
        local d = runeData(key)
        log("rune " .. key .. ": " .. (d and full(d) or "NOT FOUND"))
    end
    local invs = inventories(pc)
    if #invs == 0 then log("no inventory found via " .. table.concat(INV_PROPS, ", ")) end
    for _, e in ipairs(invs) do
        local slots = 0
        pcall(function() slots = e.inv.MaxSlotCount end)
        log("inventory via ." .. e.prop .. ": " .. full(e.inv) .. "  class " .. table.concat(classChain(e.inv), " < ") ..
            "  MaxSlotCount=" .. tostring(slots))
        for _, key in ipairs(RUNE_ORDER) do
            local d = items[key]
            if d then log("   " .. key .. " count: " .. tostring(countIn(e.inv, d))) end
        end
        if type(slots) == "number" and slots > 0 and slots <= 2000 then
            for i = 0, slots - 1 do
                local it, n, d = nil, nil, nil
                pcall(function() it = e.inv:GetItemFromSlot(i) end)
                if valid(it) then
                    pcall(function() d = it.ItemData end)
                    pcall(function() n = e.inv:GetNumItemsInSlot(i) end)
                    local name = valid(d) and full(d) or "?"
                    if name:lower():find("rune", 1, true) then
                        log("   slot " .. i .. ": " .. name .. " x" .. tostring(n))
                    end
                end
            end
        end
    end
    log("---- end dump ----")
end

-- Start --------------------------------------------------------------------------------------------

loadConfig()

local function onGameThread(fn)
    if not pcall(ExecuteInGameThread, function() pcall(fn) end) then pcall(fn) end
end

pcall(function()
    RegisterKeyBind(Key.F5, { ModifierKey.CONTROL }, function() onGameThread(dump) end)
    RegisterKeyBind(Key.F6, { ModifierKey.CONTROL }, function()
        onGameThread(function()
            cfg.Enabled = not cfg.Enabled
            if cfg.Enabled then loadConfig() end
            log(cfg.Enabled and "ON" or "OFF (runes already added stay in your pouch)")
        end)
    end)
end)

local okLoop = pcall(LoopInGameThreadWithDelay, cfg.TickMs, function() safeTick() end)
if not okLoop then
    local queued, queuedAt = false, 0
    LoopAsync(cfg.TickMs, function()
        if queued and os.clock() - queuedAt > 5 then queued = false end
        if queued then return false end
        queued, queuedAt = true, os.clock()
        if not pcall(ExecuteInGameThread, function() queued = false; safeTick() end) then queued = false end
        return false
    end)
end

log("loaded v" .. VERSION .. (okLoop and " (game-thread loop)" or " (async loop)") ..
    ". Runes stay stocked in worlds you host. Ctrl+F5 = dump, Ctrl+F6 = on/off.")
