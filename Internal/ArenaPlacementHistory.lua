local _, addon = ...;
if not addon.internal or not addon.PROJECT_MAINLINE then return end

local history = {};
addon.ArenaPlacementHistory = history;
local rounds, current, serial = {}, nil, 0;
local ended, engaged;

local function Sync()
    if select(2, IsInInstance()) ~= "arena" then
        current, ended, engaged = nil, nil, nil;
        return;
    end
    local state, states = C_PvP.GetActiveMatchState(), Enum.PvPMatchState;
    if state == states.PostRound or state == states.Complete or state == states.Inactive then
        ended = true;
        return;
    end
    if not current or ended or (engaged and state < states.Engaged) then
        serial = serial + 1;
        current = { id = serial, layouts = 0, losses = 0, start = GetTime() };
        if #rounds == 6 then table.remove(rounds, 1) end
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

local function PlayerRow(plan)
    local party = CompactPartyFrame;
    if not party or not Read(party:IsVisible()) then return "?" end
    local tops, playerTop, hidden = {};
    for _, frame in ipairs(party.memberUnitFrames) do
        local unit = Read(frame:GetAttribute("unit"));
        local shown = Read(frame:IsShown());
        if shown or (plan and plan.hide and frame == plan.members[#plan.members].frame) then
            if not unit then return "?" end
            local player = unit == "player" or Read(UnitIsUnit(unit, "player"));
            if shown then
                local top = Read(frame:GetTop()) * Read(frame:GetEffectiveScale());
                if tops[top] then return "?" end
                tops[top] = true;
                if player then playerTop = top end
            elseif player then hidden = true end
        end
    end
    if not playerTop then return hidden and "H" or "?" end
    local row = 1;
    for top in pairs(tops) do if top > playerTop then row = row + 1 end end
    return tostring(row);
end

local function Protection(slots, count)
    local flags = {};
    for i = 1, count do
        local protected, explicit = slots[i]:IsProtected();
        flags[i] = Read(protected) and (Read(explicit) and "E" or "P") or "-";
    end
    return table.concat(flags);
end

local function Observe(phase, plan, slots, result)
    local round = Sync();
    if not round and phase == "exit" then round = current end
    if not round then return end
    if phase == "ready" and plan then
        round.want = plan.expected;
        local ok, flags = pcall(Protection, slots, #plan.members);
        round.slots = ok and flags or "?";
        if round.enter then return end
    end
    local ok, row = pcall(PlayerRow, plan);
    if not ok then row = "?" end
    if phase == "ready" then
        round.prep = row;
        return;
    elseif phase == "enter" then
        round.enter = round.enter or row;
    elseif phase == "layout" then
        round.layouts = round.layouts + 1;
        if result == "lost" then round.losses = round.losses + 1 end
        round.layout = row;
    elseif phase == "next" then
        round.next = row;
    elseif phase == "exit" then
        round.exit = row;
    end
    if not round.first and round.want and row ~= "?" and row ~= round.want then
        round.first = ("%s:%s@+%.1fs"):format(phase, row, GetTime() - round.start);
    end
end

function history.Sample(...)
    local ok = pcall(Observe, ...);
    if not ok and current then current.incomplete = true end
end

function history.State()
    pcall(Sync);
end

function history.Report(output)
    for _, r in ipairs(rounds) do
        output(("R%d%s want:%s prep:%s enter:%s layout:%s>%s exit:%s first:%s lost:%d/%d slots:%s"):format(
            r.id, r.incomplete and "?" or "", r.want or "?", r.prep or "-", r.enter or "-",
            r.layout or "-", r.next or "-", r.exit or "-", r.first or "-", r.losses, r.layouts, r.slots or "?"));
    end
end
