local probe = CreateFrame("Frame");
local enabled, hooked = false, false;
local unlocked, locked, hidden, combats, unknown = 0, 0, 0, 0, 0;
local first, lastEvent, lastTime;

local function InArena()
    return select(2, IsInInstance()) == "arena";
end

local function Report(message)
    print("|cff80dfff[Party layout]|r " .. message);
end

local function OnLayout(frame)
    if not enabled or not frame or frame ~= CompactPartyFrame or not InArena() then return end

    local visible = frame:IsVisible();
    if issecretvalue and issecretvalue(visible) then
        unknown = unknown + 1;
        return;
    end
    if not visible then
        hidden = hidden + 1;
    elseif not InCombatLockdown() then
        unlocked = unlocked + 1;
    else
        locked = locked + 1;
        if not first then
            first = lastEvent and ("%s +%.2fs"):format(lastEvent, GetTime() - lastTime) or "no prior event";
            Report("First visible layout in lockdown; last event: " .. first);
        end
    end
end

local function TryHook()
    if not hooked and CompactRaidGroup_UpdateLayout then
        hooksecurefunc("CompactRaidGroup_UpdateLayout", OnLayout);
        hooked = true;
        probe:UnregisterEvent("ADDON_LOADED");
    end
end

probe:SetScript("OnEvent", function(_, event)
    if event == "ADDON_LOADED" or event == "PLAYER_ENTERING_WORLD" then TryHook() end
    if event == "ADDON_LOADED" or not InArena() then return end
    if event == "PLAYER_REGEN_DISABLED" then combats = combats + 1 end
    lastEvent, lastTime = event, GetTime();
end);

SLASH_SBPARTYLAYOUT1 = "/sblayout";
SlashCmdList.SBPARTYLAYOUT = function(msg)
    msg = strtrim(msg):lower();
    if msg == "on" or msg == "reset" then
        enabled = true;
        unlocked, locked, hidden, combats, unknown = 0, 0, 0, 0, 0;
        first, lastEvent, lastTime = nil, nil, nil;
        if not hooked then probe:RegisterEvent("ADDON_LOADED") end
        TryHook();
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
            "GROUP_ROSTER_UPDATE", "UNIT_PET", "PVP_MATCH_STATE_CHANGED" }) do
            probe:RegisterEvent(event);
        end
        Report("Arena probe started. /sblayout for counts, /sblayout off to stop.");
    elseif msg == "off" then
        enabled = false;
        probe:UnregisterAllEvents();
        Report("Stopped. Counts retained until reset or reload.");
    elseif msg == "" or msg == "status" then
        local state = not enabled and "off" or (hooked and "on" or "waiting for Blizzard UI");
        Report(("%s | combat entries %d | visible layouts: unlocked %d, locked %d | hidden %d, unknown %d"):format(
            state, combats, unlocked, locked, hidden, unknown));
        if first then Report("First locked layout; last event: " .. first) end
    else
        Report("/sblayout [on|status|reset|off]");
    end
end;
