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

-- Blizzard expects a boolean set for includeSpellIDs, not the class metadata.
for _, category in ipairs(addon.RaidBuffCategories) do
    category.spellIDs = {};
    for id in pairs(category.classes) do category.spellIDs[id] = true; end
end
