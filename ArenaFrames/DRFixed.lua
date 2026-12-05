local _, addon = ...;

local enemyDRCVar = "spellDiminishPVPEnemiesEnabled";
local slots = {};
local eventFrame;
local generationHooked;

local function GetConfig()
    return SweepyBoop.db.profile.arenaFrames.drFixed;
end

local function InArenaRound()
    return C_PvP.IsMatchConsideredArena() and C_PvP.GetActiveMatchState() == Enum.PvPMatchState.Engaged;
end

local function LayoutIcons(slot)
    local nextIcon;
    for index = #slot.icons, 1, -1 do
        local icon = slot.icons[index];
        if icon.key then
            icon:ClearAllPoints();
            if nextIcon then
                icon:SetPoint("RIGHT", nextIcon, "LEFT", -2, 0);
            else
                icon:SetPoint("BOTTOMRIGHT", slot.holder, "BOTTOMRIGHT", -2, 2);
            end
            nextIcon = icon;
        end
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

local function AcquireIcon(slot)
    for _, icon in ipairs(slot.icons) do
        if not icon.key then return icon end
    end

    local icon = CreateFrame("Frame", nil, slot.holder, "SpellDiminishStatusTrayItemTemplate");
    icon:Hide();
    icon.ImmunityIndicator:Show();
    icon.Cooldown:SetHideCountdownNumbers(false);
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

local function StartTimer(slot, source)
    if not slot.enabled or source.isEditModePreview or not InArenaRound() or not C_CVar.GetCVarBool(enemyDRCVar) then return end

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

    local icon = slot.active[key];
    local isNew = not icon;
    if isNew then
        icon = AcquireIcon(slot);
        icon.key = key;
        slot.active[key] = icon;
    end
    icon.category = category;
    icon.stockTexture = texture;
    StyleIcon(icon, GetConfig());
    -- Pass the native immunity flag to a secret-compatible UI setter without branching on it.
    -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleRegionAPIDocumentation.lua#L134-L145
    icon.ImmunityIndicator:SetAlphaFromBoolean(source.ImmunityIndicator:IsShown(), 1, 0);
    if isNew then LayoutIcons(slot) end
    icon:Show();
    icon.Cooldown:SetCooldown(GetTime(), addon.DR_WINDOW_DURATION);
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
    slot.tray:SetAlpha(slot.originalAlpha);
    slot.originalAlpha = nil;
    ClearSlot(slot);
end

function SweepyBoop:RefreshArenaDRFixed()
    local arena = CompactArenaFrame;
    if not arena or not arena.memberUnitFrames then return end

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
            -- Alpha hides the stock visuals without triggering the tray's OnHide cleanup.
            -- https://github.com/Gethe/wow-ui-source/blob/440c243e0/Interface/AddOns/Blizzard_SpellDiminishUI/Blizzard_SpellDiminishUITemplates.lua#L58-L62
            tray:SetAlpha(0);
            slot.holder:ClearAllPoints();
            slot.holder:SetPoint("BOTTOMRIGHT", member.CastingBarFrame, "TOPRIGHT", config.offsetX, 2 + config.offsetY);
            for _, icon in ipairs(slot.icons) do
                if icon.key then StyleIcon(icon, config) end
            end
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
    local function MakeRange(order, name, min, max, step)
        return { type = "range", order = order, name = name, min = min, max = max, step = step, disabled = IsDisabled };
    end
    local L = addon.L;
    local args = {
        enabled = {
            type = "toggle", order = 1, name = L["Enabled"], width = "full",
            desc = L["Replaces Blizzard's arena DR icons with countdowns that stay visible through stealth. Blizzard's enemy diminishing returns setting must be enabled."],
        },
        offsetX = MakeRange(2, L["X offset"], -250, 250, 1),
        offsetY = MakeRange(3, L["Y offset"], -150, 150, 1),
        decimalThreshold = MakeRange(4, L["Decimal Threshold"], 0, 20, 0.5),
        iconMode = {
            type = "select", order = 5, name = L["Icon source"], disabled = IsDisabled,
            values = { blizzard = L["Blizzard category icon"], static = L["Custom spell icons"] },
        },
    };
    args.decimalThreshold.desc = L["Set to 0 for whole seconds only."];
    args.iconMode.desc = L["Blizzard's arena DR updates provide a category, not the last spell that triggered it."];

    local categories = {
        { "Root", L["Root"] }, { "Taunt", L["Taunt"] }, { "Stun", L["Stun"] }, { "AoEKnockback", L["AoE knockback"] },
        { "Incapacitate", L["Incapacitate"] }, { "Disorient", L["Disorient"] }, { "Silence", L["Silence"] }, { "Disarm", L["Disarm"] },
    };
    for order, category in ipairs(categories) do
        local value = Enum.SpellDiminishCategory and Enum.SpellDiminishCategory[category[1]];
        if value ~= nil then
            local key = tostring(value);
            args["spell" .. key] = {
                type = "input", order = 10 + order, name = L["%s spell ID"]:format(category[2]),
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
                    Refresh();
                end,
            };
        end
    end

    return {
        type = "group", order = 3, name = L["DR Fixed"], args = args,
        get = function(info) return GetConfig()[info[#info]] end,
        set = SetOption,
    };
end
