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
    self:SetAttribute("mismatch", nil)
    local party = self:GetFrameRef("party")
    local n = self:GetAttribute("count")
    local scale = party:GetEffectiveScale()
    self:SetAttribute("peakPx", nil)
    self:SetAttribute("scale", scale)
    if not party:IsVisible() then self:SetAttribute("outcome", "hidden"); return end
    for i = 1, self:GetAttribute("unused") do
        if self:GetFrameRef("unused"..i):IsShown() then self:SetAttribute("outcome", "roster"); return end
    end
    -- Accept only a complete native vertical chain or our own complete plan.
    -- Each member has exactly one TOP point. Replace it in place so a
    -- rejected SetPoint cannot leave a button with no anchor.
    -- Slots use party coordinates. Compare each live member to its own plan,
    -- not the slot's rounded size. Check local gaps AND each stacked boundary.
    local drift, peak, limit = 0, 0, 0.5
    local native, bound, mismatch = true, true, ""
    for i = 1, n do
        local member = self:GetFrameRef("member"..i)
        local slot = self:GetFrameRef("slot"..i)
        local unit = self:GetAttribute("unit"..i)
        if not member:IsVisible() or member:GetAttribute("unit") ~= unit or not UnitExists(unit) then
            self:SetAttribute("outcome", "roster"); return
        end
        local id = self:GetAttribute("id"..i)
        local protected, explicit = slot:IsProtected()
        local ms = member:GetEffectiveScale()
        local ss = protected and explicit and slot:GetEffectiveScale()
        local h, planned = member:GetHeight(), self:GetAttribute("height"..i)
        if not protected or not explicit or not scale or not (scale > 0) or ms ~= scale or ss ~= scale
            or not h or not (h > 0) or not planned or not (planned > 0) then
            self:SetAttribute("mismatch", "m"..id.."->s"..i.." protected="..tostring(protected).." explicit="..tostring(explicit)
                .." member/slotScale="..tostring(ms).."/"..tostring(ss).." h="..tostring(h).."/"..tostring(planned))
            self:SetAttribute("outcome", "geometry"); return
        end
        local delta = (h-planned)*scale
        drift = drift + delta
        if not (math.abs(delta) <= limit and math.abs(drift) <= limit) then
            self:SetAttribute("mismatch", "m"..id.."->s"..i.." h="..h.."/"..planned.." rowPx="..delta.." driftPx="..drift)
            self:SetAttribute("outcome", "geometry"); return
        end
        peak = math.max(peak, math.abs(delta), math.abs(drift))
        local a, relative, b, x, y = member:GetPoint(1)
        local points = member:GetNumPoints()
        if points ~= 1 or a ~= "TOP" or x ~= 0 then
            self:SetAttribute("mismatch", "m"..id.." count="..tostring(points).." point="..tostring(a).." x="..tostring(x))
            self:SetAttribute("outcome", "points"); return
        end
        local edge, offset = self:GetAttribute("edge"..i), self:GetAttribute("offset"..i)
        local diff = ""
        if relative ~= self:GetFrameRef("base"..i) then
            local actual = relative == party and "party" or (relative and "other" or "nil")
            for j = 1, n do
                if relative == self:GetFrameRef("member"..j) then actual = "m"..self:GetAttribute("id"..j) end
                if relative == self:GetFrameRef("slot"..j) then actual = "s"..j end
            end
            diff = " base="..actual.."/"..(id == 1 and "party" or "m"..(id-1))
        end
        if b ~= edge then diff = diff.." edge="..tostring(b).."/"..edge end
        -- The native chain signature is separate from the plan's drift budget.
        if not y or not (math.abs(y-offset) <= 0.01) then
            diff = diff.." y="..tostring(y).."/"..offset.." dy="..tostring(y and y-offset)
        end
        if diff ~= "" then
            native = false
            mismatch = mismatch..(mismatch == "" and "" or "; ").."m"..id.."->s"..i..diff
        end
        bound = bound and relative == slot and b == "TOP" and y == 0
    end
    self:SetAttribute("peakPx", peak)
    if bound then self:SetAttribute("outcome", "intact"); return end
    if not native then
        self:SetAttribute("mismatch", mismatch)
        self:SetAttribute("outcome", "foreign"); return
    end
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
    local scale = plan.party:GetEffectiveScale();
    if not scale or not (scale > 0) then return "invalid party scale" end
    for i, member in ipairs(plan.members) do
        if not select(2, slots[i]:IsProtected()) then return "unprotected slot" end
        if member.frame:GetEffectiveScale() ~= scale or slots[i]:GetEffectiveScale() ~= scale then
            return "mixed scales at slot " .. i;
        end
        driver:SetAttribute("height" .. i, member.height);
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
        driver:SetAttribute("id" .. i, id);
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
    local detail = driver:GetAttribute("mismatch");
    local scale, peak = driver:GetAttribute("scale"), driver:GetAttribute("peakPx");
    if scale then
        detail = (detail and detail .. " " or "") .. "scale=" .. scale .. (peak and " peakPx=" .. peak or "");
    end
    return ("%s #%d %s %s%s [%s]"):format(status, driver:GetAttribute("serial") or 0,
        driver:GetAttribute("trigger") or "-", driver:GetAttribute("outcome") or "-",
        detail and (" (" .. detail .. ")") or "", table.concat(states, ","));
end
