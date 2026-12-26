local _, addon = ...;

local external = {
    [410358] = true, -- Anti-Magic Shell (Spellwarden)
    [196718] = true, -- Darkness
    [209426] = true, -- Darkness
    [97463] = true, -- Rallying Cry
    [102342] = true, -- Ironbark
    [357170] = true, -- Time Dilation
    [378441] = true, -- Time Stop
    [53480] = true, -- Roar of Sacrifice
    [116849] = true, -- Life Cocoon
    [1022] = true, -- Blessing of Protection
    [204018] = true, -- Blessing of Spellwarding
    [6940] = true, -- Blessing of Sacrifice
    [199448] = true, -- Ultimate Sacrifice
    [33206] = true, -- Pain Suppression
    [47788] = true, -- Guardian Spirit
    [197268] = true, -- Ray of Hope
    [147833] = true, -- Intervene
};
local defensive = {
    [196555] = true, -- Netherwalk
    [374348] = true, -- Renewing Blaze
    [414658] = true, -- Ice Cold
    [122783] = true, -- Diffuse Magic
    [122278] = true, -- Dampen Harm
    [498] = true, -- Divine Protection
    [403876] = true, -- Divine Protection (Retribution)
    [184662] = true, -- Shield of Vengeance
    [86659] = true, -- Guardian of Ancient Kings
    [19236] = true, -- Desperate Prayer
    [409293] = true, -- Burrow
    [212295] = true, -- Nether Ward
    [23920] = true, -- Spell Reflection
    [871] = true, -- Shield Wall
};
local offensive = {
    [207289] = true, -- Unholy Assault
    [162264] = true, -- Metamorphosis (Havoc)
    [5217] = true, -- Tiger's Fury
    [360952] = true, -- Coordinated Assault
    [137639] = true, -- Storm, Earth, and Fire
    [231895] = true, -- Crusade
    [391109] = true, -- Dark Ascension
    [212283] = true, -- Symbols of Death
    [384352] = true, -- Doom Winds
};

local others = {
    [117679] = true, -- Incarnation: Tree of Life
    [200183] = true, -- Apotheosis
    [343818] = true, -- Invoke Chi-Ji
    [114052] = true, -- Ascendance (Restoration)
    [363534] = true, -- Rewind
    [1044] = true, -- Blessing of Freedom
    [305395] = true, -- Unbound Freedom
    [210256] = true, -- Blessing of Sanctuary
    [49039] = true, -- Lichborne
    [378464] = true, -- Nullifying Shroud
    [198144] = true, -- Ice Form
    [31821] = true, -- Aura Mastery
    [187827] = true, -- Metamorphosis (Vengeance)
};

-- Explicit raid categories take precedence over the shared aura catalog.
for _, entry in ipairs(addon.ARENA_IMPORTANT_AURA_VOICE_CALLOUTS) do
    for _, id in ipairs(entry.spellIDs) do
        if not external[id] and not others[id] then
            if entry.category == "defensive" then
                defensive[id] = true;
            elseif entry.category == "offensive" then
                offensive[id] = true;
            end
        end
    end
end
for id in pairs(defensive) do offensive[id] = nil; end

addon.RaidBuffCategories = {
    { key = "External", name = "External Defensive", spellIDs = external },
    { key = "Defensive", name = "Defensive", spellIDs = defensive },
    { key = "Offensive", name = "Offensive", spellIDs = offensive },
    { key = "Others", name = "Others", spellIDs = others },
};
