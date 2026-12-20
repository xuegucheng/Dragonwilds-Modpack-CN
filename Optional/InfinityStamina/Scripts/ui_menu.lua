-- Injects styled per-world Mod Settings into UMainMenuCreateWorldScreen.AdvancedSettings.OptionsList.
-- Matches RuneScape: Dragonwilds's dark-gold Advanced World Settings visual style.

local rules = require("rules")

local M = {}

local SCREEN_CLASS = "MainMenuCreateWorldScreen"

-- Palette matching Dragonwilds Advanced Settings screen
local COLOR_GOLD_HEADER = { R = 0.85, G = 0.76, B = 0.52, A = 1.0 }
local COLOR_GOLD_ACCENT = { R = 0.92, G = 0.80, B = 0.44, A = 1.0 }
local COLOR_TEXT_MAIN   = { R = 0.88, G = 0.84, B = 0.75, A = 1.0 }
local COLOR_TEXT_MUTED  = { R = 0.58, G = 0.55, B = 0.49, A = 1.0 }
local COLOR_ROW_BG      = { R = 0.04, G = 0.04, B = 0.05, A = 0.42 }
local COLOR_DIVIDER     = { R = 0.72, G = 0.63, B = 0.42, A = 0.45 }
local COLOR_SLIDER_BAR  = { R = 0.62, G = 0.53, B = 0.34, A = 0.90 }
local COLOR_SLIDER_HDL  = { R = 0.94, G = 0.84, B = 0.56, A = 1.0 }

local function is_valid_obj(obj)
    if obj == nil then
        return false
    end
    local ok, valid = pcall(function()
        return obj:IsValid()
    end)
    return ok and valid == true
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

local function clone_cfg(cfg)
    return {
        infinite_stamina = (cfg and cfg.infinite_stamina == true) or false,
        infinite_weight = (cfg and cfg.infinite_weight == true) or false,
        weight_multiplier = rules.normalize_multiplier(cfg and cfg.weight_multiplier),
        hide_hud_bars = (cfg and cfg.hide_hud_bars == true) or false,
    }
end

function M.start(get_world_cfg, on_world_cfg_changed)
    local serial = 0
    local session = os.time()
    local wait = 0
    local last_error = nil

    local screen = nil
    local adv = nil
    local adv_addr = nil
    local view = nil

    local current_world_name = nil
    local pending_cfg = clone_cfg(nil)
    local suppress_sync = false

    local function new_widget(tree, class_name)
        serial = serial + 1
        local cls = StaticFindObject("/Script/UMG." .. class_name)
        local w = StaticConstructObject(
            cls,
            tree,
            FName("InfinityStamina_" .. class_name .. "_" .. session .. "_" .. serial)
        )
        assert(is_valid_obj(w), "falha ao criar " .. class_name)
        return w
    end

    local function set_text_color(tb, rgba)
        pcall(function()
            tb:SetColorAndOpacity({ SpecifiedColor = rgba, ColorUseRule = 0 })
        end)
    end

    local function make_text(tree, value, size, color)
        local tb = new_widget(tree, "TextBlock")
        tb:SetText(FText(value))
        if size then
            pcall(function()
                local font = tb.Font
                font.Size = size
                tb.Font = font
            end)
        end
        if color then
            set_text_color(tb, color)
        end
        return tb
    end

    local function make_spacer(tree, w, h)
        local sp = new_widget(tree, "Spacer")
        pcall(function()
            sp:SetSize({ X = w or 0, Y = h or 0 })
        end)
        return sp
    end

    local function wrap_size(tree, child, width, height)
        local sb = new_widget(tree, "SizeBox")
        pcall(function()
            if width then
                sb:SetWidthOverride(width)
            end
            if height then
                sb:SetHeightOverride(height)
            end
        end)
        sb:SetContent(child)
        return sb
    end

    local function add_hbox_child(hbox, child)
        local slot = hbox:AddChildToHorizontalBox(child)
        if slot then
            pcall(function()
                if slot.SetVerticalAlignment then
                    slot:SetVerticalAlignment(2) -- VAlign_Center
                end
            end)
        end
        return slot
    end

    local function make_row_card(tree, content)
        local border = new_widget(tree, "Border")
        pcall(function()
            border:SetBrushColor(COLOR_ROW_BG)
            border:SetPadding({ Left = 16.0, Top = 10.0, Right = 16.0, Bottom = 10.0 })
        end)
        border:SetContent(content)
        return wrap_size(tree, border, 580.0, nil), border
    end

    local function make_checkbox(tree, caption_str)
        local box = new_widget(tree, "CheckBox")
        box.IsFocusable = false
        if caption_str and caption_str ~= "" then
            local caption = make_text(tree, caption_str, 13, COLOR_TEXT_MAIN)
            box:SetContent(caption)
        end
        return box
    end

    local function sync_view_from_cfg(cfg)
        if not view or not is_valid_obj(view.root) then
            return
        end
        suppress_sync = true
        pcall(function()
            local inf_stam = (cfg.infinite_stamina == true)
            local inf_w = (cfg.infinite_weight == true)
            local hide_hud = (cfg.hide_hud_bars == true)

            view.cb_stamina:SetIsChecked(inf_stam)
            view.lbl_stamina_state:SetText(FText(inf_stam and "已开启" or "已关闭"))
            set_text_color(view.lbl_stamina_state, inf_stam and COLOR_GOLD_ACCENT or COLOR_TEXT_MUTED)

            view.cb_inf_weight:SetIsChecked(inf_w)
            view.lbl_inf_weight_state:SetText(FText(inf_w and "已开启" or "已关闭"))
            set_text_color(view.lbl_inf_weight_state, inf_w and COLOR_GOLD_ACCENT or COLOR_TEXT_MUTED)

            view.cb_hide_hud:SetIsChecked(hide_hud)
            view.lbl_hide_hud_state:SetText(FText(hide_hud and "已开启" or "已关闭"))
            set_text_color(view.lbl_hide_hud_state, hide_hud and COLOR_GOLD_ACCENT or COLOR_TEXT_MUTED)

            local mult = rules.normalize_multiplier(cfg.weight_multiplier)
            local slider_enabled = rules.is_weight_slider_enabled(cfg)

            view.slider_weight:SetValue(mult)
            view.slider_weight:SetIsEnabled(slider_enabled)
            view.btn_minus:SetIsEnabled(slider_enabled)
            view.btn_plus:SetIsEnabled(slider_enabled)
            view.row_weight_card:SetRenderOpacity(slider_enabled and 1.0 or 0.38)

            if slider_enabled then
                view.lbl_weight_val:SetText(FText(string.format("%.1fx", mult)))
                set_text_color(view.lbl_weight_val, COLOR_GOLD_ACCENT)
            else
                view.lbl_weight_val:SetText(FText("无限"))
                set_text_color(view.lbl_weight_val, COLOR_TEXT_MUTED)
            end

            if current_world_name and current_world_name ~= "" then
                view.lbl_world:SetText(FText("当前世界：" .. current_world_name .. "  •  仅建议用于单人世界"))
            else
                view.lbl_world:SetText(FText("在上方输入世界名称后自动保存"))
            end
        end)
        suppress_sync = false
    end

    local function build(adv_widget)
        local tree = adv_widget.WidgetTree
        local options_list = adv_widget.OptionsList
        assert(is_valid_obj(tree), "AdvancedSettings sem WidgetTree")
        assert(is_valid_obj(options_list), "AdvancedSettings sem OptionsList")

        local v = {}
        v.root = new_widget(tree, "VerticalBox")

        -- Top spacing + Gold section header + Divider
        v.root:AddChild(make_spacer(tree, 0, 26))
        v.header = make_text(tree, "体力与负重", 17, COLOR_GOLD_HEADER)
        v.root:AddChild(v.header)
        v.root:AddChild(make_spacer(tree, 0, 4))

        local divider = new_widget(tree, "Border")
        pcall(function()
            divider:SetBrushColor(COLOR_DIVIDER)
        end)
        v.root:AddChild(wrap_size(tree, divider, 580.0, 1.5))
        v.root:AddChild(make_spacer(tree, 0, 12))

        -- Row 1: 无限体力
        local row1_box = new_widget(tree, "HorizontalBox")
        add_hbox_child(row1_box, wrap_size(tree, make_text(tree, "无限体力", 14, COLOR_TEXT_MAIN), 360.0, nil))
        v.cb_stamina = make_checkbox(tree, nil)
        add_hbox_child(row1_box, v.cb_stamina)
        add_hbox_child(row1_box, make_spacer(tree, 10, 0))
        v.lbl_stamina_state = make_text(tree, "已关闭", 12, COLOR_TEXT_MUTED)
        add_hbox_child(row1_box, v.lbl_stamina_state)
        local row1_wrap = make_row_card(tree, row1_box)
        v.root:AddChild(row1_wrap)
        v.root:AddChild(make_spacer(tree, 0, 6))

        -- Row 2: 无限负重
        local row2_box = new_widget(tree, "HorizontalBox")
        add_hbox_child(row2_box, wrap_size(tree, make_text(tree, "无限负重", 14, COLOR_TEXT_MAIN), 360.0, nil))
        v.cb_inf_weight = make_checkbox(tree, nil)
        add_hbox_child(row2_box, v.cb_inf_weight)
        add_hbox_child(row2_box, make_spacer(tree, 10, 0))
        v.lbl_inf_weight_state = make_text(tree, "已关闭", 12, COLOR_TEXT_MUTED)
        add_hbox_child(row2_box, v.lbl_inf_weight_state)
        local row2_wrap = make_row_card(tree, row2_box)
        v.root:AddChild(row2_wrap)
        v.root:AddChild(make_spacer(tree, 0, 6))

        -- Row 3: 负重上限倍率
        local row3_box = new_widget(tree, "HorizontalBox")
        add_hbox_child(row3_box, wrap_size(tree, make_text(tree, "负重上限倍率", 14, COLOR_TEXT_MAIN), 220.0, nil))
        v.btn_minus = make_checkbox(tree, "  -  ")
        add_hbox_child(row3_box, v.btn_minus)
        add_hbox_child(row3_box, make_spacer(tree, 6, 0))

        v.slider_weight = new_widget(tree, "Slider")
        v.slider_weight:SetMinValue(rules.MIN_WEIGHT_MULT)
        v.slider_weight:SetMaxValue(rules.MAX_WEIGHT_MULT)
        v.slider_weight:SetStepSize(rules.WEIGHT_STEP)
        pcall(function()
            v.slider_weight:SetSliderBarColor(COLOR_SLIDER_BAR)
            v.slider_weight:SetSliderHandleColor(COLOR_SLIDER_HDL)
        end)
        add_hbox_child(row3_box, wrap_size(tree, v.slider_weight, 175.0, nil))

        add_hbox_child(row3_box, make_spacer(tree, 6, 0))
        v.btn_plus = make_checkbox(tree, "  +  ")
        add_hbox_child(row3_box, v.btn_plus)

        add_hbox_child(row3_box, make_spacer(tree, 12, 0))
        v.lbl_weight_val = make_text(tree, "1.0x", 14, COLOR_GOLD_ACCENT)
        add_hbox_child(row3_box, wrap_size(tree, v.lbl_weight_val, 75.0, nil))

        local row3_wrap, row3_border = make_row_card(tree, row3_box)
        v.row_weight_card = row3_border
        v.root:AddChild(row3_wrap)
        v.root:AddChild(make_spacer(tree, 0, 6))

        -- Row 4: 隐藏体力与负重条
        local row4_box = new_widget(tree, "HorizontalBox")
        add_hbox_child(row4_box, wrap_size(tree, make_text(tree, "隐藏体力与负重条", 14, COLOR_TEXT_MAIN), 360.0, nil))
        v.cb_hide_hud = make_checkbox(tree, nil)
        add_hbox_child(row4_box, v.cb_hide_hud)
        add_hbox_child(row4_box, make_spacer(tree, 10, 0))
        v.lbl_hide_hud_state = make_text(tree, "已关闭", 12, COLOR_TEXT_MUTED)
        add_hbox_child(row4_box, v.lbl_hide_hud_state)
        local row4_wrap = make_row_card(tree, row4_box)
        v.root:AddChild(row4_wrap)
        v.root:AddChild(make_spacer(tree, 0, 8))

        -- Footer
        v.lbl_world = make_text(tree, "按世界保存  •  仅建议用于单人世界", 11, COLOR_TEXT_MUTED)
        v.root:AddChild(v.lbl_world)
        v.root:AddChild(make_spacer(tree, 0, 24))

        options_list:AddChild(v.root)
        return v
    end

    local function read_screen_world_name()
        if not is_valid_obj(screen) then
            return nil
        end
        local name = ""
        pcall(function()
            local et = nil
            if screen.GetEditableTextWorldText then
                local candidate = screen:GetEditableTextWorldText()
                if is_valid_obj(candidate) then
                    et = candidate
                end
            end
            if not is_valid_obj(et) and is_valid_obj(screen.EditableTextWorld) then
                local wrapper = screen.EditableTextWorld
                if wrapper.GetEditableText then
                    local candidate = wrapper:GetEditableText()
                    if is_valid_obj(candidate) then
                        et = candidate
                    end
                end
                if not is_valid_obj(et) and is_valid_obj(wrapper.EditableText) then
                    et = wrapper.EditableText
                end
            end
            if is_valid_obj(et) and et.GetText then
                name = to_lua_str(et:GetText())
            end
        end)
        if name == "" then
            return nil
        end
        return name
    end

    local function tick()
        if not (is_valid_obj(screen) and is_valid_obj(adv) and view and is_valid_obj(view.root) and adv:GetAddress() == adv_addr) then
            view = nil
            adv = nil
            adv_addr = nil
            current_world_name = nil
            pending_cfg = clone_cfg(nil)

            wait = wait - 1
            if wait > 0 then
                return
            end
            wait = 10 -- ~1.5s between scans when menu is closed

            local ok_find, found = pcall(FindFirstOf, SCREEN_CLASS)
            if not ok_find or not is_valid_obj(found) then
                return
            end
            local ok_adv, found_adv = pcall(function()
                return found.AdvancedSettings
            end)
            if not ok_adv or not is_valid_obj(found_adv) then
                return
            end
            local ok_opts, opts = pcall(function()
                return found_adv.OptionsList
            end)
            if not ok_opts or not is_valid_obj(opts) then
                return
            end

            screen = found
            adv = found_adv
            adv_addr = found_adv:GetAddress()
            view = build(adv)
            current_world_name = read_screen_world_name()
            pending_cfg = clone_cfg(get_world_cfg(current_world_name))
            sync_view_from_cfg(pending_cfg)
            print("[InfinityStamina] Controles adicionados em Configuracoes Avancadas do Mundo")
            return
        end

        if suppress_sync then
            return
        end

        -- Detect world name change (e.g. user selected another world or typed a new world name)
        local wname = read_screen_world_name()
        if wname ~= current_world_name then
            local prev = current_world_name
            current_world_name = wname
            if prev == nil and wname ~= nil then
                on_world_cfg_changed(wname, pending_cfg)
            else
                pending_cfg = clone_cfg(get_world_cfg(wname))
            end
            sync_view_from_cfg(pending_cfg)
            return
        end

        local changed = false

        local s_checked = view.cb_stamina:IsChecked()
        if s_checked ~= pending_cfg.infinite_stamina then
            pending_cfg.infinite_stamina = s_checked
            changed = true
        end

        local w_checked = view.cb_inf_weight:IsChecked()
        if w_checked ~= pending_cfg.infinite_weight then
            pending_cfg.infinite_weight = w_checked
            changed = true
        end

        local h_checked = view.cb_hide_hud:IsChecked()
        if h_checked ~= pending_cfg.hide_hud_bars then
            pending_cfg.hide_hud_bars = h_checked
            changed = true
        end

        local slider_enabled = rules.is_weight_slider_enabled(pending_cfg)
        if slider_enabled then
            local raw_val = view.slider_weight:GetValue()
            local snapped = rules.normalize_multiplier(raw_val)
            if math.abs(snapped - pending_cfg.weight_multiplier) > 1e-3 then
                pending_cfg.weight_multiplier = snapped
                changed = true
            end

            if view.btn_minus:IsChecked() then
                view.btn_minus:SetIsChecked(false)
                pending_cfg.weight_multiplier = rules.step_multiplier(pending_cfg.weight_multiplier, -1)
                changed = true
            end

            if view.btn_plus:IsChecked() then
                view.btn_plus:SetIsChecked(false)
                pending_cfg.weight_multiplier = rules.step_multiplier(pending_cfg.weight_multiplier, 1)
                changed = true
            end
        else
            if view.btn_minus:IsChecked() then view.btn_minus:SetIsChecked(false) end
            if view.btn_plus:IsChecked() then view.btn_plus:SetIsChecked(false) end
        end

        if changed then
            if current_world_name then
                on_world_cfg_changed(current_world_name, pending_cfg)
            end
            sync_view_from_cfg(pending_cfg)
        end
    end

    LoopInGameThreadWithDelay(150, function()
        local ok, err = pcall(tick)
        if not ok and tostring(err) ~= last_error then
            last_error = tostring(err)
            print("[InfinityStamina] Erro UI: " .. last_error)
        end
    end)
end

return M
