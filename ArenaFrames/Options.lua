local _, addon = ...;
local yellowColor = "cFFFFFF00";

local function SetArenaFrameOption(info, val)
    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
    SweepyBoop:UpdateArenaOffensiveIcons();
end

local function SetArenaFrameOptionAndRefreshOffensiveIconPreview(info, val)
    SetArenaFrameOption(info, val);
    if addon.RefreshArenaOffensiveIconPreviewWidgets then
        addon.RefreshArenaOffensiveIconPreviewWidgets();
    end
end

local voiceItemType = "ArenaVoiceItem-SweepyBoop";
if addon.PROJECT_MAINLINE then
    local AceGUI = LibStub("AceGUI-3.0");
    AceGUI:RegisterWidgetType(voiceItemType, function()
        -- AceGUI skips the select setter when the checked item is clicked again.
        local item = AceGUI:Create("Dropdown-Item-Toggle");
        item.type = voiceItemType; -- Keep these items in their own widget pool.
        local onClick = item.frame:GetScript("OnClick");
        item.frame:SetScript("OnClick", function(frame, button)
            if item.disabled then return end
            SweepyBoop:PreviewArenaImportantAuraVoicePack(item.userdata.value);
            onClick(frame, button);
        end);
        return item;
    end, 1);
end

local function GetArenaImportantAuraVoiceOption(info)
    local config = SweepyBoop.db.profile.arenaFrames;
    local key = info[#info];
    if addon.ARENA_IMPORTANT_AURA_VOICE_CALLOUT_BY_ID[key] then
        return config.arenaImportantAuraVoiceCallouts[key] ~= false;
    end

    return config[key];
end

local function SetArenaImportantAuraVoiceOption(info, val)
    local config = SweepyBoop.db.profile.arenaFrames;
    local key = info[#info];
    local callout = addon.ARENA_IMPORTANT_AURA_VOICE_CALLOUT_BY_ID[key];
    if callout then
        config.arenaImportantAuraVoiceCallouts[key] = val;
        if val then
            SweepyBoop:PreviewArenaImportantAuraVoiceCallout(callout);
        end
    else
        config[key] = val;
    end
    config.lastModified = GetTime();
    SweepyBoop:RefreshArenaImportantAuraVoiceAnnouncements();
end

local function SetAllArenaImportantAuraVoiceCallouts(enabled)
    local config = SweepyBoop.db.profile.arenaFrames;
    for _, callout in ipairs(addon.ARENA_IMPORTANT_AURA_VOICE_CALLOUTS) do
        config.arenaImportantAuraVoiceCallouts[callout.id] = enabled;
    end
    config.lastModified = GetTime();
    SweepyBoop:RefreshArenaImportantAuraVoiceAnnouncements();
end

local function ResetArenaImportantAuraVoiceDefaults()
    local config = SweepyBoop.db.profile.arenaFrames;
    config.arenaImportantAuraVoicePack = "alliance";
    addon.FillArenaImportantAuraVoiceCalloutDefaults(config, true);
    config.lastModified = GetTime();
    SweepyBoop:RefreshArenaImportantAuraVoiceAnnouncements();
end

local function AppendArenaImportantAuraVoiceCalloutOption(classGroup, callout, order)
    local spellID = callout.iconSpellID;
    local spellName = C_Spell.GetSpellName(spellID) or callout.displayText;
    local spellIDText = table.concat(callout.spellIDs, ", ");
    local spell = Spell:CreateFromSpellID(spellID);
    spell:ContinueOnSpellLoad(function()
        addon.SPELL_DESCRIPTION[spellID] = spell:GetSpellDescription();
    end)

    classGroup.args[callout.id] = {
        order = order,
        type = "toggle",
        width = "full",
        name = addon.FORMAT_TEXTURE(addon.GetSpellTexture(spellID)) .. " " .. spellName,
        desc = function()
            local description = addon.SPELL_DESCRIPTION[spellID] or "";
            local auraSpellIDs = string.format(addon.L["Aura spell IDs: %s"], spellIDText);
            return description .. "\n\n|" .. yellowColor .. auraSpellIDs .. "|r";
        end,
    };
end

function SweepyBoop:TestArena()
    if IsInInstance() then
        addon.PRINT(addon.L["Test mode can only be used outside instances"]);
        return;
    end

    if GladiusEx then
        local frame = _G["GladiusExButtonFramearena1"];
        if ( not frame ) or ( not frame:IsShown() ) then
            GladiusEx:SetTesting(3);
        end
    elseif Gladius then
        local frame = _G["GladiusButtonFramearena1"];
        if ( not frame ) or ( not frame:IsShown() ) then
            if SlashCmdList["GLADIUS"] then
                SlashCmdList["GLADIUS"]("test 3")
            end
        end
    elseif sArena then
        local frame = _G["sArenaEnemyFrame1"];
        if ( not frame ) or ( not frame:IsShown() ) then
            sArena:Test();
        end
    elseif ArenaLiveUnitFrames then
        local frame = _G["ALUF_ArenaEnemyFramesArenaEnemyFrame1"];
        if ( not frame ) or ( not frame:IsVisible() ) then -- gets hidden via parent, IsShown doesn't account for that
            ArenaLiveUnitFrames:Test();
        end
    elseif SlashCmdList.GLADDY then
        local frame = _G["GladdyButtonFrame1"];
        if ( not frame ) or ( not frame:IsVisible() ) then
            SlashCmdList["GLADDY"]("test3");
        end
    else
        -- Use Blizzard arena frames
        if ( not CompactArenaFrame:IsShown() ) then
            CompactArenaFrame:Show();
            for i = 1, addon.MAX_ARENA_SIZE do
                _G["CompactArenaFrameMember" .. i]:Show();
            end
        end
    end

    self:TestArenaCooldownTracker();
end

function SweepyBoop:TestArenaStandalone()
    if IsInInstance() then
        addon.PRINT(addon.L["Test mode can only be used outside instances"]);
        return;
    end

    self:TestArenaStandaloneBars();
end

addon.SetupAllSpells = function (profile, spellList)
    for spellID, spellEntry in pairs(spellList) do
        -- By default only check burst and defensives
        if spellEntry.default then
            profile[tostring(spellID)] = true;
        else
            profile[tostring(spellID)] = false;
        end
    end
end

addon.UncheckAllSpells = function (profile, spellList)
    for spellID, spellEntry in pairs(spellList) do
        profile[tostring(spellID)] = false;
    end
end

addon.SetupInterrupts = function (profile, spellList)
    for spellID, spellEntry in pairs(spellList) do
        local category = spellEntry.category;
        -- By default only check interrupts
        if ( category == addon.SPELLCATEGORY.INTERRUPT ) or ( spellID == 78675 ) or ( spellID == 34490 ) then
            profile[tostring(spellID)] = true;
        else
            profile[tostring(spellID)] = false;
        end
    end
end

addon.GetMainlineArenaFrameOptions = function(order)
    local optionGroup = {
        order = order,
        type = "group",
        childGroups = "tab",
        name = "Arena frames",
        handler = SweepyBoop,
        get = function(info) return SweepyBoop.db.profile.arenaFrames[info[#info]] end,
        set = function(info, val)
            SetArenaFrameOptionAndRefreshOffensiveIconPreview(info, val);
        end,
        args = {
            offensiveIcons = {
                order = 1,
                type = "group",
                name = "Important buff alerts",
                args = {
                    arenaFramesHeader = {
                        order = 1,
                        type = "header",
                        name = "Arena frames",
                    },
                    preview = {
                        order = 2,
                        type = "description",
                        width = "full",
                        name = "Preview",
                        dialogControl = "ArenaOffensiveIconPreview-SweepyBoop",
                    },
                    arenaOffensiveIconsEnabled = {
                        order = 3,
                        type = "toggle",
                        width = "full",
                        name = addon.FORMAT_TEXTURE(addon.GetSpellTexture(190319)) .. " Show important buff icons on Blizzard arena frames",
                        desc = function()
                            return addon.L["Shows one active enemy buff that Blizzard classifies as important inside the left side of each built-in Blizzard arena frame. Blizzard decides which important buff takes priority."] .. "\n\n" .. addon.L["These icons attach to the left side inside Blizzard arena frames only. They hide if Blizzard arena frames are hidden by another arena-frame addon."];
                        end,
                        set = SetArenaFrameOptionAndRefreshOffensiveIconPreview,
                    },
                    arenaOffensiveIconSize = {
                        order = 4,
                        type = "range",
                        width = 0.8,
                        min = 24,
                        max = 96,
                        step = 1,
                        name = "Icon size",
                        set = SetArenaFrameOptionAndRefreshOffensiveIconPreview,
                        hidden = function()
                            return ( not SweepyBoop.db.profile.arenaFrames.arenaOffensiveIconsEnabled );
                        end,
                    },
                    arenaOffensiveIconOffsetX = {
                        order = 5,
                        type = "range",
                        width = 0.8,
                        min = -200,
                        max = 200,
                        step = 1,
                        name = "X offset",
                        set = SetArenaFrameOptionAndRefreshOffensiveIconPreview,
                        hidden = function()
                            return ( not SweepyBoop.db.profile.arenaFrames.arenaOffensiveIconsEnabled );
                        end,
                    },
                    arenaOffensiveIconOffsetY = {
                        order = 6,
                        type = "range",
                        width = 0.8,
                        min = -150,
                        max = 150,
                        step = 1,
                        name = "Y offset",
                        set = SetArenaFrameOptionAndRefreshOffensiveIconPreview,
                        hidden = function()
                            return ( not SweepyBoop.db.profile.arenaFrames.arenaOffensiveIconsEnabled );
                        end,
                    },
                    standaloneHeader = {
                        order = 10,
                        type = "header",
                        name = "Standalone",
                    },
                    arenaStandaloneOffensiveIconsEnabled = {
                        order = 11,
                        type = "toggle",
                        width = "relative",
                        relWidth = 0.22,
                        name = "Enabled",
                        desc = "Shows up to the configured number of important buffs for each arena opponent in three fixed enemy groups.",
                        set = SetArenaFrameOption,
                    },
                    testStandalone = {
                        order = 11.2,
                        type = "execute",
                        width = "relative",
                        relWidth = 0.25,
                        name = "Test",
                        func = "TestArenaStandaloneOffensiveIcons",
                    },
                    hideStandaloneTest = {
                        order = 11.3,
                        type = "execute",
                        width = "relative",
                        relWidth = 0.25,
                        name = "Hide",
                        func = "HideTestArenaStandaloneOffensiveIcons",
                    },
                    arenaStandaloneOffensiveIconMaxIcons = {
                        order = 12.2,
                        type = "range",
                        width = "relative",
                        relWidth = 0.24,
                        min = 1,
                        max = 6,
                        step = 1,
                        name = "Max icons / enemy",
                        desc = "Maximum number of important buff icons to show for each arena opponent.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconColumns = {
                        order = 12.3,
                        type = "range",
                        width = "relative",
                        relWidth = 0.24,
                        min = 1,
                        max = 6,
                        step = 1,
                        name = "Columns",
                        desc = "Maximum icons per row within each enemy group. Values above Max icons per enemy have no additional effect.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconGrowDirection = {
                        order = 12,
                        type = "select",
                        width = "relative",
                        relWidth = 0.27,
                        name = "Grow direction",
                        desc = "Direction icons grow within each enemy group.",
                        values = {
                            [addon.STANDALONE_GROW_DIRECTION.CENTER] = "Center",
                            [addon.STANDALONE_GROW_DIRECTION.LEFT] = "Left",
                            [addon.STANDALONE_GROW_DIRECTION.RIGHT] = "Right",
                        },
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconGrowUpward = {
                        order = 12.1,
                        type = "toggle",
                        width = "relative",
                        relWidth = 0.24,
                        name = "Grow upward",
                        desc = "Wrap additional rows upward instead of downward within each enemy group.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconShowArenaNumber = {
                        order = 13,
                        type = "toggle",
                        width = "relative",
                        relWidth = 0.33,
                        name = "Show arena number",
                        desc = "Show the arena enemy number in the group label.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconShowName = {
                        order = 13.2,
                        type = "toggle",
                        width = "relative",
                        relWidth = 0.33,
                        name = "Show name",
                        desc = "Show the arena enemy name in the group label.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconShowSpec = {
                        order = 13.1,
                        type = "toggle",
                        width = "relative",
                        relWidth = 0.33,
                        name = "Show spec",
                        desc = "Show the arena enemy specialization in the group label.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconBorderStyle = {
                        order = 11.1,
                        type = "select",
                        width = "relative",
                        relWidth = 0.25,
                        name = "Border style",
                        values = {
                            [addon.BIG_DEBUFFS_ICON_STYLE_ID.DEBUFF_BORDER] = "Plain",
                            [addon.BIG_DEBUFFS_ICON_STYLE_ID.HIGHLIGHT] = "Highlight",
                        },
                        sorting = {
                            addon.BIG_DEBUFFS_ICON_STYLE_ID.DEBUFF_BORDER,
                            addon.BIG_DEBUFFS_ICON_STYLE_ID.HIGHLIGHT,
                        },
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconSize = {
                        order = 14,
                        type = "range",
                        width = "relative",
                        relWidth = 0.33,
                        min = 16,
                        max = 100,
                        step = 1,
                        name = "Icon size",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconPadding = {
                        order = 14.1,
                        type = "range",
                        width = "relative",
                        relWidth = 0.33,
                        min = 0,
                        max = 10,
                        step = 1,
                        name = "Icon spacing",
                        desc = "Space between icons within each enemy group.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconGroupSpacing = {
                        order = 14.2,
                        type = "range",
                        width = "relative",
                        relWidth = 0.33,
                        min = 0,
                        max = 100,
                        step = 1,
                        name = "Group spacing",
                        desc = "Space between arena enemy groups.",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconOffsetX = {
                        order = 15,
                        type = "range",
                        width = "relative",
                        relWidth = 0.45,
                        min = -2500,
                        max = 2500,
                        bigStep = 5,
                        name = "X offset",
                        set = SetArenaFrameOption,
                    },
                    arenaStandaloneOffensiveIconOffsetY = {
                        order = 15.1,
                        type = "range",
                        width = "relative",
                        relWidth = 0.45,
                        min = -1500,
                        max = 1500,
                        bigStep = 3,
                        name = "Y offset",
                        set = SetArenaFrameOption,
                    },
                },
            },
            drFixed = {
                order = 3,
                type = "group",
                childGroups = "tab",
                name = addon.L["Diminishing returns"],
                args = {
                    arenaFrames = addon.GetArenaDRFixedOptions(),
                    nameplates = addon.GetNameplateDROptions(),
                },
            },
            voiceAnnouncements = {
                order = 2,
                type = "group",
                name = "Voice announcements",
                get = GetArenaImportantAuraVoiceOption,
                set = SetArenaImportantAuraVoiceOption,
                args = {
                    description = {
                        order = 1,
                        type = "description",
                        width = "full",
                        name = "Announce curated important arena auras over the Master channel. Changes made during combat apply after combat.",
                    },
                    arenaImportantAuraVoiceEnabled = {
                        order = 2,
                        type = "toggle",
                        width = 0.75,
                        name = addon.FORMAT_ATLAS("chatframe-button-icon-voicechat") .. " Enabled",
                    },
                    arenaImportantAuraVoicePack = {
                        order = 2.1,
                        type = "select",
                        width = 1.1,
                        name = "Voice",
                        itemControl = voiceItemType,
                        values = {
                            alliance = addon.ARENA_IMPORTANT_AURA_VOICE_PACKS.alliance.displayName,
                            horde = addon.ARENA_IMPORTANT_AURA_VOICE_PACKS.horde.displayName,
                        },
                        sorting = { "alliance", "horde" },
                        disabled = function()
                            return not SweepyBoop.db.profile.arenaFrames.arenaImportantAuraVoiceEnabled;
                        end,
                    },
                    controlRowBreak = {
                        order = 2.2,
                        type = "header",
                        name = "",
                    },
                    selectAll = {
                        order = 3,
                        type = "execute",
                        width = "relative",
                        relWidth = 0.25,
                        name = "Select all",
                        func = function()
                            SetAllArenaImportantAuraVoiceCallouts(true);
                        end,
                        disabled = function()
                            return not SweepyBoop.db.profile.arenaFrames.arenaImportantAuraVoiceEnabled;
                        end,
                    },
                    clearAll = {
                        order = 3.1,
                        type = "execute",
                        width = "relative",
                        relWidth = 0.25,
                        name = "Clear all",
                        func = function()
                            SetAllArenaImportantAuraVoiceCallouts(false);
                        end,
                        disabled = function()
                            return not SweepyBoop.db.profile.arenaFrames.arenaImportantAuraVoiceEnabled;
                        end,
                    },
                    resetDefaults = {
                        order = 3.2,
                        type = "execute",
                        width = "relative",
                        relWidth = 0.35,
                        name = "Reset to defaults",
                        func = ResetArenaImportantAuraVoiceDefaults,
                        disabled = function()
                            return not SweepyBoop.db.profile.arenaFrames.arenaImportantAuraVoiceEnabled;
                        end,
                    },
                    calloutsHeader = {
                        order = 10,
                        type = "header",
                        name = "Callouts",
                    },
                },
            },
        },
    };

    local classInfoByFile = {};
    local classOrder = {};
    for index, classID in ipairs(addon.CLASSORDER) do
        local classInfo = C_CreatureInfo.GetClassInfo(classID);
        if classInfo then
            classInfoByFile[classInfo.classFile] = classInfo;
            classOrder[classInfo.classFile] = index;
        end
    end

    local calloutOrderByClass = {};
    for _, callout in ipairs(addon.ARENA_IMPORTANT_AURA_VOICE_CALLOUTS) do
        local classInfo = classInfoByFile[callout.classFile];
        if classInfo then
            local groupKey = "voice" .. callout.classFile;
            local classGroup = optionGroup.args.voiceAnnouncements.args[groupKey];
            if not classGroup then
                classGroup = {
                    order = 20 + (classOrder[callout.classFile] or 100),
                    type = "group",
                    inline = true,
                    icon = addon.ICON_ID_CLASSES,
                    iconCoords = CLASS_ICON_TCOORDS[callout.classFile],
                    name = classInfo.className,
                    disabled = function()
                        return not SweepyBoop.db.profile.arenaFrames.arenaImportantAuraVoiceEnabled;
                    end,
                    args = {},
                };
                optionGroup.args.voiceAnnouncements.args[groupKey] = classGroup;
                calloutOrderByClass[callout.classFile] = 1;
            end

            AppendArenaImportantAuraVoiceCalloutOption(
                classGroup,
                callout,
                calloutOrderByClass[callout.classFile]
            );
            calloutOrderByClass[callout.classFile] = calloutOrderByClass[callout.classFile] + 1;
        end
    end

    return addon.LocalizeOptions(optionGroup);
end

addon.GetArenaFrameOptions = function(order)
    addon.importDialogs = addon.importDialogs or {};
    addon.importDialogs["arenaFrames"] = addon.CreateImportDialog("arenaFrames");
    addon.exportDialog = addon.exportDialog or addon.CreateExportDialog(); -- One shared dialog for exporting

    local optionGroup = {
        order = order,
        type = "group",
        childGroups = "tab",
        name = "Arena cooldowns",
        handler = SweepyBoop, -- for running SweepyBoop:TestArena()
        get = function(info) return SweepyBoop.db.profile.arenaFrames[info[#info]] end,
        set = function(info, val)
            SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
            SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
        end,
        args = {
            import = {
                order = 1,
                type = "execute",
                width = 0.75,
                name = "Import",
                desc = "Import a profile from an export string",
                func = function()
                    SweepyBoop:ShowImport("arenaFrames");
                end,
            },

            export = {
                order = 2,
                type = "execute",
                width = 0.75,
                name = "Export",
                desc = "Export your profile to a string",
                func = function()
                    SweepyBoop:ShowExport();
                end,
            },

            arenaFrameBars = {
                order = 3,
                type = "group",
                childGroups = "tab",
                name = "Arena frames",
                disabled = function ()
                    return ( not addon.ARENA_FRAME_BARS_SUPPORTED() );
                end,
                args = {
                    testmode = {
                        order = 1,
                        type = "execute",
                        name = "Test",
                        func = "TestArena",
                        width = "half",
                    },
                    hidetest = {
                        order = 2,
                        type = "execute",
                        name = "Hide",
                        func = "HideTestArenaCooldownTracker",
                        width = "half",
                    },

                    tooltipTestIcons = {
                        order = 3,
                        type = "description",
                        fontSize = "medium",
                        width = "full",
                        name = addon.EXCLAMATION .. " Test icons showing arena 1 only, arena 2 & 3 will be automatically set up",
                    },

                    general = {
                        order = 5,
                        type = "group",
                        childGroups = "tab",
                        name = "Settings",
                        args = {
                            arenaCooldownTrackerEnabled = {
                                order = 6,
                                width = 1,
                                type = "toggle",
                                name = addon.FORMAT_TEXTURE(addon.ICON_PATH("Spell_holy_powerinfusion")) .. " Enable Primary bar",
                            },
                            arenaCooldownSecondaryBar = {
                                order = 7,
                                width = 1.5,
                                type = "toggle",
                                name = addon.FORMAT_TEXTURE(addon.ICON_PATH("Spell_holy_painsupression")) .. " Enable secondary bar",
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownTrackerEnabled );
                                end
                            },

                            breaker1 = {
                                order = 8,
                                type = "description",
                                name = "",
                            },

                            hideBorder = {
                                order = 9,
                                type = "toggle",
                                name = "Hide border",
                            },

                            hideCountDownNumbers = {
                                order = 10,
                                type = "toggle",
                                width = 1.25,
                                name = "Hide countdown numbers",
                                desc = "Hide countdown numbers but show a more visible swiping edge",
                            },

                            breaker2 = {
                                order = 11,
                                type = "description",
                                name = "",
                            },

                            showUnusedIcons = {
                                order = 12,
                                type = "toggle",
                                width = 1,
                                name = "Show off-CD icons",
                                desc = "Show icons for abilities that are not on cooldown\nAbilities that are not baseline will only show after they are detected",
                            },

                            unusedIconAlpha = {
                                order = 13,
                                type = "range",
                                width = 0.8,
                                isPercent = true,
                                min = 0.25,
                                max = 1,
                                step = 0.05,
                                name = "Off-cooldown alpha",
                                hidden = function ()
                                    return ( not SweepyBoop.db.profile.arenaFrames.showUnusedIcons );
                                end
                            },

                            usedIconAlpha = {
                                order = 14,
                                type = "range",
                                width = 0.8,
                                isPercent = true,
                                min = 0.25,
                                max = 1,
                                step = 0.05,
                                name = "On-cooldown alpha",
                                hidden = function ()
                                    return ( not SweepyBoop.db.profile.arenaFrames.showUnusedIcons );
                                end
                            },

                            breaker3 = {
                                order = 15,
                                type = "description",
                                name = "",
                            },

                            breaker4 = {
                                order = 17,
                                type = "description",
                                name = "",
                            },

                            headerPosition = {
                                order = 18,
                                type = "header",
                                name = "Primary bar",
                            },

                            arenaCooldownTrackerGlow = {
                                order = 19,
                                type = "toggle",
                                width = 0.5,
                                name = "Glow",
                                desc = "Glow icons when active for offensive abilities",
                            },

                            arenaCooldownTrackerIconSize = {
                                order = 20,
                                type = "range",
                                width = 0.75,
                                min = 16,
                                max = 100,
                                step = 1,
                                name = "Icon size",
                            },

                            arenaCooldownTrackerIconPadding = {
                                order = 21,
                                type = "range",
                                width = 0.75,
                                min = 0,
                                max = 10,
                                step = 1,
                                name = "Padding",
                                desc = "Space between icons",
                                set = function (info, val)
                                    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
                                    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                    SweepyBoop:RepositionArenaCooldownTracker(true);
                                end
                            },

                            breaker5 = {
                                order = 22,
                                type = "description",
                                name = "",
                            },

                            arenaCooldownGrowDirection = {
                                order = 23,
                                type = "select",
                                width = 0.75,
                                name = "Grow direction",
                                values = {
                                    [addon.ARENA_COOLDOWN_GROW_DIRECTION.RIGHT] = "Right",
                                    [addon.ARENA_COOLDOWN_GROW_DIRECTION.LEFT] = "Left",
                                },
                            },

                            arenaCooldownOffsetX = {
                                order = 24,
                                type = "range",
                                min = -300,
                                max = 300,
                                bigStep = 3,
                                name = "X offset",
                                desc = "Horizontal offset of the arena cooldown icon group relative to the right edge of the arena frame",
                                set = function (info, val)
                                    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
                                    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                    SweepyBoop:RepositionArenaCooldownTracker();
                                end
                            },
                            arenaCooldownOffsetY = {
                                order = 25,
                                type = "range",
                                width = 0.8,
                                min = -150,
                                max = 150,
                                bigStep = 1.5,
                                name = "Y offset",
                                desc = "Vertical offset of the arena cooldown icon group relative to the right edge of the arena frame",
                                set = function (info, val)
                                    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
                                    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                    SweepyBoop:RepositionArenaCooldownTracker();
                                end
                            },

                            headerPosition2 = {
                                order = 26,
                                type = "header",
                                name = "Secondary bar",
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },

                            arenaCooldownTrackerGlowSecondary = {
                                order = 27,
                                type = "toggle",
                                width = 0.5,
                                name = "Glow",
                                desc = "Glow icons when active for offensive abilities",
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },

                            arenaCooldownTrackerIconSizeSecondary = {
                                order = 28,
                                type = "range",
                                width = 0.75,
                                min = 16,
                                max = 100,
                                step = 1,
                                name = "Icon size",
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },

                            arenaCooldownTrackerIconPaddingSecondary = {
                                order = 29,
                                type = "range",
                                width = 0.75,
                                min = 0,
                                max = 10,
                                step = 1,
                                name = "Padding",
                                desc = "Space between icons",
                                set = function (info, val)
                                    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
                                    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                    SweepyBoop:RepositionArenaCooldownTracker(true);
                                end,
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },

                            breaker6 = {
                                order = 30,
                                type = "description",
                                name = "",
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },

                            arenaCooldownGrowDirectionSecondary = {
                                order = 31,
                                type = "select",
                                width = 0.75,
                                name = "Grow direction",
                                values = {
                                    [addon.ARENA_COOLDOWN_GROW_DIRECTION.RIGHT] = "Right",
                                    --[addon.ARENA_COOLDOWN_GROW_DIRECTION.RIGHT_UP] = "Right up",
                                    [addon.ARENA_COOLDOWN_GROW_DIRECTION.LEFT] = "Left",
                                    --[addon.ARENA_COOLDOWN_GROW_DIRECTION.LEFT_UP] = "Left up",
                                },
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },

                            arenaCooldownOffsetXSecondary = {
                                order = 32,
                                type = "range",
                                min = -300,
                                max = 300,
                                bigStep = 3,
                                name = "X offset",
                                desc = "Horizontal offset of the arena cooldown defensive group relative to the right edge of the arena frame",
                                set = function (info, val)
                                    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
                                    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                    SweepyBoop:RepositionArenaCooldownTracker();
                                end,
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },
                            arenaCooldownOffsetYSecondary = {
                                order = 33,
                                type = "range",
                                width = 0.8,
                                min = -150,
                                max = 150,
                                bigStep = 1.5,
                                name = "Y offset",
                                desc = "Vertical offset of the arena cooldown defensive group relative to the right edge of the arena frame",
                                set = function (info, val)
                                    SweepyBoop.db.profile.arenaFrames[info[#info]] = val;
                                    SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                    SweepyBoop:RepositionArenaCooldownTracker();
                                end,
                                hidden = function()
                                    return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                                end
                            },
                        },
                    },

                    spellCatPriority = {
                        order = 6,
                        type = "group",
                        name = "Priority",
                        args = {}, -- Fill this programatically later
                    },

                    spellList = {
                        order = 7,
                        type = "group",
                        name = "Primary bar spells",
                        desc = "Select which abilities to track cooldown inside arenas",
                        get = function(info) return SweepyBoop.db.profile.arenaFrames.spellList[info[#info]] end,
                        set = function(info, val) SweepyBoop.db.profile.arenaFrames.spellList[info[#info]] = val end,
                        args = {
                            restoreDefaults = {
                                order = 1,
                                type = "execute",
                                name = "Restore default",
                                func = function ()
                                    addon.SetupAllSpells(SweepyBoop.db.profile.arenaFrames.spellList, addon.SpellData);
                                end
                            },

                            uncheckAll = {
                                order = 2,
                                type = "execute",
                                name = "Uncheck all",
                                func = function ()
                                    addon.UncheckAllSpells(SweepyBoop.db.profile.arenaFrames.spellList, addon.SpellData);
                                end
                            },
                        },
                    },

                    spellList2 = {
                        order = 8,
                        type = "group",
                        name = "Secondary bar spells",
                        desc = "Select which abilities to track cooldown inside arenas",
                        get = function(info) return SweepyBoop.db.profile.arenaFrames.spellList2[info[#info]] end,
                        set = function(info, val) SweepyBoop.db.profile.arenaFrames.spellList2[info[#info]] = val end,
                        args = {
                            restoreDefaults = {
                                order = 1,
                                type = "execute",
                                name = "Restore default",
                                func = function ()
                                    addon.SetupAllSpells(SweepyBoop.db.profile.arenaFrames.spellList2, addon.SpellData);
                                end
                            },

                            unsetAll = {
                                order = 2,
                                type = "execute",
                                name = "Uncheck all",
                                func = function ()
                                    addon.UncheckAllSpells(SweepyBoop.db.profile.arenaFrames.spellList2, addon.SpellData);
                                end
                            },
                        },
                        hidden = function()
                            return ( not SweepyBoop.db.profile.arenaFrames.arenaCooldownSecondaryBar );
                        end
                    }
                },
            },

            standaloneBars = {
                order = 4,
                type = "group",
                childGroups = "tab",
                name = "Standalone bars",
                args = {
                    testmode = {
                        order = 1,
                        type = "execute",
                        name = "Test all",
                        func = "TestArenaStandalone",
                        width = "half",
                    },
                    hidetest = {
                        order = 2,
                        type = "execute",
                        name = "Hide all",
                        func = "HideTestArenaStandaloneBars",
                        width = "half",
                    },
                },
            },

            -- TODO: Tab for shared top player profiles for quicker import
        },
    };

    -- Append options for standalone bars
    for i = 1, 6 do
        local groupName = "Bar " .. i;
        optionGroup.args.standaloneBars.args[groupName] = {
            order = i,
            type = "group",
            childGroups = "tab",
            name = function(info)
                return SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].name;
            end,
            get = function(info)
                return SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName][info[#info]];
            end,
            set = function(info, val)
                SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName][info[#info]] = val;
                SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
            end,
            args = {
                general = {
                    order = 1,
                    type = "group",
                    name = "Settings",
                    args = {
                        name = {
                            order = 1,
                            type = "input",
                            name = "Name",
                        },

                        enabled = {
                            order = 2,
                            type = "toggle",
                            name = "Enabled",
                        },

                        iconSize = {
                            order = 3,
                            type = "range",
                            min = 16,
                            max = 100,
                            step = 1,
                            name = "Icon size",
                        },

                        iconPadding = {
                            order = 4,
                            type = "range",
                            min = 0,
                            max = 10,
                            step = 1,
                            name = "Padding",
                            set = function(info, val)
                                SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName][info[#info]] = val;
                                SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                SweepyBoop:RepositionArenaStandaloneBar(groupName, true);
                            end
                        },

                        breaker1 = {
                            order = 5,
                            type = "description",
                            name = "",
                        },

                        growDirection = {
                            order = 6,
                            type = "select",
                            width = 0.75,
                            name = "Grow direction",
                            values = {
                                [addon.STANDALONE_GROW_DIRECTION.CENTER] = "Center",
                                [addon.STANDALONE_GROW_DIRECTION.LEFT] = "Left",
                                [addon.STANDALONE_GROW_DIRECTION.RIGHT] = "Right",
                            },
                        },

                        columns = {
                            order = 7,
                            type = "range",
                            width = 0.75,
                            min = 1,
                            max = 32,
                            step = 1,
                            name = "Columns",
                        },

                        growUpward = {
                            order = 8,
                            type = "toggle",
                            name = "Grow upward",
                        },

                        breaker2 = {
                            order = 9,
                            type = "description",
                            name = "",
                        },

                        offsetX = {
                            order = 10,
                            type = "range",
                            min = -2500,
                            max = 2500,
                            bigStep = 5,
                            name = "X offset",
                            set = function(info, val)
                                SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName][info[#info]] = val;
                                SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                SweepyBoop:RepositionArenaStandaloneBar(groupName);
                            end
                        },

                        offsetY = {
                            order = 11,
                            type = "range",
                            min = -1500,
                            max = 1500,
                            bigStep = 3,
                            name = "Y offset",
                            set = function(info, val)
                                SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName][info[#info]] = val;
                                SweepyBoop.db.profile.arenaFrames.lastModified = GetTime();
                                SweepyBoop:RepositionArenaStandaloneBar(groupName);
                            end
                        },

                        breaker3 = {
                            order = 12,
                            type = "description",
                            name = "",
                        },

                        glow = {
                            order = 13,
                            type = "toggle",
                            width = 0.5,
                            name = "Glow",
                            desc = "Glow icons when active for offensive abilities",
                        },

                        showName = {
                            order = 14,
                            type = "toggle",
                            width = 0.75,
                            name = "Show name",
                        },

                        classColorName = {
                            order = 15,
                            type = "toggle",
                            width = 1,
                            name = "Class-colored name",
                            hidden = function()
                                return ( not SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].showName );
                            end
                        },

                        breaker4 = {
                            order = 16,
                            type = "description",
                            name = "",
                        },

                        hideBorder = {
                            order = 17,
                            type = "toggle",
                            width = 0.75,
                            name = "Hide border",
                        },

                        showTargetHighlight = {
                            order = 18,
                            type = "toggle",
                            width = 0.75,
                            name = "Highlight target",
                        },

                        breaker5 = {
                            order = 19,
                            type = "description",
                            name = "",
                        },

                        showUnusedIcons = {
                            order = 20,
                            type = "toggle",
                            name = "Show off-CD icons",
                            width = 0.9,
                            desc = "Show icons for abilities that are not on cooldown\nAbilities that are not baseline will only show after they are detected",
                        },

                        unusedIconAlpha = {
                            order = 21,
                            type = "range",
                            width = 0.8,
                            isPercent = true,
                            min = 0.25,
                            max = 1,
                            step = 0.05,
                            name = "Off-cooldown alpha",
                            hidden = function()
                                return ( not SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].showUnusedIcons );
                            end
                        },

                        usedIconAlpha = {
                            order = 22,
                            type = "range",
                            width = 0.8,
                            isPercent = true,
                            min = 0.25,
                            max = 1,
                            step = 0.05,
                            name = "On-cooldown alpha",
                            hidden = function()
                                return ( not SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].showUnusedIcons );
                            end
                        },
                    },
                },

                spellList = {
                    order = 2,
                    type = "group",
                    name = "Spells",
                    get = function(info) return SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].spellList[info[#info]] end,
                    set = function(info, val) SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].spellList[info[#info]] = val end,
                    args = {
                        restoreDefaults = {
                            order = 1,
                            type = "execute",
                            name = "Restore default",
                            func = function ()
                                addon.SetupInterrupts(SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].spellList, addon.SpellData);
                            end
                        },

                        uncheckAll = {
                            order = 2,
                            type = "execute",
                            name = "Uncheck all",
                            func = function ()
                                addon.UncheckAllSpells(SweepyBoop.db.profile.arenaFrames.standaloneBars[groupName].spellList, addon.SpellData);
                            end
                        },
                    },
                },
            },
        };
    end

    local indexInClassGroup = {};
    local groupIndex = 3;
    -- Ensure one group for each class, in order
    for _, classID in ipairs(addon.CLASSORDER) do
        local classInfo = C_CreatureInfo.GetClassInfo(classID);
        if classInfo then
            optionGroup.args.arenaFrameBars.args.spellList.args[classInfo.classFile] = {
                order = groupIndex,
                type = "group",
                icon = addon.ICON_ID_CLASSES,
                iconCoords = CLASS_ICON_TCOORDS[classInfo.classFile],
                name = classInfo.className,
                args = {},
            };
            optionGroup.args.arenaFrameBars.args.spellList2.args[classInfo.classFile] = {
                order = groupIndex,
                type = "group",
                icon = addon.ICON_ID_CLASSES,
                iconCoords = CLASS_ICON_TCOORDS[classInfo.classFile],
                name = classInfo.className,
                args = {},
            };
            for i = 1, 6 do
                local groupName = "Bar " .. i;
                optionGroup.args.standaloneBars.args[groupName].args.spellList.args[classInfo.classFile] = {
                    order = groupIndex,
                    type = "group",
                    icon = addon.ICON_ID_CLASSES,
                    iconCoords = CLASS_ICON_TCOORDS[classInfo.classFile],
                    name = classInfo.className,
                    args = {},
                };
            end

            indexInClassGroup[classInfo.classFile] = 1;
            groupIndex = groupIndex + 1;
        end
    end
    local function AppendSpellOptions(group, spellList)
        for spellID, spellInfo in pairs(spellList) do
            if ( not spellInfo.parent ) then
                local classFile = spellInfo.class;
                local classGroup = group.args[classFile];
                local icon, name = addon.GetSpellTexture(spellID), C_Spell.GetSpellName(spellID);
                -- https://warcraft.wiki.gg/wiki/SpellMixin
                local spell = Spell:CreateFromSpellID(spellID);
                spell:ContinueOnSpellLoad(function()
                    addon.SPELL_DESCRIPTION[spellID] = spell:GetSpellDescription();
                end)
                classGroup.args[tostring(spellID)] = {
                    order = indexInClassGroup[classFile],
                    type = "toggle",
                    width = "full", -- otherwise the icon might look strange vertically
                    name = addon.FORMAT_TEXTURE(icon) .. " " .. name,
                    desc = function ()
                        local description = addon.SPELL_DESCRIPTION[spellID] or "";
                        local cooldown;
                        if ( type(spellInfo.cooldown) == "number" ) then
                            cooldown = spellInfo.cooldown;
                        else
                            cooldown = spellInfo.cooldown.default;
                        end
local additionalInfo = "\n\n|" .. yellowColor .. addon.L["Cooldown"] .. "|r " .. SecondsToTime(cooldown) ..
                                "\n\n|" .. yellowColor .. addon.L["Spell ID"] .. "|r " .. spellID ..
                                "\n\n|" .. yellowColor .. addon.L["Category"] .. "|r " .. addon.SPELLCATEGORY_NAME[spellInfo.category];
                        return description .. additionalInfo;
                    end
                };

                indexInClassGroup[classFile] = indexInClassGroup[classFile] + 1;
            end
        end
    end

    local function AppendSpellCategoryPriority(group)
        for i = 1, 12 do -- Can we not hard-code this
            group[tostring(i)] = {
                order = i,
                type = "range",
                name = addon.SPELLCATEGORY_NAME[i],
                min = 1,
                max = 100,
                step = 1,
                get = function(info)
                    return SweepyBoop.db.profile.arenaFrames.spellCatPriority[tostring(i)];
                end,
                set = function(info, val)
                    SweepyBoop.db.profile.arenaFrames.spellCatPriority[tostring(i)] = val;
                end,
            }
        end

        local otherCategory = addon.SPELLCATEGORY.OTHERS;
        group[tostring(otherCategory)] = {
            order = otherCategory,
            type = "range",
            name = addon.SPELLCATEGORY_NAME[otherCategory],
            min = 1,
            max = 100,
            step = 1,
            get = function(info)
                return SweepyBoop.db.profile.arenaFrames.spellCatPriority[tostring(otherCategory)];
            end,
            set = function(info, val)
                SweepyBoop.db.profile.arenaFrames.spellCatPriority[tostring(otherCategory)] = val;
            end,
        }
    end

    AppendSpellOptions(optionGroup.args.arenaFrameBars.args.spellList, addon.SpellData);
    AppendSpellOptions(optionGroup.args.arenaFrameBars.args.spellList2, addon.SpellData);
    AppendSpellCategoryPriority(optionGroup.args.arenaFrameBars.args.spellCatPriority.args);

    for i = 1, 6 do
        local groupName = "Bar " .. i;
        AppendSpellOptions(optionGroup.args.standaloneBars.args[groupName].args.spellList, addon.SpellData);
    end

    return addon.LocalizeOptions(optionGroup);
end
