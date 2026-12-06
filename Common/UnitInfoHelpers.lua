local _, addon = ...;

if addon.PROJECT_MAINLINE then
    addon.MAX_ARENA_SIZE = 3;
else
    addon.MAX_ARENA_SIZE = 5; -- MoP Classic
end

local UnitAura = C_UnitAuras.GetAuraDataByIndex;
local maxAuras = 255;

-- Retail 12.1 always returns a secret specialization ID. Keep raw values behind
-- one guard so callers never compare, index by, or pass them to another API.
addon.GetReadableArenaOpponentSpec = function(arenaIndex)
    local specID = GetArenaOpponentSpec(arenaIndex);
    if addon.IsSecretValue(specID) or type(specID) ~= "number" or specID <= 0 then
        return;
    end
    return specID;
end

addon.Util_GetUnitAura = function(unit, spell, filter)
    if filter and not filter:upper():find("FUL") then
        filter = filter.."|HELPFUL";
    end

    for i = 1, maxAuras do
      local auraData = UnitAura(unit, i, filter);
      if (not auraData) or (not auraData.name) then return end
      if spell == auraData.spellId or spell == auraData.name then
        return UnitAura(unit, i, filter);
      end
    end
end

addon.Util_GetFirstUnitAura = function (unit, spells, filter, sourceUnit)
    if filter and not filter:upper():find("FUL") then
        filter = filter.."|HELPFUL";
    end

    for i = 1, maxAuras do
        local auraData = UnitAura(unit, i, filter);
        if auraData and auraData.name and spells[auraData.spellId] then
            if ( not sourceUnit ) or ( auraData.sourceUnit == sourceUnit ) then
                return UnitAura(unit, i, filter);
            end
        end
    end
end

addon.Util_GetUnitBuff = function(unit, spell, filter)
    filter = filter and filter.."|HELPFUL" or "HELPFUL";
    return addon.Util_GetUnitAura(unit, spell, filter);
end

addon.Util_GetFirstUnitBuff = function (unit, spells, filter, sourceUnit)
    filter = filter and filter.."|HELPFUL" or "HELPFUL";
    return addon.Util_GetFirstUnitAura(unit, spells, filter, sourceUnit);
end

addon.GetUnitClass = function(unitId)
    local class = select(2, UnitClass(unitId)); -- Locale-independent name, e.g. "WARRIOR"
    if addon.IsSecretValue(class) then return end
    return class;
end

addon.UnitIsUnitReadable = function(unitA, unitB)
    local isSameUnit = UnitIsUnit(unitA, unitB);
    if addon.IsSecretValue(isSameUnit) then return false end
    return isSameUnit;
end

-- UnitName uses SecretWhenUnitNameIdentityRestricted and is allowed for tainted
-- callers. Blizzard's Retail 12.1 predicate exempts queried player units in PvP,
-- so arena opponents can be matched by readable name and realm even though GUID
-- identity and UnitIsUnit comparisons remain unavailable.
local function GetReadableUnitNameKey(unit)
    local name, realm = UnitName(unit);
    if addon.IsSecretValue(name) or addon.IsSecretValue(realm) then
        return;
    end
    if ( not name ) or ( name == "" ) then
        return;
    end

    -- UnitName omits the realm for same-realm players. Normalize both unit-token
    -- families to the same full identity before comparing them.
    if ( not realm ) or ( realm == "" ) then
        realm = GetNormalizedRealmName();
        if addon.IsSecretValue(realm) or ( not realm ) or ( realm == "" ) then
            return;
        end
    end

    return name .. "\031" .. realm;
end

-- arenaN identities are stable for a match or shuffle round. Cache only exact
-- name-realm matches; nameplateN tokens are recycled and must be read per lookup.
local arenaSlotByNameKey = {};

local function CacheMatchingArenaSlotIdentity(arenaSlot, expectedNameKey)
    local nameKey = GetReadableUnitNameKey("arena" .. arenaSlot);
    if nameKey ~= expectedNameKey then return end

    arenaSlotByNameKey[nameKey] = arenaSlot;
    return arenaSlot;
end

addon.GetArenaNumber = function(unit)
    local unitNameKey = GetReadableUnitNameKey(unit);
    if not unitNameKey then return end

    local arenaSlot = arenaSlotByNameKey[unitNameKey];
    if arenaSlot then return arenaSlot end

    for i = 1, addon.MAX_ARENA_SIZE do
        arenaSlot = CacheMatchingArenaSlotIdentity(i, unitNameKey);
        if arenaSlot then return arenaSlot end
    end
end

if addon.PROJECT_MAINLINE then
    local arenaIdentityCacheResetFrame = CreateFrame("Frame");
    arenaIdentityCacheResetFrame:RegisterEvent(addon.PLAYER_ENTERING_WORLD);
    arenaIdentityCacheResetFrame:RegisterEvent(addon.GROUP_ROSTER_UPDATE);
    arenaIdentityCacheResetFrame:RegisterEvent(addon.ARENA_PREP_OPPONENT_SPECIALIZATIONS);
    arenaIdentityCacheResetFrame:SetScript("OnEvent", function()
        -- This only invalidates identity data; it does not repaint existing nameplates.
        -- Blizzard name updates refresh number text, while normal widget updates refresh
        -- spec icons. Arena and Shuffle tests confirm those refresh paths after resets.
        wipe(arenaSlotByNameKey);
    end);
end

local playerClass; -- This won't change for a login session so cache it
local classesWithPets = {
    [addon.HUNTER] = true,
    [addon.WARLOCK] = true,
    [addon.SHAMAN] = true,
};

addon.IsPartyPrimaryPet = function(unitId)
    -- We're only checking hunter/warlock pets, which includes mind controlled units (which are considered as "pets")
    if UnitIsUnit(unitId, "pet") then
        playerClass = playerClass or addon.GetUnitClass("player");
        return classesWithPets[playerClass];
    else
        for i = 1, 2 do
            if UnitIsUnit(unitId, "partypet" .. i) then
                local partyUnitId = "party" .. i;
                local class = addon.GetUnitClass(partyUnitId);
                return classesWithPets[class];
            end
        end
    end
end

addon.UnitIsHostile = function(unitId)
    if addon.PROJECT_MAINLINE then
        local reaction = UnitReaction(unitId, "player");
        if addon.IsSecretValue(reaction) then return true end
        return ( not reaction ) or ( reaction < 5 );
    end

    local possessedFactor = ( UnitIsPossessed("player") ~= UnitIsPossessed(unitId) );
    -- UnitIsEnemy / UnitIsFriend will not work here, since it excludes neutral units
    local reaction = UnitReaction("player", unitId); -- this can sometimes return nil, treat as hostile to avoid showing friendly class icons on NPCs
    local isHostile = ( not reaction ) or ( reaction < 5 );
    return isHostile ~= possessedFactor;
end

addon.UnitIsHunterSecondaryPet = function(unitId) -- Only call this check on hostile targets!
    if ( not IsActiveBattlefieldArena() ) then return end -- We can't do this check outside arena, so just return false by default

    if SweepyBoop.db.profile.nameplatesEnemy.hideHunterSecondaryPet and ( addon.GetNpcIdFromGuid(UnitGUID(unitId)) == addon.HUNTERPET ) then
        for i = 1, addon.MAX_ARENA_SIZE do
            if UnitIsUnit(unitId, "arenapet" .. i) then
                return false;
            end
        end

        return true; -- Option enabled and unitId is a hunter pet, but failed to match with an arena opponent
    end

    return false; -- Option disabled or not a hunter pet
end

addon.GetSpecForPlayerOrArena = function(unit)
    if ( unit == "player" ) then
        if addon.PROJECT_MAINLINE then
            local currentSpec = GetSpecialization();
            if currentSpec then
                return GetSpecializationInfo(currentSpec);
            end
        else
            -- Temporary solution for MoP Classic, GetSpecialization is not yet in place (as it should be)
            return addon.SPECID.DESTRUCTION; -- Hard code spec ID in test (https://warcraft.wiki.gg/wiki/SpecializationID)
        end
    else
        local arenaIndex = string.sub(unit, -1, -1);
        return addon.GetReadableArenaOpponentSpec(arenaIndex);
    end
end

addon.GetClassForPlayerOrArena = function (unitId)
    if ( unitId == "player" ) then
        return addon.GetUnitClass(unitId);
    else
        -- In TBC, there are no specs, so we need to use UnitClass directly
        if addon.PROJECT_TBC then
            return addon.GetUnitClass(unitId);
        end

        local class = addon.GetUnitClass(unitId);
        if class then return class end

        -- Classic clients expose a readable arena spec during prep when UnitClass is nil.
        local index = string.sub(unitId, -1, -1);
        local specID = addon.GetReadableArenaOpponentSpec(index);
        if specID then
            return select(6, GetSpecializationInfoByID(specID));
        end
    end
end

-- TBC heuristic spec detection ---------------------------------------------------------
-- TBC has no spec API, so we infer an enemy's spec from spells they cast and buffs they
-- carry (addon.SpecDetection, defined in SpellData_TBC.lua). Stored per GUID so it
-- survives unit-token churn; reset on PLAYER_ENTERING_WORLD (see refreshFrame below).
addon.detectedSpec = {};

-- Record a detected spec for a unit. Validates the spec belongs to the unit's class to
-- guard against misattribution. Returns true only on the first successful record.
addon.RecordDetectedSpec = function (unit, spec)
    if ( not unit ) or ( not spec ) then return end
    local guid = UnitGUID(unit);
    if ( not guid ) or addon.detectedSpec[guid] then return end

    local class = addon.GetUnitClass(unit);
    if class and ( addon.SPECID_TO_CLASS[spec] ~= class ) then return end

    addon.detectedSpec[guid] = spec;
    return true;
end

addon.GetDetectedSpec = function (unit)
    local guid = unit and UnitGUID(unit);
    return guid and addon.detectedSpec[guid];
end

-- Scan a unit's auras for a spec indicator (self-cast buffs only, e.g. Shadowform, Ice
-- Barrier). Caster-applied debuffs are caught via the combat log instead. Returns true if
-- a spec was newly detected.
addon.ScanUnitForSpec = function (unit)
    if ( not addon.SpecDetection ) then return end
    if addon.GetDetectedSpec(unit) then return end

    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        for i = 1, maxAuras do
            local auraData = UnitAura(unit, i, filter);
            if ( not auraData ) then break end
            local spec = addon.SpecDetection[auraData.spellId];
            if spec and auraData.sourceUnit and UnitIsUnit(auraData.sourceUnit, unit) then
                if addon.RecordDetectedSpec(unit, spec) then
                    return true;
                end
            end
        end
    end
end

local specInfoByName = {};
local specInfoByID = {};
local specInfoByTooltip = {};

local function AddSpecName(classFile, className, specName, info)
    if not specName then return end

    specInfoByName[classFile .. "-" .. specName] = info;
    if className then
        specInfoByTooltip[specName .. " " .. className] = info;
        if addon.PROJECT_MAINLINE then
            specInfoByTooltip[className .. " " .. specName] = info;
        end
    end
end

for _, classID in pairs(addon.CLASSID) do
    local classInfo = C_CreatureInfo.GetClassInfo(classID);
    if classInfo and classInfo.classFile then
        local classFile = classInfo.classFile;
        local numSpecs = addon.PROJECT_MAINLINE and C_SpecializationInfo.GetNumSpecializationsForClassID(classID) or 4;
        for specIndex = 1, numSpecs do
            local specID, specName, _, icon, role = GetSpecializationInfoForClassID(classID, specIndex);
            if specID and specName then
                local info = { icon = icon, role = role };
                specInfoByID[specID] = info;
                AddSpecName(classFile, LOCALIZED_CLASS_NAMES_MALE[classFile], specName, info);

                local femaleSpecName = specName;
                if addon.PROJECT_MAINLINE then
                    femaleSpecName = select(2, GetSpecializationInfoForClassID(classID, specIndex, Enum.UnitSex.Female)) or specName;
                end
                AddSpecName(classFile, LOCALIZED_CLASS_NAMES_FEMALE[classFile], femaleSpecName, info);
            end
        end
    end
end

addon.cachedPlayerSpec = {};

local refreshFrame = CreateFrame("Frame");
refreshFrame:RegisterEvent(addon.PLAYER_ENTERING_WORLD);
refreshFrame:SetScript("OnEvent", function (self, event)
    addon.cachedPlayerSpec = {};
    addon.detectedSpec = {};
end)

addon.GetPlayerSpec = function (unitId)
    if ( not unitId ) or ( not UnitIsPlayer(unitId) ) then return end

    local tooltipData = C_TooltipInfo.GetUnit(unitId);
    local lines = ( not addon.IsSecretValue(tooltipData) ) and tooltipData and tooltipData.lines;
    if ( not addon.IsSecretValue(lines) ) and lines then
        local guid = tooltipData.guid;
        local canCache = ( not addon.IsSecretValue(guid) ) and guid ~= nil;
        if canCache and addon.cachedPlayerSpec[guid] then
            return addon.cachedPlayerSpec[guid];
        end

        for i = 2, #lines do
            local line = lines[i];
            local text = line and line.leftText;
            local lineType = line and line.type;
            if ( not addon.IsSecretValue(text) ) and text
                and ( addon.PROJECT_MAINLINE or ( ( not addon.IsSecretValue(lineType) ) and lineType == Enum.TooltipDataLineType.None ) ) then
                local info = specInfoByTooltip[text];
                if info then
                    if canCache then
                        addon.cachedPlayerSpec[guid] = info;
                    end
                    return info;
                end
            end
        end
    end

    if not addon.PROJECT_MAINLINE then return end

    -- PvpInfoDocumentation marks GetScoreInfoByPlayerGuid secret during active matches.
    if UnitInBattleground("player") then
        local guid = UnitGUID(unitId);
        if ( not addon.IsSecretValue(guid) ) and guid then
            local score = C_PvP.GetScoreInfoByPlayerGuid(guid);
            if ( not addon.IsSecretValue(score) ) and score then
                local class, spec = score.classToken, score.talentSpec;
                if ( not addon.IsSecretValue(class) ) and ( not addon.IsSecretValue(spec) ) and class and spec then
                    local info = specInfoByName[class .. "-" .. spec];
                    if info then return info end
                end
            end
        end
    end

    local specID = C_SpecializationInfo.GetInspectSpecialization(unitId);
    if ( not addon.IsSecretValue(specID) ) and specID then
        return specInfoByID[specID];
    end
end
