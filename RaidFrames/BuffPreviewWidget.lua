local _, addon = ...;

local Type, Version = "RaidFrameBuffBarPreview-SweepyBoop", 1;
local AceGUI = LibStub and LibStub("AceGUI-3.0", true);
if not AceGUI or ( AceGUI:GetWidgetVersion(Type) or 0 ) >= Version then return end

local widgets = setmetatable({}, { __mode = "k" });
local spells = {
    Defensive = { 22812, 642, 871 },
    External = { 33206, 102342, 6940 },
    Offensive = { 31884, 1719, 19574 },
};
local height = 156;

local function CreateBar(sample)
    local root = CreateFrame("Frame", nil, sample);
    root:SetSize(1, 1);
    root.container = CreateFrame("Frame", nil, root);
    root.layout = AnchorUtil.CreateFlowLayout();
    root.icons = {};
    return root;
end

local function GetIcon(root, key, index)
    root.icons[key] = root.icons[key] or {};
    local icon = root.icons[key][index];
    if not icon then
        icon = CreateFrame("Frame", nil, root.container);
        icon.texture, icon.cooldown, icon.glow, icon.border, icon.shadow = addon.CreateRaidBuffVisual(icon, key);
        icon.texture:SetTexture(addon.GetSpellTexture(spells[key][index]));
        root.icons[key][index] = icon;
    end
    local color = SweepyBoop.db.profile.raidFrames["buffBorder" .. key];
    icon.glow:SetVertexColor(unpack(color));
    icon.border:SetVertexColor(unpack(color));
    icon.shadow:SetVertexColor(unpack(color));
    icon:Show();
    return icon;
end

local function Refresh(self)
    if not self.frame:IsShown() then return end
    local config = SweepyBoop.db.profile.raidFrames;
    local extentX, extentY = 48, 24;
    local anyVisible = false;
    for i, root in ipairs(self.bars) do
        local prefix = "buffBar" .. i;
        local layout = addon.PositionRaidBuffBar(self.sample, root, root.container, config, prefix);
        local elements = {};
        for _, category in ipairs(addon.RaidBuffCategories) do
            local key = category.key;
            local enabled = config[prefix .. "Enabled"] and config[prefix .. key];
            local count = enabled and layout.maxIcons or 0;
            for index = 1, count do
                elements[#elements + 1] = GetIcon(root, key, index);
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
            local width, barHeight = root.container:GetSize();
            local scale = root:GetScale();
            extentX = math.max(extentX, 48 + math.abs(config[prefix .. "OffsetX"]) + width * scale * (layout.centered and 0.5 or 1));
            extentY = math.max(extentY, 24 + math.abs(config[prefix .. "OffsetY"]) + barHeight * scale);
        end
    end
    self.sample:SetScale(math.min(1.5, math.max(1, self.frame:GetWidth() - 16) / (2 * extentX), (height - 32) / (2 * extentY)));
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
    local sample = CreateFrame("Frame", nil, frame);
    sample:SetPoint("CENTER", frame, "CENTER", 0, 0);
    sample:SetSize(96, 48);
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
        bars = { CreateBar(sample), CreateBar(sample), CreateBar(sample) },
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
    frame:SetScript("OnShow", function() Refresh(widget); end);
    return AceGUI:RegisterAsWidget(widget);
end

AceGUI:RegisterWidgetType(Type, Constructor, Version);
