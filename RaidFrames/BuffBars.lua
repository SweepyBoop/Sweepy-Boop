local _, addon = ...;

local size = 20;
local spacing = 2;
local style = addon.BIG_DEBUFFS_ICON_STYLE;
local categories = {
    { key = "Defensive", name = "Defensive", filter = "HELPFUL|BIG_DEFENSIVE" },
    { key = "External", name = "External Defensive", filter = "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE" },
    { key = "Offensive", name = "Offensive", filter = "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE" },
};
addon.RaidBuffCategories = categories;

local axis = AnchorUtil.FlowLayoutAxis;
local flow = AnchorUtil.FlowDirection;
local directions = {
    RIGHT = { axis.Horizontal, "LEFT", flow.Right, flow.Down },
    LEFT = { axis.Horizontal, "RIGHT", flow.Left, flow.Down },
    UP = { axis.Vertical, "BOTTOM", flow.Right, flow.Up },
    DOWN = { axis.Vertical, "TOP", flow.Right, flow.Down },
};

local function GetColor(key)
    return unpack(SweepyBoop.db.profile.raidFrames["buffBorder" .. key]);
end

local function InitializeButton(button, borders, key)
    button:SetSize(size, size);
    button:SetMouseMotionEnabled(false);
    local icon = button:CreateTexture(nil, "ARTWORK");
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1);
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1);
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
    button:SetIcon(icon);

    local border = button:CreateTexture(nil, "OVERLAY");
    local padding = size * style.HIGHLIGHT_PADDING / style.HIGHLIGHT_BASE_SIZE;
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -padding, padding);
    border:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", padding, -padding);
    border:SetTexture(style.HIGHLIGHT_BORDER_TEXTURE);
    border:SetVertexColor(GetColor(key));
    borders[border] = key;

    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate");
    cooldown:SetAllPoints(icon);
    cooldown:SetDrawBling(false);
    cooldown:SetReverse(true);
    cooldown:SetDrawSwipe(true);
    cooldown:SetSwipeColor(0, 0, 0, 0.5);
    cooldown:SetDrawEdge(true);
    cooldown:SetEdgeTexture(style.GLOW_COOLDOWN_EDGE_TEXTURE, 1, 1, 1, 1);
    cooldown:SetHideCountdownNumbers(true);
    cooldown.noCooldownCount = true;
    button:SetDurationCooldown(cooldown);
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

local function ApplyLayout(frame, bar, config, prefix)
    local container = bar.container;
    local direction = directions[config[prefix .. "Direction"]];
    container:SetFlowLayoutAxis(direction[1]);
    container:SetFlowLayoutAnchorPoint(direction[2]);
    container:SetFlowLayoutGrowthDirection(direction[3], direction[4]);
    local scale = config[prefix .. "Scale"];
    bar.root:SetScale(scale);
    bar.root:ClearAllPoints();
    bar.root:SetPoint("CENTER", frame, config[prefix .. "Anchor"],
        config[prefix .. "OffsetX"] / scale, config[prefix .. "OffsetY"] / scale);
    container:ClearAllPoints();
    container:SetPoint(direction[2], bar.root, "CENTER");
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
