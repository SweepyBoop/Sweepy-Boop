local _, addon = ...;

local Type, Version = "RaidFrameBuffBarPreview-SweepyBoop", 1;
local AceGUI = LibStub and LibStub("AceGUI-3.0", true);
if not AceGUI or ( AceGUI:GetWidgetVersion(Type) or 0 ) >= Version then return end

local widgets = setmetatable({}, { __mode = "k" });
local spells = { Defensive = 22812, External = 33206, Offensive = 31884 };
local height = 156;

local function CreateBar(sample)
    local root = CreateFrame("Frame", nil, sample);
    root:SetSize(1, 1);
    root.icons = {};
    for _, category in ipairs(addon.RaidBuffCategories) do
        local icon = CreateFrame("Frame", nil, root);
        icon.texture, icon.cooldown, icon.glow, icon.border = addon.CreateRaidBuffVisual(icon, category.key);
        icon.texture:SetTexture(addon.GetSpellTexture(spells[category.key]));
        root.icons[category.key] = icon;
    end
    return root;
end

local function Refresh(self)
    if not self.frame:IsShown() then return end
    local config = SweepyBoop.db.profile.raidFrames;
    local extentX, extentY = 48, 24;
    local anyVisible = false;
    for i, root in ipairs(self.bars) do
        local prefix = "buffBar" .. i;
        local direction, step = addon.PositionRaidBuffBar(self.sample, root, config, prefix);
        local vertical = direction[1] == AnchorUtil.FlowLayoutAxis.Vertical;
        local count = 0;
        if config[prefix .. "Enabled"] then
            for _, category in ipairs(addon.RaidBuffCategories) do
                if config[prefix .. category.key] then count = count + 1; end
            end
        end
        local position = direction.centered and -(count - 1) / 2 or 0;
        for _, category in ipairs(addon.RaidBuffCategories) do
            local key = category.key;
            local icon = root.icons[key];
            local visible = config[prefix .. "Enabled"] and config[prefix .. key];
            icon:SetShown(visible);
            if visible then
                local color = config["buffBorder" .. key];
                icon.glow:SetVertexColor(unpack(color));
                icon.border:SetVertexColor(unpack(color));
                icon:ClearAllPoints();
                icon:SetPoint(direction.centered and "CENTER" or direction[2], root, "CENTER",
                    vertical and 0 or position * step * direction[3],
                    vertical and position * step * direction[4] or 0);
                position = position + 1;
            end
        end
        if count > 0 then
            anyVisible = true;
            local stride = step * root:GetScale();
            extentX = math.max(extentX, 48 + math.abs(config[prefix .. "OffsetX"]) + stride * (vertical and 0.5 or direction.centered and count / 2 or count));
            extentY = math.max(extentY, 24 + math.abs(config[prefix .. "OffsetY"]) + stride * (vertical and count or 0.5));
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
