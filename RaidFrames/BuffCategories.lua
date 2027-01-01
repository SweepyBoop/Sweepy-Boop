local _, addon = ...;

local external = {
    [410358] = "DEATHKNIGHT", -- Anti-Magic Shell (Spellwarden)
    [196718] = "DEMONHUNTER", -- Darkness
    [209426] = "DEMONHUNTER", -- Darkness
    [97463] = "WARRIOR", -- Rallying Cry
    [102342] = "DRUID", -- Ironbark
    [357170] = "EVOKER", -- Time Dilation
    [378441] = "EVOKER", -- Time Stop
    [53480] = "HUNTER", -- Roar of Sacrifice
    [116849] = "MONK", -- Life Cocoon
    [1022] = "PALADIN", -- Blessing of Protection
    [204018] = "PALADIN", -- Blessing of Spellwarding
    [6940] = "PALADIN", -- Blessing of Sacrifice
    [199448] = "PALADIN", -- Ultimate Sacrifice
    [33206] = "PRIEST", -- Pain Suppression
    [47788] = "PRIEST", -- Guardian Spirit
    [197268] = "PRIEST", -- Ray of Hope
    [147833] = "WARRIOR", -- Intervene
};
local defensive = {
    [377362] = "GENERAL", -- Precognition
    [196555] = "DEMONHUNTER", -- Netherwalk
    [374348] = "EVOKER", -- Renewing Blaze
    [414658] = "MAGE", -- Ice Cold
    [122783] = "MONK", -- Diffuse Magic
    [122278] = "MONK", -- Dampen Harm
    [498] = "PALADIN", -- Divine Protection
    [403876] = "PALADIN", -- Divine Protection (Retribution)
    [184662] = "PALADIN", -- Shield of Vengeance
    [86659] = "PALADIN", -- Guardian of Ancient Kings
    [19236] = "PRIEST", -- Desperate Prayer
    [409293] = "SHAMAN", -- Burrow
    [212295] = "WARLOCK", -- Nether Ward
    [23920] = "WARRIOR", -- Spell Reflection
    [871] = "WARRIOR", -- Shield Wall
};
local offensive = {
    [207289] = "DEATHKNIGHT", -- Unholy Assault
    [162264] = "DEMONHUNTER", -- Metamorphosis (Havoc)
    [5217] = "DRUID", -- Tiger's Fury
    [360952] = "HUNTER", -- Coordinated Assault
    [137639] = "MONK", -- Storm, Earth, and Fire
    [231895] = "PALADIN", -- Crusade
    [391109] = "PRIEST", -- Dark Ascension
    [212283] = "ROGUE", -- Symbols of Death
    [384352] = "SHAMAN", -- Doom Winds
};

local others = {
    [5215] = "DRUID", -- Prowl
    [117679] = "DRUID", -- Incarnation: Tree of Life
    [200183] = "PRIEST", -- Apotheosis
    [343818] = "MONK", -- Invoke Chi-Ji
    [114052] = "SHAMAN", -- Ascendance (Restoration)
    [363534] = "EVOKER", -- Rewind
    [1044] = "PALADIN", -- Blessing of Freedom
    [305395] = "PALADIN", -- Unbound Freedom
    [210256] = "PALADIN", -- Blessing of Sanctuary
    [49039] = "DEATHKNIGHT", -- Lichborne
    [378464] = "EVOKER", -- Nullifying Shroud
    [198144] = "MAGE", -- Ice Form
    [31821] = "PALADIN", -- Aura Mastery
    [187827] = "DEMONHUNTER", -- Metamorphosis (Vengeance)
};

-- Explicit raid categories take precedence over the shared aura catalog.
for _, entry in ipairs(addon.ARENA_IMPORTANT_AURA_VOICE_CALLOUTS) do
    for _, id in ipairs(entry.spellIDs) do
        if not external[id] and not others[id] then
            if entry.category == "defensive" then
                defensive[id] = entry.classFile;
            elseif entry.category == "offensive" then
                offensive[id] = entry.classFile;
            end
        end
    end
end
for id in pairs(defensive) do offensive[id] = nil; end

addon.RaidBuffCategories = {
    { key = "External", name = "External Defensive", classes = external },
    { key = "Defensive", name = "Defensive", classes = defensive },
    { key = "Offensive", name = "Offensive", classes = offensive },
    { key = "Others", name = "Others", classes = others },
};

-- Only equivalent effects share a checkbox. A shared name (Ascendance) or
-- voice callout (Protection / Spellwarding) alone isn't enough.
local equivalentTo = {
    [209426] = 196718, -- Darkness
    [403876] = 498, -- Divine Protection
    [1219480] = 114050, -- Ascendance (Elemental)
    [384352] = 466772, -- Doom Winds
};
local wingsName = C_Spell.GetSpellName(454351);
if wingsName and wingsName == C_Spell.GetSpellName(31884) then
    equivalentTo[454351] = 31884; -- Avenging Wrath
elseif wingsName and wingsName == C_Spell.GetSpellName(231895) then
    equivalentTo[454351] = 231895; -- Crusade
end

-- Keep every ID in Blizzard's filter, but list each effect only once in settings.
for _, category in ipairs(addon.RaidBuffCategories) do
    category.spellIDs = {};
    category.effects = {};
    for id, class in pairs(category.classes) do
        category.spellIDs[id] = true;
        local primary = equivalentTo[id];
        if not primary or category.classes[primary] ~= class then primary = id; end
        local ids = category.effects[primary] or { primary };
        if id ~= primary then ids[#ids + 1] = id; end
        category.effects[primary] = ids;
    end
end

-- Respect older profiles that excluded only one variant until the next toggle.
function addon.IsRaidBuffEffectEnabled(ids, excluded)
    if not excluded then return true end
    for _, id in ipairs(ids) do
        if not excluded[id] then return true end
    end
    return false;
end
