local _, addon = ...;
if not addon.PROJECT_MAINLINE then return end

-- One restricted writer, two callers. Only an out-of-combat Execute can
-- authorize a fresh plan. State changes must first recognize a native reset.
local repair = {};
addon.ArenaPetRepair = repair;
local driver, count, armed, prepared, status = nil, 0, nil, nil, "off";

local refreshHeader, refreshStatus = nil, "untested";

-- Both secure sources enter the same authorization and writer. The header
-- cannot tell us which event it received; the layout history supplies that.
local attempt = [[
    if not self:GetAttribute("armed") or SecureCmdOptionParse("[combat] yes; no") ~= "yes" then return end
    local source = ...
    local trace = self:GetAttribute("trace")
    if trace then
        self:SetAttribute("serial", (self:GetAttribute("serial") or 0) + 1)
        self:SetAttribute("trigger", source)
        if source == "refresh" then
            self:SetAttribute("refreshCount", (self:GetAttribute("refreshCount") or 0) + 1)
        end
        self:SetAttribute("outcome", "checking")
    end
    local result = self:RunAttribute("applyLayout", false)
    if trace then
        self:SetAttribute("outcome", result or "no result")
        -- A second callback may report positioned before the deferred sample.
        if result and strsub(result, 1, 7) == "rebound" then
            self:SetAttribute("lastWrite", self:GetAttribute("serial")..":"..source)
        end
    end
]];

local transition = [[
    if not self:GetAttribute("armed") then return end
    self:RunAttribute("attempt", self:GetAttribute(stateid)..":"..newstate)
]];

-- SecureGroupHeaders.lua: configureChildren clears its one unused child on
-- every refresh, including UNIT_PET with unchanged existence. No show flags:
-- no roster is built, no unit is assigned and no button is created. Probe
-- nil-to-nil delivery once out of combat; never manufacture a unit change.
local onClear = [[
    if name ~= "unit" or value ~= nil then return end
    local manager = self:GetFrameRef("manager")
    if manager:GetAttribute("probing") then
        manager:SetAttribute("observed", true)
    else
        manager:RunAttribute("attempt", "refresh")
    end
]];

local function SetupRefresh()
    refreshHeader = CreateFrame("Frame", nil, UIParent, "SecureGroupPetHeaderTemplate");
    refreshHeader:UnregisterEvent("UNIT_NAME_UPDATE");
    refreshHeader:SetAttribute("templateType", "Frame");
    refreshHeader:SetAttribute("template", "SecureHandlerAttributeTemplate");
    refreshHeader:SetPoint("TOPLEFT", UIParent, "TOPLEFT");
    refreshHeader:Show();
    refreshHeader:Hide();
    local child = refreshHeader:GetAttribute("child1");
    if not child or child:IsShown() or child:GetAttribute("unit") then return "unexpected-child" end
    child:SetFrameRef("manager", driver);
    child:SetAttribute("_onattributechanged", onClear);
    driver:SetAttribute("probing", true);
    refreshHeader:Show();
    return driver:GetAttribute("observed") and "ready" or "no-clear";
end

local function EnableRefresh()
    if refreshStatus == "untested" then
        local ok, result = pcall(SetupRefresh);
        driver:SetAttribute("probing", nil);
        refreshStatus = ok and result or "setup-error";
        if refreshStatus ~= "ready" and refreshHeader then refreshHeader:Hide() end
    elseif refreshStatus == "ready" then
        refreshHeader:Show();
    end
end

-- Restricted closures scrub arguments and results. Pass a reference key,
-- resolve the handle here, and return only primitive numbers.
local bounds = [[
    local key = ...
    local frame = self:GetFrameRef(key)
    local x, y, w, h = frame:GetRect()
    if x and y and w and h and w > 0 and h > 0 then return x+w/2, y+h, y, w end
]];

local applyLayout = [[
    local fresh = ...
    if fresh and (self:GetAttribute("armed") or SecureCmdOptionParse("[combat] yes; no") ~= "no") then return "locked" end
    local party = self:GetFrameRef("party")
    local n, scale = self:GetAttribute("count"), party:GetEffectiveScale()
    if not party:IsVisible() then return "hidden" end
    if not scale or not (scale > 0) then return "geometry:scale" end
    for i = 1, self:GetAttribute("unused") do
        if self:GetFrameRef("unused"..i):IsShown() then return "roster:extra" end
    end
    local drift, peak, limit = 0, 0, 0.5
    local targetError, nativeError, signature = 0, 0, nil
    local coords = ""
    local center, nextTop
    if not fresh then
        center, nextTop = self:RunAttribute("bounds", "party")
        if not center then return "rect-unavailable party" end
        nextTop = nextTop - self:GetAttribute("titleHeight")
    end
    for i = 1, n do
        local member, slot = self:GetFrameRef("member"..i), self:GetFrameRef("slot"..i)
        local unit, id = self:GetAttribute("unit"..i), self:GetAttribute("id"..i)
        local label = "m"..id.."->s"..i
        if not member:IsVisible() or member:GetAttribute("unit") ~= unit or not UnitExists(unit) then
            return "roster "..label
        end
        local protected, explicit = slot:IsProtected()
        local ms, ss = member:GetEffectiveScale(), protected and explicit and slot:GetEffectiveScale()
        local h, planned = member:GetHeight(), self:GetAttribute("height"..i)
        if not protected or not explicit or ms ~= scale or ss ~= scale or not h or not (h > 0)
            or not planned or not (planned > 0) then
            return "geometry "..label.." protected="..tostring(protected).." explicit="..tostring(explicit)
                .." scale="..scale.." member/slot="..tostring(ms).."/"..tostring(ss).." h="..tostring(h).."/"..tostring(planned)
        end
        local delta = (h-planned)*scale
        drift = drift + delta
        if not (math.abs(delta) <= limit and math.abs(drift) <= limit) then
            return "geometry "..label.." h="..h.."/"..planned.." rowPx="..delta.." driftPx="..drift.." scale="..scale
        end
        peak = math.max(peak, math.abs(delta), math.abs(drift))
        if not fresh then
            local base = self:GetFrameRef("base"..i)
            local mx, mt = self:RunAttribute("bounds", "member"..i)
            local sx, st = self:RunAttribute("bounds", "slot"..i)
            local bx, bt, bb = self:RunAttribute("bounds", "base"..i)
            if not mx or not sx or not bx then return "rect-unavailable "..label end
            if not (math.abs(sx-center)*scale <= limit and math.abs(st-nextTop)*scale <= limit) then
                return "slot-mismatch "..label.." dx="..(sx-center).." dy="..(st-nextTop)
            end
            nextTop = nextTop - planned
            local offset, edge = self:GetAttribute("offset"..i), self:GetAttribute("edge"..i)
            local expectedTop = (id == 1 and bt or bb) + offset
            targetError = math.max(targetError, math.abs(mx-sx)*scale, math.abs(mt-st)*scale)
            nativeError = math.max(nativeError, math.abs(mx-bx)*scale, math.abs(mt-expectedTop)*scale)
            if self:GetAttribute("trace") then
                coords = coords.." "..label.." center/top="..mx..","..mt.."/"..sx..","..st
            end
            local a, relative, b, x, y = member:GetPoint(1)
            if member:GetNumPoints() ~= 1 or a ~= "TOP" or (relative and relative ~= base)
                or b ~= edge or x ~= 0 or not y or not (math.abs(y-offset) <= 0.01) then
                signature = signature or (label.." "..tostring(a).."/"..tostring(b).." x="..tostring(x).." y="..tostring(y))
            end
        end
    end
    local detail = " scale="..scale.." peakPx="..peak
    if not fresh then
        detail = detail.." targetPx="..targetError.." nativePx="..nativeError..coords
        if targetError <= limit then return "positioned"..detail end
        if signature then return "signature "..signature..detail end
        if not (nativeError <= limit) then return "native-mismatch"..detail end
    end

    -- Preflight dependencies before the first write. A pet layout can change
    -- since preparation. Only the leading pet follows the last member; never
    -- move a pet that is now chained below another pet.
    local border, lead, leadKey = self:GetAttribute("border"), nil, nil
    if not fresh then
        if border then
            local frame = self:GetFrameRef("border")
            if not frame:IsProtected() or not frame:IsShown() or frame:GetNumPoints() ~= 2 then return "dependency:border" end
        else
            for j = 1, self:GetAttribute("pets") do
                local pet = self:GetFrameRef("petFrame"..j)
                if pet:IsShown() then lead, leadKey = pet, "petFrame"..j; break end
            end
        end
    end
    local extras, matched = self:GetAttribute("extras"), 0
    -- Prefer the current pet's own prepared point. A formerly chained pet
    -- can inherit the prepared leader's anchor, never its frame or bounds.
    local leadPoint, promoted
    if lead then
        if not lead:IsProtected() then return "dependency:pet" end
        for j = 1, extras do
            if self:GetFrameRef("extra"..j) == lead then leadPoint = j; break end
        end
        if not leadPoint then
            leadPoint = self:GetAttribute("leadTemplate")
            promoted = true
        end
    end
    for j = 1, extras do
        if not fresh and (border or j == leadPoint) then
            local frame = lead or self:GetFrameRef("extra"..j)
            local point, from = self:GetAttribute("point"..j), self:GetFrameRef("from"..j)
            local found = false
            for k = 1, frame:GetNumPoints() do
                local a, relative, b, x, y = frame:GetPoint(k)
                if a == point and (not relative or relative == from) and b == self:GetAttribute("other"..j)
                    and x == self:GetAttribute("x"..j) and y == self:GetAttribute("y"..j) then found = true end
            end
            if not found or frame:GetEffectiveScale() ~= scale then return "dependency:points "..point end
            local fx, ft, fb, fw = self:RunAttribute("bounds", leadKey or "extra"..j)
            local bx, bt, bb, bw = self:RunAttribute("bounds", "from"..j)
            if not fx or not bx then return "dependency:rect" end
            local dx, dy = fx-bx, ft-bb
            if point == "TOPLEFT" then dx, dy = dx-(fw-bw)/2, ft-bt end
            if point == "BOTTOMRIGHT" then dx, dy = dx+(fw-bw)/2, fb-bb end
            if not (math.abs(dx-self:GetAttribute("x"..j))*scale <= limit and math.abs(dy-self:GetAttribute("y"..j))*scale <= limit) then
                return "dependency:alignment "..point.." dx="..dx.." dy="..dy
            end
            matched = matched + 1
        end
    end
    if not fresh and lead then
        local points = lead:GetNumPoints()
        if matched ~= 1 or points ~= 1 then
            return "dependency:lead matched="..matched.." points="..tostring(points)
        end
    end
    if not fresh and self:GetAttribute("trace") then self:SetAttribute("outcome", "writing") end
    for i = 1, n do
        local member = self:GetFrameRef("member"..i)
        if fresh then member:ClearAllPoints() end
        member:SetPoint("TOP", self:GetFrameRef("slot"..i), "TOP", 0, 0)
    end
    for j = 1, extras do
        if fresh or border or j == leadPoint then
            local frame = lead or self:GetFrameRef("extra"..j)
            frame:SetPoint(self:GetAttribute("point"..j), self:GetFrameRef("to"..j), self:GetAttribute("other"..j),
                self:GetAttribute("x"..j), self:GetAttribute("y"..j))
        end
    end
    if fresh then return "prepared" end
    if promoted and self:GetAttribute("trace") then self:SetAttribute("lastPromotion", self:GetAttribute("serial")) end
    return "rebound"..detail.." extras="..matched
]];

function repair.NeedsPreparation()
    return status == "off";
end

function repair.Disarm(reason)
    if InCombatLockdown() then return end
    armed, prepared, status = nil, nil, reason or "off";
    if not driver then return end
    driver:SetAttribute("armed", nil);
    if refreshHeader and refreshHeader:IsShown() then refreshHeader:Hide() end
    for i = 1, count do UnregisterStateDriver(driver, "pet" .. i) end
    count = 0;
end

local function Configure(plan, slots, originals)
    if not driver then
        driver = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate");
        driver:SetAttribute("trace", not not addon.internal);
        driver:SetAttribute("attempt", attempt);
        driver:SetAttribute("bounds", bounds);
        driver:SetAttribute("applyLayout", applyLayout);
    end
    local party = plan.party;
    if not party:IsProtected() then return "unprotected party" end
    driver:SetFrameRef("party", party);
    driver:SetAttribute("titleHeight", plan.top);
    local unused, extras = 0, 0;
    for _, frame in ipairs(party.memberUnitFrames) do
        if not frame:IsProtected() then return "unprotected member" end
        if not plan.native[frame] then
            unused = unused + 1;
            driver:SetFrameRef("unused" .. unused, frame);
        end
    end
    for i, member in ipairs(plan.members) do
        local id = member.id;
        if id > #plan.members then return "noncontiguous roster" end
        local pet = member.unit == "player" and "pet" or member.unit:gsub("(%d+)$", "pet%1");
        if not (pet == "pet" or pet:match("^raidpet%d+$") or pet:match("^partypet%d+$")) then return "token" end
        driver:SetAttribute("id" .. i, id);
        driver:SetAttribute("height" .. i, member.height);
        driver:SetFrameRef("member" .. i, member.frame);
        driver:SetFrameRef("slot" .. i, slots[i]);
        driver:SetFrameRef("base" .. i, id == 1 and party or party.memberUnitFrames[id - 1]);
        driver:SetAttribute("offset" .. i, id == 1 and -plan.top or 0);
        driver:SetAttribute("edge" .. i, id == 1 and "TOP" or "BOTTOM");
        driver:SetAttribute("unit" .. i, member.unit);
        local key = "pet" .. i;
        driver:SetAttribute(key, pet);
        driver:SetAttribute("_onstate-" .. key, transition);
        count = i;
        RegisterStateDriver(driver, key, "[@" .. pet .. ",exists] present; absent");
    end
    local border = party.borderFrame and party.borderFrame:IsShown() or false;
    if border then driver:SetFrameRef("border", party.borderFrame) end
    driver:SetAttribute("border", border);
    local pets = party.petUnitFrames or {};
    local lead, template;
    for j, pet in ipairs(pets) do
        if not pet:IsProtected() then return "unprotected pet" end
        if not border and not lead and pet:IsShown() then lead = pet end
        driver:SetFrameRef("petFrame" .. j, pet);
    end
    driver:SetAttribute("pets", #pets);
    for frame in pairs(plan.extras) do
        local points = originals[frame].points;
        if border ~= (frame == party.borderFrame) or #points ~= (border and 2 or 1) then return "dependency shape" end
        for _, point in ipairs(points) do
            local row = plan.native[point[2]];
            local a, b = point[1], point[3];
            if border then
                if not (a == b and ((a == "TOPLEFT" and row == 1) or (a == "BOTTOMRIGHT" and row == count))) then
                    return "border shape";
                end
            elseif a ~= "TOP" or b ~= "BOTTOM" or row ~= count then return "pet shape" end
            extras = extras + 1;
            if frame == lead then template = extras end
            driver:SetFrameRef("extra" .. extras, frame);
            driver:SetAttribute("point" .. extras, a);
            driver:SetAttribute("other" .. extras, b);
            driver:SetAttribute("x" .. extras, point[4]);
            driver:SetAttribute("y" .. extras, point[5]);
            driver:SetFrameRef("from" .. extras, point[2]);
            driver:SetFrameRef("to" .. extras, slots[row]);
        end
    end
    if border and extras ~= 2 then return "border missing" end
    driver:SetAttribute("leadTemplate", template);
    plan.leadTemplate = template and originals[lead];
    driver:SetAttribute("extras", extras);
    driver:SetAttribute("unused", unused);
    driver:SetAttribute("count", count);
    return "configured";
end

local function Prepare(plan, slots, originals)
    local result = Configure(plan, slots, originals);
    if result ~= "configured" then return result end
    driver:SetAttribute("prep", "no result");
    driver:Execute([[ self:SetAttribute("prep", self:RunAttribute("applyLayout", true)) ]]);
    return driver:GetAttribute("prep");
end

function repair.Prepare(plan, slots, originals)
    if InCombatLockdown() or plan.hide then return false end
    repair.Disarm();
    local ok, result = pcall(Prepare, plan, slots, originals);
    if ok and result == "prepared" then prepared = plan; return true end
    repair.Disarm();
    status = "fallback: " .. (ok and result or "setup error");
    if not ok then geterrorhandler()(result) end
    return false;
end

function repair.Arm(plan)
    if InCombatLockdown() or armed == plan or prepared ~= plan then return end
    EnableRefresh(); -- Show while disarmed: setup must never attempt a repair.
    driver:SetAttribute("armed", true);
    armed, status = plan, "armed";
end

if not addon.internal then return end

function repair.Snapshot()
    if not armed then return status end
    local states = {};
    for i = 1, count do
        states[i] = driver:GetAttribute("pet" .. i) .. "=" .. (driver:GetAttribute("state-pet" .. i) or "?");
    end
    return ("%s #%d %s %s [%s] refresh=%s hits=%d lastWrite=%s lastPromotion=%s"):format(status, driver:GetAttribute("serial") or 0,
        driver:GetAttribute("trigger") or "-", driver:GetAttribute("outcome") or "-", table.concat(states, ","),
        refreshStatus, driver:GetAttribute("refreshCount") or 0, driver:GetAttribute("lastWrite") or "-",
        driver:GetAttribute("lastPromotion") or "-");
end
