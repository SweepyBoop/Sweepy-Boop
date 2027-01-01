local addonName, addon = ...;

local blizzardBuffCVar = "raidFramesDisplayBuffs";

local function RefreshOptions()
    LibStub("AceConfigRegistry-3.0"):NotifyChange(addonName);
end

local function GetBlizzardBuffsHidden()
    return tostring(GetCVar(blizzardBuffCVar)) == "0";
end

local function SetBlizzardBuffsHidden(hidden)
    local desired = hidden and "0" or "1";
    local callSucceeded, setSucceeded = pcall(SetCVar, blizzardBuffCVar, desired);
    if ( not callSucceeded )
            or ( setSucceeded == false )
            or ( tostring(GetCVar(blizzardBuffCVar)) ~= desired ) then
        print(
            addon.addonTitle
                .. ": "
                .. format(
                    addon.L["Could not change %s."],
                    blizzardBuffCVar
                )
        );
    end
    RefreshOptions();
end

local cvarEventFrame = CreateFrame("Frame");
cvarEventFrame:RegisterEvent("CVAR_UPDATE");
cvarEventFrame:SetScript("OnEvent", function(_, _, cvarName)
    if cvarName
            and ( string.lower(cvarName) == string.lower(blizzardBuffCVar) ) then
        RefreshOptions();
    end
end);

-- Inline a spell's in-game icon for tooltips (empty string if the texture isn't available yet).
local function SpellIcon(spellId)
    local icon = addon.GetSpellTexture(spellId);
    return icon and addon.FORMAT_TEXTURE(icon) or "";
end

local function SetRaidFrameOptionAndRefresh(info, val, refreshFunc)
    local raidFrames = SweepyBoop.db.profile.raidFrames;
    raidFrames[info[#info]] = val;
    raidFrames.lastModified = GetTime();
    refreshFunc();
end

local function DebuffIconOptionsDisabled()
    return not SweepyBoop.db.profile.raidFrames.raidFrameDebuffIconsEnabled;
end

local function DebuffIconCountdownOptionsDisabled()
    local config = SweepyBoop.db.profile.raidFrames;
    return ( not config.raidFrameDebuffIconsEnabled )
        or config.raidFrameDebuffIconShowCountdown == false;
end

local function HealerBuffHelperLayoutDisabled()
    local raidFrames = SweepyBoop.db.profile.raidFrames;
    return ( not raidFrames.druidBuffHelper ) and ( not raidFrames.evokerBuffHelper );
end

local function SetAggroHighlightOptionAndRefresh(info, val)
    SetRaidFrameOptionAndRefresh(info, val, function ()
        SweepyBoop:RefreshRaidFrameAggroHighlight();
        if addon.RefreshRaidFrameAggroPreviewWidgets then
            addon.RefreshRaidFrameAggroPreviewWidgets();
        end
    end);
end

local function RefreshRaidFrameDebuffIconsAndPreview()
    SweepyBoop:RefreshRaidFrameIcons();
    if addon.RefreshRaidFrameDebuffIconPreviewWidgets then
        addon.RefreshRaidFrameDebuffIconPreviewWidgets();
    end
end

local function SetDebuffIconOptionAndRefresh(info, val)
    SetRaidFrameOptionAndRefresh(info, val, RefreshRaidFrameDebuffIconsAndPreview);
end

local function TeammateTrinketOptionsDisabled()
    return not SweepyBoop.db.profile.raidFrames.raidFrameTeammateTrinketEnabled;
end

local function TeammateTrinketCountdownOptionsDisabled()
    local config = SweepyBoop.db.profile.raidFrames;
    return ( not config.raidFrameTeammateTrinketEnabled )
        or config.raidFrameTeammateTrinketShowCountdown == false;
end

local function RefreshRaidFrameTeammateTrinketsAndPreview()
    SweepyBoop:RefreshRaidFrameTeammateTrinkets();
    if addon.RefreshRaidFrameTeammateTrinketPreviewWidgets then
        addon.RefreshRaidFrameTeammateTrinketPreviewWidgets();
    end
end

local function SetTeammateTrinketOptionAndRefresh(info, val)
    SetRaidFrameOptionAndRefresh(info, val, RefreshRaidFrameTeammateTrinketsAndPreview);
end

local debuffIconStyleSorting = {
    addon.BIG_DEBUFFS_ICON_STYLE_ID.DEBUFF_BORDER,
    addon.BIG_DEBUFFS_ICON_STYLE_ID.HIGHLIGHT,
};

local function GetDebuffIconStyleValues()
    return {
        [addon.BIG_DEBUFFS_ICON_STYLE_ID.DEBUFF_BORDER] = addon.L["Plain"],
        [addon.BIG_DEBUFFS_ICON_STYLE_ID.HIGHLIGHT] = addon.L["Highlight"],
    };
end

local aggroHighlightShapeOrder = {
    "Disabled",
    "Star",
    "Circle",
    "Diamond",
    "Triangle",
    "Moon",
    "Square",
    "Cross",
    "Skull",
};

local function BuildAggroHighlightLayoutOptions(args, orderOffset, keyPrefix, sectionName, previewName)
    local function LayoutDisabled()
        return SweepyBoop.db.profile.raidFrames[keyPrefix .. "Shape"] == "Disabled";
    end

    args[keyPrefix .. "Header"] = {
        order = orderOffset,
        type = "header",
        name = sectionName,
    };

    args[keyPrefix .. "Preview"] = {
            order = orderOffset + 1,
            type = "description",
            width = "full",
            name = previewName,
            dialogControl = "RaidFrameAggroPreview-SweepyBoop",
            arg = {
                keyPrefix = keyPrefix,
            },
        };

    args[keyPrefix .. "Shape"] = {
            order = orderOffset + 2,
            width = 0.9,
            type = "select",
            name = "Shape",
            desc = "Shape used for class-colored target indicators.",
            values = {
                Disabled = "Disabled",
                Star = "Star",
                Circle = "Circle",
                Diamond = "Diamond",
                Triangle = "Triangle",
                Moon = "Moon",
                Square = "Square",
                Cross = "Cross",
                Skull = "Skull",
            },
            sorting = aggroHighlightShapeOrder,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "Size"] = {
            order = orderOffset + 3,
            width = 0.65,
            type = "range",
            min = 8,
            max = 32,
            step = 1,
            name = "Size",
            desc = "Indicator size in pixels.",
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "BorderThickness"] = {
            order = orderOffset + 4,
            width = 0.95,
            type = "range",
            min = 1,
            max = 5,
            step = 1,
            name = "Border Thickness",
            desc = "Thickness of the black marker outline.",
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "FirstRowBreak"] = {
            order = orderOffset + 4.5,
            type = "description",
            name = "",
            width = "full",
        };

    args[keyPrefix .. "Anchor"] = {
            order = orderOffset + 5,
            width = 0.9,
            type = "select",
            name = "Anchor",
            desc = "Point on the indicator group used for positioning and first-icon placement.",
            values = {
                TOPLEFT = "TOPLEFT",
                TOP = "TOP",
                TOPRIGHT = "TOPRIGHT",
                LEFT = "LEFT",
                CENTER = "CENTER",
                RIGHT = "RIGHT",
                BOTTOMLEFT = "BOTTOMLEFT",
                BOTTOM = "BOTTOM",
                BOTTOMRIGHT = "BOTTOMRIGHT",
            },
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "RelativePoint"] = {
            order = orderOffset + 6,
            width = 0.9,
            type = "select",
            name = "Relative To",
            desc = "Point on the Blizzard frame that the indicator group attaches to.",
            values = {
                TOPLEFT = "TOPLEFT",
                TOP = "TOP",
                TOPRIGHT = "TOPRIGHT",
                LEFT = "LEFT",
                CENTER = "CENTER",
                RIGHT = "RIGHT",
                BOTTOMLEFT = "BOTTOMLEFT",
                BOTTOM = "BOTTOM",
                BOTTOMRIGHT = "BOTTOMRIGHT",
            },
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "GrowDirection"] = {
            order = orderOffset + 7,
            width = 0.9,
            type = "select",
            name = "Grow Direction",
            desc = "Direction additional target indicators grow from the first indicator. Centered modes place the full indicator group on the configured relative point.",
            values = {
                RIGHT = "RIGHT",
                LEFT = "LEFT",
                UP = "UP",
                DOWN = "DOWN",
                CENTER_HORIZONTAL = "CENTER_HORIZONTAL",
                CENTER_VERTICAL = "CENTER_VERTICAL",
            },
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "SecondRowBreak"] = {
            order = orderOffset + 7.5,
            type = "description",
            name = "",
            width = "full",
        };

    args[keyPrefix .. "Spacing"] = {
            order = orderOffset + 8,
            width = 0.65,
            type = "range",
            min = 0,
            max = 12,
            step = 1,
            name = "Spacing",
            desc = "Spacing between multiple indicators.",
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "OffsetX"] = {
            order = orderOffset + 9,
            width = 0.75,
            type = "range",
            min = -80,
            max = 80,
            step = 1,
            name = "Offset X",
            desc = "Horizontal offset from the selected frame point.",
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };

    args[keyPrefix .. "OffsetY"] = {
            order = orderOffset + 10,
            width = 0.75,
            type = "range",
            min = -80,
            max = 80,
            step = 1,
            name = "Offset Y",
            desc = "Vertical offset from the selected frame point.",
            disabled = LayoutDisabled,
            set = SetAggroHighlightOptionAndRefresh,
        };
end

local function RefreshBuffBars()
    SweepyBoop:RefreshRaidFrameIcons();
    if addon.RefreshRaidBuffPreviews then addon.RefreshRaidBuffPreviews(); end
end

local buffSpellControl = "RaidBuffSpellCheckBox-SweepyBoop";
local AceGUI = LibStub("AceGUI-3.0");

-- AceConfig's tooltipHyperlink shows the native tooltip but can't append the aura ID.
-- SetCustomData runs after AceConfig wires its callbacks, including the usual OnLeave.
local function SetBuffSpellData(self, ids)
    self:SetCallback("OnEnter", function(widget)
        local tooltip = LibStub("AceConfigDialog-3.0").tooltip;
        tooltip:SetOwner(widget.frame, "ANCHOR_TOPRIGHT");
        tooltip:SetSpellByID(ids[1]);
        tooltip:AddLine(" ");
        if #ids > 1 then
            tooltip:AddLine(string.format(addon.L["Aura spell IDs: %s"], table.concat(ids, ", ")), 1, 1, 0);
        else
            tooltip:AddLine("|cFFFFFF00" .. addon.L["Spell ID"] .. "|r " .. ids[1], 1, 1, 1);
        end
        tooltip:Show();
    end);
end

AceGUI:RegisterWidgetType(buffSpellControl, function()
    local widget = AceGUI:Create("CheckBox");
    widget.type = buffSpellControl;
    widget.SetCustomData = SetBuffSpellData;
    return widget;
end, 1);

local function BuildBuffSpellOptions()
    local icons = {
        External = addon.FORMAT_ATLAS("roleicon-tiny-healer", 16),
        Defensive = addon.FORMAT_ATLAS("roleicon-tiny-tank", 16),
        Offensive = addon.FORMAT_ATLAS("roleicon-tiny-dps", 16),
        Others = addon.FORMAT_TEXTURE("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", 16),
    };
    local legend = {};
    for i, category in ipairs(addon.RaidBuffCategories) do
        legend[i] = icons[category.key] .. " " .. addon.LocalizeText(category.name);
    end
    local bar = 1;
    local args = {
        legend = {
            order = 0, type = "description", width = "full", fontSize = "medium",
            name = table.concat(legend, "    "),
        },
        bar = {
            order = 0.5, type = "select", style = "radio", name = "Big Buffs",
            values = CopyTable(addon.RAID_BUFF_BAR_NAMES),
            get = function() return bar; end,
            set = function(_, value) bar = value; end,
        },
        GENERAL = {
            order = 1, type = "group", inline = true, name = "General", args = {},
        },
    };
    for index, classID in ipairs(addon.CLASSORDER) do
        local class = C_CreatureInfo.GetClassInfo(classID);
        if class then
            args[class.classFile] = {
                order = index + 1, type = "group", inline = true, name = class.className,
                icon = addon.ICON_ID_CLASSES, iconCoords = CLASS_ICON_TCOORDS[class.classFile],
                args = {},
            };
        end
    end

    for index, category in ipairs(addon.RaidBuffCategories) do
        local function Setting()
            return "buffBar" .. bar .. category.key .. "Excluded";
        end
        for id, ids in pairs(category.effects) do
            local group = args[category.classes[id]];
            if group then
                local name = C_Spell.GetSpellName(id) or "?";
                group.args[tostring(id)] = {
                    order = index, type = "toggle", width = 1.65,
                    name = SpellIcon(id) .. " " .. name .. " " .. icons[category.key],
                    dialogControl = buffSpellControl, arg = ids,
                    get = function()
                        return addon.IsRaidBuffEffectEnabled(ids, SweepyBoop.db.profile.raidFrames[Setting()]);
                    end,
                    set = function(_, enabled)
                        -- Replace the set so existing containers detect only the changed group.
                        local key = Setting();
                        local excluded = CopyTable(SweepyBoop.db.profile.raidFrames[key] or {});
                        for _, auraID in ipairs(ids) do excluded[auraID] = not enabled or nil; end
                        SetRaidFrameOptionAndRefresh({ key }, next(excluded) and excluded or nil, RefreshBuffBars);
                    end,
                };
            end
        end
    end
    return args;
end

local function BuildBuffBarOptions()
    local args = {
        preview = {
            order = 0, type = "description", width = "full", name = "Preview",
            dialogControl = "RaidFrameBuffBarPreview-SweepyBoop",
        },
        borders = { order = 1, type = "header", name = "Border Colors (All Bars)" },
    };
    for index, category in ipairs(addon.RaidBuffCategories) do
        args["buffBorder" .. category.key] = {
            order = 2 + index, type = "color", name = category.name,
            get = function(info) return unpack(SweepyBoop.db.profile.raidFrames[info[#info]]); end,
            set = function(info, r, g, b)
                SetRaidFrameOptionAndRefresh(info, { r, g, b }, RefreshBuffBars);
            end,
        };
    end

    local descriptions = {
        Offensive = "Damage cooldowns such as Avenging Wrath and Combustion.",
        Others = "Healing and utility buffs such as Tree of Life and Blessing of Freedom.",
    };
    local anchors = {
        TOPLEFT = "Top Left", TOP = "Top", TOPRIGHT = "Top Right",
        LEFT = "Left", CENTER = "Center", RIGHT = "Right",
        BOTTOMLEFT = "Bottom Left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom Right",
    };
    for i, barName in ipairs(addon.RAID_BUFF_BAR_NAMES) do
        local prefix = "buffBar" .. i;
        local order = i * 20;
        local function Disabled() return not SweepyBoop.db.profile.raidFrames[prefix .. "Enabled"]; end
        args[prefix .. "Header"] = { order = order, type = "header", name = barName };
        args[prefix .. "Enabled"] = {
            order = order + 1, type = "toggle", name = "Enabled",
        };
        for index, category in ipairs(addon.RaidBuffCategories) do
            args[prefix .. category.key] = {
                order = order + 1 + index, type = "toggle",
                name = category.key == "External" and "External" or category.name,
                disabled = Disabled,
                desc = category.key == "External" and category.name or descriptions[category.key],
            };
        end
        local function RowBreak(position)
            return { order = order + position, type = "description", name = "", width = "full", hidden = Disabled };
        end
        args[prefix .. "IconsBreak"] = RowBreak(5.5);
        args[prefix .. "MaxIcons"] = {
            order = order + 6, type = "range", name = "Max icons per category",
            min = 1, max = 3, step = 1, hidden = Disabled,
        };
        args[prefix .. "Spacing"] = {
            order = order + 7, type = "range", name = "Icon spacing",
            min = 0, max = 8, step = 1, hidden = Disabled,
        };
        args[prefix .. "Scale"] = {
            order = order + 8, type = "range", name = "Icon Scale", isPercent = true,
            min = 0.5, max = 2.5, step = 0.05, hidden = Disabled,
            desc = "Scale all icons on this bar together. Offsets stay fixed.",
        };
        args[prefix .. "GrowthBreak"] = RowBreak(9);
        args[prefix .. "Direction"] = {
            order = order + 10, type = "select", name = "Grow Direction",
            hidden = Disabled,
            values = { LEFT = "Left", CENTER_HORIZONTAL = "Center", RIGHT = "Right" },
        };
        args[prefix .. "GrowUpward"] = {
            order = order + 11, type = "toggle", name = "Grow upward",
            hidden = Disabled,
        };
        args[prefix .. "Columns"] = {
            order = order + 12, type = "range", name = "Columns",
            min = 1, max = 3 * #addon.RaidBuffCategories, step = 1, hidden = Disabled,
        };
        args[prefix .. "PlacementBreak"] = RowBreak(13);
        args[prefix .. "Anchor"] = {
            order = order + 14, type = "select", name = "Anchor", values = anchors,
            hidden = Disabled,
            desc = "Point on the raid frame where the bar starts.",
        };
        for index, axis in ipairs({ "X", "Y" }) do
            args[prefix .. "Offset" .. axis] = {
                order = order + 14 + index, type = "range", name = "Offset " .. axis,
                min = -80, max = 80, step = 1, hidden = Disabled,
            };
        end
    end
    local measure = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    measure:Hide();
    local function TextWidth(text)
        measure:SetText(addon.LocalizeText(text));
        return math.ceil(measure:GetStringWidth());
    end
    for _, option in pairs(args) do
        local kind = option.type;
        if kind == "toggle" or kind == "color" or kind == "range" or kind == "select" then
            local width = TextWidth(option.name);
            if kind == "select" then
                for _, value in pairs(option.values) do
                    width = math.max(width, TextWidth(value) + 60);
                end
                width = math.max(145, width + 14);
            elseif kind == "range" then
                width = math.max(130, width + 18);
            elseif kind == "toggle" then
                width = width + 24 + 6; -- AceGUI checkbox and label gap
            else
                width = width + 19 + 2 + 5; -- AceGUI color swatch, label gap, trailing space
            end
            option.width = width / 170; -- AceConfigDialog width units
        end
    end
    measure:SetText("");
    return args;
end

addon.GetRaidFrameOptions = function(order)
    local optionGroup = {
        order = order,
        type = "group",
        childGroups = "tab",
        name = "Raid frames",
        get = function(info) return SweepyBoop.db.profile.raidFrames[info[#info]] end,
        set = function(info, val) SweepyBoop.db.profile.raidFrames[info[#info]] = val end,
        args = {
            general = {
                order = 1,
                type = "group",
                name = "General",
                args = {
                    header2 = {
                        order = 5,
                        type = "header",
                        name = "Healer Buff Helper",
                    },

                    hideBlizzardRaidFrameBuffs = {
                        order = 5.5,
                        width = "full",
                        type = "toggle",
                        name = addon.FORMAT_ATLAS("gmchat-icon-blizz") .. " Hide Blizzard raid-frame buffs via CVar",
                        desc = "Persistent Blizzard setting. SweepyBoop does not change it automatically or store it in profiles.",
                        confirm = function(_, hidden)
                            return hidden;
                        end,
                        confirmText = addon.L["SweepyBoop will set raidFramesDisplayBuffs to 0. This hides Blizzard's built-in raid-frame buffs until you turn this option off. Continue?"],
                        get = GetBlizzardBuffsHidden,
                        set = function(_, hidden)
                            SetBlizzardBuffsHidden(hidden);
                        end,
                    },

                    healerBuffHelperScale = {
                        order = 6,
                        width = 0.8,
                        type = "range",
                        isPercent = true,
                        min = 0.5,
                        max = 2.5,
                        step = 0.05,
                        name = "Icon Scale",
                        desc = "Adjust all helper icons together from 50% to 250%.",
                        disabled = HealerBuffHelperLayoutDisabled,
                        set = function(info, val)
                            SweepyBoop.db.profile.raidFrames[info[#info]] = val;
                            SweepyBoop:RefreshHealerBuffHelper(); -- repaint frames so the new scale applies immediately
                        end,
                    },

                    healerBuffHelperOffsetX = {
                        order = 6.1,
                        width = 0.8,
                        type = "range",
                        min = -80,
                        max = 80,
                        step = 1,
                        name = "Offset X",
                        desc = "Horizontal offset from the helper's default position.",
                        disabled = HealerBuffHelperLayoutDisabled,
                        set = function(info, val)
                            SweepyBoop.db.profile.raidFrames[info[#info]] = val;
                            SweepyBoop:RefreshHealerBuffHelper();
                        end,
                    },

                    healerBuffHelperOffsetY = {
                        order = 6.2,
                        width = 0.8,
                        type = "range",
                        min = -80,
                        max = 80,
                        step = 1,
                        name = "Offset Y",
                        desc = "Vertical offset from the helper's default position.",
                        disabled = HealerBuffHelperLayoutDisabled,
                        set = function(info, val)
                            SweepyBoop.db.profile.raidFrames[info[#info]] = val;
                            SweepyBoop:RefreshHealerBuffHelper();
                        end,
                    },

                    healerBuffHelperOffsetBreak = {
                        order = 7,
                        type = "description",
                        name = "",
                        width = "full",
                    },

                    druidBuffHelper = {
                        order = 8,
                        width = "normal",
                        type = "toggle",
                        name = addon.FORMAT_TEXTURE(addon.ICON_PATH("spell_nature_healingtouch")) .. "Resto Druid",
                        desc = function ()
                            return table.concat({
                                addon.L["Enable the helper while playing Restoration Druid."],
                                "",
                                "\226\128\162 " .. SpellIcon(33763) .. " " .. addon.L["Lifebloom with a green glow in its 30% refresh window when timing is readable."],
                                "\226\128\162 " .. addon.L["Row 2: Regrowth, Wild Growth, Rejuvenation, Germination."],
                                "\226\128\162 " .. addon.L["Warn when Mark of the Wild is missing."],
                                "\226\128\162 " .. addon.L["Securely rendered by Blizzard's aura container."],
                            }, "\n");
                        end,
                        set = function(info, val)
                            SweepyBoop.db.profile.raidFrames[info[#info]] = val;
                            SweepyBoop:RefreshHealerBuffHelper();
                        end,
                    },

                    druidBuffHelperWarning = {
                        order = 9,
                        width = 1.4,
                        type = "toggle",
                        name = addon.FORMAT_TEXTURE("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew") .. "Missing-buff warning",
                        desc = "For Restoration Druid only: show the warning icon when none of the Swiftmend-consumable buffs are active.",
                        disabled = function () return not SweepyBoop.db.profile.raidFrames.druidBuffHelper; end,
                        set = function(info, val)
                            SweepyBoop.db.profile.raidFrames[info[#info]] = val;
                            SweepyBoop:RefreshHealerBuffHelper(); -- repaint frames so the warning icon appears/disappears immediately
                        end,
                    },

                    druidBuffHelperBreak = {
                        order = 10,
                        type = "description",
                        name = "",
                        width = "full",
                    },

                    evokerBuffHelper = {
                        order = 11,
                        width = "full",
                        type = "toggle",
                        name = addon.FORMAT_TEXTURE(addon.ICON_PATH("Classicon_evoker")) .. "Preservation Evoker",
                        desc = function ()
                            return table.concat({
                                addon.L["Enable the helper while playing Preservation Evoker."],
                                "",
                                "\226\128\162 " .. SpellIcon(364343) .. " " .. addon.L["Top row: Echo, Dream Breath."],
                                "\226\128\162 " .. addon.L["Row 2, least-to-most important: Reversion, Lifebind, Time Dilation."],
                                "\226\128\162 " .. addon.L["Warn when Blessing of the Bronze is missing."],
                                "\226\128\162 " .. addon.L["Securely rendered by Blizzard's aura container."],
                            }, "\n");
                        end,
                        set = function(info, val)
                            SweepyBoop.db.profile.raidFrames[info[#info]] = val;
                            SweepyBoop:RefreshHealerBuffHelper();
                        end,
                    },

                    raidFrameDebuffIconsHeader = {
                        order = 12,
                        type = "header",
                        name = "Big Debuff Icons",
                    },

                    raidFrameDebuffIconsPreview = {
                        order = 13,
                        type = "description",
                        width = "full",
                        name = "Preview",
                        dialogControl = "RaidFrameDebuffIconPreview-SweepyBoop",
                    },

                    raidFrameDebuffIconsEnabled = {
                        order = 14,
                        width = 0.675,
                        type = "toggle",
                        name = SpellIcon(118) .. " Enabled",
                        desc = "Show large crowd-control debuffs to the right of Blizzard raid-style frames.",
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconsLayoutBreak1 = {
                        order = 15,
                        type = "description",
                        name = "",
                        width = "full",
                    },

                    raidFrameDebuffIconCount = {
                        order = 16,
                        width = 0.8,
                        type = "range",
                        min = 1,
                        max = 5,
                        step = 1,
                        name = "Max Icons",
                        desc = "Maximum number of crowd-control debuff icons to show beside each raid frame.",
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconStyle = {
                        order = 16.5,
                        width = 1.2,
                        type = "select",
                        name = addon.L["Border style"],
                        values = GetDebuffIconStyleValues,
                        sorting = debuffIconStyleSorting,
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconsLayoutBreak2 = {
                        order = 19,
                        type = "description",
                        name = "",
                        width = "full",
                    },

                    raidFrameDebuffIconShowCountdown = {
                        order = 19.5,
                        width = 1,
                        type = "toggle",
                        name = addon.FORMAT_TEXTURE(addon.ICON_PATH("ability_racial_timeismoney")) .. " " .. addon.L["Show countdown"],
                        desc = addon.L["Show remaining time as countdown text on icons."],
                        get = function()
                            return SweepyBoop.db.profile.raidFrames.raidFrameDebuffIconShowCountdown ~= false;
                        end,
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconMillisecondsThreshold = {
                        order = 20,
                        width = 0.8,
                        type = "range",
                        min = 1,
                        max = 6,
                        step = 1,
                        name = "Decimal Threshold",
                        desc = "Show decimal countdowns below this many seconds.",
                        disabled = DebuffIconCountdownOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconScale = {
                        order = 22,
                        width = 0.8,
                        type = "range",
                        isPercent = true,
                        min = 0.25,
                        max = 1.5,
                        step = 0.05,
                        name = "Debuff Scale",
                        desc = "Size of crowd-control debuffs as a percentage of the raid-frame height.",
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconDispellableScale = {
                        order = 21,
                        hidden = true, -- One secure group uses one size and one total icon budget.
                        width = 0.8,
                        type = "range",
                        isPercent = true,
                        min = 0.25,
                        max = 1.5,
                        step = 0.05,
                        name = "Dispellable Scale",
                        desc = "Size of dispellable crowd-control debuffs as a percentage of the raid-frame height, such as Magic, Curse, Disease, or Poison.",
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconOffsetX = {
                        order = 17,
                        width = 0.8,
                        type = "range",
                        min = -20,
                        max = 80,
                        step = 1,
                        name = "Offset X",
                        desc = "Horizontal offset from the right edge of the raid frame.",
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                    raidFrameDebuffIconOffsetY = {
                        order = 18,
                        width = 0.8,
                        type = "range",
                        min = -80,
                        max = 80,
                        step = 1,
                        name = "Offset Y",
                        desc = "Vertical offset from the center of the raid frame.",
                        disabled = DebuffIconOptionsDisabled,
                        set = SetDebuffIconOptionAndRefresh,
                    },

                },
            },

            teammateTrinkets = {
                order = 2,
                type = "group",
                name = "Teammate Trinkets",
                args = {
                    preview = {
                        order = 1,
                        type = "description",
                        width = "full",
                        name = "Preview",
                        dialogControl = "RaidFrameTeammateTrinketPreview-SweepyBoop",
                    },
                    raidFrameTeammateTrinketEnabled = {
                        order = 2,
                        width = 0.8,
                        type = "toggle",
                        name = SpellIcon(336126) .. " Enabled",
                        desc = "Show arena teammate PvP trinket cooldowns to the left of Blizzard raid-style frames. The player is excluded.",
                        set = SetTeammateTrinketOptionAndRefresh,
                    },
                    layoutBreak1 = {
                        order = 3,
                        type = "description",
                        name = "",
                        width = "full",
                    },
                    raidFrameTeammateTrinketShowCountdown = {
                        order = 4,
                        width = 1,
                        type = "toggle",
                        name = addon.FORMAT_TEXTURE(addon.ICON_PATH("ability_racial_timeismoney")) .. " " .. addon.L["Show countdown"],
                        desc = addon.L["Show remaining time as countdown text on icons."],
                        get = function()
                            return SweepyBoop.db.profile.raidFrames.raidFrameTeammateTrinketShowCountdown ~= false;
                        end,
                        disabled = TeammateTrinketOptionsDisabled,
                        set = SetTeammateTrinketOptionAndRefresh,
                    },
                    raidFrameTeammateTrinketMillisecondsThreshold = {
                        order = 5,
                        width = 0.8,
                        type = "range",
                        min = 1,
                        max = 6,
                        step = 1,
                        name = "Decimal Threshold",
                        desc = "Show decimal countdowns below this many seconds.",
                        disabled = TeammateTrinketCountdownOptionsDisabled,
                        set = SetTeammateTrinketOptionAndRefresh,
                    },
                    layoutBreak2 = {
                        order = 5.5,
                        type = "description",
                        name = "",
                        width = "full",
                    },
                    raidFrameTeammateTrinketScale = {
                        order = 6,
                        width = 0.8,
                        type = "range",
                        isPercent = true,
                        min = 0.25,
                        max = 1.5,
                        step = 0.05,
                        name = "Trinket Scale",
                        desc = "Size of teammate trinket icons as a percentage of the raid-frame height.",
                        disabled = TeammateTrinketOptionsDisabled,
                        set = SetTeammateTrinketOptionAndRefresh,
                    },
                    raidFrameTeammateTrinketOffsetX = {
                        order = 7,
                        width = 0.8,
                        type = "range",
                        min = -80,
                        max = 20,
                        step = 1,
                        name = "Offset X",
                        desc = "Horizontal offset from the left edge of the raid frame.",
                        disabled = TeammateTrinketOptionsDisabled,
                        set = SetTeammateTrinketOptionAndRefresh,
                    },
                    raidFrameTeammateTrinketOffsetY = {
                        order = 8,
                        width = 0.8,
                        type = "range",
                        min = -80,
                        max = 80,
                        step = 1,
                        name = "Offset Y",
                        desc = "Vertical offset from the center of the raid frame.",
                        disabled = TeammateTrinketOptionsDisabled,
                        set = SetTeammateTrinketOptionAndRefresh,
                    },
                },
            },

            buffBars = {
                order = 1.5,
                type = "group",
                name = "Big Buffs",
                childGroups = "tab",
                args = {
                    general = {
                        order = 1, type = "group", name = "General",
                        set = function(info, val) SetRaidFrameOptionAndRefresh(info, val, RefreshBuffBars); end,
                        args = BuildBuffBarOptions(),
                    },
                    spells = {
                        order = 2, type = "group", name = "Spells",
                        args = BuildBuffSpellOptions(),
                    },
                },
            },

            aggroHighlight = {
                order = 3,
                type = "group",
                name = "Arena target",
                args = (function ()
                    local args = {};

                    BuildAggroHighlightLayoutOptions(
                        args,
                        10,
                        "raidFrameAggroHighlightRaidFrames",
                        "Raid frames",
                        "Raid frames preview (disable: Shape -> Disabled)"
                    );
                    BuildAggroHighlightLayoutOptions(
                        args,
                        30,
                        "raidFrameAggroHighlightArenaFrames",
                        "Arena frames",
                        "Arena frames preview (disable: Shape -> Disabled)"
                    );
                    return args;
                end)(),
            },
        },
    };

    if addon.RefreshArenaSorting then
        local function Bracket(prefix, title, order)
            local three = prefix == "arena3v3";
            local function Disabled() return not SweepyBoop.db.profile.raidFrames[prefix .. "Enabled"] end
            return {
                type = "group", inline = true, name = title, order = order,
                args = {
                    [prefix .. "Enabled"] = {
                        type = "toggle", name = "Enable", order = 1, width = "full",
                        desc = "Arrange vertical raid-style party frames outside combat.",
                    },
                    [prefix .. "Position"] = {
                        type = "select", name = "Player position", order = 2, disabled = Disabled,
                        values = { Top = "Top", Middle = three and "Middle" or nil, Bottom = "Bottom", Hidden = "Hidden" },
                        sorting = three and { "Top", "Middle", "Bottom", "Hidden" } or { "Top", "Bottom", "Hidden" },
                    },
                    [prefix .. "SortBy"] = {
                        type = "select", name = HUD_EDIT_MODE_SETTING_UNIT_FRAME_SORT_BY, order = 3, disabled = Disabled,
                        desc = not three and "With one teammate, player position determines the visible order." or nil,
                        values = {
                            Role = HUD_EDIT_MODE_SETTING_UNIT_FRAME_SORT_BY_SETTING_ROLE,
                            Group = HUD_EDIT_MODE_SETTING_UNIT_FRAME_SORT_BY_SETTING_GROUP,
                            Alphabetical = HUD_EDIT_MODE_SETTING_UNIT_FRAME_SORT_BY_SETTING_ALPHABETICAL,
                        },
                        sorting = { "Role", "Group", "Alphabetical" },
                    },
                },
            };
        end
        optionGroup.args.arenaSorting = {
            order = 1.25, type = "group", name = "Sorting",
            set = function(info, val) SetRaidFrameOptionAndRefresh(info, val, addon.RefreshArenaSorting) end,
            args = {
                two = Bracket("arena2v2", "Arena - 2v2", 1),
                three = Bracket("arena3v3", "Arena - 3v3", 2),
            },
        };
    end

    return addon.LocalizeOptions(optionGroup);
end
