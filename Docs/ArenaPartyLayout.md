# Arena party layout — design and validation plan

**Status (2026-12-28): player placement worked in two consecutive live Solo Shuffle rounds after the sizing fix.** Lua 5.1 startup mocks passed with a ready roster in preparation and with lockdown followed by combat exit. Live reload timing and binding persistence through a confirmed locked layout remain unverified. No protected writes during lockdown. The read-only `/sblayout` probe is unchanged and independent.

**Decision to make:** Does Blizzard overwrite our member anchors during combat lockdown? Entering an arena is not itself lockdown. If bindings survive, we do not need a secure in-combat controller for the tested cases.

Update this file with each implementation change and test session. Check off only verified work, append observations with the client build, and revise the next step when the evidence changes.

## Scope and invariants

Retail, friendly Blizzard raid-style party frames in 2v2, 3v3 and Solo Shuffle. Not enemy arena frames, full raid groups, or replacement unit buttons. Vertical only. Each bracket independently saves Enable, Player position and Sort By (Role, Group, Alphabetical; default Group). 2v2 offers Top, Bottom and Hidden; 3v3 also offers Middle. Public defaults are off and Bottom for both brackets. Internal defaults are on with Bottom in 2v2 and Middle in 3v3. In 2v2 there is only one teammate, so the saved sort mode cannot change the visible order while player position is fixed. Hidden removes the player from view and closes the border/pet gap.

- Blizzard owns member identity, click actions, auras, size and roster events. Hidden is the only explicit visibility override, restored outside combat. Never set `unit`, replace `flowSortFunc`, reparent members or reorder Blizzard's arrays.
- `Blizzard_EditMode/Shared/EditModeSettingDisplayInfo.lua:340–346` supplies localized Sort By labels in Role / Group / Alphabetical order. Use the native role and alphabetical comparisons on the two teammates outside combat, without installing a custom comparator. Lua 5.1 mock tests covered all 21 position/sort combinations in both builds, profile defaults and deferred restoration.
- SweepyBoop owns only slot geometry and the mapping from unit token to slot. No sorting engine, proxy roster, fabricated state transitions or event reordering.
- Never move protected frames from ordinary Lua during lockdown, including timers and post-hooks. Recheck `InCombatLockdown()` at the write, not just when scheduling it.
- If the roster is incomplete, duplicated, inaccessible or unsupported, do not apply a partial permutation. Defer changes until a valid out-of-combat refresh. Never use a stale role decision for a new round.

## Blizzard contracts and build-specific observations

Source baseline: `wow-ui-source` Retail 12.1.7 (71586), `1b7e7107d`. Paths below are relative to `Interface/AddOns/`. Internal mixins and fields are observations, not stable API promises; recheck on client updates.

| Source | Observation and design consequence |
| --- | --- |
| `Blizzard_UnitFrame/Shared/CompactPartyFrame.lua:1–37,148–181,201–212` | The party frame is created on demand. `GROUP_ROSTER_UPDATE` calls `RefreshMembers`, which assigns units before calling `updateLayoutFunc`. Discover members at runtime; never assume Member1 means player. A unit change can fire too early to repair layout. |
| `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua:1630–1637` | Edit Mode selects Blizzard's comparator. Leave that path intact. |
| `Blizzard_UnitFrame/Shared/CompactRaidGroup.lua:95–160` | The first member is offset below the title; later members chain to their predecessors. Layout can rewrite points without changing units. The border depends on endpoint frames. |
| `Blizzard_UnitFrame/Shared/CompactPartyFrame.lua:66–146` | Pet anchors depend on the border or first/last visible member. Moving members can break pet placement even if player order is correct. |
| `Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua:405–413` | Secure wrappers include `OnShow`, `OnHide`, `OnAttributeChanged`. None promises a callback after the final layout write. `hooksecurefunc` observes a call; it does not grant secure execution. |

## Design: three fixed destinations

1. **Geometry.** Outside lockdown create up to three persistent, noninteractive anchors relative to `CompactPartyFrame`, never relative to a member. Each slot uses its assigned member's positive width and height. Start below the title and sum preceding heights in display order; do not require identical sizes or discard fractional offsets.
2. **Policy.** Resolve a complete one-to-one assignment from the current roster before moving anything. For player last: 2v2 `party1 → 1, player → 2`; 3v3 `party1 → 1, party2 → 2, player → 3`. Middle applies only to 3v3. Role priority must have a deterministic party-index fallback when roles are unknown.
3. **Binding.** Match existing members by their actual unit token. Check the current point against the expected slot and change only mismatches. Keep bindings independent of member order. Validate border endpoints and pet anchors separately; do not ship combinations that overlap or clip.
4. **Lifecycle.** Reconcile on world entry, roster/role changes, round transitions, Edit Mode changes and `PLAYER_REGEN_ENABLED`. Coalesce ordinary refreshes after Blizzard finishes, guard against recursion, and check instance, visibility and lockdown again. On disable or exit, relinquish bindings and restore current native layout outside lockdown; verify the restoration path against the live build. Cancel stale scheduled work.
5. **Conditional secure repair.** Only if testing demonstrates a reset: configure a secure handler, frame references and a validated assignment outside lockdown. A restricted snippet may rebind known members to existing slots, never recompute policy. Test real state transitions or member wrappers against the observed reset sequence. If no supported trigger occurs after the final write, defer until combat ends and document the limitation. Do not claim continuous enforcement.

## Milestones

- [x] Trace Blizzard's member assignment, layout and secure wrapper paths.
- [x] Add internal read-only layout counter. Lua 5.1 mock test: 100 locked callbacks produced one automatic alert; checked filtering, reset, late loading and disable.
- [x] Collect read-only counts in a live match.
- [x] Extend read-only trace with caller hints and signals on both sides of layout. Lua 5.1 mocks verified event ordering, time window, bounded output, unavailable stack, reset and hook reuse.
- [x] Collect extended traces in a second live match. Player-member callbacks alone did not cover the two visible traces.
- [x] Added pet-frame and completion markers. Lua 5.1 mocks verified ordering, deduplication, timeout, reset, disable and 100-layout burst.
- [x] Collect match 3 (no locked samples).
- [x] Compare pet-frame signals to locked layouts: 0/4. Sample #3 shows pet attributes before layout and another layout during roster processing. Final sample detail not visible; no reliable late secure callback established.

### Match 3 trace key

`p1+`, `p1-`, `p1.unit` are show, hide and unit notifications on a real Blizzard pet frame, unlike `pet` (event only). `pets N/M` is hook coverage, not visible pets. `size` marks party `OnSizeChanged`; `layout-end` marks return from the cached `updateLayoutFunc` after pet positioning; `refresh-end` marks return from `RefreshMembers`. Size and completion markers are observational only, not secure repair callbacks.

`followed by` counts visible locked layouts with each signal at least once while still locked, within 250 ms and before the next party layout, including layouts omitted from the three detail lines. Detailed windows may overlap. Compare counts against `locked`, not combat entries. A zero pet-frame count with full coverage and positive layout-end counts argues against relying on pet-frame callbacks alone.
### Remaining milestones

- [x] Implement vertical player-last prototype in `RaidFrames/ArenaSorting.lua`. Lua 5.1 mocks covered 2v2/3v3, border/pet anchors, overwrite detection, deferred restore, exit, combat race, inaccessible values and invalid rosters. Live validation pending.
- [ ] Run the persistence test in 2v2 and 3v3. Record traces and decide whether secure repair is necessary.
- [ ] Verify Solo Shuffle roster changes, horizontal layout, borders, pets, supported preferences and restoration.
- [ ] If needed, prove a secure repair trigger and repeat the failing case with repair enabled.
- [ ] Confirm correct click targets and no attributable blocked actions or taint; remove or disable diagnostics by default.

## Phase 0: read-only in-game check (available now)

1. Load the updated internal Retail addon, enable raid-style party frames and type `/sblayout on` before entering arena. The probe is off after reload. No other addon changes are required.
2. Play normally through actual combat. If convenient, include a pet change and a Shuffle round transition. Only the first visible locked layout prints automatically. The reported last event is context, not a proven cause.
3. Type `/sblayout` after the match, before reloading. Save the summary and bracket. `/sblayout reset` starts a fresh sample; `/sblayout off` stops counting but keeps results. The post-hook remains inert until re-enabled or reloaded.

`Internal/ArenaPartyLayoutProbe.lua` post-hooks `CompactRaidGroup_UpdateLayout` for `CompactPartyFrame` only in arenas. No polling, anchor reads or layout writes. `locked > 0` confirms the native positioning path ran during visible lockdown, not that any custom binding was lost. `locked = 0` means none observed; check for combat entries and visible unlocked calls as positive controls. Missing controls, unknown visibility or a waiting hook make negative results inconclusive. Hidden/unknown totals include both combat states.

## Reading the extended trace

`Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.lua:61–74,206–208` calls `TryUpdate` for roster, qualifying pet, world and LFG events; `TryUpdate` calls `CompactPartyFrame:RefreshMembers()`. The probe's own event listener can run later, so the previous event alone cannot tell us why a layout ran.

Save all summary lines before reload. We retain the first and latest two visible locked calls. Each line shows a best-effort stack hint (`?` if unavailable), watched member frames / total frames, and observations within 250 ms on either side of the member layout post-hook. The outer party layout can still be positioning pets at this point.

- `m1.unit`, `m1+`, `m1-`: member 1 unit-attribute notification, show or hide. No unit values read. Only observations to the right of `> layout >` are later candidates. Hooks are installed outside lockdown; incomplete coverage makes missing signals inconclusive.
- `raid:pet` or `party:roster`: the corresponding Blizzard frame's event script just returned. Plain `pet`, `roster`, `lfg`, etc. mark the probe's own event delivery. Several markers may describe the same event. `layout` in a window marks another locked layout. `-` means no signal and `...` means truncated.
- These are ordinary post-hooks, not secure execution. Neither timing nor the stack hint proves causation, secure eligibility, or anchor loss. There is no polling, secure wrapping, positioning or attribute modification.

## Phase 1: does the binding survive lockdown?

Update the internal Retail addon and reload. Use **vertical raid-style party frames**. **Raid frames > Sorting** is available in all Retail builds. The 2v2 and 3v3 toggles are saved per profile, both off by default for public users and on by default for `addon.internal`. No activation command is needed. Only internal builds have `/sbplacement` and combat tracing. For the original player-last baseline select Bottom in the bracket being tested. Also verify Middle in 3v3, Hidden and restoration, and 3v3 role/name ordering. Switching profiles or toggling the option applies outside combat; disabling restores native anchors. Leaving arena restores native placement without disabling the option.

Check the one-time order message, then run `/sbplacement` after the match **before reloading**. This is a read-only summary, not a toggle. Save all output, including any `unknown` or `changed` lines. Reloading or disabling and re-enabling starts fresh diagnostics without changing the saved preference. The separate `/sblayout` probe is optional.

The module saves the original points for each modified member and any border or pet anchored directly to a moved member. It restores points only while they still reference its own slots, leaving newer native layouts alone. It never rewrites unit attributes. If the display breaks, disable the experiment and reload outside combat.

First run with no other layout addons, vertical orientation, and a native order visibly different from player-last. Record the client build, Edit Mode sort, pet/border settings and bracket. Enable Lua errors (`/console scriptErrors 1`); for taint diagnosis use `/console taintLog 1`, reload, inspect `Logs/taint.log` and restore prior settings afterward.

### What the prototype must record

`applied` counts verified out-of-combat applications. `lost at locked layout` counts anchor mismatches immediately after `CompactRaidGroup_UpdateLayout` over observed locked passes with an active plan. `lost next frame` counts how many of those losses were still present at the deferred check, over completed follow-ups to losses. A burst may share the same next frame. `0/0` is not evidence of persistence. Unreadable layouts are not successes.

The trace keeps the first anomaly plus the latest layout, next-frame and pre-recovery samples. A 0.5 s read-only combat check catches silent changes. `m1:player->s3=party` means member 1 was expected at slot 3 but anchored to the party container. `changed` means a unit or visibility changed without an anchor mismatch; `unknown` means inaccessible data. Use the separate probe only if callback ordering needs further investigation.

### Player checklist

| Step | Action | Pass condition |
| --- | --- | --- |
| 1. Baseline | In preparation, note the native order, enable the prototype and confirm player-last. Click each member and compare the target to the displayed teammate. | Two or three unique slots, matching click targets, no gaps. If not, fix the baseline before testing combat. |
| 2. Lockdown | Let gates open, then actually enter combat. Check order during combat, not only after it ends. | Trace confirms lockdown and all members remain attached to their intended slots. Gates opening alone is not proof. |
| 3. Layout stress | With a pet class, summon/dismiss a pet where possible during combat. Observe deaths, visibility changes and any natural roster refresh. | No snap-back, overlap, detached border or displaced pet. Note which events actually occurred; an unobserved reset path is untested. |
| 4. Recovery | Leave combat, then compare the trace immediately before and after reconciliation. | A repair at combat end must not mask an earlier failure. |
| 5. Shuffle | Check each new preparation roster and the next combat, including changed teammates. | Player stays last, current teammates occupy the correct slots, no previous-round mapping leaks. |
| 6. Restore | Disable out of combat, re-enable, leave arena and check normal party layout. Repeat with horizontal layout and border/pets on and off once supported. | Native order, spacing, border, pets and clicks return without reload. No new addon-attributable errors or blocked actions. |

### Interpret the result

- **Bindings persist through a confirmed in-combat layout pass:** keep the simpler out-of-combat design for that case. No layout pass observed means inconclusive for resets, not a pass for that path.
- **Bindings reset during lockdown:** save the first mismatch and preceding/following callbacks. Test whether a supported secure trigger fires *after* the last native point write. Repeat with repair enabled and compare traces.
- **Bindings match but order is wrong:** inspect unit reassignment or stale policy. A positioning retry alone will not fix it.
- **No reliable late trigger:** explicitly limit support to preparation and post-combat reconciliation. Do not introduce polling writes or synthetic drivers.

## Test log

One row per run. Include a trace excerpt or path for failures. Mark scenarios not exercised as untested.

| Date / build | Bracket / settings | Lockdown + native layout observed? | First mismatch / trigger order | Visuals, clicks, taint | Decision / next step |
| --- | --- | --- | --- | --- | --- |
| 2026-12-27 / build not recorded | Arena, bracket and settings not recorded | 5 combat entries; visible locked 2, unlocked 0; hidden 0, unknown 0 | First locked call 14.11 s after `PLAYER_REGEN_DISABLED` (last tracked event, not proven cause). No custom anchors installed. | Not tested | Native layout runs during lockdown. Test binding loss before choosing a repair trigger. |
| 2026-12-27 / build not recorded | Arena, extended probe | 3 combat entries; visible locked 4, unlocked 0; hidden 0, unknown 0 | Screenshots show #3 and #4 only: both `TryUpdate`, 5/5 watched, `raid:pet,pet` after layout; #3 also sees #4 within 250 ms. No member signals after either. | No custom anchors | Pet-related burst likely. Event post-hooks are not secure repair triggers. Check actual binding loss and pet-frame timing. |
| 2026-12-27 / build not recorded | Arena, pet-frame probe | 2 combat entries; visible locked 0, unlocked 10; hidden 0, unknown 0 | Pet-frame, size and layout-end all 0; no eligible locked samples. | No custom anchors | Repeat with the same probe; callback timing inconclusive. |
| 2026-12-28 / build not recorded | Solo Shuffle after roster change | Applied 0 | `waiting for uniform member sizes`; old check combined nonpositive and unequal dimensions. | No placement | Removed equality check; Lua 5.1 mocks passed mixed fractional sizes, zero-size deferral and recovery, 2v2 and restoration. |
| 2026-12-28 / build not recorded | Solo Shuffle after sizing fix | Locked layout counts not reported | Player placement worked in the last two rounds. | User confirmed placement | Verify a preparation-phase reload; collect `/sbplacement` before reloading if retaining prior results. |
| 2026-12-28 / build not recorded | Solo Shuffle | No eligible sample | `waiting for 2 or 3 players`, applied 0; the old guard rejected raid membership or a non-2/3 group count. | No placement | Use shown friendly frames, identify self with UnitIsUnit, and require three in Shuffle. Retest next round. |
| 2026-12-27 / build not recorded | Arena, pet timing follow-up | 4 combat entries; visible locked 4, unlocked 2; hidden 0, unknown 0 | Pet-frame 0/4, size 1/4, layout-end 4/4. #3 TryUpdate: 5/5 members and 5/5 pets watched; p3–p5 unit notifications precede layout, then layout-end, refresh-end, raid:roster, another layout, layout-end, refresh-end, party:roster, roster. | No custom anchors | Neither pet callbacks nor size changes cover these passes. Test actual anchor persistence next. |
