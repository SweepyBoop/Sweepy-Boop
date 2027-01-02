local _, addon = ...;

if not addon.PROJECT_MAINLINE then return end

local style = addon.ARENA_OFFENSIVE_ICON_STYLE;
local baseIconSize = style.BASE_SIZE;
local slots = {};
local eventFrame;
local generationHooked;
local layoutPending;
local stylePending;
local roundedShape = addon.INTERFACE_SWEEPY .. "Art/ArenaBigAuraRounded";
local defensiveColors = addon.DEFENSIVE_AURA_BORDER_COLORS;

-- Bottom to top: later slots cover earlier ones at the same position. These are
-- Blizzard's aura filters, not spell-ID lists. `!` excludes a classification so
-- an important defensive remains a defensive and a major one wins over external.
-- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_FrameXMLUtil/AuraUtil.lua#L270-L319
local categories = {
    { key = "External", name = "External Defensive", filter = "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE", color = defensiveColors.External },
    { key = "Defensive", name = "Major Defensive", filter = "HELPFUL|BIG_DEFENSIVE", color = defensiveColors.Defensive },
    { key = "Important", name = "Important Buff", filter = "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE", color = style.HIGHLIGHT_COLOR },
    { key = "CrowdControl", name = "Crowd Control", filter = "HARMFUL|CROWD_CONTROL", color = { 0.92, 0.19, 0.15 } },
};
addon.ArenaBigAuraCategories = categories;

function addon.GetArenaBigAuraBorderColor(config, category)
    local colors = config.arenaOffensiveIconBorderColors;
    return ( colors and colors[category.key] ) or category.color;
end

local function GetConfig()
    return SweepyBoop.db.profile.arenaFrames;
end

function addon.PositionArenaBigAura(frame, stockIcon, config)
    local scale = ( config.arenaOffensiveIconScale or 1 ) * style.STOCK_SIZE / baseIconSize;
    frame:SetScale(scale);
    frame:ClearAllPoints();
    -- Offsets are in the arena frame's units, not the scaled icon's units.
    frame:SetPoint("CENTER", stockIcon, "CENTER",
        ( config.arenaOffensiveIconOffsetX or 0 ) / scale,
        ( config.arenaOffensiveIconOffsetY or 0 ) / scale
    );
end

function addon.SetArenaBigAuraDecimalThreshold(cooldown, seconds)
    -- Blizzard's FrameAPICooldownDocumentation declares Seconds, despite the method name.
    -- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICooldownDocumentation.lua#L379-L387
    cooldown:SetCountdownMillisecondsThreshold(seconds or 0);
end

local function SetInset(region, frame, inset)
    region:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset);
    region:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset);
end

local function CreateAuraVisual(frame, inset, countdownFontScale)
    frame:SetSize(baseIconSize, baseIconSize);

    local icon = frame:CreateTexture(nil, "ARTWORK");
    SetInset(icon, frame, inset);
    icon:SetTexCoord(unpack(style.ICON_TEX_COORDS));
    if not countdownFontScale then return icon end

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
            text:SetFont(font, math.floor(baseIconSize * countdownFontScale), flags);
        end
    end
    return icon, cooldown;
end

-- Shared with raid-frame Big Buffs; keep their existing shadow and edge styling.
function addon.CreateImportantAuraVisual(frame, shadowTexture)
    local icon, cooldown = CreateAuraVisual(frame, style.ICON_INSET, addon.COUNTDOWN_FONT_SIZE_COEFFICIENT);
    local backdrop = frame:CreateTexture(nil, "BACKGROUND");
    backdrop:SetAllPoints(frame);
    backdrop:SetColorTexture(unpack(style.BACKDROP_COLOR));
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

local function PreserveSubpixelEdges(texture)
    texture:SetTexelSnappingBias(0);
    texture:SetSnapToPixelGrid(false);
end

function addon.CreateArenaBigAuraVisual(frame, noCooldown)
    -- Match the DR countdowns on the same arena frames.
    local icon, cooldown = CreateAuraVisual(frame, 2.95, not noCooldown and addon.DR_COUNTDOWN_FONT_SCALE);

    -- Keep the feathered outer edge neutral. The inset allows the plate's alpha
    -- to reach one before any colored rim pixels, covering lower-priority art.
    local plate = frame:CreateTexture(nil, "BACKGROUND");
    plate:SetAllPoints(frame);
    plate:SetTexture(roundedShape);
    plate:SetVertexColor(0.07, 0.08, 0.10);

    local rim = frame:CreateTexture(nil, "BORDER");
    SetInset(rim, frame, 1.45);
    rim:SetTexture(roundedShape);

    local mask = frame:CreateMaskTexture();
    mask:SetAllPoints(icon);
    mask:SetTexture(roundedShape, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE");
    -- Let the rim and art mask sample the softened edge at fractional UI scales.
    PreserveSubpixelEdges(plate);
    PreserveSubpixelEdges(rim);
    PreserveSubpixelEdges(icon);
    PreserveSubpixelEdges(mask);
    icon:AddMaskTexture(mask);
    if cooldown then
        cooldown:SetSwipeTexture(roundedShape, 0, 0, 0, style.COOLDOWN_SWIPE_ALPHA);
        cooldown:SetDrawEdge(false);
        cooldown:SetUsingParentLevel(true);
    end
    return icon, cooldown, rim;
end

function addon.CreateArenaStealthIndicatorVisual(frame)
    local texture, _, rim = addon.CreateArenaBigAuraVisual(frame, true); -- No timer for a visibility state.
    texture:SetTexture("Interface\\Icons\\Ability_Stealth");
    -- Like Blizzard's StealthIcon, keep the badge at full opacity on the dimmed frame.
    frame:SetIgnoreParentAlpha(true);
    rim:SetVertexColor(0.68, 0.72, 0.78);
end

local function CreateSlot(member, stockIcon, unit, config, threshold)
    local root = CreateFrame("Frame", nil, member);
    root:SetSize(baseIconSize, baseIconSize);
    root:Hide();

    local container = CreateFrame("AuraContainer", nil, root, "CustomAuraContainerTemplate");
    container:SetAllPoints(root);
    container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None);
    container:SetEditModePreviewEnabled(false);

    local baseLevel = container:GetFrameLevel();
    local visuals = {};
    for priority, category in ipairs(categories) do
        -- Blizzard's slot manager shows only the top match per filter. The
        -- compositor's fixed levels choose across filters; Lua never reads secret visibility.
        -- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerSlots.lua#L167-L195
        local level = baseLevel + 3 * priority;
        container:AddAuraSlot(category.key, category.filter, {
            -- Blizzard compares instance IDs ascending; Reverse swaps the operands.
            -- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_FrameXMLUtil/AuraUtil.lua#L266-L268
            -- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerUtil.lua#L175-L199
            sortMethod = AuraContainerSortMethod.AuraInstanceIDOnly,
            sortDirection = AuraContainerSortDirection.Reverse,
            initializeFrame = function(button)
                button:SetPoint("CENTER", container, "CENTER");
                button:SetFrameLevel(level);
                button:SetMouseClickEnabled(false);
                button:SetMouseMotionEnabled(false);
                local icon, cooldown, rim = addon.CreateArenaBigAuraVisual(button);
                local color = addon.GetArenaBigAuraBorderColor(config, category);
                rim:SetVertexColor(unpack(color));
                addon.SetArenaBigAuraDecimalThreshold(cooldown, threshold);
                button:SetIcon(icon);
                button:SetDurationCooldown(cooldown);
                visuals[priority] = { rim = rim, cooldown = cooldown, color = color };
            end,
        });
    end
    container:SetUnit(unit);
    return { root = root, container = container, stock = stockIcon, visuals = visuals, threshold = threshold };
end

local function RefreshSlotStyle(slot, config, threshold)
    local thresholdChanged = slot.threshold ~= threshold;
    for priority, category in ipairs(categories) do
        local visual = slot.visuals[priority];
        local color = addon.GetArenaBigAuraBorderColor(config, category);
        local colorChanged = visual.color ~= color;
        if colorChanged or thresholdChanged then
            if C_Secrets.ShouldAurasBeSecret() then
                stylePending = true;
                return;
            end
            if colorChanged then
                visual.rim:SetVertexColor(unpack(color));
                visual.color = color;
            end
            if thresholdChanged then addon.SetArenaBigAuraDecimalThreshold(visual.cooldown, threshold) end
        end
    end
    slot.threshold = threshold;
end

local function HideStealthIndicator(display)
    if not display or display.stockAlpha == nil then return end
    display.root:Hide();
    if not display.stock:IsForbidden() then display.stock:SetAlpha(display.stockAlpha) end
    display.stockAlpha = nil;
end

local function RefreshStealthIndicator(slot, stealthedMember, config)
    local stock = stealthedMember and stealthedMember.StealthIcon;
    local display = slot.stealthDisplay;
    if display and display.stock ~= stock then
        HideStealthIndicator(display);
        slot.stealthDisplay = nil;
        display = nil;
    end
    if not stock or stock:IsForbidden() then return end

    local stockAlpha;
    if not display or display.stockAlpha == nil then
        stockAlpha = stock:GetAlpha();
        if addon.IsSecretValue(stockAlpha) then return end
    end
    if not display then
        -- Blizzard shows this sibling when the normal arena member is unseen. Inherit
        -- its visibility instead of checking visibility, auras, or unit state ourselves.
        -- https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_UnitFrame/Mainline/CompactArenaFrame.lua#L559-L570
        local root = CreateFrame("Frame", nil, stealthedMember);
        root:Hide();
        addon.CreateArenaStealthIndicatorVisual(root);
        display = { root = root, stock = stock };
        slot.stealthDisplay = display;
    end

    addon.PositionArenaBigAura(display.root, slot.stock, config);
    if stockAlpha ~= nil then
        display.stockAlpha = stockAlpha;
        -- The stock badge ignores parent alpha; suppress that texture alone.
        stock:SetAlpha(0);
        display.root:Show();
    end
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
        HideStealthIndicator(slot.stealthDisplay);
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
    layoutPending, stylePending = false, false;
    local arena = CompactArenaFrame;
    local members = arena and arena.memberUnitFrames;
    local stealthedMembers = arena and arena.stealthedUnitFrames;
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
                slot = CreateSlot(member, stock, unit, config, threshold);
                slots[unit] = slot;
            end
            addon.PositionArenaBigAura(slot.root, stock, config);
            RefreshSlotStyle(slot, config, threshold);
            SetReplacementShown(slot, true);
            if slot.stockAlpha ~= nil then
                RefreshStealthIndicator(slot, stealthedMembers and stealthedMembers[index], config);
            end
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
            elseif event ~= "PLAYER_REGEN_ENABLED" or layoutPending or stylePending then
                RefreshReplacement();
            end
        end);
        HookArenaGeneration();
        addon.RegisterAuraDataProviderListener("ArenaOffensiveIcons", RefreshReplacement);
        addon.RegisterAuraRestrictionListener("ArenaOffensiveIcons", function()
            if stylePending then RefreshReplacement() end
        end);
    end
    RefreshReplacement();
end
