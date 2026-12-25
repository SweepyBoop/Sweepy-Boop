local _, addon = ...;

local style = addon.BIG_DEBUFFS_ICON_STYLE;
local size = style.HIGHLIGHT_BASE_SIZE;
local defaultSize = 11;
local spacing = 6;
local categories = {
    { key = "Defensive", name = "Defensive", filter = "HELPFUL|BIG_DEFENSIVE" },
    { key = "External", name = "External Defensive", filter = "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE" },
    { key = "Offensive", name = "Offensive", filter = "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE" },
};
addon.RaidBuffCategories = categories;

local axis = AnchorUtil.FlowLayoutAxis;
local flow = AnchorUtil.FlowDirection;
local directions = {
    CENTER_HORIZONTAL = { axis.Horizontal, "LEFT", flow.Right, flow.Down, centered = true },
    RIGHT = { axis.Horizontal, "LEFT", flow.Right, flow.Down },
    LEFT = { axis.Horizontal, "RIGHT", flow.Left, flow.Down },
    UP = { axis.Vertical, "BOTTOM", flow.Right, flow.Up },
    DOWN = { axis.Vertical, "TOP", flow.Right, flow.Down },
};

local function GetColor(key)
    return unpack(SweepyBoop.db.profile.raidFrames["buffBorder" .. key]);
end

function addon.CreateRaidBuffVisual(button, key)
    button:SetSize(size, size);
    local icon, cooldown, backing = addon.CreateRaidAuraVisual(button, false);
    local edge = spacing / 2;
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
            maxFrameCount = 3,
            sortMethod = AuraContainerSortMethod.Default,
            sortDirection = AuraContainerSortDirection.Normal,
            initializeFrame = function(button) InitializeButton(button, borders, key); end,
            layout = {
                layoutIndex = index,
                elementSpacing = spacing, groupSpacing = spacing,
                elementWidth = size, elementHeight = size,
            },
        });
    end
    return { root = root, container = container, borders = borders };
end

local revision = 0;
local pendingColors = false;

function addon.PositionRaidBuffBar(frame, root, config, prefix)
    local scale = defaultSize / size * config[prefix .. "Scale"];
    root:SetScale(scale);
    root:ClearAllPoints();
    root:SetPoint("CENTER", frame, config[prefix .. "Anchor"],
        config[prefix .. "OffsetX"] / scale, config[prefix .. "OffsetY"] / scale);
    return directions[config[prefix .. "Direction"]], size + spacing;
end

local function ApplyLayout(frame, bar, config, prefix)
    local container = bar.container;
    local direction = addon.PositionRaidBuffBar(frame, bar.root, config, prefix);
    container:SetFlowLayoutAxis(direction[1]);
    container:SetFlowLayoutAnchorPoint(direction[2]);
    container:SetFlowLayoutGrowthDirection(direction[3], direction[4]);
    container:ClearAllPoints();
    container:SetPoint(direction.centered and "CENTER" or direction[2], bar.root, "CENTER");
    for _, category in ipairs(categories) do
        local enabled = config[prefix .. category.key];
        if container:IsAuraGroupEnabled(category.key) ~= enabled then
            container:SetAuraGroupEnabled(category.key, enabled);
        end
    end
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
