# Arena Big auras

Retail 12.1.7, checked against Blizzard source for build **71586** (`1b7e7107d`). The feature replaces the dedicated CC/debuff icon on each **Blizzard compact enemy arena frame**. It does not replace the arena frame, cast bar, trinket, compact aura rows, prep specialization portrait, or the DR tray. It is inactive when the Blizzard member frame is hidden. The old standalone important-buff display is retired; standalone **cooldown** bars and voice announcements are independent and unchanged.

## One position, one visible aura

Highest to lowest priority:

| Priority | Input to Blizzard `AddAuraSlot` |
| --- | --- |
| Crowd control | `HARMFUL\|CROWD_CONTROL` |
| Important buff | `HELPFUL\|IMPORTANT\|!BIG_DEFENSIVE\|!EXTERNAL_DEFENSIVE` |
| Major defensive | `HELPFUL\|BIG_DEFENSIVE` |
| External defensive | `HELPFUL\|EXTERNAL_DEFENSIVE\|!BIG_DEFENSIVE` |

Within each category, Blizzard's reverse instance-ID sort selects the aura with the highest instance ID. Big auras does not match spell IDs or maintain a per-spell allowlist. The options preview uses sample spell icons only; the separate Voice announcements feature is not part of visual selection. A silence appears if Blizzard classifies its aura as crowd control. With no eligible aura, the slot is empty; the native prep/spec display is untouched.

Each opponent has **one** custom aura container with fixed category slots. The buttons share their bounds and use fixed frame levels, so the top occupied layer covers all lower-priority art. The same rounded-square texture shapes the neutral outer plate, inset category rim, spell icon mask, and cooldown swipe. Only the neutral edge is antialiased outside the plate's opaque area, so overlapping auras cannot show a second category color at the corners. Blizzard selects, shows, and times the auras; addon Lua does not read their IDs, duration, or visibility. The root is parented to the stock member. The only stock changes are muting the dedicated icon and disabling its mouse motion while the replacement is enabled; original alpha and mouse-motion state are restored on disable or when Blizzard activates the fake Edit Mode aura provider. The native LoC handler is left intact. Layout and stock changes wait for combat lockdown to end; restyling existing rims and cooldowns also waits for aura restrictions to clear.

## Blizzard contracts

- [`CompactArenaFrame.lua`, lines 90–108](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_UnitFrame/Mainline/CompactArenaFrame.lua#L90-L108) creates `member.DebuffFrame` and anchors the cast bar to it. The [native debuff update](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_UnitFrame/Mainline/CompactArenaFrame.lua#L470-L518) maintains LoC and compact-frame aura blocking; the replacement does not change those updates or that layout.
- [`CustomAuraContainerSharedMixin:AddAuraSlot`](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraContainer.lua#L417-L439) accepts a filter and native sort settings; [aura slots](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerSlots.lua#L1-L5) display at most one match per slot. [`AuraUtil` lists supported filters and negation](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_FrameXMLUtil/AuraUtil.lua#L266-L315); the [sort adapter](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerUtil.lua#L175-L199) supports `AuraInstanceIDOnly` with `Reverse`.
- [`CustomAuraButton:SetDurationCooldown`](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua#L155-L168) adopts the configured cooldown. Blizzard [binds its duration object](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua#L599-L605) and controls [secret visibility](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua#L695-L705). The frame provider calls [`initializeFrame` before applying access restrictions](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerFrameProviders.lua#L75-L90).
- Blizzard [`Texture:AddMaskTexture`](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleTextureAPIDocumentation.lua#L10-L19) clips the spell icon, and [`Cooldown:SetSwipeTexture`](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICooldownDocumentation.lua#L526-L537) shapes the sweep. SweepyBoop's original texture is `Art/ArenaBigAuraRounded.tga`; regenerate it with `python Tools/GenerateArenaBigAuraShape.py`.
- [`Cooldown:SetCountdownMillisecondsThreshold`](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICooldownDocumentation.lua#L379-L387) takes **seconds**, not milliseconds. Default is 3 seconds; 0 shows only whole seconds. Preview uses the same anchor, visual, and threshold helpers as live.

## Settings and verification

The **Big auras** tab has a preview, enable toggle, size percentage, X/Y offsets, and decimal threshold. X/Y `0 / 0` centers the replacement on the stock icon. **100%** is the stock 34×34 footprint from [`ArenaUnitFrameDebuffTemplate`](https://github.com/Gethe/wow-ui-source/blob/1b7e7107d/Interface/AddOns/Blizzard_UnitFrame/Mainline/CompactArenaFrame.xml#L10-L14). Offsets are always relative to the stock icon and do not change with icon size. Existing numeric offsets are kept, but old anchor choices are dropped. Existing pixel sizes are converted to a percentage without changing the displayed size. Old standalone aura settings are discarded on load/import.

**Border colors** has four RGB pickers: Crowd Control, Important Buff, Major Defensive, and External Defensive. Major defensives default to green and external defensives to blue, matching raid-frame Big Buffs. Changing a color shows that category in the one-icon preview and applies to every arena opponent. Arena and raid color overrides are independent.

Run `lua5.1 Tools/ArenaBigAurasTest.lua` from the checkout root (or run it with a Lua 5.1 binding). The mocks cover registration, layer order, mask and swipe wiring, the four category pickers, deferred color changes, anchor offsets, thresholds, and safe stock restoration. They do not simulate rendering or secure execution. In-client checks for build 71586:

1. Apply two buffs in a category and then overlap CC, an important buff, a major defensive, and an external defensive. Verify the winner, clean handoff when it expires, and that no lower icon, edge, or timer peeks through. Check that CC still appears when the stock LoC icon would have been visible.
2. Check that `0 / 0` matches the stock position and that nonzero offsets stay the same distance from it at different sizes. Check decimal thresholds (including 0) and verify that the cast bar, trinket, and DR tray have not moved.
3. Check arena prep, stealth/reappearance, round changes, a reload, Edit Mode, and enable/disable including a setting change during combat. Verify that disabling restores the stock icon and that hiding the Blizzard arena frame also hides the replacement.
