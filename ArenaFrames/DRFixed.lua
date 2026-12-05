local _, addon = ...;

local slots = {};
local itemStyles = setmetatable({}, { __mode = "k" });
local eventFrame;
local generationHooked;
local refreshPending;

local function GetConfig()
    return SweepyBoop.db.profile.arenaFrames.drFixed;
end

local function StyleItem(item, config)
    local style = itemStyles[item];
    if not config then
        if style then
            if style.icon then style.icon:Hide() end
            if style.decimalThreshold ~= nil then
                item.Cooldown:SetCountdownMillisecondsThreshold(style.decimalThreshold);
                style.decimalThreshold = nil;
            end
        end
        return;
    end

    if not style then
        style = {};
        itemStyles[item] = style;
    end
    if style.decimalThreshold == nil then
        style.decimalThreshold = item.Cooldown:GetCountdownMillisecondsThreshold();
    end
    item.Cooldown:SetCountdownMillisecondsThreshold(config.decimalThreshold);

    local texture;
    if config.iconMode == "static" then
        local categoryInfo = item.categoryInfo;
        if not addon.IsSecretValue(categoryInfo) and type(categoryInfo) == "table" then
            local category = categoryInfo.category;
            if not addon.IsSecretValue(category) and type(category) == "number" then
                local spellID = config.spellIDs[tostring(category)];
                if spellID then texture = C_Spell.GetSpellTexture(spellID) end
            end
        end
    end

    if texture and not style.icon then
        style.icon = item:CreateTexture(nil, "OVERLAY", nil, 1);
        style.icon:SetAllPoints(item.Icon);
    end
    if style.icon then
        style.icon:SetTexture(texture);
        style.icon:SetShown(texture ~= nil);
    end
end

local function StyleTray(slot, config)
    for _, item in ipairs({ slot.tray:GetChildren() }) do
        if item.Icon and item.Cooldown and item.GetCategory and item.Cooldown.SetCountdownMillisecondsThreshold then
            StyleItem(item, config);
        end
    end
end

local function UpdateVisibility(slot)
    if not slot.enabled then return end

    local inMatch = C_PvP.IsMatchConsideredArena() and C_PvP.GetActiveMatchState() == Enum.PvPMatchState.Engaged;
    local inPreview = EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() and slot.member:IsShown();
    slot.holder:SetShown(inMatch or not not inPreview);
end

local function CreateSlot(arena, member, tray)
    local slot = { member = member, tray = tray, holder = CreateFrame("Frame", nil, arena) };
    slot.holder:Hide();
    hooksecurefunc(tray, "RefreshTrayLayout", function()
        if slot.enabled and tray:GetParent() == slot.holder then StyleTray(slot, slot.config) end
    end);
    member:HookScript("OnShow", function() UpdateVisibility(slot) end);
    member:HookScript("OnHide", function() UpdateVisibility(slot) end);
    return slot;
end

local function ApplyConfig(arena, member, index, config)
    local tray = member.SpellDiminishStatusTray;
    if not tray or not member.CastingBarFrame then return end

    local slot = slots[index];
    local parent = tray:GetParent();
    if parent ~= member and (not slot or parent ~= slot.holder) then return end

    if not config.enabled then
        if not slot or not slot.enabled then return end
        slot.enabled = false;
        slot.config = nil;
        StyleTray(slot);
        tray:SetParent(member);
        local anchor = slot.originalAnchor;
        tray:ClearAllPoints();
        tray:SetPoint(unpack(anchor));
        slot.holder:Hide();
        return;
    end

    if not slot then
        slot = CreateSlot(arena, member, tray);
        slots[index] = slot;
    end
    if not slot.enabled then
        slot.originalAnchor = { tray:GetPoint(1) };
    end

    slot.config = config;
    slot.enabled = true;
    UpdateVisibility(slot);
    if parent ~= slot.holder then
        tray:SetParent(slot.holder);
        tray:UpdateShownState();
    end
    local point, relativeTo, relativePoint, x, y = unpack(slot.originalAnchor);
    tray:ClearAllPoints();
    tray:SetPoint(point, relativeTo, relativePoint, x + config.offsetX, y + config.offsetY);
    StyleTray(slot, config);
end

function SweepyBoop:RefreshArenaDRFixed()
    if InCombatLockdown() then
        refreshPending = true;
        return;
    end
    refreshPending = false;

    local arena = CompactArenaFrame;
    if not arena or not arena.memberUnitFrames then return end

    local config = GetConfig();
    for index, member in ipairs(arena.memberUnitFrames) do
        ApplyConfig(arena, member, index, config);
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

function SweepyBoop:SetupArenaDRFixed()
    if eventFrame then return end

    eventFrame = CreateFrame("Frame");
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
        "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE", "ARENA_OPPONENT_UPDATE" }) do
        eventFrame:RegisterEvent(event);
    end
    eventFrame:SetScript("OnEvent", function(_, event, unit, reason)
        if event == "ADDON_LOADED" then
            HookArenaGeneration();
            Refresh();
        elseif event == "PLAYER_REGEN_ENABLED" then
            if refreshPending then Refresh() end
        elseif event == "PLAYER_ENTERING_WORLD" then
            for _, slot in pairs(slots) do
                if slot.enabled then slot.holder:Hide() end
            end
            Refresh();
        elseif event == "ARENA_OPPONENT_UPDATE" then
            if reason ~= "cleared" then return end
            for index, slot in pairs(slots) do
                if slot.enabled and unit == "arena" .. index then
                    slot.holder:Hide();
                    UpdateVisibility(slot);
                    break;
                end
            end
        elseif event == "PVP_MATCH_COMPLETE" then
            for _, slot in pairs(slots) do
                if slot.enabled then slot.holder:Hide() end
            end
        else
            for _, slot in pairs(slots) do UpdateVisibility(slot) end
        end
    end);
    for _, event in ipairs({ "EditMode.Enter", "EditMode.Exit" }) do
        EventRegistry:RegisterCallback(event, function()
            for _, slot in pairs(slots) do UpdateVisibility(slot) end
        end, eventFrame);
    end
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
    local args = {
        enabled = {
            type = "toggle", order = 1, name = "Enable DR Fixed", width = "full",
            desc = "Keeps Blizzard arena DR timers visible through stealth. Blizzard's enemy diminishing returns setting still controls whether icons are shown. Changes made in combat apply after combat.",
        },
        offsetX = MakeRange(2, "X offset", -250, 250, 1),
        offsetY = MakeRange(3, "Y offset", -150, 150, 1),
        decimalThreshold = MakeRange(4, "Show decimals below (seconds)", 0, 20, 0.5),
        iconMode = {
            type = "select", order = 5, name = "Icon source", disabled = IsDisabled,
            values = { blizzard = "Blizzard category icon", static = "Custom spell icons" },
        },
    };
    args.decimalThreshold.desc = "Set to 0 for whole seconds only.";
    args.iconMode.desc = "Blizzard's arena DR updates provide a category, not the last spell that triggered it.";

    local categories = {
        { "Root", "Root" }, { "Taunt", "Taunt" }, { "Stun", "Stun" }, { "AoEKnockback", "AoE knockback" },
        { "Incapacitate", "Incapacitate" }, { "Disorient", "Disorient" }, { "Silence", "Silence" }, { "Disarm", "Disarm" },
    };
    for order, category in ipairs(categories) do
        local value = Enum.SpellDiminishCategory and Enum.SpellDiminishCategory[category[1]];
        if value ~= nil then
            local key = tostring(value);
            args["spell" .. key] = {
                type = "input", order = 10 + order, name = category[2] .. " spell ID",
                desc = "Leave blank to use Blizzard's category icon.", disabled = IsDisabled,
                hidden = function() return GetConfig().iconMode ~= "static" end,
                get = function() return tostring(GetConfig().spellIDs[key] or "") end,
                validate = function(_, text)
                    if text:match("^%s*$") then return true end
                    local spellID = tonumber(text:match("^%s*(%d+)%s*$"));
                    return (spellID and spellID > 0 and spellID <= 4294967295 and C_Spell.GetSpellTexture(spellID) ~= nil)
                        or "Enter a valid spell ID, or leave blank to use Blizzard's icon.";
                end,
                set = function(_, text)
                    GetConfig().spellIDs[key] = tonumber(text);
                    Refresh();
                end,
            };
        end
    end

    return {
        type = "group", order = 3, name = "DR Fixed", args = args,
        get = function(info) return GetConfig()[info[#info]] end,
        set = SetOption,
    };
end
