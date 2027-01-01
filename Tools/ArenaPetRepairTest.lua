-- Run from the checkout root with Lua 5.1. Exercise the real sorter and
-- restricted snippets; this is not a simulation of WoW's security policy.
local function run(internal, scrub)
    local locked, driver, restricted, writes = false, nil, false, 0
    local Frame = {}
    Frame.__index = Frame
    function CreateFrame(_, _, _, template)
        local f = setmetatable({ attrs = {}, refs = {}, points = {}, shown = true, h = 72, w = 100 }, Frame)
        if template == 'SecureHandlerStateTemplate' then driver = f end
        return f
    end
    function Frame:GetPoint(i)
        local p = self.points[i]
        local relative = p[2]
        if restricted and scrub then relative = nil end
        return p[1], relative, p[3], p[4], p[5]
    end
    function Frame:SetPoint(a, relative, b, x, y)
        assert(not locked or restricted, 'ordinary combat write')
        writes = writes + 1
        for i, p in ipairs(self.points) do
            if p[1] == a then self.points[i] = {a, relative, b, x, y}; return end
        end
        table.insert(self.points, {a, relative, b, x, y})
    end
    function Frame:GetRect()
        if self == CompactPartyFrame then return 0, 0, self.w, self.h end
        if self == CompactPartyFrame.borderFrame then return 0, -154, 100, 216 end
        local p = self.points[1]
        local x, y, w, h = p[2]:GetRect()
        return x + (w-self.w)/2 + p[4], y + (p[3] == 'TOP' and h or 0) + p[5] - self.h + (self.drift or 0), self.w, self.h
    end
    function Frame:ClearAllPoints() assert(not locked); self.points = {} end
    function Frame:GetNumPoints() return #self.points end
    function Frame:IsProtected() return true, true end
    function Frame:GetEffectiveScale() return self.scale or 1 end
    function Frame:GetHeight() return self.h end
    function Frame:GetWidth() return self.w end
    function Frame:SetSize(w, h) self.w, self.h = w, h end
    function Frame:IsVisible() return self.shown end
    function Frame:IsShown() return self.shown end
    function Frame:Show() self.shown = true end
    function Frame:Hide() self.shown = false end
    function Frame:SetAttribute(k, v) self.attrs[k] = v end
    function Frame:GetAttribute(k) return self.attrs[k] end
    function Frame:SetFrameRef(k, v) self.refs[k] = v end
    function Frame:GetFrameRef(k) return self.refs[k] end
    function Frame:Execute(code, ...)
        return assert(loadstring('return function(self, ...) '..code..' end'))()(self, ...)
    end
    function Frame:RunAttribute(k, ...)
        for i = 1, select('#', ...) do assert(type(select(i, ...)) ~= 'table') end
        return self:Execute(assert(self.attrs[k]), ...)
    end
    local function noop() end
    Frame.RegisterEvent, Frame.UnregisterEvent, Frame.UnregisterAllEvents = noop, noop, noop
    Frame.SetScript, Frame.HookScript = noop, noop
    RegisterStateDriver, UnregisterStateDriver = noop, noop
    function SecureCmdOptionParse() return locked and 'yes' or 'no' end
    function InCombatLockdown() return locked end
    function UnitExists() return true end
    function UnitIsUnit(u) return u == 'raid3' end
    function IsInInstance() return true, 'arena' end
    function geterrorhandler() return error end
    function RunNextFrame(fn) fn() end
    function GetTime() return 1 end
    strsub, C_PvP, SlashCmdList = string.sub, {}, {}
    EditModeManagerFrame = { ShouldRaidFrameUseHorizontalRaidGroups = noop }
    local config = {arena3v3Enabled = true, arena3v3Position = 'Middle', arena3v3SortBy = 'Group'}
    SweepyBoop = {db = {profile = {raidFrames = config}}}
    local party, a, b = CreateFrame(), CreateFrame(), CreateFrame()
    CompactPartyFrame = party
    local m = {CreateFrame(), CreateFrame(), CreateFrame()}
    party.memberUnitFrames, party.petUnitFrames = m, {a, b}
    party.title = CreateFrame(); party.title.h = 10
    a.h, b.h = 30, 30
    local function native(first, second)
        for i, f in ipairs(m) do
            f.attrs.unit = 'raid'..i
            f.points = {{'TOP', m[i-1] or party, i == 1 and 'TOP' or 'BOTTOM', 0, i == 1 and -10 or 0}}
        end
        a.shown, b.shown = first, second
        a.points = first and {{'TOP', m[3], 'BOTTOM', 0, -2}} or {}
        b.points = second and {{'TOP', first and a or m[3], 'BOTTOM', 0, -2}} or {}
    end
    local addon = {PROJECT_MAINLINE = true, internal = internal}
    assert(loadfile('RaidFrames/ArenaPetRepair.lua'))('SweepyBoop', addon)
    assert(loadfile('RaidFrames/ArenaSorting.lua'))('SweepyBoop', addon)
    local function enable(on)
        locked = false
        config.arena3v3Enabled = on
        addon.RefreshArenaSorting()
    end
    local function target(f) return f.points[1][2] end
    local function attempt(success)
        local before = writes
        locked, restricted = true, true
        driver:RunAttribute('attempt', 'refresh')
        restricted = false
        if success then
            assert(target(m[1]) == driver.refs.slot1 and target(m[3]) == driver.refs.slot2 and target(m[2]) == driver.refs.slot3)
        else
            assert(writes == before, 'invalid dependency caused a partial write')
        end
    end
    native(true, true); enable(true)
    assert(driver.attrs.armed and target(a) == driver.refs.slot3 and target(b) == a)
    native(false, true); attempt(true)
    assert(target(b) == driver.refs.slot3 and #a.points == 0)
    assert(not internal or addon.ArenaPetRepair.Snapshot():find('lastPromotion=1'))
    native(false, true); attempt(true) -- same pet state, new native layout
    assert(target(b) == driver.refs.slot3)
    attempt(false) -- already positioned: no new write
    native(false, false); attempt(true)
    assert(#a.points == 0 and #b.points == 0)
    native(true, true); attempt(true)
    assert(target(a) == driver.refs.slot3 and target(b) == a)
    native(true, false); attempt(true); assert(target(a) == driver.refs.slot3)
    native(false, true); b.points[1][5] = -3; attempt(false)
    native(false, true); b.points[2] = {'LEFT', m[3], 'LEFT', 0, 0}; attempt(false)
    native(false, true); b.scale = 2; attempt(false); b.scale = nil
    native(false, true); b.drift = 1; attempt(false); b.drift = nil
    native(true, true); a.shown = false; attempt(false) -- still chained to hidden A
    native(false, true); attempt(true); enable(false)
    assert(target(b) == m[3] and b.points[1][5] == -2, 'restored stale pet chain')
    native(true, true); enable(true); native(false, true); attempt(true)
    native(true, true); enable(false); assert(target(b) == a, 'overwrote newer native chain')
    native(true, true); enable(true); native(false, true); attempt(true)
    enable(true) -- combat exit: re-plan with B as the only native leader
    assert(driver.attrs.armed and target(b) == driver.refs.slot3)
    native(false, true); attempt(true); assert(target(b) == driver.refs.slot3)
    enable(false); assert(target(b) == m[3])
    native(false, false); enable(true); assert(driver.attrs.armed)
    native(false, true); attempt(false) -- no template; never reuse the previous plan
    enable(false)
    local border = CreateFrame()
    party.borderFrame = border
    local function resetBorder()
        native(false, false)
        border.points = {{'TOPLEFT', m[1], 'TOPLEFT', 0, 0}, {'BOTTOMRIGHT', m[3], 'BOTTOMRIGHT', 0, 0}}
    end
    resetBorder(); enable(true); assert(driver.attrs.armed)
    resetBorder(); attempt(true)
    assert(target(border) == driver.refs.slot1 and border.points[2][2] == driver.refs.slot3)
    enable(false); assert(target(border) == m[1] and border.points[2][2] == m[3])
    print('PASS internal='..tostring(internal)..' scrub='..tostring(scrub))
end
for _, internal in ipairs({false, true}) do
    for _, scrub in ipairs({false, true}) do run(internal, scrub) end
end
