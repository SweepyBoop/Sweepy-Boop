local _, addon = ...;
local AceGUI = LibStub("AceGUI-3.0");

function addon.RemoveObsoleteProfileSettings(profile)
    if type(profile) ~= "table" then return end

    local raidFrames = rawget(profile, "raidFrames");
    if type(raidFrames) == "table" then
        raidFrames.arenaRaidFrameSortOrder = nil;
        raidFrames.arena2v2Reverse = nil;
        raidFrames.arena3v3Reverse = nil;
        raidFrames.arena2v2SortBy = nil;
        if raidFrames.arena2v2Position == "Middle" then raidFrames.arena2v2Position = "Bottom" end
        for i = 1, #addon.RAID_BUFF_BAR_NAMES do
            local prefix = "buffBar" .. i;
            local direction = raidFrames[prefix .. "Direction"];
            if direction == "UP" or direction == "DOWN" then
                raidFrames[prefix .. "Direction"] = "CENTER_HORIZONTAL";
                raidFrames[prefix .. "Columns"] = 1;
                raidFrames[prefix .. "GrowUpward"] = direction == "UP";
            end
        end
    end

    local arenaFrames = rawget(profile, "arenaFrames");
    if type(arenaFrames) ~= "table" then return end

    local oldIdentifier = rawget(
        arenaFrames,
        "arenaStandaloneOffensiveIconIdentifier"
    );
    if oldIdentifier ~= nil then
        local hasNewLabelSetting = rawget(
            arenaFrames,
            "arenaStandaloneOffensiveIconShowArenaNumber"
        ) ~= nil or rawget(
            arenaFrames,
            "arenaStandaloneOffensiveIconShowName"
        ) ~= nil or rawget(
            arenaFrames,
            "arenaStandaloneOffensiveIconShowSpec"
        ) ~= nil;
        if not hasNewLabelSetting then
            if oldIdentifier == "none" then
                arenaFrames.arenaStandaloneOffensiveIconShowArenaNumber = false;
                arenaFrames.arenaStandaloneOffensiveIconShowName = false;
                arenaFrames.arenaStandaloneOffensiveIconShowSpec = false;
            elseif oldIdentifier == "name" then
                arenaFrames.arenaStandaloneOffensiveIconShowArenaNumber = false;
                arenaFrames.arenaStandaloneOffensiveIconShowName = true;
                arenaFrames.arenaStandaloneOffensiveIconShowSpec = false;
            elseif oldIdentifier == "arenaNumber" then
                arenaFrames.arenaStandaloneOffensiveIconShowArenaNumber = true;
                arenaFrames.arenaStandaloneOffensiveIconShowName = false;
                arenaFrames.arenaStandaloneOffensiveIconShowSpec = false;
            end
        end
        arenaFrames.arenaStandaloneOffensiveIconIdentifier = nil;
    end

    local oldPadding = rawget(
        arenaFrames,
        "arenaStandaloneOffensiveIconPadding"
    );
    if oldPadding ~= nil and rawget(
        arenaFrames,
        "arenaStandaloneOffensiveIconGroupSpacing"
    ) == nil then
        arenaFrames.arenaStandaloneOffensiveIconGroupSpacing = oldPadding;
    end
end

function SweepyBoop:Decode(encoded, module)
    local importDialog = addon.importDialogs and addon.importDialogs[module]; -- module = "" for importing the entire profile, it's valid to use "" as table key
    if ( not importDialog ) then return end

    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local decoded = LibDeflate:DecodeForPrint(encoded);
    if (not decoded) then return self:ImportError(importDialog, "DecodeForPrint") end

    local decompressed = LibDeflate:DecompressZlib(decoded);
    if (not decompressed) then return self:ImportError(importDialog, "DecompressZlib") end

    local success, deserialized = self:Deserialize(decompressed);
    if ( not success ) then return self:ImportError(importDialog, "Deserialize") end
    return deserialized;
end

-- For export, just export the entire profile
-- Then we can selectively import for certain modules only
function SweepyBoop:ExportProfile()
    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local data = {
        profile = self.db.profile,
        version = addon.PROFILE_VERSION,
    };
    local serialized = self:Serialize(data);
    if ( not serialized ) then return end
    local compressed = LibDeflate:CompressZlib(serialized);
    if ( not compressed ) then return end
    return LibDeflate:EncodeForPrint(compressed);
end

function SweepyBoop:ImportError(importDialog, message)
    if ( not message ) or ( importDialog.editBox.editBox:GetNumLetters() == 0 ) then
        importDialog.statustext:SetTextColor(1, 0.82, 0);
        importDialog:SetStatusText("Paste code to import a profile");
    else
        importDialog.statustext:SetTextColor(1, 0, 0);
        importDialog:SetStatusText(string.format("Import failed (%s)", message));
    end
    importDialog.button:SetDisabled(true);
end

function SweepyBoop:ValidateImport(module)
    local import = addon.importDialogs and addon.importDialogs[module];
    if ( not import ) then return end

    if ( not import.data ) then
        return;
    end

    if import.profileNameEditBox then
        local profileName = import.profileName;
        if ( profileName == nil ) or ( profileName == "" ) then
            import.statustext:SetTextColor(1, 0.82, 0);
            import:SetStatusText("Specify a profile name");
            return;
        elseif ( self.db.profiles[profileName] ) then
            self:ImportError(import, "Profile name already exists");
            return;
        end
    end

    import.statustext:SetTextColor(0,1,0);
    import:SetStatusText("Ready to import");
    import.button:SetDisabled(false);
    return true;
end

function SweepyBoop:ImportProfile(data, module)
    local importDialog = addon.importDialogs and addon.importDialogs[module]; -- module = "" for importing the entire profile, it's valid to use "" as table key
    if ( not importDialog ) then return end

    if ( data.version ~= addon.PROFILE_VERSION ) then return self:ImportError(importDialog, "Invalid version") end

    addon.RemoveObsoleteProfileSettings(data.profile);

    if ( module ~= "" ) then
        self.db.profile[module] = data.profile[module];
    else
        -- Setting self.db.profile = data.profile will not work, it will reset to default on reload / logout
        if ( not self:ValidateImport(module) ) then return end -- Validate again to be safe
        local profile = importDialog.profileName;
        self.db.profiles[profile] = data.profile;
        self.db:SetProfile(profile);
    end

    self:RefreshConfig(); -- TODO: optimize this to only refresh the module that was imported
    LibStub("AceConfigRegistry-3.0"):NotifyChange("SweepyBoop"); -- To trigger UI update, e.g., enabled spells in the arena cooldown tracker
    return true;
end

function SweepyBoop:ShowImport(module)
    local importDialog = addon.importDialogs and addon.importDialogs[module];
    if ( not importDialog ) then return end

    importDialog.data = nil;
    importDialog.editBox:SetText("");
    if importDialog.profileNameEditBox then
        importDialog.profileName = nil;
        importDialog.profileNameEditBox:SetText("");
    end
    self:ImportError(importDialog);
    importDialog:Show();
    importDialog.button:SetDisabled(true);
    importDialog.editBox:SetFocus();
end

function SweepyBoop:ShowExport()
    local exportDialog = addon.exportDialog;
    if ( not exportDialog ) then return end

    local data = self:ExportProfile();
    if ( not data ) then return end

    exportDialog.editBox:SetText(self:ExportProfile());
    exportDialog:Show();
    exportDialog.editBox:SetFocus();
    exportDialog.editBox:HighlightText();
end

addon.CreateExportDialog = function()
    local export = AceGUI:Create("Frame");

    export:SetWidth(550);
    export:EnableResize(false);
    export:SetStatusText("");
    export:SetLayout("Flow");
    export:SetTitle("Export");
    export:SetStatusText("Copy code to share this profile");
    export:Hide();
    local exportEditBox = AceGUI:Create("MultiLineEditBox");
    exportEditBox:SetLabel("");
    exportEditBox:SetNumLines(29);
    exportEditBox:SetText("");
    exportEditBox:SetFullWidth(true);
    exportEditBox:SetWidth(500);
    exportEditBox.button:Hide();
    exportEditBox.frame:SetClipsChildren(true);
    export:AddChild(exportEditBox);
    export.editBox = exportEditBox;

    return export;
end

addon.CreateImportDialog = function(module)
    local import = AceGUI:Create("Frame");

    import:SetWidth(600);
    if ( module == "" ) then
        import:SetHeight(525);
    end

    import:EnableResize(false);
    import:SetStatusText("");
    import:SetLayout("Flow");
    import:SetTitle("Import");
    import:Hide();
    local importEditBox = AceGUI:Create("MultiLineEditBox");
    importEditBox:SetLabel("");
    importEditBox:SetNumLines(25);
    importEditBox:SetText("");
    importEditBox:SetFullWidth(true);
    importEditBox:SetWidth(550);
    importEditBox.button:Hide();
    importEditBox.frame:SetClipsChildren(true);
    import:AddChild(importEditBox);
    import.editBox = importEditBox;

    if ( module == "" ) then
        local profileNameEditBox = AceGUI:Create("EditBox");
        profileNameEditBox:SetLabel("Profile name");
        profileNameEditBox:SetText("");
        profileNameEditBox:SetWidth(250);
        profileNameEditBox:DisableButton(true);
        import:AddChild(profileNameEditBox);
        import.profileNameEditBox = profileNameEditBox;
    end

    local importButton = AceGUI:Create("Button");
    importButton:SetWidth(100);
    importButton:SetText("Import");
    importButton:SetCallback("OnClick", function()
        local data = import.data;
        if (not data) then return end
        if SweepyBoop:ImportProfile(data, module) then import:Hide() end
    end)
    import:AddChild(importButton);
    import.button = importButton;
    importEditBox:SetCallback("OnTextChanged", function(widget)
        local data = SweepyBoop:Decode(widget:GetText(), module);
        if (not data) then return end
        import.data = data;
        SweepyBoop:ValidateImport(module);
    end)
    if import.profileNameEditBox then
        import.profileNameEditBox:SetCallback("OnTextChanged", function(widget)
            import.profileName = widget:GetText();
            SweepyBoop:ValidateImport(module);
        end)
    end

    return import;
end
