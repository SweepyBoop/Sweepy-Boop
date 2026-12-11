local _, addon = ...;

local enemyDRCVar = "spellDiminishPVPEnemiesEnabled";
local slots = {};
local nameplateDisplays = {};
local displaysByUnit = {};
local eventFrame;
local generationHooked;
local previewWidgets = setmetatable({}, { __mode = "k" });
local previewCategory;
local nameplatePreviewCategory;
local previewType = "ArenaDRFixedPreview-SweepyBoop";
local nameplatePreviewType = "NameplateDRPreview-SweepyBoop";
local drIconBaseSize = 26; -- SpellDiminishStatusTrayItemTemplate

local function GetConfig()
    return SweepyBoop.db.profile.arenaFrames.drFixed;
end

local function GetNameplateConfig()
    local config = SweepyBoop.db.profile.nameplatesEnemy.drFixed;
    local legacySize = tonumber(rawget(config, "iconSize"));
    if legacySize then
        config.iconScale = math.max(0.5, math.min(2.5, legacySize / drIconBaseSize));
        config.iconSize = nil;
    end
    return config;
end

local function IsCategoryEnabled(config, category)
    return category == nil or not config.disabledCategories[tostring(category)];
end

local function InArenaRound()
    return C_PvP.IsMatchConsideredArena() and C_PvP.GetActiveMatchState() == Enum.PvPMatchState.Engaged;
end

local function LayoutNameplateIcons(slot)
    local config = GetNameplateConfig();
    local step = drIconBaseSize + 2;
    local count = 0;
    for _, icon in ipairs(slot.icons) do
        if icon.key then count = count + 1 end
    end
    local index = 0;
    for _, icon in ipairs(slot.icons) do
        if icon.key then
            local x;
            if config.flow == "left" then
                x = -drIconBaseSize / 2 - index * step;
            elseif config.flow == "right" then
                x = drIconBaseSize / 2 + index * step;
            else
                x = (index - (count - 1) / 2) * step;
            end
            icon:ClearAllPoints();
            icon:SetPoint("BOTTOM", slot.holder, "CENTER", x, 0);
            index = index + 1;
        end
    end
end

local function LayoutIcons(slot)
    if slot.nameplate then return LayoutNameplateIcons(slot) end

    local iconScale = GetConfig().iconScale;
    local scale = iconScale;
    if slot.tray then scale = scale * slot.tray:GetEffectiveScale() / slot.holder:GetEffectiveScale() end
    local inset = 2 / iconScale;
    local nextIcon, rightmostIcon;
    for index = #slot.icons, 1, -1 do
        local icon = slot.icons[index];
        if icon.key then
            if icon:GetScale() ~= scale then icon:SetScale(scale) end
            icon:ClearAllPoints();
            if nextIcon then
                icon:SetPoint("RIGHT", nextIcon, "LEFT", -inset, 0);
            else
                rightmostIcon = icon;
            end
            nextIcon = icon;
        end
    end
    if rightmostIcon then
        -- Keep the scaled rim clear of the aura and cast-bar borders at the stock anchor.
        local rim = 2 * iconScale;
        local stockRightInset = nextIcon == rightmostIcon and 2 or 0;
        local rightInset = math.max(stockRightInset, rim - 4) / iconScale;
        local bottomInset = math.max(2, rim) / iconScale;
        rightmostIcon:SetPoint("BOTTOMRIGHT", slot.holder, "BOTTOMRIGHT", -rightInset, bottomInset);
    end
end

local function ReleaseIcon(slot, icon)
    if not icon.key then return end
    slot.active[icon.key] = nil;
    icon.key = nil;
    icon.category = nil;
    icon.stockTexture = nil;
    icon:Hide();
    icon.Cooldown:Clear();
end

local function ClearSlot(slot)
    for _, icon in ipairs(slot.icons) do ReleaseIcon(slot, icon) end
end

local function CreateDRIcon(parent)
    local icon = CreateFrame("Frame", nil, parent, "SpellDiminishStatusTrayItemTemplate");
    icon:SetSize(drIconBaseSize, drIconBaseSize);
    icon:Hide();
    icon.border = addon.CreateDRBorder(icon, icon.Cooldown);
    icon.ImmunityIndicator:Hide();
    icon.Cooldown:SetDrawEdge(false);
    return icon;
end

local function SetDRState(icon, immune)
    addon.ShowDRBorder(icon.border, immune);
end

local function SetDRCooldown(icon, startTime)
    icon.Cooldown:SetCooldown(startTime, addon.DR_WINDOW_DURATION);
    local countdown = icon.Cooldown:GetCountdownFontString();
    local font, _, flags = countdown:GetFont();
    if font then
        countdown:SetFont(font, math.floor(drIconBaseSize * addon.DR_COUNTDOWN_FONT_SCALE), flags);
    end
end

local function AcquireIcon(slot)
    for index, icon in ipairs(slot.icons) do
        if not icon.key then
            table.remove(slot.icons, index);
            table.insert(slot.icons, icon);
            return icon;
        end
    end

    local icon = CreateDRIcon(slot.holder);
    icon.Cooldown:SetScript("OnCooldownDone", function()
        ReleaseIcon(slot, icon);
        LayoutIcons(slot);
    end);
    table.insert(slot.icons, icon);
    return icon;
end

local function StyleIcon(icon, config)
    local customTexture;
    if config.iconMode == "static" and icon.category ~= nil then
        local spellID = config.spellIDs[tostring(icon.category)];
        if spellID then customTexture = C_Spell.GetSpellTexture(spellID) end
    end
    if customTexture then
        icon.Icon:SetTexture(customTexture);
    else
        icon.Icon:SetTexture(icon.stockTexture);
    end
    -- SetCountdownMillisecondsThreshold takes seconds despite its name.
    -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICooldownDocumentation.lua#L379-L387
    icon.Cooldown:SetCountdownMillisecondsThreshold(config.decimalThreshold);
end

local function GetSourceKey(source)
    local category;
    local categoryInfo = source.categoryInfo;
    if not addon.IsSecretValue(categoryInfo) and type(categoryInfo) == "table" then
        local value = categoryInfo.category;
        if not addon.IsSecretValue(value) and type(value) == "number" then category = value end
    end
    local texture = source.Icon:GetTexture();
    local key = category;
    if key == nil then
        key = not addon.IsSecretValue(texture) and texture and ("texture:" .. texture) or source;
    end

    return key, category, texture;
end

local function RenderTimer(slot, timer, config)
    local key = timer.key;
    local icon = slot.active[key];
    local isNew = not icon;
    if isNew then
        icon = AcquireIcon(slot);
        icon.key = key;
        slot.active[key] = icon;
    end
    icon.category = timer.category;
    icon.stockTexture = timer.texture;
    StyleIcon(icon, config);
    SetDRState(icon, timer.immune);
    if isNew then LayoutIcons(slot) end
    icon:Show();
    SetDRCooldown(icon, timer.startTime);
end

local function DetachNameplate(display)
    if not display then return end
    if display.unit then displaysByUnit[display.unit] = nil end
    if display.source then display.source.display = nil end
    display.unit, display.source = nil, nil;
    ClearSlot(display);
end

local function ClearSource(slot)
    ClearSlot(slot);
    wipe(slot.nameplateTimers);
    slot.timerOrder = 0;
    DetachNameplate(slot.display);
end

local nameplateAnchors = { left = "TOPLEFT", center = "TOP", right = "TOPRIGHT" };

local function AnchorNameplateDR(holder, anchor, config)
    local scale = config.iconScale;
    holder:SetScale(scale);
    holder:ClearAllPoints();
    holder:SetPoint("CENTER", anchor, nameplateAnchors[config.anchor], config.offsetX / scale, config.offsetY / scale);
end

local function RefreshNameplate(nameplate, config, force)
    if addon.IsSecretValue(nameplate) or not nameplate then return end
    local display = nameplateDisplays[nameplate];
    if nameplate:IsForbidden() then return end
    local frame = nameplate.UnitFrame;
    if addon.IsSecretValue(frame) or not frame or frame:IsForbidden() then
        DetachNameplate(display);
        return;
    end

    local unit = frame.unit;
    local source;
    if not addon.IsSecretValue(unit) and unit and UnitIsPlayer(unit) and addon.UnitIsHostile(unit) then
        source = slots[addon.GetArenaNumber(unit)];
    end
    if not source or not source.enabled then
        DetachNameplate(display);
        return;
    end

    local anchor = frame.healthBar or frame;
    if display and display.source == source and display.unit == unit and display.anchor == anchor and not force then return end
    if not display then
        local holder = CreateFrame("Frame", nil, nameplate);
        holder:SetSize(1, 1);
        holder:SetFrameStrata("HIGH");
        display = { nameplate = nameplate, holder = holder, icons = {}, active = {} };
        nameplateDisplays[nameplate] = display;
    end
    DetachNameplate(display);
    DetachNameplate(displaysByUnit[unit]);
    DetachNameplate(source.display);
    display.source, display.unit, display.anchor = source, unit, anchor;
    source.display = display;
    displaysByUnit[unit] = display;
    AnchorNameplateDR(display.holder, anchor, config);

    local timers, now = {}, GetTime();
    for key, timer in pairs(source.nameplateTimers) do
        if now >= timer.startTime + addon.DR_WINDOW_DURATION then
            source.nameplateTimers[key] = nil;
        elseif IsCategoryEnabled(config, timer.category) then
            timers[#timers + 1] = timer;
        end
    end
    table.sort(timers, function(a, b) return a.order < b.order end);
    for _, timer in ipairs(timers) do RenderTimer(display, timer, config) end
end

local function RefreshNameplates(force)
    local config = GetNameplateConfig();
    if config.enabled and InArenaRound() and C_CVar.GetCVarBool(enemyDRCVar) then
        local visible = {};
        for _, nameplate in ipairs(C_NamePlate.GetNamePlates()) do
            if not addon.IsSecretValue(nameplate) then
                visible[nameplate] = true;
                RefreshNameplate(nameplate, config, force);
            end
        end
        for _, display in pairs(displaysByUnit) do
            if not visible[display.nameplate] then DetachNameplate(display) end
        end
    else
        for _, slot in pairs(slots) do
            DetachNameplate(slot.display);
            if not config.enabled then wipe(slot.nameplateTimers) end
        end
    end
end

local function StartTimer(slot, source)
    if not slot.enabled or source.isEditModePreview or not InArenaRound() or not C_CVar.GetCVarBool(enemyDRCVar) then return end

    local key, category, texture = GetSourceKey(source);
    local timer = { key = key, category = category, texture = texture, startTime = GetTime(), immune = source.ImmunityIndicator:IsShown() };
    local config = GetConfig();
    if config.enabled and IsCategoryEnabled(config, category) then RenderTimer(slot, timer, config) end

    local nameplateConfig = GetNameplateConfig();
    if not nameplateConfig.enabled then return end
    local timers = slot.nameplateTimers;
    for activeKey, activeTimer in pairs(timers) do
        if timer.startTime >= activeTimer.startTime + addon.DR_WINDOW_DURATION then timers[activeKey] = nil end
    end
    if timers[key] then
        timer.order = timers[key].order;
    else
        slot.timerOrder = slot.timerOrder + 1;
        timer.order = slot.timerOrder;
    end
    timers[key] = timer;
    if slot.display and IsCategoryEnabled(nameplateConfig, category) then RenderTimer(slot.display, timer, nameplateConfig) end
end

local function HookTrayItems(slot)
    for _, source in ipairs({ slot.tray:GetChildren() }) do
        if source.Icon and source.Cooldown and source.ImmunityIndicator and not slot.hooked[source] then
            slot.hooked[source] = true;
            -- Blizzard calls SetCooldown for a running countdown and Clear otherwise. Use only the start signal.
            -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_FrameXMLUtil/Cooldown.lua#L2-L13
            hooksecurefunc(source.Cooldown, "SetCooldown", function()
                StartTimer(slot, source);
            end);
            hooksecurefunc(source.ImmunityIndicator, "SetShown", function(_, immune)
                if not slot.enabled or source.isEditModePreview then return end
                local key = GetSourceKey(source);
                local icon = slot.active[key];
                if icon then SetDRState(icon, immune) end
                local timer = slot.nameplateTimers[key];
                if timer then timer.immune = immune end
                local displayIcon = slot.display and slot.display.active[key];
                if displayIcon then SetDRState(displayIcon, immune) end
            end);
        end
    end
end

local function CreateSlot(arena, tray)
    local holder = CreateFrame("Frame", nil, arena);
    holder:SetSize(1, 1);
    local slot = { tray = tray, holder = holder, icons = {}, active = {}, hooked = {}, nameplateTimers = {}, timerOrder = 0 };
    -- Blizzard creates and shows the pooled item before UpdateState starts its first cooldown.
    -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_SpellDiminishUI/Blizzard_SpellDiminishUITemplates.lua#L127-L142
    hooksecurefunc(tray, "CreateTrayItemForCategory", function()
        if slot.enabled then HookTrayItems(slot) end
    end);
    return slot;
end

local function SetStockHidden(slot, hidden)
    if hidden then
        if slot.originalAlpha == nil then slot.originalAlpha = slot.tray:GetAlpha() end
        slot.tray:SetAlpha(0);
    elseif slot.originalAlpha ~= nil then
        slot.tray:SetAlpha(slot.originalAlpha);
        slot.originalAlpha = nil;
    end
end

local function SetArenaReplacement(slot, enabled)
    SetStockHidden(slot, enabled);
    if not enabled then
        if slot.stockParent and slot.tray:GetParent() == slot.holder:GetParent() then
            slot.tray:SetParent(slot.stockParent);
        end
        slot.stockParent = nil;
    end
end

local function DisableSlot(slot)
    if not slot.enabled then return end
    slot.enabled = false;
    SetArenaReplacement(slot, false);
    ClearSource(slot);
end

local function AnchorDR(slot, castBar, config)
    local holder = slot.holder;
    holder:ClearAllPoints();
    if slot.tray then
        holder:SetPoint("BOTTOMRIGHT", slot.tray, "BOTTOMRIGHT", config.offsetX, config.offsetY);
    else
        holder:SetPoint("BOTTOMRIGHT", castBar, "TOPRIGHT", config.offsetX, 2 + config.offsetY);
    end
end

local previewHeight = 176;
local drCategories = {
    { "Root", "Root", 339 }, { "Taunt", "Taunt", 355 }, { "Stun", "Stun", 408 },
    { "AoEKnockback", "AoE knockback", 132469 }, { "Incapacitate", "Incapacitate", 118 },
    { "Disorient", "Disorient", 2094 }, { "Silence", "Silence", 15487 }, { "Disarm", "Disarm", 236077 },
};

local function GetPreviewTexture(categoryID, spellID)
    local info = C_SpellDiminish.GetSpellDiminishCategoryInfo(categoryID);
    if not addon.IsSecretValue(info) and type(info) == "table" then
        local texture = info.icon;
        if not addon.IsSecretValue(texture) and texture then return texture end
    end
    return C_Spell.GetSpellTexture(spellID);
end

local function GetPreviewCategories(config, preferredCategory)
    local enabled, byName = {}, {};
    local categoryEnum = Enum.SpellDiminishCategory or {};
    for _, category in ipairs(drCategories) do
        local id = categoryEnum[category[1]];
        if id ~= nil and IsCategoryEnabled(config, id) then
            enabled[#enabled + 1] = category;
            byName[category[1]] = category;
        end
    end

    local first = byName[preferredCategory or "Stun"] or byName.Stun or byName.Root or enabled[1];
    if not first then return {} end
    local second = byName[first[1] == "Root" and "Stun" or "Root"];
    if not second then second = enabled[1] ~= first and enabled[1] or enabled[2] end
    return { first, second };
end

local function StartPreviewCooldown(icon)
    SetDRCooldown(icon, GetTime() - addon.DR_WINDOW_DURATION + icon.previewRemaining);
end

local function StopPreview(widget, firstIndex)
    local icons = widget.sample.icons;
    for index = firstIndex or 1, #icons do
        local icon = icons[index];
        icon.key = nil;
        icon.previewActive = false;
        icon:Hide();
        icon.Cooldown:Clear();
    end
end

local function RefreshPreview(widget)
    if not widget.frame:IsVisible() or not SweepyBoop.db or not SpellDiminishStatusTrayItemMixin then return end

    local sample = widget.sample;
    local config, preferredCategory;
    if sample.nameplate then
        config, preferredCategory = GetNameplateConfig(), nameplatePreviewCategory;
        AnchorNameplateDR(sample.holder, sample.health, config);
    else
        config, preferredCategory = GetConfig(), previewCategory;
        AnchorDR(sample, sample.castBar, config);
    end
    local categories = GetPreviewCategories(config, preferredCategory);
    sample.canvas:SetAlpha(config.enabled and 1 or 0.45);
    widget.disabledText:SetShown(not config.enabled);
    StopPreview(widget, #categories + 1);

    for index, category in ipairs(categories) do
        local icon = sample.icons[index];
        if not icon then
            icon = CreateDRIcon(sample.holder);
            icon.previewRemaining = index == 1 and 4.5 or 8;
            SetDRState(icon, index == 2);
            icon.Cooldown:SetScript("OnCooldownDone", function()
                if icon.previewActive and widget.frame:IsVisible() then StartPreviewCooldown(icon) end
            end);
            sample.icons[index] = icon;
        end
        icon.key = index;
        icon.category = Enum.SpellDiminishCategory[category[1]];
        icon.stockTexture = GetPreviewTexture(icon.category, category[3]);
        StyleIcon(icon, config);
        icon:Show();
        if not icon.previewActive then
            icon.previewActive = true;
            StartPreviewCooldown(icon);
        end
    end
    LayoutIcons(sample);
end

local function CreatePreviewWidget(isNameplate)
    local frame = CreateFrame("Frame", nil, UIParent);
    frame:Hide();
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    label:SetPoint("TOPLEFT", 0, -4);
    local disabledText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
    disabledText:SetPoint("LEFT", label, "RIGHT", 8, 0);
    disabledText:SetText(addon.L["Disabled"]);

    local canvas = CreateFrame("Frame", nil, frame);
    canvas:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, isNameplate and -20 or -24);
    canvas:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 4);
    canvas:SetClipsChildren(true);
    local background = canvas:CreateTexture(nil, "BACKGROUND");
    background:SetAllPoints();
    background:SetColorTexture(0.08, 0.08, 0.1, 0.85);

    local holder = CreateFrame("Frame", nil, canvas);
    holder:SetSize(1, 1);
    local sample = { canvas = canvas, holder = holder, icons = {}, nameplate = isNameplate };
    if isNameplate then
        sample.health = addon.CreateNameplatePreviewHealthBar(canvas);
        sample.health:SetPoint("BOTTOM", canvas, "BOTTOM", 0, 4);
    else
        local unit = addon.CreateArenaPreviewUnitFrame(canvas);
        unit:SetPoint("CENTER", canvas, "CENTER", 62, 0);
        sample.castBar = CreateFrame("Frame", nil, canvas);
        sample.castBar:SetSize(1, 1);
        -- Stock places the cast bar 5 px left of the 34 px CC icon, which is 3 px left of the unit frame.
        sample.castBar:SetPoint("TOPRIGHT", unit, "LEFT", -42, -5);
    end

    local widget = { type = isNameplate and nameplatePreviewType or previewType, frame = frame, disabledText = disabledText, sample = sample };
    function widget:OnAcquire()
        self:SetFullWidth(true);
        self:SetHeight(isNameplate and 144 or previewHeight);
        previewWidgets[self] = true;
        RefreshPreview(self);
    end
    function widget:OnRelease()
        previewWidgets[self] = nil;
        StopPreview(self);
    end
    function widget:SetText(text) label:SetText(text) end
    function widget:SetFontObject(font) label:SetFontObject(font) end
    function widget:SetDisabled() end
    function widget:OnWidthSet() RefreshPreview(self) end
    frame:SetScript("OnShow", function() RefreshPreview(widget) end);
    frame:SetScript("OnHide", function() StopPreview(widget) end);
    return LibStub("AceGUI-3.0"):RegisterAsWidget(widget);
end

local AceGUI = LibStub("AceGUI-3.0");
AceGUI:RegisterWidgetType(previewType, function() return CreatePreviewWidget(false) end, 1);
AceGUI:RegisterWidgetType(nameplatePreviewType, function() return CreatePreviewWidget(true) end, 1);

function SweepyBoop:RefreshArenaDRFixed()
    for widget in pairs(previewWidgets) do RefreshPreview(widget) end

    local arena = CompactArenaFrame;
    if not arena or not arena.memberUnitFrames then
        RefreshNameplates(true);
        return;
    end
    if InCombatLockdown() then
        if eventFrame then eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
        RefreshNameplates(true);
        return;
    end

    local config = GetConfig();
    local track = config.enabled or GetNameplateConfig().enabled;
    for index, member in ipairs(arena.memberUnitFrames) do
        local tray = member.SpellDiminishStatusTray;
        local slot = slots[index];
        if slot and slot.tray ~= tray then
            DisableSlot(slot);
            slots[index] = nil;
            slot = nil;
        end
        if track and tray and tray.CreateTrayItemForCategory then
            if not slot then
                slot = CreateSlot(arena, tray);
                slots[index] = slot;
            end
            if not slot.enabled then
                slot.enabled = true;
                HookTrayItems(slot);
            end
            SetArenaReplacement(slot, config.enabled);
            if config.enabled then
                -- Keep the tray subscribed when its opponent becomes unseen.
                if tray:GetParent() == member then
                    slot.stockParent = member;
                    tray:SetParent(arena);
                end
                AnchorDR(slot, nil, config);
                for _, icon in ipairs(slot.icons) do
                    if icon.key then
                        if IsCategoryEnabled(config, icon.category) then
                            StyleIcon(icon, config);
                        else
                            ReleaseIcon(slot, icon);
                        end
                    end
                end
                LayoutIcons(slot);
            else
                ClearSlot(slot);
            end
        elseif slot then
            DisableSlot(slot);
        end
    end
    RefreshNameplates(true);
end

local function Refresh()
    SweepyBoop:RefreshArenaDRFixed();
end

local function HookArenaGeneration()
    if not generationHooked and CompactArenaFrame_Generate then
        generationHooked = true;
        hooksecurefunc("CompactArenaFrame_Generate", Refresh);
        eventFrame:UnregisterEvent("ADDON_LOADED");
    end
end

local function ClearAllSlots()
    for _, slot in pairs(slots) do ClearSource(slot) end
end

function SweepyBoop:SetupArenaDRFixed()
    if eventFrame then return end

    eventFrame = CreateFrame("Frame");
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE",
        "ARENA_OPPONENT_UPDATE", "ARENA_PREP_OPPONENT_SPECIALIZATIONS", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
        "UNIT_NAME_UPDATE", "UNIT_FACTION" }) do
        eventFrame:RegisterEvent(event);
    end
    eventFrame:SetScript("OnEvent", function(_, event, unit, reason)
        if event == "ADDON_LOADED" then
            HookArenaGeneration();
            Refresh();
        elseif event == "PLAYER_REGEN_ENABLED" then
            eventFrame:UnregisterEvent(event);
            Refresh();
        elseif event == "PLAYER_ENTERING_WORLD" then
            ClearAllSlots();
            Refresh();
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            DetachNameplate(displaysByUnit[unit]);
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            DetachNameplate(displaysByUnit[unit]);
            local config = GetNameplateConfig();
            if config.enabled and InArenaRound() and C_CVar.GetCVarBool(enemyDRCVar) then
                RefreshNameplate(C_NamePlate.GetNamePlateForUnit(unit), config);
            end
        elseif event == "ARENA_OPPONENT_UPDATE" then
            if reason == "cleared" then
                for index, slot in pairs(slots) do
                    if unit == "arena" .. index then ClearSource(slot); break end
                end
            else
                RefreshNameplates();
            end
        elseif event == "UNIT_NAME_UPDATE" or event == "UNIT_FACTION" then
            if not addon.IsSecretValue(unit) and unit and ( unit:match("^arena%d+$") or unit:match("^nameplate%d+$") ) then
                RefreshNameplates();
            end
        elseif event == "PVP_MATCH_COMPLETE" or event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" or not InArenaRound() then
            ClearAllSlots();
        else
            RefreshNameplates();
        end
    end);
    CVarCallbackRegistry:RegisterCallback(enemyDRCVar, function()
        if C_CVar.GetCVarBool(enemyDRCVar) then
            RefreshNameplates();
        else
            ClearAllSlots();
        end
    end, eventFrame);
    HookArenaGeneration();
    Refresh();
end

local function GetDROptions(getConfig, isNameplate)
    local function SetPreviewCategory(category)
        if isNameplate then
            nameplatePreviewCategory = category;
        else
            previewCategory = category;
        end
    end
    local function SetOption(info, value)
        getConfig()[info[#info]] = value;
        Refresh();
    end
    local function IsDisabled()
        return not getConfig().enabled;
    end
    local function MakeRange(order, name, min, max, step, relWidth)
        return { type = "range", order = order, name = name, min = min, max = max, step = step, disabled = IsDisabled,
            width = relWidth and "relative", relWidth = relWidth };
    end
    local L = addon.L;
    local args = {
        preview = { type = "description", order = 0, name = L["Preview"], width = "full",
            dialogControl = isNameplate and nameplatePreviewType or previewType },
        enabled = {
            type = "toggle", order = 1, name = L["Enabled"], width = "full",
            desc = L["Replaces Blizzard's arena DR icons with countdowns that stay visible through stealth. Blizzard's enemy diminishing returns setting must be enabled."],
        },
        offsetX = MakeRange(2, L["X offset"], -250, 250, 1, 0.33),
        offsetY = MakeRange(3, L["Y offset"], -150, 150, 1, 0.33),
        iconScale = MakeRange(4, L["Icon size"], 0.5, 2.5, 0.01, 0.33),
        decimalThreshold = MakeRange(5, L["Decimal Threshold"], 0, 20, 0.5),
        iconMode = {
            type = "select", order = 6, name = L["Icon source"], disabled = IsDisabled,
            values = { blizzard = L["Blizzard category icon"], static = L["Custom spell icons"] },
        },
    };
    if isNameplate then
        args.enabled.desc = L["Shows DR icons above enemy players in arenas. Blizzard's enemy diminishing returns setting must be enabled."];
        args.offsetX.relWidth, args.offsetY.relWidth = 0.24, 0.24;
        args.iconScale.order, args.iconScale.relWidth = 5, 0.29;
        args.decimalThreshold.order = 6;
        args.decimalThreshold.width, args.decimalThreshold.relWidth = "relative", 0.29;
        args.iconMode.order = 7;
        args.iconMode.width, args.iconMode.relWidth = "relative", 0.40;
        local directions = { left = L["Left"], center = L["Center"], right = L["Right"] };
        local sorting = { "left", "center", "right" };
        args.anchor = { type = "select", order = 4, name = L["Anchor"], values = directions, sorting = sorting,
            disabled = IsDisabled, width = "relative", relWidth = 0.24 };
        args.flow = { type = "select", order = 4.1, name = L["Grow direction"], values = directions, sorting = sorting,
            disabled = IsDisabled, width = "relative", relWidth = 0.24 };
    end
    args.iconScale.isPercent = true;
    args.decimalThreshold.desc = L["Set to 0 for whole seconds only."];
    args.iconMode.desc = L["Blizzard's arena DR updates provide a category, not the last spell that triggered it."];

    local categoryEnum = Enum.SpellDiminishCategory or {};
    local categoryToggles = {};
    for order, category in ipairs(drCategories) do
        local categoryName, label = category[1], L[category[2]];
        local value = categoryEnum[categoryName];
        if value ~= nil then
            local key = tostring(value);
            categoryToggles[key] = {
                type = "toggle", order = order, name = label,
                get = function() return IsCategoryEnabled(getConfig(), value) end,
                set = function(_, enabled)
                    getConfig().disabledCategories[key] = not enabled;
                    if enabled then SetPreviewCategory(categoryName) end
                    Refresh();
                end,
            };
            args["spell" .. key] = {
                type = "input", order = 10 + order, name = L["%s spell ID"]:format(label),
                desc = L["Leave blank to use Blizzard's category icon."], disabled = IsDisabled,
                hidden = function() return getConfig().iconMode ~= "static" end,
                get = function() return tostring(getConfig().spellIDs[key] or "") end,
                validate = function(_, text)
                    if text:match("^%s*$") then return true end
                    local spellID = tonumber(text:match("^%s*(%d+)%s*$"));
                    return (spellID and spellID > 0 and spellID <= 4294967295 and C_Spell.GetSpellTexture(spellID) ~= nil)
                        or L["Enter a valid spell ID, or leave blank to use Blizzard's icon."];
                end,
                set = function(_, text)
                    getConfig().spellIDs[key] = tonumber(text);
                    SetPreviewCategory(categoryName);
                    Refresh();
                end,
            };
        end
    end
    if next(categoryToggles) then
        args.categories = {
            type = "group", order = 20, name = L["DR Categories"], inline = true,
            disabled = IsDisabled, args = categoryToggles,
        };
    end

    return {
        type = "group", order = isNameplate and 2 or 1, name = L[isNameplate and "Nameplates" or "Arena frames"], args = args,
        get = function(info) return getConfig()[info[#info]] end,
        set = SetOption,
    };
end

function addon.GetArenaDRFixedOptions()
    return GetDROptions(GetConfig, false);
end

function addon.GetNameplateDROptions()
    return GetDROptions(GetNameplateConfig, true);
end
