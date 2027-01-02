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
function Frame:IsMouseMotionEnabled() return self.motion end
function Frame:SetMouseMotionEnabled(enabled) writable(); self.motion = enabled end
function Frame:Show() writable(); self.shown = true end
function Frame:Hide() writable(); self.shown = false end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:SetShown(shown) self.shown = shown end
function Frame:SetColorTexture(...) self.color = {...}; self.parent.backing = self end
function Frame:SetUsingParentLevel(enabled) self.usingParentLevel = enabled end
function Frame:SetIcon(icon) self.icon = icon end
function Frame:SetDurationCooldown(cooldown) self.cooldown = cooldown end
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
for _, method in ipairs({ "SetTexture", "SetVertexColor", "SetTexCoord", "SetDrawBling", "SetDrawSwipe",
    "SetReverse", "SetHideCountdownNumbers", "SetSwipeColor", "GetCountdownFontString", "SetDrawEdge",
    "SetMouseClickEnabled", "SetAuraProcessingPolicy", "SetText", "SetWidth",
    "SetTextColor", "SetClipsChildren" }) do Frame[method] = noop end
function Frame:CreateTexture() return CreateFrame("Texture", nil, self) end
Frame.CreateFontString = Frame.CreateTexture
function CreateFrame(kind, _, parent)
    local frame = setmetatable({ parent = parent, level = parent and parent.level + 1 or 0, alpha = 1,
        motion = true, shown = true, events = {} }, Frame)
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
    arenaOffensiveIconAnchor = "STOCK", arenaOffensiveIconDecimalThreshold = 3 }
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
    PROJECT_MAINLINE = true, MAX_ARENA_SIZE = 3, COUNTDOWN_FONT_SIZE_COEFFICIENT = 0.375,
    ARENA_OFFENSIVE_ICON_STYLE = { BASE_SIZE = 36, STOCK_SIZE = 34, ICON_INSET = 1,
        ICON_TEX_COORDS = { 0, 1, 0, 1 }, HIGHLIGHT_COLOR = { 1, 0.8, 0, 1 }, COOLDOWN_SWIPE_ALPHA = 0.55 },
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
local function makeRoster()
    local arena = CreateFrame("Frame", nil, UIParent)
    arena.memberUnitFrames = {}
    for i = 1, 3 do
        local member = CreateFrame("Frame", nil, arena)
        member.DebuffFrame = CreateFrame("Frame", nil, member)
        member.DebuffFrame:SetSize(34, 34)
        member.DebuffFrame.alpha = 0.7
        member.CastingBarFrame = CreateFrame("Frame", nil, member)
        member.CastingBarFrame:SetPoint("TOPRIGHT", member.DebuffFrame, "LEFT", -5, -5)
        arena.memberUnitFrames[i] = member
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
local container, root = containers[1], containers[1].parent
assert(stock.alpha == 0 and not stock.motion and stock.shown)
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
    assert(button.backing.allPoints == button and button.backing.color[4] == 1, "winner must be opaque")
    assert(button.cooldown.usingParentLevel and button.cooldown.threshold == 3)
    assert(slot.filter == filters[key] and not slot.options.candidateFilters)
    assert(slot.options.sortMethod == AuraContainerSortMethod.AuraInstanceIDOnly)
    assert(slot.options.sortDirection == AuraContainerSortDirection.Reverse)
    previousLevel = button.cooldown.level
end
local cc = container.slots.CrowdControl.button.cooldown
firstMember:Hide(); assert(not root:IsVisible()); firstMember:Show(); assert(root:IsVisible())
locked, secret = true, true
config.arenaOffensiveIconAnchor, config.arenaOffensiveIconScale = "RIGHT", 1.5
config.arenaOffensiveIconOffsetX, config.arenaOffensiveIconOffsetY = 10, -12
config.arenaOffensiveIconDecimalThreshold = 6
SweepyBoop:UpdateArenaOffensiveIcons()
assert(root.point[2] == stock and cc.threshold == 3)
event("ARENA_OPPONENT_UPDATE", "arena1", "seen")
assert(container.refreshes == 1 and containers[2].refreshes == 0)
locked = false
event("PLAYER_REGEN_ENABLED")
assert(root.point[1] == "RIGHT" and root.point[2] == firstMember and root.point[3] == "RIGHT")
assert(math.abs(root.width * root.scale - 51) < 0.001)
assert(math.abs(root.point[4] * root.scale - 10) < 0.001)
assert(math.abs(root.point[5] * root.scale + 12) < 0.001 and cc.threshold == 3)
secret = false; restrictionListener(); assert(cc.threshold == 6)

local options = addon.GetMainlineArenaFrameOptions(5)
local tabs = options.args
assert(tabs.offensiveIcons.name == "Big auras" and tabs.offensiveIcons.order == 1)
assert(tabs.drFixed.order == 2 and tabs.voiceAnnouncements.order == 3)
assert(tabs.offensiveIcons.args.arenaOffensiveIconScale.isPercent)
for key in pairs(tabs.offensiveIcons.args) do assert(not key:lower():find("standalone")) end
local widget = constructors[tabs.offensiveIcons.args.preview.dialogControl]()
widget.frame:Show(); widget:OnAcquire()
assert(widget.icon.point[2] == widget.member and widget.icon.scale == root.scale)
assert(math.abs(widget.icon.point[4] * widget.icon.scale - 10) < 0.001)
assert(widget.cooldown.threshold == 6 and widget.cooldown.remaining == 2.5)
options.set({"arenaOffensiveIconDecimalThreshold"}, 0)
assert(widget.cooldown.threshold == 0 and cc.threshold == 0)
options.set({"arenaOffensiveIconAnchor"}, "STOCK")
assert(widget.icon.point[2] == widget.stockIcon and root.point[2] == stock)
options.set({"arenaOffensiveIconOffsetX"}, 0)
options.set({"arenaOffensiveIconOffsetY"}, 0)
options.set({"arenaOffensiveIconScale"}, 1)
assert(widget.icon.point[1] == "CENTER" and widget.icon.point[3] == "CENTER")
assert(widget.icon.point[4] == 0 and widget.icon.point[5] == 0)
assert(math.abs(widget.icon.width * widget.icon.scale - widget.stockIcon.width) < 0.001)
widget:OnRelease(); assert(widget.cooldown.remaining == nil)

realProvider = false; providerListener(); assert(stock.alpha == 0.7 and stock.motion and not root.shown)
realProvider = true; providerListener(); assert(stock.alpha == 0 and not stock.motion and root.shown)
locked = true
options.set({"arenaOffensiveIconsEnabled"}, false)
assert(stock.alpha == 0 and root.shown)
locked = false; event("PLAYER_REGEN_ENABLED"); assert(stock.alpha == 0.7 and stock.motion and not root.shown)
assert(tabs.offensiveIcons.args.arenaOffensiveIconScale.disabled())
options.set({"arenaOffensiveIconsEnabled"}, true)
local newArena = CompactArenaFrame_Generate()
assert(#containers == 6 and newArena.memberUnitFrames[1].DebuffFrame.alpha == 0)
assert(stock.alpha == 0.7 and stock.motion and not root.shown)

local loaded = { arenaFrames = { arenaStandaloneOffensiveIconsEnabled = true, arenaStandaloneOffensiveIconMaxIcons = 2,
    standaloneBars = {}, arenaOffensiveIconOffsetX = 12, arenaOffensiveIconSize = 55,
    arenaImportantAuraVoiceEnabled = true } }
addon.RemoveObsoleteProfileSettings(loaded)
assert(loaded.arenaFrames.arenaStandaloneOffensiveIconsEnabled == nil)
assert(loaded.arenaFrames.arenaStandaloneOffensiveIconMaxIcons == nil)
assert(loaded.arenaFrames.standaloneBars and loaded.arenaFrames.arenaOffensiveIconOffsetX == 12)
assert(loaded.arenaFrames.arenaImportantAuraVoiceEnabled)
assert(loaded.arenaFrames.arenaOffensiveIconSize == nil)
assert(math.abs(loaded.arenaFrames.arenaOffensiveIconScale * 34 - 55) < 0.001)
local mixed = { arenaFrames = { arenaOffensiveIconSize = 55, arenaOffensiveIconScale = 1 } }
addon.RemoveObsoleteProfileSettings(mixed)
assert(mixed.arenaFrames.arenaOffensiveIconSize == nil and mixed.arenaFrames.arenaOffensiveIconScale == 1)
print("Arena Big auras mocks passed")
