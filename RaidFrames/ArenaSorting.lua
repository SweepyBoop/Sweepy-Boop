local _, addon = ...;
if not addon.PROJECT_MAINLINE then return end

local events = CreateFrame("Frame");
local slots, originals = {}, {};
local enabled, hooked, queued, active, applying, hiddenPlayer;
local stats, reason = {}, "off";
local history = addon.internal and addon.ArenaPlacementHistory;
local repair = addon.ArenaPetRepair;
local watched = {};

local function Print(text)
    print("|cff80dfff[Sorting]|r " .. text);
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
    if repair then repair.Disarm() end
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
        local unit = Read(hiddenPlayer:GetAttribute("unit"));
        if not Read(hiddenPlayer:IsShown()) and unit and Read(UnitExists(unit)) then
            hiddenPlayer:Show();
        end
        hiddenPlayer = nil;
    end
    active = nil;
end

local function Assignment(config, prefix, player, teammates)
    local position = config[prefix .. "Position"];
    local first, second = teammates[1], teammates[2];
    if second then
        if second < first then first, second = second, first end
        local sort = config.arena3v3SortBy;
        local compare = sort == "Role" and CRFSort_Role or sort == "Alphabetical" and CRFSort_Alphabetical;
        if compare then
            local ok, before = pcall(compare, second, first);
            if ok and not (issecretvalue and issecretvalue(before)) and before then first, second = second, first end
        end
    end
    local row = position == "Top" and 1 or position == "Middle" and 2 or #teammates + 1;
    local order = { [player] = row, [first] = row == 1 and 2 or 1 };
    if second then order[second] = row == 3 and 2 or 3 end
    return order, position == "Hidden";
end

local function Plan()
    if not Arena() then return nil, "outside arena" end
    local party = CompactPartyFrame;
    if not party or not Read(party:IsVisible()) then return nil, "waiting for raid-style party frames", true end
    if EditModeManagerFrame.editModeActive then return nil, "edit mode" end
    if EditModeManagerFrame:ShouldRaidFrameUseHorizontalRaidGroups(party.groupType) then
        return nil, "vertical layout required";
    end
    -- Arena party frames can use raid tokens, including for the player.
    local plan = { party = party, members = {}, extras = {}, top = Read(party.title:GetHeight()) };
    local native, members, teammates = {}, {}, {};
    local player, n = nil, 0;
    for i, frame in ipairs(party.memberUnitFrames) do
        if Read(frame:IsShown()) or frame == hiddenPlayer then
            local unit = Read(frame:GetAttribute("unit"));
            if not unit or members[unit] or not Read(UnitExists(unit)) then return nil, "roster in flux", true end
            if unit == "player" or Read(UnitIsUnit(unit, "player")) then
                if player then return nil, "duplicate player frame", true end
                player = unit;
            else
                teammates[#teammates + 1] = unit;
            end
            local w, h = Read(frame:GetWidth()), Read(frame:GetHeight());
            if w <= 0 or h <= 0 then return nil, ("waiting for member %d to be sized"):format(i), true end
            n = n + 1;
            native[frame] = n;
            members[unit] = { frame = frame, unit = unit, id = i, width = w, height = h };
        end
    end
    local shuffle = C_PvP.IsSoloShuffle and C_PvP.IsSoloShuffle();
    if not player or (n ~= 2 and n ~= 3) or (shuffle and n ~= 3) then
        return nil, ("waiting for friendly roster: %d shown, player %s"):format(n, player or "missing"), true;
    end
    local config = SweepyBoop.db.profile.raidFrames;
    local prefix = n == 2 and "arena2v2" or "arena3v3";
    if not config[prefix .. "Enabled"] then return nil, "disabled for this bracket" end
    local order, hide = Assignment(config, prefix, player, teammates);
    plan.hide, plan.player, plan.prefix = hide, player, prefix;
    for unit, member in pairs(members) do plan.members[order[unit]] = member end

    plan.expected = hide and "H" or tostring(order[player]);
    plan.native = native;
    return plan;
end

local function SamePoints(frame, expected)
    local current = Points(frame);
    if #current ~= #expected then return false end
    for i, point in ipairs(current) do
        for k = 1, 5 do if point[k] ~= expected[i][k] then return false end end
    end
    return true;
end

local function PrepareExtras(plan)
    local party, n = plan.party, #plan.members;
    local function PreserveRow(frame)
        local saved = originals[frame];
        local points = Points(frame);
        if saved and SamePoints(frame, saved.bound) then
            points = {};
            for i, point in ipairs(saved.points) do points[i] = { unpack(point, 1, 5) } end
        end
        local changed = false;
        for _, point in ipairs(points) do
            local row = plan.native[point[2]];
            if row then
                point[2] = slots[plan.hide and math.min(row, n - 1) or row];
                changed = true;
            end
        end
        if changed then plan.extras[frame] = points end
    end
    for i = 1, n do
        slots[i] = slots[i] or CreateFrame("Frame", nil, party, repair and "SecureFrameTemplate" or nil);
    end
    if party.borderFrame and Read(party.borderFrame:IsShown()) then PreserveRow(party.borderFrame) end
    for _, pet in ipairs(party.petUnitFrames or {}) do PreserveRow(pet) end
    return plan;
end

local function Remember(frame, points)
    local saved = { points = Points(frame), targets = {}, bound = points };
    for _, point in ipairs(points) do saved.targets[point[2]] = true end
    originals[frame] = saved;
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
        elseif result == "ok" and (unit ~= member.unit or Read(frame:IsShown()) ~= (not plan.hide or member.unit ~= plan.player)) then
            result = "changed";
        end
        detail[i] = ("m%d:%s->s%d=%s"):format(member.id, unit or "nil", i, label);
    end
    return result, table.concat(detail, " ");
end

local function Sample(phase, pass)
    local ok, result, detail = pcall(Inspect, active);
    if not ok then result, detail = "unknown", "unreadable" end
    if phase == "apply" and not history then return result end
    local entry = ("%.2f %s %s %s %s"):format(GetTime(), phase, InCombatLockdown() and "locked" or "free", result, detail);
    if phase == "layout" then
        stats.immediate = entry;
        if result == "unknown" then stats.unreadable = (stats.unreadable or 0) + 1 end
    end
    if phase == "next" then stats.nextFrame = entry end
    if phase == "exit" then stats.exit = entry end
    if result ~= "ok" and not stats.first then stats.first = entry end
    if history and phase ~= "apply" and phase ~= "status" then
        return result, history.Sample(phase, active, slots, result, detail, pass);
    end
    return result;
end

local function AlreadyBound(plan)
    if not active or active.party ~= plan.party or active.hide ~= plan.hide or active.top ~= plan.top
        or active.player ~= plan.player or #active.members ~= #plan.members then return false end
    for i, member in ipairs(plan.members) do
        local prev = active.members[i];
        if member.frame ~= prev.frame or member.unit ~= prev.unit or member.width ~= prev.width
            or member.height ~= prev.height then return false end
    end
    for frame in pairs(active.extras) do if not plan.extras[frame] then return false end end
    for frame, points in pairs(plan.extras) do if not SamePoints(frame, points) then return false end end
    return Inspect(plan) == "ok";
end

local function Apply()
    if InCombatLockdown() then return end
    if not enabled then
        Restore();
        events:UnregisterAllEvents();
        reason = "off";
        return;
    end
    local plan, why, transient = Plan();
    if not plan then
        reason = why;
        if repair then repair.Disarm() end
        if transient and active and active.party == CompactPartyFrame and Read(active.party:IsVisible())
            and SweepyBoop.db.profile.raidFrames[active.prefix .. "Enabled"] and not hiddenPlayer then
            return;
        end
        Restore();
        return;
    end
    PrepareExtras(plan);
    if AlreadyBound(plan) and not (repair and not plan.hide and repair.NeedsPreparation()) then
        reason = active.label;
        if history then history.Sample("ready", active, slots) end
        return;
    end
    if history and active then history.Sample("before", active, slots) end
    Restore();
    local offset = plan.top;
    for i, member in ipairs(plan.members) do
        local slot = slots[i];
        slot:SetSize(member.width, member.height);
        slot:ClearAllPoints();
        slot:SetPoint("TOP", plan.party, "TOP", 0, -offset);
        offset = offset + member.height;
        Remember(member.frame, { { "TOP", slot, "TOP", 0, 0 } });
    end
    for frame, points in pairs(plan.extras) do Remember(frame, points) end
    -- Capture originals before either writer runs. Only arm after ordinary
    -- Lua has independently verified the actual relative frames.
    local prepared = repair and repair.Prepare(plan, slots, originals);
    if InCombatLockdown() then return end
    if prepared then
        for frame, saved in pairs(originals) do
            if not SamePoints(frame, saved.bound) then
                repair.Disarm("fallback: verification");
                prepared = false;
                break;
            end
        end
    end
    if not prepared then
        for _, member in ipairs(plan.members) do SetPoints(member.frame, originals[member.frame].bound) end
        for frame, points in pairs(plan.extras) do SetPoints(frame, points) end
    end
    if plan.hide then
        hiddenPlayer = plan.members[#plan.members].frame;
        hiddenPlayer:Hide();
    end
    active = plan;
    if Sample("apply") ~= "ok" then Restore(); reason = "binding verification failed"; return end
    if prepared then
        -- A chained pet may become the leader in combat. Only a pet still
        -- targeting our slot will be restored, to the native last member
        -- rather than to its former (possibly hidden) predecessor.
        if plan.leadTemplate then
            for _, pet in ipairs(plan.party.petUnitFrames) do
                if not originals[pet] then originals[pet] = plan.leadTemplate end
            end
        end
        repair.Arm(plan);
    end
    if history then stats.applied = stats.applied + 1 end
    local labels = {};
    for i, member in ipairs(plan.members) do labels[i] = member.unit end
    if plan.hide then labels[#labels] = "(player hidden)" end
    reason = table.concat(labels, " / ");
    plan.label = reason;
    if history then history.Sample("apply", plan, slots) end
end

local Queue;
local function OnReady()
    if enabled and not applying and not InCombatLockdown() and Arena() then Queue() end
end

local function WatchParty()
    local party = CompactPartyFrame;
    if not enabled or not party or not Arena() then return end
    if not watched[party] then
        party:HookScript("OnShow", OnReady);
        party:HookScript("OnHide", OnReady);
        watched[party] = true;
    end
    for _, member in ipairs(party.memberUnitFrames or {}) do
        if not watched[member] then
            member:HookScript("OnSizeChanged", OnReady);
            member:HookScript("OnShow", OnReady);
            member:HookScript("OnHide", OnReady);
            member:HookScript("OnAttributeChanged", function(_, name)
                if not (issecretvalue and issecretvalue(name)) and name == "unit" then OnReady() end
            end);
            watched[member] = true;
        end
    end
end

local function Reconcile()
    queued = false;
    if InCombatLockdown() then return end
    applying = true;
    local ok, err = pcall(function()
        if history then stats = history.State(enabled) or stats end
        WatchParty();
        Apply();
        if history then history.Note(reason) end
    end);
    applying = false;
    if not ok then
        enabled = false;
        local restored = pcall(Restore);
        reason = restored and "stopped after error" or "restore failed; /reload";
        Print(reason);
        geterrorhandler()(err);
    end
end

Queue = function()
    if queued or applying or InCombatLockdown() then return end
    queued = true;
    RunNextFrame(Reconcile);
end

local function OnLayout(frame)
    if not enabled or not frame or frame ~= CompactPartyFrame then return end
    if not InCombatLockdown() then Queue(); return end
    if not addon.internal or not active or not Arena() then return end
    local plan, run = active, stats;
    run.layouts = run.layouts + 1;
    local immediate, pass = Sample("layout");
    local lost = immediate == "lost";
    if lost then run.lost = run.lost + 1 end
    RunNextFrame(function()
        if not enabled or active ~= plan or stats ~= run or not Arena() then
            if pass then pass.skipped = "plan, session or arena changed" end
            return;
        end
        local result = Sample("next", pass);
        -- The state driver and RunNextFrame can run in either order.
        if repair and pass and lost and result ~= "ok" then
            RunNextFrame(function()
                if enabled and active == plan and stats == run and Arena() then Sample("later", pass) end
            end);
        end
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

local function ResetStats()
    stats = { applied = 0, layouts = 0, lost = 0, checked = 0, persisted = 0 };
end

events:SetScript("OnEvent", function(_, event)
    if history then stats = history.State(enabled) or stats end
    if not enabled then
        if event == "PLAYER_REGEN_ENABLED" then Reconcile() end
        return;
    end
    if not hooked then TryHook() end
    if event == "ADDON_LOADED" and not hooked then return end
    if event == "UNIT_NAME_UPDATE" and (not Arena() or SweepyBoop.db.profile.raidFrames.arena3v3SortBy == "Group") then return end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        local phase = event == "PLAYER_REGEN_DISABLED" and "enter" or "exit";
        if addon.internal and Arena() then
            if active then Sample(phase) elseif history then history.Sample(phase) end
        end
        if phase == "enter" then return end
    end
    Queue();
end);

function addon.RefreshArenaSorting()
    local config = SweepyBoop.db.profile.raidFrames;
    local wanted = config.arena2v2Enabled or config.arena3v3Enabled;
    if history then stats = history.State(wanted) or {} end
    if enabled == wanted then
        if enabled then Queue() end
        return;
    end
    enabled = wanted;
    if enabled then
        reason = InCombatLockdown() and "waiting for combat to end" or "waiting for arena";
        if not history or not stats.applied then ResetStats() end
        if not hooked then events:RegisterEvent("ADDON_LOADED") end
        TryHook();
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED", "PVP_MATCH_STATE_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_ROLES_ASSIGNED",
            "UNIT_NAME_UPDATE" }) do
            events:RegisterEvent(event);
        end
        Queue();
    else
        if InCombatLockdown() then reason = "restore pending until combat ends" else Reconcile() end
    end
end

if not addon.internal then return end

SLASH_SBPLACEMENTCLEAR1 = "/sbclear";
SlashCmdList.SBPLACEMENTCLEAR = function()
    history.Clear();
    ResetStats();
    if enabled then stats = history.State(true) or stats end
    Print("Placement history cleared for this profile.");
end;

SLASH_SBPLAYERLAST1 = "/sbplacement";
SlashCmdList.SBPLAYERLAST = function()
    if not stats.applied or stats.applied == 0 then
        Print(reason);
    else
        Print(("A%d L%d/%d N%d/%d ?%d"):format(stats.applied, stats.lost, stats.layouts,
            stats.persisted, stats.checked, stats.unreadable or 0));
    end
    if repair then Print("Pet repair: " .. repair.Snapshot()) end
    if history then history.Report() end
end;
