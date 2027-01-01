local _, addon = ...;

local Type, Version = "RaidFrameBuffBarPreview-SweepyBoop", 1;
local AceGUI = LibStub and LibStub("AceGUI-3.0", true);
if not AceGUI or ( AceGUI:GetWidgetVersion(Type) or 0 ) >= Version then return end

local widgets = setmetatable({}, { __mode = "k" });
local spells = {
    Defensive = { 22812, 642, 871 },
    External = { 33206, 102342, 6940 },
    Offensive = { 194223, 10060, 19574 },
    Others = { 1044, 117679, 200183 },
};
-- Keep the familiar examples first, then fall back to other tracked buffs.
for _, category in ipairs(addon.RaidBuffCategories) do
    local ids = spells[category.key];
    local priority = {};
    for i, id in ipairs(ids) do priority[id] = i; end
    ids = {};
    for id in pairs(category.spellIDs) do ids[#ids + 1] = id; end
    table.sort(ids, function(a, b) return (priority[a] or a) < (priority[b] or b); end);
    spells[category.key] = ids;
end
local height = 156;

local function CreateBar(sample)
    local root = CreateFrame("Frame", nil, sample);
    root:SetSize(1, 1);
    root.container = CreateFrame("Frame", nil, root);
    root.layout = AnchorUtil.CreateFlowLayout();
    root.icons = {};
    return root;
end

local function GetIcon(root, key, index, spellID)
    root.icons[key] = root.icons[key] or {};
    local icon = root.icons[key][index];
    if not icon then
        icon = CreateFrame("Frame", nil, root.container);
        icon.texture, icon.cooldown, icon.border = addon.CreateRaidBuffVisual(icon, key);
        root.icons[key][index] = icon;
    end
    icon.texture:SetTexture(addon.GetSpellTexture(spellID));
    local color = SweepyBoop.db.profile.raidFrames["buffBorder" .. key];
    icon.border:SetVertexColor(unpack(color));
    icon:Show();
    return icon;
end

local function Refresh(self)
    if not self.frame:IsShown() then return end
    local config = SweepyBoop.db.profile.raidFrames;
    local anyVisible = false;
    for i, root in ipairs(self.bars) do
        local prefix = "buffBar" .. i;
        local layout = addon.PositionRaidBuffBar(self.sample, root, root.container, config, prefix);
        local elements = {};
        for _, category in ipairs(addon.RaidBuffCategories) do
            local key = category.key;
            local enabled = config[prefix .. "Enabled"] and config[prefix .. key];
            local count = 0;
            if enabled then
                local excluded = config[prefix .. key .. "Excluded"];
                for _, id in ipairs(spells[key]) do
                    if not (excluded and excluded[id]) then
                        count = count + 1;
                        elements[#elements + 1] = GetIcon(root, key, count, id);
                        if count == layout.maxIcons then break end
                    end
                end
            end
            local icons = root.icons[key];
            if icons then
                for index = count + 1, #icons do icons[index]:Hide(); end
            end
        end
        if #elements > 0 then
            anyVisible = true;
            root.layout:SetAnchorPoint(layout.anchor);
            root.layout:SetGrowthDirection(layout.horizontal, layout.vertical);
            root.layout:SetMaximumLineSize(layout.maxWidth);
            root.layout:Apply(root.container, {
                { elements = elements, elementSpacing = layout.gap, lineSpacing = layout.gap },
            });
        end
    end
    self.sample:SetAlpha(anyVisible and 1 or 0.45);
    self.disabledText:SetShown(not anyVisible);
end

function addon.RefreshRaidBuffPreviews()
    for widget in pairs(widgets) do Refresh(widget); end
end

local function Constructor()
    local frame = CreateFrame("Frame", nil, UIParent);
    frame:Hide();
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    label:SetPoint("TOPLEFT", 0, -4);
    local canvas = CreateFrame("Frame", nil, frame);
    canvas:SetPoint("TOPLEFT", 0, -18);
    canvas:SetPoint("BOTTOMRIGHT", 0, 0);
    canvas:SetClipsChildren(true);
    local sample = CreateFrame("Frame", nil, canvas);
    sample:SetPoint("CENTER", canvas, "CENTER");
    sample:SetSize(144, 72);
    local outline = sample:CreateTexture(nil, "BACKGROUND");
    outline:SetAllPoints();
    outline:SetColorTexture(0, 0, 0, 1);
    local background = sample:CreateTexture(nil, "BORDER");
    background:SetPoint("TOPLEFT", 1, -1);
    background:SetPoint("BOTTOMRIGHT", -1, 1);
    background:SetColorTexture(1, 0.45, 0, 1);
    local disabledText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
    disabledText:SetPoint("TOP", sample, "BOTTOM", 0, -6);
    disabledText:SetText(addon.L["Disabled"]);
    local widget = {
        type = Type, frame = frame, sample = sample, disabledText = disabledText,
        bars = {},
        OnAcquire = function(self)
            widgets[self] = true;
            self:SetFullWidth(true);
            self:SetHeight(height);
            Refresh(self);
        end,
        OnRelease = function(self) widgets[self] = nil; end,
        OnWidthSet = function(self, width) self.frame:SetWidth(width); Refresh(self); end,
        SetText = function(_, text) label:SetText(text); end,
        SetFontObject = function(_, font) label:SetFontObject(font or GameFontNormal); end,
        SetDisabled = function(self) Refresh(self); end,
    };
    for i = 1, #addon.RAID_BUFF_BAR_NAMES do
        widget.bars[i] = CreateBar(sample);
    end
    frame:SetScript("OnShow", function() Refresh(widget); end);
    return AceGUI:RegisterAsWidget(widget);
end

AceGUI:RegisterWidgetType(Type, Constructor, Version);
