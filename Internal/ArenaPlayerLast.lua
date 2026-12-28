local _, addon = ...;
if not addon.internal or not addon.PROJECT_MAINLINE then return end

local events = CreateFrame("Frame");
local slots, originals = {}, {};
local enabled, hooked, queued, active, ticker, hiddenPlayer;
local stats, reason = {}, "off";

local function Print(text)
    print("|cff80dfff[Arena sorting]|r " .. text);
end

local function Arena()
    return select(2, IsInInstance()) == "arena";
end

local function Read(value)
    if issecretvalue and issecretvalue(value) then error("restricted value") end
    return value;
end

local function Points(frame)
    local points = {};
    for i = 1, Read(frame:GetNumPoints()) do
        local a, relative, b, x, y = frame:GetPoint(i);
        points[i] = { Read(a), Read(relative), Read(b), Read(x), Read(y) };
    end
    return points;
end

local function SetPoints(frame, points)
    frame:ClearAllPoints();
    for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
end

local function Restore()
    if InCombatLockdown() then return end
    for frame, saved in pairs(originals) do
        -- Do not overwrite a newer native layout.
        for _, point in ipairs(Points(frame)) do
            if saved.targets[point[2]] then
                SetPoints(frame, saved.points);
                break;
            end
        end
        originals[frame] = nil;
    end
    if hiddenPlayer then
        if not Read(hiddenPlayer:IsShown()) and Read(hiddenPlayer:GetAttribute("unit")) == "player" then
            hiddenPlayer:Show();
        end
        hiddenPlayer = nil;
    end
    active = nil;
end

local function Assignment(config, prefix, n)
    local position = config[prefix .. "Position"];
    local first, second = "party1", "party2";
    if n == 3 then
        local sort = config[prefix .. "SortBy"];
        local compare = sort == "Role" and CRFSort_Role or sort == "Alphabetical" and CRFSort_Alphabetical;
        local swap = false;
        if compare then
            local ok, before = pcall(compare, second, first);
            if ok and not (issecretvalue and issecretvalue(before)) then swap = not not before end
        end
        if config[prefix .. "Reverse"] then swap = not swap end
        if swap then first, second = second, first end
    end
    local row = position == "Top" and 1 or position == "Middle" and 2 or n;
    local order = { player = row, [first] = row == 1 and 2 or 1 };
    if n == 3 then order[second] = row == 3 and 2 or 3 end
    return order, position == "Hidden";
end

local function Plan()
    if not Arena() then return nil, "outside arena" end
    local party = CompactPartyFrame;
    if not party or not Read(party:IsVisible()) then return nil, "waiting for raid-style party frames" end
    if EditModeManagerFrame:ShouldRaidFrameUseHorizontalRaidGroups(party.groupType) then
        return nil, "vertical layout required";
    end
    local n = GetNumGroupMembers();
    if IsInRaid() or (n ~= 2 and n ~= 3) then return nil, "waiting for 2 or 3 players" end
    local config = SweepyBoop.db.profile.raidFrames;
    local prefix = n == 2 and "arena2v2" or "arena3v3";
    if not config[prefix .. "Enabled"] then return nil, "disabled for this bracket" end
    local order, hide = Assignment(config, prefix, n);
    local plan = { party = party, members = {}, extras = {}, top = Read(party.title:GetHeight()), hide = hide };
    local native, count = {}, 0;
    for i, frame in ipairs(party.memberUnitFrames) do
        if Read(frame:IsShown()) then
            local unit = Read(frame:GetAttribute("unit"));
            local index = order[unit];
            if not index or plan.members[index] or not Read(UnitExists(unit)) then return nil, "roster in flux" end
            local w, h = Read(frame:GetWidth()), Read(frame:GetHeight());
            if w <= 0 or h <= 0 or (plan.width and (w ~= plan.width or h ~= plan.height)) then
                return nil, "waiting for uniform member sizes";
            end
            plan.width, plan.height = w, h;
            count = count + 1;
            native[frame] = count;
            plan.members[index] = { frame = frame, unit = unit, id = i };
        end
    end
    if count ~= n then return nil, "waiting for all members" end

    -- Keep the border and pet chain attached to their original visual rows.
    local function PreserveRow(frame)
        local points = Points(frame);
        local changed = false;
        for _, point in ipairs(points) do
            local row = native[point[2]];
            if row then
                point[2] = slots[hide and math.min(row, n - 1) or row];
                changed = true;
            end
        end
        if changed then plan.extras[frame] = points end
    end
    for i = 1, n do slots[i] = slots[i] or CreateFrame("Frame", nil, party) end
    if party.borderFrame and Read(party.borderFrame:IsShown()) then PreserveRow(party.borderFrame) end
    for _, pet in ipairs(party.petUnitFrames or {}) do PreserveRow(pet) end
    return plan;
end

local function Bind(frame, points)
    local saved = { points = Points(frame), targets = {} };
    for _, point in ipairs(points) do saved.targets[point[2]] = true end
    originals[frame] = saved;
    SetPoints(frame, points);
end

local function Inspect(plan)
    local result, detail = "ok", {};
    for i, member in ipairs(plan.members) do
        local frame = member.frame;
        local point, relative, other, x, y = frame:GetPoint(1);
        relative = Read(relative);
        local unit = Read(frame:GetAttribute("unit"));
        local label = relative == plan.party and "party" or "other";
        for j, slot in ipairs(slots) do if relative == slot then label = "s" .. j end end
        for j, peer in ipairs(plan.party.memberUnitFrames) do if relative == peer then label = "m" .. j end end
        if relative ~= slots[i] or Read(frame:GetNumPoints()) ~= 1 or Read(point) ~= "TOP" or
            Read(other) ~= "TOP" or Read(x) ~= 0 or Read(y) ~= 0 then
            result = "lost";
        elseif result == "ok" and (unit ~= member.unit or Read(frame:IsShown()) ~= (not plan.hide or member.unit ~= "player")) then
            result = "changed";
        end
        detail[i] = ("m%d:%s->s%d=%s"):format(member.id, unit or "nil", i, label);
    end
    return result, table.concat(detail, " ");
end

local function Sample(phase)
    local ok, result, detail = pcall(Inspect, active);
    if not ok then result, detail = "unknown", "unreadable" end
    local entry = ("%.2f %s %s %s %s"):format(GetTime(), phase, InCombatLockdown() and "locked" or "free", result, detail);
    if phase == "layout" then
        stats.immediate = entry;
        if result == "unknown" then stats.unreadable = (stats.unreadable or 0) + 1 end
    end
    if phase == "next" then stats.nextFrame = entry end
    if phase == "exit" then stats.exit = entry end
    if result ~= "ok" and not stats.first then stats.first = entry end
    return result;
end

local function Apply()
    if InCombatLockdown() then return end
    Restore();
    if not enabled then
        events:UnregisterAllEvents();
        reason = "off";
        return;
    end
    local plan, why = Plan();
    if not plan then reason = why; return end
    for i, member in ipairs(plan.members) do
        local slot = slots[i];
        slot:SetSize(plan.width, plan.height);
        slot:ClearAllPoints();
        slot:SetPoint("TOP", plan.party, "TOP", 0, -plan.top - (i - 1) * plan.height);
        Bind(member.frame, { { "TOP", slot, "TOP", 0, 0 } });
    end
    for frame, points in pairs(plan.extras) do Bind(frame, points) end
    if plan.hide then
        hiddenPlayer = plan.members[#plan.members].frame;
        hiddenPlayer:Hide();
    end
    active = plan;
    if Sample("apply") ~= "ok" then Restore(); reason = "binding verification failed"; return end
    stats.applied = stats.applied + 1;
    local labels = {};
    for i, member in ipairs(plan.members) do labels[i] = member.unit end
    if plan.hide then labels[#labels] = "(player hidden)" end
    reason = table.concat(labels, " / ");
    if stats.applied == 1 then Print(reason) end
end

local function Reconcile()
    queued = false;
    if InCombatLockdown() then return end
    local ok, err = pcall(Apply);
    if not ok then
        enabled = false;
        local restored = pcall(Restore);
        reason = restored and "stopped after error" or "restore failed; /reload";
        Print(reason);
        geterrorhandler()(err);
    end
end

local function Queue()
    if queued or InCombatLockdown() then return end
    queued = true;
    C_Timer.After(0, Reconcile);
end

local function OnLayout(frame)
    if not enabled or not frame or frame ~= CompactPartyFrame then return end
    if not InCombatLockdown() then Queue(); return end
    if not active or not Arena() then return end
    local plan, run = active, stats;
    run.layouts = run.layouts + 1;
    local lost = Sample("layout") == "lost";
    if lost then run.lost = run.lost + 1 end
    C_Timer.After(0, function()
        if not enabled or active ~= plan or stats ~= run or not Arena() then return end
        local result = Sample("next");
        if lost then
            run.checked = run.checked + 1;
            if result == "lost" then run.persisted = run.persisted + 1 end
        end
    end);
end

local function TryHook()
    if not hooked and CompactRaidGroup_UpdateLayout then
        hooksecurefunc("CompactRaidGroup_UpdateLayout", OnLayout);
        hooked = true;
        events:UnregisterEvent("ADDON_LOADED");
    end
end

local function StopTicker()
    if ticker then ticker:Cancel(); ticker = nil end
end

events:SetScript("OnEvent", function(_, event)
    if not enabled then
        if event == "PLAYER_REGEN_ENABLED" then Reconcile() end
        return;
    end
    if not hooked then TryHook() end
    if event == "ADDON_LOADED" and not hooked then return end
    if event == "UNIT_NAME_UPDATE" and (not Arena() or SweepyBoop.db.profile.raidFrames.arena3v3SortBy == "Group") then return end
    if event == "PLAYER_REGEN_DISABLED" then
        if active and Arena() then
            Sample("enter");
            StopTicker();
            ticker = C_Timer.NewTicker(0.5, function()
                if enabled and active and Arena() and InCombatLockdown() then Sample("check") end
            end);
        end
        return;
    end
    if event == "PLAYER_REGEN_ENABLED" then
        StopTicker();
        if active and Arena() then Sample("exit") end
    end
    Queue();
end);

function addon.RefreshArenaSorting()
    local config = SweepyBoop.db.profile.raidFrames;
    local wanted = config.arena2v2Enabled or config.arena3v3Enabled;
    if enabled == wanted then
        if enabled then Queue() end
        return;
    end
    enabled = wanted;
    if enabled then
        reason = InCombatLockdown() and "waiting for combat to end" or "waiting for arena";
        stats = { applied = 0, layouts = 0, lost = 0, checked = 0, persisted = 0 };
        if not hooked then events:RegisterEvent("ADDON_LOADED") end
        TryHook();
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED", "PVP_MATCH_STATE_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_ROLES_ASSIGNED",
            "UNIT_NAME_UPDATE" }) do
            events:RegisterEvent(event);
        end
        Queue();
    else
        StopTicker();
        if InCombatLockdown() then reason = "restore pending until combat ends" else Reconcile() end
    end
end

SLASH_SBPLAYERLAST1 = "/sbplacement";
SlashCmdList.SBPLAYERLAST = function(msg)
    msg = strtrim(msg):lower();
    if msg == "" or msg == "status" then
        Print(reason .. (active and (" | now: " .. Sample("status")) or ""));
        if not stats.applied then return end
        Print(("applied %d | lost at locked layout %d/%d | lost next frame %d/%d | unreadable layouts %d"):format(
            stats.applied, stats.lost, stats.layouts, stats.persisted, stats.checked, stats.unreadable or 0));
        for _, key in ipairs({ "first", "immediate", "nextFrame", "exit" }) do
            if stats[key] and (key == "first" or stats[key] ~= stats.first) then Print(stats[key]) end
        end
    else
        Print("/sbplacement shows results. Configure under Raid frames > Arena sorting.");
    end
end;
