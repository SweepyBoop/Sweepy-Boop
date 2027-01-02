local _, addon = ...;

if not addon.PROJECT_MAINLINE then return end

local Type, Version = "ArenaOffensiveIconPreview-SweepyBoop", 2;
local AceGUI = LibStub("AceGUI-3.0");
if ( AceGUI:GetWidgetVersion(Type) or 0 ) >= Version then return end

local previewWidgets = setmetatable({}, { __mode = "k" });
local previewHeight = 180;
local sampleSpellID = 12472; -- Icy Veins
local sampleDuration = 10;

function addon.CreateArenaPreviewUnitFrame(parent)
    local previewFrame = CreateFrame("Frame", nil, parent);
    previewFrame:SetSize(144, 72);

    local background = previewFrame:CreateTexture(nil, "BACKGROUND");
    background:SetAllPoints(previewFrame);
    background:SetTexture("Interface\\BUTTONS\\WHITE8X8");
    local mageColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS.MAGE;
    background:SetVertexColor(
        ( mageColor and mageColor.r ) or 0.25,
        ( mageColor and mageColor.g ) or 0.78,
        ( mageColor and mageColor.b ) or 0.92,
        1
    );

    local function CreateBorderEdge(point, relativePoint, width, height)
        local edge = previewFrame:CreateTexture(nil, "OVERLAY");
        edge:SetColorTexture(0, 0, 0, 1);
        edge:SetPoint(point, previewFrame, relativePoint);
        edge:SetSize(width, height);
    end

    CreateBorderEdge("TOPLEFT", "TOPLEFT", 144, 1);
    CreateBorderEdge("BOTTOMLEFT", "BOTTOMLEFT", 144, 1);
    CreateBorderEdge("TOPLEFT", "TOPLEFT", 1, 72);
    CreateBorderEdge("TOPRIGHT", "TOPRIGHT", 1, 72);
    return previewFrame;
end

local function RestartPreview(widget)
    widget.cooldown:SetCooldown(GetTime() - ( sampleDuration - 2.5 ), sampleDuration);
end

local function StopPreview(widget)
    widget.active = false;
    widget.cooldown:Clear();
end

local function RefreshPreview(widget)
    if not widget.frame:IsVisible() or not SweepyBoop.db then return end

    local config = SweepyBoop.db.profile.arenaFrames;
    addon.AnchorArenaBigAura(widget.icon, widget.member, widget.stockIcon, config);
    addon.SetArenaBigAuraDecimalThreshold(widget.cooldown, config.arenaOffensiveIconDecimalThreshold);
    widget.canvas:SetAlpha(config.arenaOffensiveIconsEnabled and 1 or 0.45);
    widget.disabledText:SetShown(not config.arenaOffensiveIconsEnabled);
    if not widget.active then
        widget.active = true;
        RestartPreview(widget);
    end
end

function addon.RefreshArenaOffensiveIconPreviewWidgets()
    for widget in pairs(previewWidgets) do RefreshPreview(widget) end
end

local function Constructor()
    local frame = CreateFrame("Frame", nil, UIParent);
    frame:Hide();
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    label:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -4);
    local disabledText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
    disabledText:SetPoint("LEFT", label, "RIGHT", 8, 0);
    disabledText:SetText(addon.L["Disabled"]);

    local canvas = CreateFrame("Frame", nil, frame);
    canvas:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -22);
    canvas:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 4);
    canvas:SetClipsChildren(true);
    local background = canvas:CreateTexture(nil, "BACKGROUND");
    background:SetAllPoints();
    background:SetColorTexture(0.08, 0.08, 0.1, 0.85);

    local member = addon.CreateArenaPreviewUnitFrame(canvas);
    member:SetPoint("CENTER", canvas, "CENTER", 10, 0);
    local stockIcon = CreateFrame("Frame", nil, member);
    local stockSize = addon.ARENA_OFFENSIVE_ICON_STYLE.DEFAULT_DISPLAY_SIZE;
    stockIcon:SetSize(stockSize, stockSize);
    stockIcon:SetPoint("RIGHT", member, "LEFT", -3, 0);

    local icon = CreateFrame("Frame", nil, member);
    local texture, cooldown = addon.CreateArenaBigAuraVisual(icon);
    texture:SetTexture(addon.GetSpellTexture(sampleSpellID));
    local widget = {
        type = Type, frame = frame, canvas = canvas, member = member, stockIcon = stockIcon,
        icon = icon, cooldown = cooldown, disabledText = disabledText,
    };
    function widget:OnAcquire()
        self:SetFullWidth(true);
        self:SetHeight(previewHeight);
        previewWidgets[self] = true;
        RefreshPreview(self);
    end
    function widget:OnRelease()
        previewWidgets[self] = nil;
        StopPreview(self);
    end
    function widget:SetText(text) label:SetText(text) end
    function widget:SetFontObject(font) label:SetFontObject(font) end
    function widget:SetDisabled() end
    function widget:OnWidthSet() RefreshPreview(self) end
    frame:SetScript("OnShow", function() RefreshPreview(widget) end);
    frame:SetScript("OnHide", function() StopPreview(widget) end);
    cooldown:SetScript("OnCooldownDone", function()
        if widget.active then RestartPreview(widget) end
    end);
    return AceGUI:RegisterAsWidget(widget);
end

AceGUI:RegisterWidgetType(Type, Constructor, Version);
