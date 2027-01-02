-- Run from the checkout root with Lua 5.1. Mocks verify the configuration sent
-- to FrameXML and lifecycle, not the client renderer or security policy.
local locked, secret, realProvider = false, false, true
local eventFrame, providerListener, restrictionListener
local containers, constructors = {}, {}
local function noop() end
local function writable() assert(not locked, "ordinary combat write") end
local Frame = {}; Frame.__index = Frame
function Frame:SetPoint(...) writable(); self.point = {...} end
function Frame:ClearAllPoints() writable(); self.point = nil end
function Frame:SetAllPoints(target) self.allPoints = target end
function Frame:SetScale(scale) writable(); self.scale = scale end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:GetParent() return self.parent end
function Frame:GetFrameLevel() return self.level end
function Frame:SetFrameLevel(level) writable(); self.level = level end
function Frame:SetScript(key, handler) self[key] = handler end
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:IsForbidden() return self.forbidden end
function Frame:GetAlpha() return self.alpha end
function Frame:SetAlpha(alpha) writable(); self.alpha = alpha end
function Frame:SetIgnoreParentAlpha(ignore) self.ignoreParentAlpha = ignore end
function Frame:GetEffectiveAlpha()
    return self.alpha * (self.parent and not self.ignoreParentAlpha and self.parent:GetEffectiveAlpha() or 1)
end
function Frame:IsMouseMotionEnabled() return self.motion end
function Frame:SetMouseMotionEnabled(enabled) writable(); self.motion = enabled end
function Frame:Show() writable(); self.shown = true end
function Frame:Hide() writable(); self.shown = false end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:SetShown(shown) self.shown = shown end
function Frame:SetColorTexture(...) self.color = {...} end
function Frame:SetVertexColor(r, g, b, a)
    assert(not secret or not self.parent.restricted, "write to a restricted aura button's rim")
    self.color = {r, g, b, a or 1}
end
function Frame:SetTexture(asset) self.asset = asset end
function Frame:SetDesaturated(value) self.desaturated = value end
function Frame:SetSnapToPixelGrid(snap) self.pixelSnap = snap end
function Frame:SetTexelSnappingBias(bias) self.texelBias = bias end
function Frame:AddMaskTexture(mask) self.mask = mask end
function Frame:SetSwipeTexture(asset, r, g, b, a)
    assert(r and g and b and a)
    self.swipe = asset
end
function Frame:SetText(text) self.text = text end
function Frame:SetUsingParentLevel(enabled) self.usingParentLevel = enabled end
function Frame:SetIcon(icon) self.icon = icon end
function Frame:SetDurationCooldown(cooldown) self.cooldown = cooldown end
function Frame:GetCountdownFontString()
    self.countdownText = self.countdownText or {
        GetFont = function() return "MockFont", 12, "OUTLINE" end,
        SetFont = function(text, _, size) text.size = size end,
    }
    return self.countdownText
end
function Frame:SetCountdownMillisecondsThreshold(seconds)
    assert(not secret or not self.parent.restricted, "write to a restricted aura button's cooldown")
    self.threshold = seconds
end
function Frame:SetCooldown(start, duration) self.remaining = start + duration - GetTime() end
function Frame:Clear() self.remaining = nil end
function Frame:SetUnit(unit) self.unit = unit end
function Frame:SetEditModePreviewEnabled(enabled) self.editMode = enabled end
function Frame:UpdateAllAuras() self.refreshes = self.refreshes + 1 end
function Frame:AddAuraSlot(key, filter, options)
    local button = CreateFrame("AuraButton", nil, self)
    options.initializeFrame(button)
    button.restricted = true
    self.slots[key] = { filter = filter, options = options, button = button }
end
for _, method in ipairs({ "SetTexCoord", "SetDrawBling", "SetDrawSwipe",
    "SetReverse", "SetHideCountdownNumbers", "SetSwipeColor", "SetDrawEdge",
    "SetMouseClickEnabled", "SetAuraProcessingPolicy", "SetWidth", "SetEdgeTexture",
    "SetTextColor", "SetClipsChildren", "SetHorizTile", "SetVertTile" }) do Frame[method] = noop end
function Frame:CreateTexture(_, layer)
    local texture = CreateFrame("Texture", nil, self)
    self.layers[layer] = texture
    return texture
end
function Frame:CreateMaskTexture() return CreateFrame("MaskTexture", nil, self) end
Frame.CreateFontString = Frame.CreateTexture
function CreateFrame(kind, _, parent)
    local frame = setmetatable({ parent = parent, level = parent and parent.level + 1 or 0, alpha = 1,
        kind = kind, motion = true, shown = true, events = {}, layers = {}, children = {} }, Frame)
    if parent then table.insert(parent.children, frame) end
    if kind == "AuraContainer" then
        frame.slots, frame.refreshes = {}, 0
        containers[#containers + 1] = frame
    elseif kind == "Frame" and not parent and not eventFrame then
        eventFrame = frame
    end
    return frame
end
function InCombatLockdown() return locked end
function GetTime() return 100 end
function hooksecurefunc(name, fn)
    local old = _G[name]
    _G[name] = function(...)
        local result = old(...)
        fn(...)
        return result
    end
end
C_Secrets = { ShouldAurasBeSecret = function() return secret end }
CustomAuraContainerAuraProcessingPolicy = { None = 0 }
AuraContainerSortMethod = { AuraInstanceIDOnly = 8 }
AuraContainerSortDirection = { Reverse = 1 }
local config = { arenaOffensiveIconsEnabled = true,
    arenaOffensiveIconAnchor = "RIGHT", arenaOffensiveIconDecimalThreshold = 3 } -- Legacy anchor must be ignored.
SweepyBoop = { db = { profile = { arenaFrames = config } } }
local aceGUI = {
    GetWidgetVersion = noop,
    RegisterWidgetType = function(_, name, constructor) constructors[name] = constructor end,
    RegisterAsWidget = function(_, widget)
        widget.SetFullWidth = noop
        widget.SetHeight = function(w, height) w.frame.height = height end
        return widget
    end,
}
function LibStub() return aceGUI end
local addon = {
    PROJECT_MAINLINE = true, MAX_ARENA_SIZE = 3, COUNTDOWN_FONT_SIZE_COEFFICIENT = 0.375, DR_COUNTDOWN_FONT_SCALE = 0.425,
    INTERFACE_SWEEPY = "Interface/AddOns/SweepyBoop/",
    DEFENSIVE_AURA_BORDER_COLORS = { Defensive = { 0, 1, 0 }, External = { 0, 0, 1 } },
    ARENA_OFFENSIVE_ICON_STYLE = { BASE_SIZE = 36, STOCK_SIZE = 34, ICON_INSET = 1,
        ICON_TEX_COORDS = { 0, 1, 0, 1 }, HIGHLIGHT_COLOR = { 1, 0.8, 0, 1 }, COOLDOWN_SWIPE_ALPHA = 0.55,
        BACKDROP_COLOR = { 0, 0, 0, 1 }, SHADOW_TEX_COORDS = { 0, 1, 0, 1 }, SHADOW_SIZE = 48,
        SHADOW_ALPHA = 1, SHADOW_OFFSET_X = 0, SHADOW_OFFSET_Y = 0 },
    IsUsingRealAuraData = function() return realProvider end, IsSecretValue = function() return false end,
    RegisterAuraDataProviderListener = function(_, fn) providerListener = fn end,
    RegisterAuraRestrictionListener = function(_, fn) restrictionListener = fn end,
    L = setmetatable({}, { __index = function(_, key) return key end }),
    CLASSORDER = {}, ARENA_IMPORTANT_AURA_VOICE_CALLOUTS = {}, RAID_BUFF_BAR_NAMES = {},
    ARENA_IMPORTANT_AURA_VOICE_PACKS = { alliance = {}, horde = {} },
    FORMAT_ATLAS = function() return "" end, GetSpellTexture = function(id) return id end,
    GetArenaDRFixedOptions = function() return {} end, GetNameplateDROptions = function() return {} end,
    LocalizeOptions = function(options) return options end,
}
for _, path in ipairs({"ArenaFrames/OffensiveIcons", "ArenaFrames/OffensiveIconPreviewWidget", "ArenaFrames/Options",
    "Profiles/Helpers"}) do assert(loadfile(path .. ".lua"))("SweepyBoop", addon) end
SweepyBoop:SetupArenaOffensiveIcons()
local function event(name, ...)
    assert(eventFrame.events[name], name)
    eventFrame:OnEvent(name, ...)
end
assert(#containers == 0)
UIParent = CreateFrame("Frame")
local raidButton = CreateFrame("Frame", nil, UIParent)
local raidIcon, raidCooldown, raidBacking, raidBorder = addon.CreateImportantAuraVisual(raidButton, "RaidShadow")
assert(not raidIcon.mask and not raidCooldown.swipe and raidBacking.color[4] == 1)
assert(raidCooldown:GetCountdownFontString().size == 13)
assert(raidBorder.asset == "RaidShadow" and raidBorder.width == 48)
local function makeRoster()
    local arena = CreateFrame("Frame", nil, UIParent)
    arena.memberUnitFrames = {}
    arena.stealthedUnitFrames = {}
    for i = 1, 3 do
        local member = CreateFrame("Frame", nil, arena)
        member.DebuffFrame = CreateFrame("Frame", nil, member)
        member.DebuffFrame:SetSize(34, 34)
        member.DebuffFrame.alpha = 0.7
        member.CastingBarFrame = CreateFrame("Frame", nil, member)
        member.CastingBarFrame:SetPoint("TOPRIGHT", member.DebuffFrame, "LEFT", -5, -5)
        arena.memberUnitFrames[i] = member
        if i < 3 then -- An absent stealth frame must not prevent the aura replacement.
            local stealthedMember = CreateFrame("Frame", nil, arena)
            stealthedMember.alpha = 0.55
            stealthedMember:Hide()
            stealthedMember.StealthIcon = stealthedMember:CreateTexture(nil, "ARTWORK")
            stealthedMember.StealthIcon.alpha = 0.8
            stealthedMember.NameText = stealthedMember:CreateFontString(nil, "OVERLAY")
            stealthedMember.BarTexture = stealthedMember:CreateTexture(nil, "BORDER")
            arena.stealthedUnitFrames[i] = stealthedMember
        end
    end
    CompactArenaFrame = arena
    return arena
end
CompactArenaFrame_Generate = makeRoster
-- Handle late load and create replacements when Blizzard generates its frames.
local arena = makeRoster()
event("ADDON_LOADED")
assert(not eventFrame.events.ADDON_LOADED and #containers == 3)
local firstMember = arena.memberUnitFrames[1]
local stock = firstMember.DebuffFrame
local stealthedMember = arena.stealthedUnitFrames[1]
local stealthIcon = stealthedMember.StealthIcon
local stealthIndicator = stealthedMember.children[#stealthedMember.children]
local container, root = containers[1], containers[1].parent
assert(stock.alpha == 0 and not stock.motion and stock.shown)
assert(stealthIcon.alpha == 0 and not stealthIndicator:IsVisible())
assert(stealthIndicator.kind == "Frame" and stealthIndicator:GetParent() == stealthedMember)
assert(stealthIndicator.point[2] == stock and stealthIndicator.scale == root.scale)
assert(stealthIndicator.layers.ARTWORK.asset == "Interface\\Icons\\Ability_Stealth")
assert(not stealthIndicator.layers.ARTWORK.desaturated)
assert(stealthIndicator.layers.ARTWORK:GetEffectiveAlpha() == 1 and stealthedMember:GetEffectiveAlpha() == 0.55)
for _, child in ipairs(stealthIndicator.children) do assert(child.kind ~= "Cooldown") end
assert(firstMember.CastingBarFrame.point[2] == stock)
assert(root.parent == firstMember and root.point[2] == stock)
assert(root.point[1] == "CENTER" and root.point[3] == "CENTER" and root.point[4] == 0 and root.point[5] == 0)
assert(math.abs(root.width * root.scale - stock.width) < 0.001)
assert(math.abs(root.height * root.scale - stock.height) < 0.001)
assert(container.unit == "arena1" and not container.editMode and containers[3].unit == "arena3")

local filters = {
    External = "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE", Defensive = "HELPFUL|BIG_DEFENSIVE",
    Important = "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE", CrowdControl = "HARMFUL|CROWD_CONTROL",
}
local previousLevel = 0
for _, key in ipairs({"External", "Defensive", "Important", "CrowdControl"}) do
    local slot = assert(container.slots[key], key)
    local button = slot.button
    assert(button.parent == container and button.point[1] == "CENTER" and button.point[2] == container)
    assert(button.level > previousLevel and button.width == 36 and button.height == 36 and not button.motion)
    local plate, rim = button.layers.BACKGROUND, button.layers.BORDER
    if key == "Defensive" then assert(rim.color[1] == 0 and rim.color[2] == 1 and rim.color[3] == 0) end
    if key == "External" then assert(rim.color[1] == 0 and rim.color[2] == 0 and rim.color[3] == 1) end
    assert(plate.allPoints == button and plate.color[4] == 1)
    assert(plate.asset == "Interface/AddOns/SweepyBoop/Art/ArenaBigAuraRounded")
    assert(rim.asset == plate.asset and rim.point[4] == -1.45 and rim.color[4] == 1)
    assert(button.icon.mask.allPoints == button.icon and button.icon.mask.asset == plate.asset)
    for _, texture in ipairs({plate, rim, button.icon, button.icon.mask}) do
        assert(texture.texelBias == 0 and texture.pixelSnap == false)
    end
    assert(button.cooldown.swipe == plate.asset and button.cooldown.usingParentLevel and button.cooldown.threshold == 3)
    assert(button.cooldown:GetCountdownFontString().size == 15)
    assert(slot.filter == filters[key] and not slot.options.candidateFilters)
    assert(slot.options.sortMethod == AuraContainerSortMethod.AuraInstanceIDOnly)
    assert(slot.options.sortDirection == AuraContainerSortDirection.Reverse)
    previousLevel = button.cooldown.level
end
local cc = container.slots.CrowdControl.button.cooldown
locked, secret = true, true
-- Mock Blizzard's visibility change in combat; the addon must not write anything to detect it.
firstMember.shown, stealthedMember.shown = false, true
assert(not root:IsVisible() and stealthIndicator:IsVisible())
assert(stealthedMember:IsVisible() and stealthedMember.alpha == 0.55 and stealthIcon.alpha == 0)
assert(stealthedMember.NameText:IsVisible() and stealthedMember.BarTexture:IsVisible())
firstMember.shown, stealthedMember.shown = true, false
assert(root:IsVisible() and not stealthIndicator:IsVisible())
config.arenaOffensiveIconScale = 1.5
config.arenaOffensiveIconOffsetX, config.arenaOffensiveIconOffsetY = 10, -12
config.arenaOffensiveIconDecimalThreshold = 6
SweepyBoop:UpdateArenaOffensiveIcons()
assert(root.point[2] == stock and root.point[4] == 0 and root.point[5] == 0 and cc.threshold == 3)
event("ARENA_OPPONENT_UPDATE", "arena1", "seen")
assert(container.refreshes == 1 and containers[2].refreshes == 0)
locked = false
event("PLAYER_REGEN_ENABLED")
assert(root.point[1] == "CENTER" and root.point[2] == stock and root.point[3] == "CENTER")
assert(math.abs(root.width * root.scale - 51) < 0.001)
assert(math.abs(root.point[4] * root.scale - 10) < 0.001)
assert(math.abs(root.point[5] * root.scale + 12) < 0.001 and cc.threshold == 3)
assert(stealthIndicator.scale == root.scale)
assert(stealthIndicator.point[4] == root.point[4] and stealthIndicator.point[5] == root.point[5])
secret = false; restrictionListener(); assert(cc.threshold == 6)

local options = addon.GetMainlineArenaFrameOptions(5)
local tabs = options.args
assert(tabs.offensiveIcons.name == "Big auras" and tabs.offensiveIcons.order == 1)
assert(tabs.drFixed.order == 2 and tabs.voiceAnnouncements.order == 3)
assert(tabs.offensiveIcons.args.arenaOffensiveIconScale.isPercent)
local auraArgs = tabs.offensiveIcons.args
assert(not auraArgs.arenaOffensiveIconAnchor)
local colorPickers = 0
for key, option in pairs(auraArgs) do
    assert(not key:lower():find("standalone"))
    if option.type == "color" then colorPickers = colorPickers + 1 end
end
assert(colorPickers == 4)
for key in pairs(filters) do assert(auraArgs["border" .. key].type == "color") end
assert(not auraArgs.stealthIndicatorHeader)
assert(not auraArgs.arenaStealthIndicatorScale and not auraArgs.arenaStealthIndicatorOffsetX and not auraArgs.arenaStealthIndicatorOffsetY)
local widget = constructors[auraArgs.preview.dialogControl]()
widget.frame:Show(); widget:OnAcquire()
assert(widget.texture.asset == 12472 and widget.rim.color[1] == 1)
local captions = 0
for _, child in ipairs(widget.canvas.children) do
    if child.text then
        assert(child.text == "Stealth")
        captions = captions + 1
    end
end
assert(captions == 1, "only the right sample has a caption")
assert(widget.icon.point[2] == widget.stockIcon and widget.icon.scale == root.scale)
assert(math.abs(widget.icon.point[4] * widget.icon.scale - 10) < 0.001)
assert(widget.cooldown.threshold == 6 and widget.cooldown.remaining == 8)
assert(widget.cooldown:GetCountdownFontString().size == 15)
assert(widget.stealthIcon.point[2] == widget.stealthStockIcon)
assert(widget.stealthIcon.parent.alpha == stealthedMember.alpha)
assert(widget.stealthIcon.layers.ARTWORK.asset == stealthIndicator.layers.ARTWORK.asset)
assert(not widget.stealthIcon.layers.ARTWORK.desaturated and widget.stealthIcon:GetEffectiveAlpha() == 1)
for _, child in ipairs(widget.stealthIcon.children) do assert(child.kind ~= "Cooldown") end

options.set({"arenaOffensiveIconOffsetX"}, -18)
options.set({"arenaOffensiveIconOffsetY"}, 7)
options.set({"arenaOffensiveIconScale"}, 0.75)
assert(math.abs(root.width * root.scale - 25.5) < 0.001)
assert(math.abs(root.point[4] * root.scale + 18) < 0.001)
assert(math.abs(root.point[5] * root.scale - 7) < 0.001)
for _, icon in ipairs({stealthIndicator, widget.icon, widget.stealthIcon}) do
    assert(icon.scale == root.scale and icon.point[4] == root.point[4] and icon.point[5] == root.point[5])
end

widget.cooldown.remaining = 4.25
options.set({"arenaOffensiveIconDecimalThreshold"}, 0)
assert(widget.cooldown.threshold == 0 and cc.threshold == 0 and widget.cooldown.remaining == 4.25)
widget.cooldown:OnCooldownDone()
assert(widget.cooldown.remaining == 8)
options.set({"arenaOffensiveIconOffsetX"}, 0)
options.set({"arenaOffensiveIconOffsetY"}, 0)
options.set({"arenaOffensiveIconScale"}, 1)
assert(widget.icon.point[1] == "CENTER" and widget.icon.point[3] == "CENTER")
assert(widget.icon.point[4] == 0 and widget.icon.point[5] == 0)
assert(math.abs(widget.icon.width * widget.icon.scale - widget.stockIcon.width) < 0.001)

local ccRim = container.slots.CrowdControl.button.layers.BORDER
local defensiveRim = container.slots.Defensive.button.layers.BORDER
local ccBefore, defensiveBefore = ccRim.color, defensiveRim.color
secret = true
auraArgs.borderCrowdControl.set(nil, 0.1, 0.2, 0.3)
assert(widget.texture.asset == 118)
assert(widget.rim.color[1] == 0.1 and ccRim.color == ccBefore)
secret = false; restrictionListener()
local r, g, b = auraArgs.borderCrowdControl.get()
assert(r == 0.1 and g == 0.2 and b == 0.3)
assert(ccRim.color[1] == r and ccRim.color[2] == g and ccRim.color[3] == b)
assert(defensiveRim.color == defensiveBefore and #containers == 3, "restyle only the changed category")

config.arenaOffensiveIconsEnabled = false
addon.RefreshArenaOffensiveIconPreviewWidgets()
assert(widget.stealthIcon:GetEffectiveAlpha() == 0.45 and widget.icon:GetEffectiveAlpha() == 0.45)
config.arenaOffensiveIconsEnabled = true
addon.RefreshArenaOffensiveIconPreviewWidgets()
widget:OnRelease(); assert(widget.cooldown.remaining == nil)

realProvider = false; providerListener(); assert(stock.alpha == 0.7 and stock.motion and not root.shown)
assert(stealthIcon.alpha == 0.8 and not stealthIndicator.shown)
realProvider = true; providerListener(); assert(stock.alpha == 0 and not stock.motion and root.shown)
assert(stealthIcon.alpha == 0 and stealthIndicator.shown)
assert(stealthedMember.children[#stealthedMember.children] == stealthIndicator, "reuse the unseen badge")
locked = true
options.set({"arenaOffensiveIconsEnabled"}, false)
assert(stock.alpha == 0 and root.shown and stealthIcon.alpha == 0 and stealthIndicator.shown)
locked = false; event("PLAYER_REGEN_ENABLED"); assert(stock.alpha == 0.7 and stock.motion and not root.shown)
assert(stealthIcon.alpha == 0.8 and not stealthIndicator.shown)
assert(tabs.offensiveIcons.args.arenaOffensiveIconScale.disabled())
options.set({"arenaOffensiveIconsEnabled"}, true)
local newArena = CompactArenaFrame_Generate()
assert(#containers == 6 and newArena.memberUnitFrames[1].DebuffFrame.alpha == 0)
assert(newArena.stealthedUnitFrames[1].StealthIcon.alpha == 0)
assert(stock.alpha == 0.7 and stock.motion and not root.shown and stealthIcon.alpha == 0.8)

local loaded = { arenaFrames = { arenaStandaloneOffensiveIconsEnabled = true, arenaStandaloneOffensiveIconMaxIcons = 2,
    standaloneBars = {}, arenaOffensiveIconOffsetX = 12, arenaOffensiveIconSize = 55,
    arenaOffensiveIconAnchor = "RIGHT", arenaImportantAuraVoiceEnabled = true } }
addon.RemoveObsoleteProfileSettings(loaded)
assert(loaded.arenaFrames.arenaStandaloneOffensiveIconsEnabled == nil)
assert(loaded.arenaFrames.arenaStandaloneOffensiveIconMaxIcons == nil)
assert(loaded.arenaFrames.standaloneBars and loaded.arenaFrames.arenaOffensiveIconOffsetX == 12)
assert(loaded.arenaFrames.arenaImportantAuraVoiceEnabled)
assert(loaded.arenaFrames.arenaOffensiveIconAnchor == nil)
assert(loaded.arenaFrames.arenaOffensiveIconSize == nil)
assert(math.abs(loaded.arenaFrames.arenaOffensiveIconScale * 34 - 55) < 0.001)
local mixed = { arenaFrames = { arenaOffensiveIconSize = 55, arenaOffensiveIconScale = 1 } }
addon.RemoveObsoleteProfileSettings(mixed)
assert(mixed.arenaFrames.arenaOffensiveIconSize == nil and mixed.arenaFrames.arenaOffensiveIconScale == 1)
print("Arena Big auras mocks passed")
