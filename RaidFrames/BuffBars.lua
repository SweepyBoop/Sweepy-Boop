local _, addon = ...;

local alertStyle = addon.ARENA_OFFENSIVE_ICON_STYLE;
local borderTexture = addon.INTERFACE_SWEEPY .. "Art/RaidBuffIconShadow";
local size = alertStyle.BASE_SIZE;
local edge = 2;
local footprint = size + 2 * edge;
local maxBaseSize = 26;

local function CenterIconSize(frame)
    local center = frame.centerStatusIcon;
    if center and not center:IsForbidden() then
        local width = center:GetWidth();
        if not addon.IsSecretValue(width) and width and width > 0 then return width end
    end

    -- CompactUnitFrame scales its 22px center icon against a 72 x 36 frame.
    local width, height = frame:GetSize();
    if addon.IsSecretValue(width) or addon.IsSecretValue(height)
        or not width or not height or width <= 0 or height <= 0 then return 22 end
    return 22 * math.min(width / 72, height / 36);
end

local categories = addon.RaidBuffCategories;
local flow = AnchorUtil.FlowDirection;

local function GetColor(key)
    return unpack(SweepyBoop.db.profile.raidFrames["buffBorder" .. key]);
end

function addon.CreateRaidBuffVisual(button, key)
    local icon, cooldown, backing, border = addon.CreateImportantAuraVisual(button, borderTexture);
    cooldown:SetHideCountdownNumbers(true);
    cooldown.noCooldownCount = true;
    backing:Hide();
    border:SetSize(size + 18, size + 18);
    border:SetTexCoord(0, 1, 0, 1);
    border:SetVertexColor(GetColor(key));
    return icon, cooldown, border;
end

local function InitializeButton(button, borders, key)
    button:SetMouseMotionEnabled(false);
    local icon, cooldown, border = addon.CreateRaidBuffVisual(button, key);
    button:SetIcon(icon);
    button:SetDurationCooldown(cooldown);
    borders[border] = key;
end

local function GroupLayout(index, gap)
    return {
        layoutIndex = index,
        elementSpacing = gap, lineSpacing = gap, groupSpacing = 0,
        elementWidth = size, elementHeight = size,
    };
end

local function CreateBar(frame)
    local root = CreateFrame("Frame", nil, frame);
    root:SetSize(1, 1);
    root:SetFrameLevel(frame:GetFrameLevel() + 10);
    local container = CreateFrame("AuraContainer", nil, root, "CustomAuraContainerTemplate");
    container:Hide();
    container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None);
    local borders = {};
    for index, category in ipairs(categories) do
        local key = category.key;
        -- AuraContainerUtil.DoesAuraPassCandidateFilters checks includeSpellIDs internally;
        -- we never need to read a potentially secret aura spell ID.
        container:AddAuraGroup(key, "HELPFUL", {
            candidateFilters = { includeSpellIDs = category.spellIDs },
            maxFrameCount = 1,
            sortMethod = AuraContainerSortMethod.Default,
            sortDirection = AuraContainerSortDirection.Normal,
            -- AuraContainerCustomFrameProviderMixin:CreateFrame runs this before applying button restrictions.
            initializeFrame = function(button) InitializeButton(button, borders, key); end,
            layout = GroupLayout(index, 0),
        });
    end
    return { root = root, container = container, borders = borders, excluded = {} };
end

local revision = 0;
local pendingColors = false;

function addon.PositionRaidBuffBar(frame, root, container, config, prefix, centerSize)
    local baseScale = math.min(centerSize or CenterIconSize(frame), maxBaseSize) / footprint;
    local scale = baseScale * config[prefix .. "Scale"];
    local direction = config[prefix .. "Direction"];
    local upward = config[prefix .. "GrowUpward"];
    local columns = config[prefix .. "Columns"];
    local horizontal = direction == "LEFT" and flow.Left or flow.Right;
    local vertical = upward and flow.Up or flow.Down;
    local side = horizontal == flow.Left and "RIGHT" or "LEFT";
    local row = upward and "BOTTOM" or "TOP";
    local centered = direction == "CENTER_HORIZONTAL";
    local gap = 2 * edge + config[prefix .. "Spacing"] / baseScale;
    local anchor = config[prefix .. "Anchor"];
    local firstRowY = 0;
    if anchor:sub(1, 3) == "TOP" then
        firstRowY = -footprint / 2;
    elseif anchor:sub(1, 6) == "BOTTOM" then
        firstRowY = footprint / 2;
    end
    root:SetScale(scale);
    root:ClearAllPoints();
    root:SetPoint("CENTER", frame, anchor,
        config[prefix .. "OffsetX"] / scale, config[prefix .. "OffsetY"] / scale);
    container:ClearAllPoints();
    container:SetPoint(centered and row or row .. side, root, "CENTER",
        centered and 0 or horizontal * edge, firstRowY - vertical * size / 2);
    return {
        anchor = row .. side, horizontal = horizontal, vertical = vertical,
        -- AnchorUtil.ApplyFlowLayout tests the next icon before its trailing gap; allow for rounding.
        maxWidth = columns * (size + gap) - gap + 0.01,
        gap = gap, maxIcons = config[prefix .. "MaxIcons"], centered = centered,
    };
end

local function ApplyLayout(frame, bar, config, prefix, centerSize)
    local container = bar.container;
    local layout = addon.PositionRaidBuffBar(frame, bar.root, container, config, prefix, centerSize);
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal);
    container:SetFlowLayoutAnchorPoint(layout.anchor);
    container:SetFlowLayoutGrowthDirection(layout.horizontal, layout.vertical);
    container:SetFlowLayoutMaximumLineSize(layout.maxWidth);
    for index, category in ipairs(categories) do
        local key = category.key;
        local enabled = config[prefix .. key];
        local excluded = config[prefix .. key .. "Excluded"];
        if bar.excluded[key] ~= excluded then
            container:SetAuraGroupCandidateFilters(key, {
                includeSpellIDs = category.spellIDs, excludeSpellIDs = excluded,
            });
            bar.excluded[key] = excluded;
        end
        if bar.gap ~= layout.gap then
            container:SetAuraGroupLayout(key, GroupLayout(index, layout.gap));
        end
        container:SetAuraGroupMaxFrameCount(key, layout.maxIcons);
        if container:IsAuraGroupEnabled(key) ~= enabled then
            container:SetAuraGroupEnabled(key, enabled);
        end
    end
    bar.centerSize = centerSize;
    bar.gap = layout.gap;
    bar.revision = revision;
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        pendingColors = true;
        return;
    end
    for border, key in pairs(bar.borders) do
        border:SetVertexColor(GetColor(key));
    end
end

local function HasEnabledCategory(config, prefix)
    for _, category in ipairs(categories) do
        if config[prefix .. category.key] then return true end
    end
    return false;
end

function addon.UpdateRaidBuffBars(frame, unit, forceRefresh)
    local config = SweepyBoop.db.profile.raidFrames;
    local bars = frame.sweepyBoopBuffBars;
    local centerSize;
    for i = 1, #addon.RAID_BUFF_BAR_NAMES do
        local prefix = "buffBar" .. i;
        local bar = bars and bars[i];
        if unit and config[prefix .. "Enabled"] and HasEnabledCategory(config, prefix) then
            if not bar then
                bars = bars or {};
                frame.sweepyBoopBuffBars = bars;
                bar = CreateBar(frame);
                bars[i] = bar;
            end
            centerSize = centerSize or CenterIconSize(frame);
            if bar.revision ~= revision or bar.centerSize ~= centerSize then
                ApplyLayout(frame, bar, config, prefix, centerSize);
            end
            local container = bar.container;
            if container:GetUnit() ~= unit then
                container:SetUnit(unit);
            elseif forceRefresh then
                -- AuraContainerSharedMixin:SetUnit skips unchanged tokens, even after a roster swap.
                container:UpdateAllAuras();
            end
            container:Show();
        elseif bar then
            bar.container:Hide();
        end
    end
end

function addon.InvalidateRaidBuffBars()
    revision = revision + 1;
    pendingColors = false;
end

function addon.RaidBuffColorsPending()
    return pendingColors;
end
