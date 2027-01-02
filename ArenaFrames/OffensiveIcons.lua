local _, addon = ...;

if not addon.PROJECT_MAINLINE then return end

local style = addon.ARENA_OFFENSIVE_ICON_STYLE;
local baseIconSize = style.BASE_SIZE;
local slots = {};
local eventFrame;
local generationHooked;
local layoutPending;
local thresholdPending;

local anchorPoints = {
    LEFT = { "LEFT", "LEFT" },
    CENTER = { "CENTER", "CENTER" },
    RIGHT = { "RIGHT", "RIGHT" },
    TOP = { "BOTTOM", "TOP" },
    BOTTOM = { "TOP", "BOTTOM" },
};

-- Bottom to top. Use Blizzard's filters and sort, not Lua inspection of arena auras.
local categories = {
    { "External", "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE", { 0.22, 0.53, 0.93, 1 } },
    { "Defensive", "HELPFUL|BIG_DEFENSIVE", { 0.22, 0.53, 0.93, 1 } },
    { "Important", "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE", style.HIGHLIGHT_COLOR },
    { "CrowdControl", "HARMFUL|CROWD_CONTROL", { 0.92, 0.19, 0.15, 1 } },
};

local function GetConfig()
    return SweepyBoop.db.profile.arenaFrames;
end

function addon.AnchorArenaBigAura(frame, member, stockIcon, config)
    local points = anchorPoints[config.arenaOffensiveIconAnchor];
    local scale = ( config.arenaOffensiveIconSize or style.DEFAULT_DISPLAY_SIZE ) / baseIconSize;
    frame:SetScale(scale);
    frame:ClearAllPoints();
    frame:SetPoint(
        points and points[1] or "CENTER",
        points and member or stockIcon,
        points and points[2] or "CENTER",
        ( config.arenaOffensiveIconOffsetX or 0 ) / scale,
        ( config.arenaOffensiveIconOffsetY or 0 ) / scale
    );
end

function addon.SetArenaBigAuraDecimalThreshold(cooldown, seconds)
    -- Blizzard's FrameAPICooldownDocumentation declares Seconds, despite the method name.
    -- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICooldownDocumentation.lua#L379-L387
    cooldown:SetCountdownMillisecondsThreshold(seconds or 0);
end

local function CreateAuraVisual(frame, backdropColor)
    frame:SetSize(baseIconSize, baseIconSize);

    local backdrop = frame:CreateTexture(nil, "BACKGROUND");
    backdrop:SetAllPoints(frame);
    backdrop:SetColorTexture(unpack(backdropColor));

    local icon = frame:CreateTexture(nil, "ARTWORK");
    icon:SetPoint("TOPLEFT", frame, "TOPLEFT", style.ICON_INSET, -style.ICON_INSET);
    icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -style.ICON_INSET, style.ICON_INSET);
    icon:SetTexCoord(unpack(style.ICON_TEX_COORDS));

    local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate");
    cooldown:SetAllPoints(icon);
    cooldown:SetDrawBling(false);
    cooldown:SetDrawSwipe(true);
    cooldown:SetReverse(true);
    cooldown:SetHideCountdownNumbers(false);
    cooldown:SetSwipeColor(0, 0, 0, style.COOLDOWN_SWIPE_ALPHA);
    local text = cooldown:GetCountdownFontString();
    if text then
        local font, _, flags = text:GetFont();
        if font then
            text:SetFont(font, math.floor(baseIconSize * addon.COUNTDOWN_FONT_SIZE_COEFFICIENT), flags);
        end
    end
    return icon, cooldown, backdrop;
end

-- Shared with raid-frame Big Buffs; keep their existing shadow and edge styling.
function addon.CreateImportantAuraVisual(frame, shadowTexture)
    local icon, cooldown, backdrop = CreateAuraVisual(frame, style.BACKDROP_COLOR);
    local shadow = frame:CreateTexture(nil, "OVERLAY", nil, 2);
    shadow:SetTexture(shadowTexture or style.SHADOW_TEXTURE);
    shadow:SetTexCoord(unpack(style.SHADOW_TEX_COORDS));
    shadow:SetHorizTile(false);
    shadow:SetVertTile(false);
    shadow:SetAlpha(style.SHADOW_ALPHA);
    shadow:SetSize(style.SHADOW_SIZE, style.SHADOW_SIZE);
    shadow:SetPoint("CENTER", frame, "CENTER", style.SHADOW_OFFSET_X, style.SHADOW_OFFSET_Y);
    cooldown:SetDrawEdge(true);
    cooldown:SetEdgeTexture(style.COOLDOWN_EDGE_TEXTURE);
    addon.SetArenaBigAuraDecimalThreshold(cooldown, 0);
    return icon, cooldown, backdrop, shadow;
end

function addon.CreateArenaBigAuraVisual(frame, borderColor)
    local icon, cooldown = CreateAuraVisual(frame, borderColor or style.HIGHLIGHT_COLOR);
    -- Every layer has the same opaque bounds so only its highest-priority aura is visible.
    cooldown:SetDrawEdge(false);
    cooldown:SetUsingParentLevel(true);
    return icon, cooldown;
end

local function CreateSlot(member, stockIcon, unit, threshold)
    local root = CreateFrame("Frame", nil, member);
    root:SetSize(baseIconSize, baseIconSize);
    root:Hide();

    local container = CreateFrame("AuraContainer", nil, root, "CustomAuraContainerTemplate");
    container:SetAllPoints(root);
    container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None);
    container:SetEditModePreviewEnabled(false);

    local baseLevel = container:GetFrameLevel();
    local cooldowns = {};
    for priority, category in ipairs(categories) do
        -- AddAuraSlot selects at most one aura. Buttons overlap exactly; the fixed levels
        -- decide cross-category priority without querying the buttons' secret visibility.
        -- Leave room for each button's child cooldown below the next button.
        local level = baseLevel + 3 * priority;
        container:AddAuraSlot(category[1], category[2], {
            sortMethod = AuraContainerSortMethod.AuraInstanceIDOnly,
            sortDirection = AuraContainerSortDirection.Reverse,
            initializeFrame = function(button)
                button:SetPoint("CENTER", container, "CENTER");
                button:SetFrameLevel(level);
                button:SetMouseClickEnabled(false);
                button:SetMouseMotionEnabled(false);
                local icon, cooldown = addon.CreateArenaBigAuraVisual(button, category[3]);
                addon.SetArenaBigAuraDecimalThreshold(cooldown, threshold);
                button:SetIcon(icon);
                button:SetDurationCooldown(cooldown);
                cooldowns[priority] = cooldown;
            end,
        });
    end
    container:SetUnit(unit);
    return { root = root, container = container, stock = stockIcon, cooldowns = cooldowns, threshold = threshold };
end

local function SetReplacementShown(slot, shown)
    if shown then
        if slot.stockAlpha ~= nil then return end
        local alpha, mouseMotion = slot.stock:GetAlpha(), slot.stock:IsMouseMotionEnabled();
        if addon.IsSecretValue(alpha) or addon.IsSecretValue(mouseMotion) then return end
        -- Leave the stock LoC updates and cast-bar anchor alone. Mute only the visual and
        -- prevent an invisible tooltip hit target, then restore both on disable.
        slot.stockAlpha, slot.stockMouseMotion = alpha, mouseMotion;
        slot.stock:SetAlpha(0);
        slot.stock:SetMouseMotionEnabled(false);
        slot.root:Show();
    else
        slot.root:Hide();
        if slot.stockAlpha ~= nil then
            slot.stock:SetAlpha(slot.stockAlpha);
            slot.stock:SetMouseMotionEnabled(slot.stockMouseMotion);
            slot.stockAlpha, slot.stockMouseMotion = nil, nil;
        end
    end
end

local function RefreshReplacement()
    if InCombatLockdown() then
        layoutPending = true;
        return;
    end
    layoutPending, thresholdPending = false, false;
    local arena = CompactArenaFrame;
    local members = arena and arena.memberUnitFrames;
    local config = GetConfig();
    local enabled = config.arenaOffensiveIconsEnabled and addon.IsUsingRealAuraData();
    local threshold = config.arenaOffensiveIconDecimalThreshold or 0;

    for index = 1, addon.MAX_ARENA_SIZE do
        local member = members and members[index];
        local stock = member and member.DebuffFrame;
        local unit = "arena" .. index;
        local slot = slots[unit];
        if slot and ( slot.stock ~= stock or slot.root:GetParent() ~= member ) then
            SetReplacementShown(slot, false);
            slots[unit] = nil;
            slot = nil;
        end
        if enabled and stock and not stock:IsForbidden() then
            if not slot then
                slot = CreateSlot(member, stock, unit, threshold);
                slots[unit] = slot;
            end
            addon.AnchorArenaBigAura(slot.root, member, stock, config);
            if slot.threshold ~= threshold then
                if C_Secrets.ShouldAurasBeSecret() then
                    thresholdPending = true;
                else
                    for _, cooldown in ipairs(slot.cooldowns) do
                        addon.SetArenaBigAuraDecimalThreshold(cooldown, threshold);
                    end
                    slot.threshold = threshold;
                end
            end
            SetReplacementShown(slot, true);
        elseif slot then
            SetReplacementShown(slot, false);
        end
    end
end

function SweepyBoop:UpdateArenaOffensiveIcons()
    RefreshReplacement();
    addon.RefreshArenaOffensiveIconPreviewWidgets();
end

local function HookArenaGeneration()
    if not generationHooked and CompactArenaFrame_Generate then
        generationHooked = true;
        hooksecurefunc("CompactArenaFrame_Generate", RefreshReplacement);
        eventFrame:UnregisterEvent("ADDON_LOADED");
        return true;
    end
end

function SweepyBoop:SetupArenaOffensiveIcons()
    if not eventFrame then
        eventFrame = CreateFrame("Frame");
        eventFrame:RegisterEvent("ADDON_LOADED");
        eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD");
        eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED");
        eventFrame:RegisterEvent("ARENA_OPPONENT_UPDATE");
        eventFrame:SetScript("OnEvent", function(_, event, unit)
            if event == "ADDON_LOADED" then
                if HookArenaGeneration() then RefreshReplacement() end
            elseif event == "ARENA_OPPONENT_UPDATE" then
                -- An arena token can change occupants without its string changing. The
                -- container takes care of UNIT_AURA; explicitly refresh on token updates.
                local slot = slots[unit];
                if slot and slot.stockAlpha ~= nil then slot.container:UpdateAllAuras() end
            elseif event ~= "PLAYER_REGEN_ENABLED" or layoutPending or thresholdPending then
                RefreshReplacement();
            end
        end);
        HookArenaGeneration();
        addon.RegisterAuraDataProviderListener("ArenaOffensiveIcons", RefreshReplacement);
        addon.RegisterAuraRestrictionListener("ArenaOffensiveIcons", function()
            if thresholdPending then RefreshReplacement() end
        end);
    end
    RefreshReplacement();
end
