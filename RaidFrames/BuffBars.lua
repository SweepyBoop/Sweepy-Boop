local _, addon = ...;

local style = addon.BIG_DEBUFFS_ICON_STYLE;
local size = style.HIGHLIGHT_BASE_SIZE;
local defaultSize = 11;
local edge = 3;
local footprint = size + 2 * edge;
local baseScale = defaultSize / footprint;
local categories = {
    { key = "Defensive", name = "Defensive", filter = "HELPFUL|BIG_DEFENSIVE" },
    { key = "External", name = "External Defensive", filter = "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE" },
    { key = "Offensive", name = "Offensive", filter = "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE" },
};
addon.RaidBuffCategories = categories;

local flow = AnchorUtil.FlowDirection;

local function GetColor(key)
    return unpack(SweepyBoop.db.profile.raidFrames["buffBorder" .. key]);
end

function addon.CreateRaidBuffVisual(button, key)
    button:SetSize(size, size);
    local icon, cooldown, backing = addon.CreateRaidAuraVisual(button, false);
    backing:ClearAllPoints();
    backing:SetPoint("TOPLEFT", button, "TOPLEFT", -edge, edge);
    backing:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", edge, -edge);

    local glow = button:CreateTexture(nil, "BORDER");
    glow:SetAllPoints(backing);
    glow:SetTexture(style.HIGHLIGHT_GLOW_TEXTURE);
    glow:SetAlpha(0.9);
    local crop = (style.HIGHLIGHT_PADDING - edge) / (size + 2 * style.HIGHLIGHT_PADDING);
    glow:SetTexCoord(crop, 1 - crop, crop, 1 - crop);
    local border = button:CreateTexture(nil, "OVERLAY");
    local padding = style.DEBUFF_BORDER_PADDING;
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -padding, padding);
    border:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", padding, -padding);
    border:SetTexture(style.DEBUFF_BORDER_TEXTURE);
    border:SetTexCoord(unpack(style.DEBUFF_BORDER_TEX_COORDS));
    glow:SetBlendMode("BLEND");
    glow:SetVertexColor(GetColor(key));
    border:SetVertexColor(GetColor(key));
    return icon, cooldown, glow, border;
end

local function InitializeButton(button, borders, key)
    button:SetMouseMotionEnabled(false);
    local icon, cooldown, glow, border = addon.CreateRaidBuffVisual(button, key);
    button:SetIcon(icon);
    button:SetDurationCooldown(cooldown);
    borders[glow] = key;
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
        container:AddAuraGroup(key, category.filter, {
            maxFrameCount = 1,
            sortMethod = AuraContainerSortMethod.Default,
            sortDirection = AuraContainerSortDirection.Normal,
            initializeFrame = function(button) InitializeButton(button, borders, key); end,
            layout = GroupLayout(index, 0),
        });
    end
    return { root = root, container = container, borders = borders };
end

local revision = 0;
local pendingColors = false;

function addon.PositionRaidBuffBar(frame, root, container, config, prefix)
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
    root:SetScale(scale);
    root:ClearAllPoints();
    root:SetPoint("CENTER", frame, config[prefix .. "Anchor"],
        config[prefix .. "OffsetX"] / scale, config[prefix .. "OffsetY"] / scale);
    container:ClearAllPoints();
    container:SetPoint(centered and row or row .. side, root, "CENTER",
        centered and 0 or horizontal * edge, -vertical * size / 2);
    return {
        anchor = row .. side, horizontal = horizontal, vertical = vertical,
        maxWidth = columns * (size + gap) - gap + 0.01,
        gap = gap, maxIcons = config[prefix .. "MaxIcons"], centered = centered,
    };
end

local function ApplyLayout(frame, bar, config, prefix)
    local container = bar.container;
    local layout = addon.PositionRaidBuffBar(frame, bar.root, container, config, prefix);
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal);
    container:SetFlowLayoutAnchorPoint(layout.anchor);
    container:SetFlowLayoutGrowthDirection(layout.horizontal, layout.vertical);
    container:SetFlowLayoutMaximumLineSize(layout.maxWidth);
    for index, category in ipairs(categories) do
        local key = category.key;
        local enabled = config[prefix .. key];
        if bar.gap ~= layout.gap then
            container:SetAuraGroupLayout(key, GroupLayout(index, layout.gap));
        end
        container:SetAuraGroupMaxFrameCount(key, layout.maxIcons);
        if container:IsAuraGroupEnabled(key) ~= enabled then
            container:SetAuraGroupEnabled(key, enabled);
        end
    end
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

function addon.UpdateRaidBuffBars(frame, unit, forceRefresh)
    local config = SweepyBoop.db.profile.raidFrames;
    local bars = frame.sweepyBoopBuffBars;
    for i = 1, 3 do
        local prefix = "buffBar" .. i;
        local bar = bars and bars[i];
        if unit and config[prefix .. "Enabled"] and (config[prefix .. "Defensive"]
            or config[prefix .. "External"] or config[prefix .. "Offensive"]) then
            if not bar then
                bars = bars or {};
                frame.sweepyBoopBuffBars = bars;
                bar = CreateBar(frame);
                bars[i] = bar;
            end
            if bar.revision ~= revision then
                ApplyLayout(frame, bar, config, prefix);
            end
            local container = bar.container;
            if container:GetUnit() ~= unit then
                container:SetUnit(unit);
            elseif forceRefresh then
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
