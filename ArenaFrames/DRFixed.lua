local _, addon = ...;

local enemyDRCVar = "spellDiminishPVPEnemiesEnabled";
local slots = {};
local eventFrame;
local generationHooked;
local previewWidgets = setmetatable({}, { __mode = "k" });
local previewCategory;
local previewType = "ArenaDRFixedPreview-SweepyBoop";
local drIconBaseSize = 26; -- SpellDiminishStatusTrayItemTemplate

local function GetConfig()
    return SweepyBoop.db.profile.arenaFrames.drFixed;
end

local function IsCategoryEnabled(config, category)
    return category == nil or not config.disabledCategories[tostring(category)];
end

local function InArenaRound()
    return C_PvP.IsMatchConsideredArena() and C_PvP.GetActiveMatchState() == Enum.PvPMatchState.Engaged;
end

local function LayoutIcons(slot)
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

local function StartTimer(slot, source)
    if not slot.enabled or source.isEditModePreview or not InArenaRound() or not C_CVar.GetCVarBool(enemyDRCVar) then return end

    local config = GetConfig();
    local key, category, texture = GetSourceKey(source);
    if not IsCategoryEnabled(config, category) then return end

    local icon = slot.active[key];
    local isNew = not icon;
    if isNew then
        icon = AcquireIcon(slot);
        icon.key = key;
        slot.active[key] = icon;
    end
    icon.category = category;
    icon.stockTexture = texture;
    StyleIcon(icon, config);
    SetDRState(icon, source.ImmunityIndicator:IsShown());
    if isNew then LayoutIcons(slot) end
    icon:Show();
    SetDRCooldown(icon, GetTime());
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
                local icon = slot.active[GetSourceKey(source)];
                if icon then SetDRState(icon, immune) end
            end);
        end
    end
end

local function CreateSlot(arena, tray)
    local holder = CreateFrame("Frame", nil, arena);
    holder:SetSize(1, 1);
    local slot = { tray = tray, holder = holder, icons = {}, active = {}, hooked = {} };
    -- Blizzard creates and shows the pooled item before UpdateState starts its first cooldown.
    -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_SpellDiminishUI/Blizzard_SpellDiminishUITemplates.lua#L127-L142
    hooksecurefunc(tray, "CreateTrayItemForCategory", function()
        if slot.enabled then HookTrayItems(slot) end
    end);
    return slot;
end

local function DisableSlot(slot)
    if not slot.enabled then return end
    slot.enabled = false;
    if slot.stockParent and slot.tray:GetParent() == slot.holder:GetParent() then
        slot.tray:SetParent(slot.stockParent);
    end
    slot.stockParent = nil;
    slot.tray:SetAlpha(slot.originalAlpha);
    slot.originalAlpha = nil;
    ClearSlot(slot);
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

local function GetPreviewCategories(config)
    local enabled, byName = {}, {};
    local categoryEnum = Enum.SpellDiminishCategory or {};
    for _, category in ipairs(drCategories) do
        local id = categoryEnum[category[1]];
        if id ~= nil and IsCategoryEnabled(config, id) then
            enabled[#enabled + 1] = category;
            byName[category[1]] = category;
        end
    end

    local first = byName[previewCategory or "Stun"] or byName.Stun or byName.Root or enabled[1];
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

    local config = GetConfig();
    local sample = widget.sample;
    local categories = GetPreviewCategories(config);
    AnchorDR(sample, sample.castBar, config);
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

local function CreatePreviewWidget()
    local frame = CreateFrame("Frame", nil, UIParent);
    frame:Hide();
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    label:SetPoint("TOPLEFT", 0, -4);
    local disabledText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
    disabledText:SetPoint("LEFT", label, "RIGHT", 8, 0);
    disabledText:SetText(addon.L["Disabled"]);

    local canvas = CreateFrame("Frame", nil, frame);
    canvas:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -24);
    canvas:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 4);
    canvas:SetClipsChildren(true);
    local background = canvas:CreateTexture(nil, "BACKGROUND");
    background:SetAllPoints();
    background:SetColorTexture(0.08, 0.08, 0.1, 0.85);

    local unit = addon.CreateArenaPreviewUnitFrame(canvas);
    unit:SetPoint("CENTER", canvas, "CENTER", 62, 0);
    local castBar = CreateFrame("Frame", nil, canvas);
    castBar:SetSize(1, 1);
    -- Stock places the cast bar 5 px left of the 34 px CC icon, which is 3 px left of the unit frame.
    castBar:SetPoint("TOPRIGHT", unit, "LEFT", -42, -5);

    local holder = CreateFrame("Frame", nil, canvas);
    holder:SetSize(1, 1);
    local widget = { type = previewType, frame = frame, disabledText = disabledText,
        sample = { canvas = canvas, castBar = castBar, holder = holder, icons = {} } };
    function widget:OnAcquire()
        self:SetFullWidth(true);
        self:SetHeight(previewHeight);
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

LibStub("AceGUI-3.0"):RegisterWidgetType(previewType, CreatePreviewWidget, 1);

function SweepyBoop:RefreshArenaDRFixed()
    for widget in pairs(previewWidgets) do RefreshPreview(widget) end

    local arena = CompactArenaFrame;
    if not arena or not arena.memberUnitFrames then return end
    if InCombatLockdown() then
        if eventFrame then eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return;
    end

    local config = GetConfig();
    for index, member in ipairs(arena.memberUnitFrames) do
        local tray = member.SpellDiminishStatusTray;
        local slot = slots[index];
        if slot and slot.tray ~= tray then
            DisableSlot(slot);
            slots[index] = nil;
            slot = nil;
        end
        if config.enabled and tray and tray.CreateTrayItemForCategory and member.CastingBarFrame then
            if not slot then
                slot = CreateSlot(arena, tray);
                slots[index] = slot;
            end
            if not slot.enabled then
                slot.originalAlpha = tray:GetAlpha();
                slot.enabled = true;
                HookTrayItems(slot);
            end
            -- The member hides when its opponent becomes unseen. Tray OnHide unregisters DR updates and clears its pool.
            -- Keep the tray under the arena root instead, and hide only its visuals with alpha.
            -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_SpellDiminishUI/Blizzard_SpellDiminishUITemplates.lua#L47-L62
            tray:SetAlpha(0);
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
        elseif slot then
            DisableSlot(slot);
        end
    end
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
    for _, slot in pairs(slots) do ClearSlot(slot) end
end

function SweepyBoop:SetupArenaDRFixed()
    if eventFrame then return end

    eventFrame = CreateFrame("Frame");
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD",
        "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE", "ARENA_OPPONENT_UPDATE" }) do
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
        elseif event == "ARENA_OPPONENT_UPDATE" then
            if reason ~= "cleared" then return end
            for index, slot in pairs(slots) do
                if unit == "arena" .. index then
                    ClearSlot(slot);
                    break;
                end
            end
        elseif event == "PVP_MATCH_COMPLETE" or not InArenaRound() then
            ClearAllSlots();
        end
    end);
    CVarCallbackRegistry:RegisterCallback(enemyDRCVar, function()
        if not C_CVar.GetCVarBool(enemyDRCVar) then ClearAllSlots() end
    end, eventFrame);
    HookArenaGeneration();
    Refresh();
end

function addon.GetArenaDRFixedOptions()
    local function SetOption(info, value)
        GetConfig()[info[#info]] = value;
        Refresh();
    end
    local function IsDisabled()
        return not GetConfig().enabled;
    end
    local function MakeRange(order, name, min, max, step, relWidth)
        return { type = "range", order = order, name = name, min = min, max = max, step = step, disabled = IsDisabled,
            width = relWidth and "relative", relWidth = relWidth };
    end
    local L = addon.L;
    local args = {
        preview = { type = "description", order = 0, name = L["Preview"], width = "full", dialogControl = previewType },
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
                get = function() return IsCategoryEnabled(GetConfig(), value) end,
                set = function(_, enabled)
                    GetConfig().disabledCategories[key] = not enabled or nil;
                    if enabled then previewCategory = categoryName end
                    Refresh();
                end,
            };
            args["spell" .. key] = {
                type = "input", order = 10 + order, name = L["%s spell ID"]:format(label),
                desc = L["Leave blank to use Blizzard's category icon."], disabled = IsDisabled,
                hidden = function() return GetConfig().iconMode ~= "static" end,
                get = function() return tostring(GetConfig().spellIDs[key] or "") end,
                validate = function(_, text)
                    if text:match("^%s*$") then return true end
                    local spellID = tonumber(text:match("^%s*(%d+)%s*$"));
                    return (spellID and spellID > 0 and spellID <= 4294967295 and C_Spell.GetSpellTexture(spellID) ~= nil)
                        or L["Enter a valid spell ID, or leave blank to use Blizzard's icon."];
                end,
                set = function(_, text)
                    GetConfig().spellIDs[key] = tonumber(text);
                    previewCategory = categoryName;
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
        type = "group", order = 1, name = L["Arena frames"], args = args,
        get = function(info) return GetConfig()[info[#info]] end,
        set = SetOption,
    };
end
