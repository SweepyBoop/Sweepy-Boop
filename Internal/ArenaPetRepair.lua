local _, addon = ...;
if not addon.internal or not addon.PROJECT_MAINLINE then return end

-- Experimental: let Blizzard evaluate real pet transitions after event delivery.
-- No event handler, timer or ordinary Lua callback writes anchors in combat.
local repair = {};
addon.ArenaPetRepair = repair;
local driver, count, armed, status = nil, 0, nil, "off";

local transition = [[
    if not self:GetAttribute("armed") or SecureCmdOptionParse("[combat] yes; no") ~= "yes" then return end
    self:SetAttribute("serial", (self:GetAttribute("serial") or 0) + 1)
    self:SetAttribute("trigger", self:GetAttribute(stateid)..":"..newstate)
    self:SetAttribute("outcome", "checking")
    local party = self:GetFrameRef("party")
    local n = self:GetAttribute("count")
    if not party:IsVisible() then self:SetAttribute("outcome", "hidden"); return end
    for i = 1, self:GetAttribute("unused") do
        if self:GetFrameRef("unused"..i):IsShown() then self:SetAttribute("outcome", "roster"); return end
    end
    -- Accept only a complete native vertical chain or our own complete plan.
    -- Each member has exactly one TOP point. Replace it in place so a
    -- rejected SetPoint cannot leave a button with no anchor.
    local native, bound = true, true
    for i = 1, n do
        local member = self:GetFrameRef("member"..i)
        local slot = self:GetFrameRef("slot"..i)
        local unit = self:GetAttribute("unit"..i)
        if not member:IsVisible() or member:GetAttribute("unit") ~= unit or not UnitExists(unit) then
            self:SetAttribute("outcome", "roster"); return
        end
        if not slot:IsProtected() or member:GetWidth() ~= slot:GetWidth() or member:GetHeight() ~= slot:GetHeight() then
            self:SetAttribute("outcome", "geometry"); return
        end
        local a, relative, b, x, y = member:GetPoint(1)
        if member:GetNumPoints() ~= 1 or a ~= "TOP" or x ~= 0 then
            self:SetAttribute("outcome", "points"); return
        end
        native = native and relative == self:GetFrameRef("base"..i) and b == self:GetAttribute("edge"..i)
            and y == self:GetAttribute("offset"..i)
        bound = bound and relative == slot and b == "TOP" and y == 0
    end
    if bound then self:SetAttribute("outcome", "intact"); return end
    if not native then self:SetAttribute("outcome", "foreign"); return end
    self:SetAttribute("outcome", "writing")
    for i = 1, n do
        local member = self:GetFrameRef("member"..i)
        member:SetPoint("TOP", self:GetFrameRef("slot"..i), "TOP", 0, 0)
    end
    -- Redirect only previously owned direct points. A newly chained pet must
    -- stay attached to its predecessor, not the previous round's pet layout.
    for i = 1, self:GetAttribute("extras") do
        local extra = self:GetFrameRef("extra"..i)
        for j = 1, extra:GetNumPoints() do
            local a, relative, b, x, y = extra:GetPoint(j)
            if a == self:GetAttribute("point"..i) and relative == self:GetFrameRef("from"..i) then
                extra:SetPoint(a, self:GetFrameRef("to"..i), b, x, y)
                break
            end
        end
    end
    self:SetAttribute("outcome", "rebound")
]];

function repair.Disarm()
    if InCombatLockdown() or not driver then return end
    driver:SetAttribute("armed", nil);
    armed, status = nil, "off";
    for i = 1, count do UnregisterStateDriver(driver, "pet" .. i) end
    count = 0;
end

local function Configure(plan, slots, originals)
    driver = driver or CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate");
    if not plan.party:IsProtected() then return "unprotected party" end
    for i = 1, #plan.members do
        if not select(2, slots[i]:IsProtected()) then return "unprotected slot" end
    end
    driver:SetFrameRef("party", plan.party);
    local unused, extras = 0, 0;
    for _, frame in ipairs(plan.party.memberUnitFrames) do
        if not frame:IsProtected() then return "unprotected member" end
        if not plan.native[frame] then
            unused = unused + 1;
            driver:SetFrameRef("unused" .. unused, frame);
        end
    end
    for i, member in ipairs(plan.members) do
        local id = member.id;
        local pet = member.unit == "player" and "pet" or member.unit:gsub("(%d+)$", "pet%1");
        if not (pet == "pet" or pet:match("^raidpet%d+$") or pet:match("^partypet%d+$")) then return "token" end
        driver:SetFrameRef("member" .. i, member.frame);
        driver:SetFrameRef("slot" .. i, slots[i]);
        driver:SetFrameRef("base" .. i, id == 1 and plan.party or plan.party.memberUnitFrames[id - 1]);
        driver:SetAttribute("offset" .. i, id == 1 and -plan.top or 0);
        driver:SetAttribute("edge" .. i, id == 1 and "TOP" or "BOTTOM");
        driver:SetAttribute("unit" .. i, member.unit);
        local key = "pet" .. i;
        driver:SetAttribute(key, pet);
        driver:SetAttribute("_onstate-" .. key, transition);
        count = i;
        RegisterStateDriver(driver, key, "[@" .. pet .. ",exists] present; absent");
    end
    for frame in pairs(plan.extras) do
        if frame:IsProtected() then
            for _, point in ipairs(originals[frame].points) do
                local row = plan.native[point[2]];
                if row then
                    extras = extras + 1;
                    driver:SetFrameRef("extra" .. extras, frame);
                    driver:SetAttribute("point" .. extras, point[1]);
                    driver:SetFrameRef("from" .. extras, point[2]);
                    driver:SetFrameRef("to" .. extras, slots[row]);
                end
            end
        end
    end
    driver:SetAttribute("extras", extras);
    driver:SetAttribute("unused", unused);
    driver:SetAttribute("count", count);
    driver:SetAttribute("armed", true);
    armed = plan;
    return "armed";
end

function repair.Arm(plan, slots, originals)
    if InCombatLockdown() or armed == plan then return end
    repair.Disarm();
    if plan.hide then status = "hidden mode"; return end
    local ok, result = pcall(Configure, plan, slots, originals);
    if not ok or not armed then
        repair.Disarm();
        status = ok and result or "setup error";
        if not ok then geterrorhandler()(result) end
    else
        status = result;
    end
end

function repair.Snapshot()
    if not armed then return status end
    local states = {};
    for i = 1, count do
        states[i] = driver:GetAttribute("pet" .. i) .. "=" .. (driver:GetAttribute("state-pet" .. i) or "?");
    end
    return ("%s #%d %s %s [%s]"):format(status, driver:GetAttribute("serial") or 0,
        driver:GetAttribute("trigger") or "-", driver:GetAttribute("outcome") or "-", table.concat(states, ","));
end
