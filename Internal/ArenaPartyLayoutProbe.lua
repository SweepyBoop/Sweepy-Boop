local probe = CreateFrame("Frame");
local enabled, hooked = false, false;
local unlocked, locked, hidden, combats, unknown = 0, 0, 0, 0, 0;
local watched, recent, samples = {}, {}, {};
local window = 0.25;
local lastLayout, petAfter, sizeAfter, ended = nil, 0, 0, 0;
local events = {
    PLAYER_ENTERING_WORLD = "world", PLAYER_REGEN_DISABLED = "combat+", PLAYER_REGEN_ENABLED = "combat-",
    GROUP_ROSTER_UPDATE = "roster", UNIT_PET = "pet", PVP_MATCH_STATE_CHANGED = "match", LFG_UPDATE = "lfg",
};

local function InArena()
    return select(2, IsInInstance()) == "arena";
end

local function Report(message)
    print("|cff80dfff[Party layout]|r " .. message);
end

local function Record(label)
    if not enabled or not InArena() then return end
    local now = GetTime();
    if lastLayout and now - lastLayout.time <= window and InCombatLockdown() then
        if label:match("^p%d") and not lastLayout.pet then
            lastLayout.pet = true;
            petAfter = petAfter + 1;
        elseif label == "size" and not lastLayout.size then
            lastLayout.size = true;
            sizeAfter = sizeAfter + 1;
        elseif label == "layout-end" and not lastLayout.ended then
            lastLayout.ended = true;
            ended = ended + 1;
        end
    end
    if #recent == 16 then table.remove(recent, 1) end
    recent[#recent + 1] = { time = now, label = label };
    for _, sample in ipairs(samples) do
        if now - sample.time <= window then
            if #sample.after < 8 then
                sample.after[#sample.after + 1] = label;
            else
                sample.overflow = true;
            end
        end
    end
end

local function WatchMember(member, id)
    if watched[member] then return end
    member:HookScript("OnShow", function() Record(id .. "+") end);
    member:HookScript("OnHide", function() Record(id .. "-") end);
    member:HookScript("OnAttributeChanged", function(_, name)
        if not enabled or (issecretvalue and issecretvalue(name)) then return end
        if name == "unit" then Record(id .. ".unit") end
    end);
    watched[member] = true;
end

local function WatchEvents(frame, prefix)
    if not frame or watched[frame] then return end
    frame:HookScript("OnEvent", function(_, event)
        if enabled and events[event] then Record(prefix .. events[event]) end
    end);
    watched[frame] = true;
end

local function WatchParty()
    if InCombatLockdown() then return end
    WatchEvents(CompactRaidFrameContainer, "raid:");
    local party = CompactPartyFrame;
    if not party then return end
    if not watched[party] then
        WatchEvents(party, "party:");
        party:HookScript("OnSizeChanged", function() Record("size") end);
        -- RefreshMembers calls the cached function, not the UpdateLayout method.
        if party.updateLayoutFunc then
            hooksecurefunc(party, "updateLayoutFunc", function() Record("layout-end") end);
        end
        if party.RefreshMembers then
            hooksecurefunc(party, "RefreshMembers", function() Record("refresh-end") end);
        end
    end
    for i, member in ipairs(party.memberUnitFrames or {}) do WatchMember(member, "m" .. i) end
    for i, pet in ipairs(party.petUnitFrames or {}) do WatchMember(pet, "p" .. i) end
end

local function Caller()
    local stack = debugstack(2, 16, 0);
    if issecretvalue and issecretvalue(stack) then return "?" end
    if stack:find("EditMode", 1, true) then return "EditMode" end
    if stack:find("TryUpdate", 1, true) or stack:find("Blizzard_CompactRaidFrameContainer.lua:207", 1, true) then
        return "TryUpdate";
    end
    if stack:find("RefreshMembers", 1, true) or stack:find("CompactPartyFrame.lua:211", 1, true) then
        return "RefreshMembers";
    end
    return "?";
end

local function Coverage(frames)
    local count = 0;
    for _, frame in ipairs(frames or {}) do
        if watched[frame] then count = count + 1 end
    end
    return count .. "/" .. #(frames or {});
end

local function Capture(frame)
    local now, before = GetTime(), {};
    for _, signal in ipairs(recent) do
        if now - signal.time <= window then before[#before + 1] = signal.label end
    end
    if #before > 6 then before = { "...", unpack(before, #before - 4) } end
    local ok, caller = pcall(Caller);
    Record("layout");
    if #samples == 3 then table.remove(samples, 2) end
    samples[#samples + 1] = {
        time = now, index = locked, caller = ok and caller or "?", before = before, after = {},
        coverage = Coverage(frame.memberUnitFrames) .. " pets " .. Coverage(frame.petUnitFrames),
    };
end

local function OnLayout(frame)
    if not enabled or not frame or frame ~= CompactPartyFrame or not InArena() then return end
    lastLayout = nil;
    local visible = frame:IsVisible();
    if issecretvalue and issecretvalue(visible) then
        unknown = unknown + 1;
    elseif not visible then
        hidden = hidden + 1;
    elseif not InCombatLockdown() then
        unlocked = unlocked + 1;
    else
        locked = locked + 1;
        Capture(frame);
        lastLayout = samples[#samples];
        if locked == 1 then Report("Visible layout in lockdown. /sblayout for trace after match.") end
    end
end

local function TryHook()
    if not hooked and CompactRaidGroup_UpdateLayout then
        hooksecurefunc("CompactRaidGroup_UpdateLayout", OnLayout);
        hooked = true;
        probe:UnregisterEvent("ADDON_LOADED");
    end
    if hooked then WatchParty() end
end

probe:SetScript("OnEvent", function(_, event)
    if event == "ADDON_LOADED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED"
        or event == "GROUP_ROSTER_UPDATE" then TryHook() end
    if event == "ADDON_LOADED" or not InArena() then return end
    if event == "PLAYER_REGEN_DISABLED" then combats = combats + 1 end
    Record(events[event]);
end);

local function Summary()
    local state = not enabled and "off" or (hooked and "on" or "waiting for Blizzard UI");
    Report(("%s | combat entries %d | visible layouts: unlocked %d, locked %d | hidden %d, unknown %d | followed by: pet-frame %d, size %d, layout-end %d"):format(
        state, combats, unlocked, locked, hidden, unknown, petAfter, sizeAfter, ended));
    for _, sample in ipairs(samples) do
        local before = #sample.before > 0 and table.concat(sample.before, ",") or "-";
        local after = #sample.after > 0 and table.concat(sample.after, ",") or "-";
        Report(("#%d %s members %s | %s > layout > %s%s"):format(sample.index, sample.caller,
            sample.coverage, before, after, sample.overflow and ",..." or ""));
    end
end

SLASH_SBPARTYLAYOUT1 = "/sblayout";
SlashCmdList.SBPARTYLAYOUT = function(msg)
    msg = strtrim(msg):lower();
    if msg == "on" or msg == "reset" then
        enabled = true;
        unlocked, locked, hidden, combats, unknown = 0, 0, 0, 0, 0;
        lastLayout, petAfter, sizeAfter, ended = nil, 0, 0, 0;
        recent, samples = {}, {};
        if not hooked then probe:RegisterEvent("ADDON_LOADED") end
        TryHook();
        for event in pairs(events) do probe:RegisterEvent(event) end
        Report("Arena probe started. /sblayout for counts and trace, /sblayout off to stop.");
    elseif msg == "off" then
        enabled = false;
        probe:UnregisterAllEvents();
        Report("Stopped. Results retained until reset or reload.");
    elseif msg == "" or msg == "status" then
        Summary();
    else
        Report("/sblayout [on|status|reset|off]");
    end
end;
