local _, addon = ...;
if not addon.internal or not addon.PROJECT_MAINLINE then return end

local history = {};
addon.ArenaPlacementHistory = history;
local rounds, current, serial = {}, nil, 0;
local ended, engaged, inside;
local db, runs, run;
local watched = {};
local pending;
local triggerEvents = { GROUP_ROSTER_UPDATE = true, UNIT_PET = true, PLAYER_ENTERING_WORLD = true, LFG_UPDATE = true };

-- Keep only Blizzard source locations, not the raw stack or event payloads.
local function LayoutCaller()
    local stack = debugstack(2, 24, 0);
    if issecretvalue and issecretvalue(stack) then return "restricted" end
    local path = {};
    for file, line in stack:gmatch('([%w_]+)%.lua["%]]*:(%d+)') do
        if file == "CompactPartyFrame" or file == "Blizzard_CompactRaidFrameContainer"
            or file == "EditModeSystemTemplates" or file == "EditModeManager" then
            path[#path + 1] = file .. ":" .. line;
        end
    end
    return #path > 0 and table.concat(path, " <- ") or "unknown";
end

local function WatchHandler(frame, source)
    if not frame or watched[frame] then return end
    frame:HookScript("OnEvent", function(_, event, unit)
        local pass = pending;
        if not pass or not triggerEvents[event] then return end
        pending = nil;
        if not inside or pass ~= run.passes[#run.passes] or pass.immediate.tick ~= GetTime() then return end
        pass.handlerReturn = source .. ":" .. event;
        if event == "UNIT_PET" and not (issecretvalue and issecretvalue(unit)) and type(unit) == "string"
            and (unit == "player" or unit:match("^party%d+$") or unit:match("^raid%d+$")) then
            pass.petOwnerToken = unit;
        end
    end);
    watched[frame] = true;
end

-- Keep traces with the selected AceDB profile, outside the exported settings table.
local function SelectProfile()
    db = db or SweepyBoop.db:RegisterNamespace("ArenaPlacement");
    local profile = db.profile;
    profile.runs = profile.runs or {};
    if runs == profile.runs then return end
    runs = profile.runs;
    run = runs[#runs];
    rounds = run and run.rounds or {};
    current, ended, engaged, inside = nil, nil, nil, false;
end

function history.Clear()
    SelectProfile();
    wipe(runs);
    rounds, serial = {}, 0;
    run, current, ended, engaged, inside = nil, nil, nil, nil, false;
end

local function Timestamp(stamp)
    return date("%Y-%m-%d %H:%M:%S", stamp or time());
end

local function StartRun()
    local version, build = GetBuildInfo();
    local started = time();
    local arena, _, _, _, _, _, _, instanceID = GetInstanceInfo();
    rounds, serial, inside = {}, 0, true;
    run = {
        schema = 10, started = started, startedLocal = Timestamp(started), passes = {},
        arena = arena, instanceID = instanceID, mode = "Arena",
        version = version, build = build, rounds = rounds,
        stats = { applied = 0, layouts = 0, lost = 0, checked = 0, persisted = 0 },
    };
    runs[#runs + 1] = run;
end

local function FinishRound(now)
    if current and not current.ended then
        current.ended, current.endedLocal = now, Timestamp(now);
    end
end

local function Sync()
    local now = time();
    if select(2, IsInInstance()) ~= "arena" then
        if inside then
            FinishRound(now);
            run.left, run.leftLocal = now, Timestamp(now);
        end
        current, ended, engaged, inside = nil, nil, nil, false;
        return;
    end
    if not inside then StartRun() end
    run.lastSeen = now;
    if run.mode ~= "Solo Shuffle" and C_PvP.IsSoloShuffle and C_PvP.IsSoloShuffle() then
        run.mode = "Solo Shuffle";
    end
    local state, states = C_PvP.GetActiveMatchState(), Enum.PvPMatchState;
    if state == states.PostRound or state == states.Complete or state == states.Inactive then
        FinishRound(now);
        if state == states.Complete and not run.completed then
            run.completed, run.completedLocal = now, Timestamp(now);
        end
        ended = true;
        return;
    end
    if not current or ended or (engaged and state < states.Engaged) then
        FinishRound(now);
        serial = serial + 1;
        current = { id = serial, layouts = 0, losses = 0, start = GetTime(), trace = {}, entries = 0,
            started = now, startedLocal = Timestamp(now), observedMidRound = state == states.Engaged };
        rounds[#rounds + 1] = current;
        ended = false;
    end
    engaged = state == states.Engaged;
    return current;
end

local function Read(value)
    if issecretvalue and issecretvalue(value) then error("restricted") end
    return value;
end

local function VisibleOrder(plan)
    local party = CompactPartyFrame;
    if not party or not Read(party:IsVisible()) then return end
    local tops, units, playerTop, hidden = {}, {};
    for _, frame in ipairs(party.memberUnitFrames) do
        local shown = Read(frame:IsShown());
        if shown or (plan and plan.hide and frame == plan.members[#plan.members].frame) then
            local unit = Read(frame:GetAttribute("unit"));
            if not unit then return end
            local player = unit == "player" or Read(UnitIsUnit(unit, "player"));
            if shown then
                local top = Read(frame:GetTop()) * Read(frame:GetEffectiveScale());
                if units[top] then return end
                tops[#tops + 1] = top;
                units[top] = player and "me" or unit;
                if player then playerTop = top end
            elseif player then hidden = true end
        end
    end
    if not playerTop and not hidden then return end
    if plan and #tops + (hidden and 1 or 0) ~= #plan.members then return end
    table.sort(tops);
    local order, row = {}, "H";
    for i = #tops, 1, -1 do
        order[#order + 1] = units[tops[i]];
        if tops[i] == playerTop then row = tostring(#order) end
    end
    return row, table.concat(order, "/");
end

local function Protection(slots, count)
    local flags = {};
    for i = 1, count do
        local protected, explicit = slots[i]:IsProtected();
        flags[i] = Read(protected) and (Read(explicit) and "E" or "P") or "-";
    end
    return table.concat(flags);
end

local function ExpectedOrder(plan)
    local order = {};
    for _, member in ipairs(plan.members) do
        if member.unit ~= plan.player then order[#order + 1] = member.unit
        elseif not plan.hide then order[#order + 1] = "me" end
    end
    return table.concat(order, "/");
end

local phaseKey = { prep = "P", ready = "V", enter = "E", layout = "L", next = "N", exit = "X", before = "B", reapply = "R" };

local function MatchPhase()
    local state = C_PvP.GetActiveMatchState();
    for name, value in pairs(Enum.PvPMatchState) do
        if state == value then return name end
    end
    return "Unknown";
end

local function Trace(r, phase, row, order, result, detail)
    local elapsed = GetTime() - r.start;
    local changed = order ~= r.lastOrder or r.goal ~= r.lastGoal or result ~= r.lastResult
        or (detail and detail ~= r.lastDetail);
    if not changed and phase ~= "enter" and phase ~= "exit" then return end
    local marker = ("%s%s@%d"):format(phaseKey[phase] or "?", row, math.floor(elapsed + 0.5));
    if order and r.goal then
        if order ~= r.goal then
            r.first = r.first or marker;
            r.pending = r.goal;
        elseif r.pending == r.goal then
            r.recovery = r.recovery or marker;
            r.pending = nil;
        end
    end
    local line = ("%s +%.3fs %s %s %s %s %s"):format(Timestamp(), elapsed, MatchPhase(), phase,
        InCombatLockdown() and "locked" or "free", order or "?", result or "-");
    if detail then
        line = line .. " | " .. detail;
        r.lastDetail = detail;
    end
    if r.goal and r.goal ~= r.lastGoal then line = line .. " want:" .. r.goal end
    r.trace[#r.trace + 1] = line;
    r.lastOrder, r.lastGoal, r.lastResult = order, r.goal, result;
end

local function Observe(phase, plan, slots, result, detail, pass)
    local r = Sync();
    local ok, row, order = pcall(VisibleOrder, plan);
    if not ok or not row then row, order = "?", nil end
    -- Preserve every locked pass, even between rounds or in a same-frame burst.
    if inside and (phase == "layout" or phase == "next" or phase == "later") then
        local sample = {
            repair = addon.ArenaPetRepair and addon.ArenaPetRepair.Snapshot() or "unavailable",
            at = Timestamp(), tick = GetTime(), state = MatchPhase(), locked = not not InCombatLockdown(),
            round = r and r.id, row = row, order = order, binding = result, anchors = detail,
            expected = r and r.goal, plan = plan and ExpectedOrder(plan),
        };
        if phase == "layout" then
            local readable, caller = pcall(LayoutCaller);
            pass = { immediate = sample, caller = readable and caller or "unknown" };
            run.passes[#run.passes + 1] = pass;
            pending = pass;
        elseif phase == "later" then
            if pass then pass.later = sample end
            return;
        elseif pass then
            if pending == pass then pending = nil end
            pass.followup = sample;
            if pass.immediate.round ~= sample.round then return end
        end
    end
    if not r and phase == "exit" then r = current end
    if not r then return pass end
    if phase == "ready" or phase == "apply" then
        r.want = plan.expected;
        local config = SweepyBoop.db.profile.raidFrames;
        r.bracket, r.position, r.sortBy = plan.prefix, config[plan.prefix .. "Position"], config[plan.prefix .. "SortBy"];
        run.bracket = #plan.members == 3 and "3v3" or "2v2";
        r.playerUnit = plan.player;
        local goal = ExpectedOrder(plan);
        if r.goal ~= goal then r.pending = nil end
        r.goal = goal;
        local ok, flags = pcall(Protection, slots, #plan.members);
        r.slots = ok and flags or "?";
        r.repair = addon.ArenaPetRepair and addon.ArenaPetRepair.Snapshot() or "unavailable";
        result = "ok";
        if phase == "apply" then phase = r.enter and "reapply" or "prep" end
    end
    if phase == "before" and (not r.goal or order == r.lastOrder) then return end
    if phase == "ready" or phase == "prep" then
        if not r.enter then r.prep = row end
    elseif phase == "enter" then
        r.enter = r.enter or row;
        r.entries = r.entries + 1;
    elseif phase == "layout" then
        r.layouts = r.layouts + 1;
        if result == "lost" then r.losses = r.losses + 1 end
        r.layout, r.next = row, nil;
    elseif phase == "next" then
        r.next = row;
    elseif phase == "exit" then
        r.exit = row;
    end
    Trace(r, phase, row, order, result, detail);
    return pass;
end

function history.Sample(...)
    local ok, pass = pcall(Observe, ...);
    if ok then return pass end
    if current then current.incomplete = true end
end

function history.State(enabled)
    local ok = pcall(function()
        SelectProfile();
        if enabled then Sync() else inside, current, ended, engaged = false, nil, nil, nil end
        if not inside then
            pending = nil;
        elseif not InCombatLockdown() then
            WatchHandler(CompactRaidFrameContainer, "raid");
            WatchHandler(CompactPartyFrame, "party");
        end
    end);
    if ok and run then return run.stats end
end

function history.Note(reason)
    if not inside or not run then return end
    run.lastStatus = reason;
    if current and not ended and current.lastStatus ~= reason then
        current.lastStatus = reason;
        current.statusChanges = current.statusChanges or {};
        local changes = current.statusChanges;
        changes[#changes + 1] = Timestamp() .. " " .. reason;
    end
end

function history.Report()
    for i = math.max(1, #rounds - 5), #rounds do
        local r = rounds[i];
        local change = "";
        if r.first then
            change = " |cffffaa55" .. r.first .. "|r";
            if r.recovery then change = change .. ">|cff77ff99" .. r.recovery .. "|r" end
        end
        local flags = r.slots and r.slots:find("[-?]") and (" " .. r.slots) or "";
        print(("|cff80dfffR%d%s|r %s:%s/%s/%s %d/%d C%d%s%s"):format(r.id, r.incomplete and "?" or "",
            r.want or "?", r.prep or "-", r.enter or "-", r.exit or "-", r.losses, r.layouts, r.entries, flags, change));
    end
end
