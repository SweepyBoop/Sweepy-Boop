# Arena party layout: engineering handoff

## Start here on a new device

**2026-12-28 · Retail · no persistent displacement in the two Mac Shuffle logs.** Schema 4 caught one `Engaged` burst at The Tiger’s Peak: `UNIT_PET` triggered the layout, but visible order recovered by the next frame. The older Mugambala failure remains unexplained. Next: capture a **schema 4 mismatch that persists into an Engaged follow-up**, not another timing experiment.

1. **Verify the checkout.** Use `SweepyBoop/Sweepy-Boop` `main` with `e610ad2` or a later revision containing the trigger diagnostics. From the repository root, check `git status -sb`, `git log -1 --oneline` and `git grep -n 'schema = ' -- Internal/ArenaPlacementHistory.lua`. The separate `wow-ui-source` checkout is only needed to verify Blizzard code paths. See the [source map](#blizzard-source-map).
2. **Locate Retail on this device.** Read the matching root from [WoWInstallPaths.txt](../WoWInstallPaths.txt): `MAC_WOW_PATH` = `/Applications/World of Warcraft` (verified here) or `WINDOWS_WOW_PATH` = `C:\Program Files (x86)\World of Warcraft`. For a custom install use the local Battle.net install location. Append `_retail_/WTF/Account/*/SavedVariables/SweepyBoop.lua` to the root on either platform. Check all matching accounts and profiles by run timestamp, not just file modification time. No deployment or branch switch is needed to read logs.
3. **Locate evidence on the device that ran the match.** Git carries code and this document, not live logs. Read the [saved diagnostics](#saved-placement-diagnostics-internal-only) on that device, or request just the relevant `ArenaPlacement` run. Do not commit or request a whole account file. If no schema 4 run exists yet, collect a fresh match. Older runs cannot be upgraded retroactively. Do not use `/sbclear` during investigation.
4. **Analyze before changing code.** Select by `mode`, `started` and arena; local clocks can differ across devices. In `passes`, group calls with the same `immediate.tick` as a burst. Compare phase, lockdown, goal, visible order and anchor state on both samples. Keep distinct the first wrong placement and later calls that merely leave it wrong. Cross-check caller locations and handler markers against the matching client build. If no qualifying failure exists, report that rather than guessing a trigger.
5. **Hand back a finding.** Record build/revision, arena and local time, observed round, expected → actual order, burst count, first mismatch, last observed wrong sample, recovery if seen, and trigger evidence/confidence. Append to the [test log](#test-log). Keep diagnostics internal and event-driven. No automatic retries, persistent timers, proxy rosters or protected writes from ordinary Lua during lockdown. Do not push or merge unless explicitly requested.

## Current evidence

In **Mugambala, observed round 3**, at 10:48:57 and 10:49:02 local, two separate bursts of native layout calls moved the player from the configured middle row to the top or left them there. Immediate and deferred samples were `Engaged` and locked. This meets the investigation threshold below. Next: identify the native caller/event and determine whether a supported secure trigger occurs after the last member anchor write. Do not assume a pet or death triggered these passes; schema 3 does not capture the caller.

SweepyBoop positions Blizzard's existing vertical raid-style friendly party frames outside combat. The goal is correct order when players can act. A temporary swap in `PostRound` or `Complete` needs no fix, even if lockdown persists. Let the existing event-driven layout restore the configured order before the next round. Do not add in-combat repair solely to preserve anchors between rounds.

The earlier phase-aware Shuffle log (Maldraxxus Coliseum) recorded six locked resets: two in `PostRound`, four in `StartUp` and none in `Engaged`. All three observed combat entries had the player in the configured middle row. This explains the reported post-round symptom without establishing that active play is immune to resets.

## Identifying the trigger

Schema 4 adds `caller` to each locked pass: a filtered chain of Blizzard file/line locations captured during the layout, or `unknown`/`restricted`. `handlerReturn` is the first observed relevant container event handler returning in the same frame after that pass, before another pass or its deferred check. `petOwnerToken` is included for a readable friendly `UNIT_PET` token only. These are internal diagnostic post-hooks, not repair triggers. No raw stacks, names or GUIDs are saved.

On build 71586, check `Blizzard_CompactRaidFrameContainer.lua:63` for roster, `:68` for pet, `:72` for world/LFG, and `CompactPartyFrame.lua:36` for the party roster handler. `:207` alone only identifies `TryUpdate`, not its caller. Cross-check the stack against `handlerReturn` and the exact client build. Same-frame proximity alone is not proof; a missing or conflicting signal is inconclusive. Prioritize Engaged passes with a readable wrong order on both samples.

## What warrants a fix

Investigate if the order is wrong when play begins, changes during active gameplay, or fails to recover for the next round. A death report or an anchor-loss count alone is not enough: check the match phase and actual visible order. A preparation delay that resolves before play begins is not a gameplay failure.

Schema 3 and later store each observed locked layout with an active plan in `run.passes`, even during PostRound, Complete or Inactive. Each `immediate` and `followup` has a timestamp, client tick, Blizzard match `state`, lockdown flag, observed round (absent between rounds), visible row/order, binding result, anchor details, current round goal (`expected`) and bound plan order (`plan`). `skipped` indicates a stale follow-up. Repeated calls may share a deferred frame. Check `#passes` against `stats.layouts`; round totals intentionally omit transitions.

Prioritize readable **Engaged** order mismatches persisting into an Engaged follow-up, failed preparation, and mismatches at entry or after recovery. Treat unknown samples as inconclusive. Check for a valid current goal before comparing: a previous plan may remain at a round boundary. Record every phase, not just Engaged. Do not infer death from match state alone.

### Reproduction steps if gameplay is affected

1. Enable vertical raid-style party frames. Under **Raid frames → Sorting**, select an order visibly different from Blizzard's. Use Bottom for the original baseline or Middle for 3v3/Shuffle. Start without other frame movers. Record the client build, addon revision, bracket, Edit Mode sort, player position, sort mode, border and pet settings.
2. During preparation, check the visible player row and click targets. Optionally use `/sbplacement` to confirm a nonzero application count. If placement never applied, diagnose that first; there is nothing to test for persistence yet.
3. Enter actual combat. Gates opening alone do not establish lockdown. Watch for snap-back, gaps, overlaps, detached borders or displaced pets. If practical, exercise a friendly pet summon/dismissal. Note deaths, roster changes and which scenarios actually occurred.
4. After leaving the arena, `/reload` or log out normally to flush SavedVariables. Read the latest `ArenaPlacement` run from disk; no screenshot or command is required. The pre-recovery sample matters: out-of-combat reconciliation can hide a failure.
5. Append a row to the [test log](#test-log). Update the status and next step when evidence changes. Keep observations separate from hypotheses; mark missing data as untested.

| Result | Decision |
| --- | --- |
| No active plan, no locked pass (`0/0`), unreadable sample or missing follow-up | Inconclusive. Get a valid baseline or repeat the unobserved case. |
| Readable bindings and correct units survive a confirmed locked pass | Keep the out-of-combat design for that case. Do not generalize to untested paths. |
| Immediate loss but intact next frame | Check for a burst of writes and visible flicker. Do not equate a transient mismatch with persistent displacement. |
| Loss persists after a round or during early setup only | Accept if the configured order returns before play resumes. No repair work. |
| Visible order is wrong during `Engaged` and still wrong on an `Engaged` follow-up | Save the first mismatch and surrounding callbacks. Establish which write was last before evaluating a repair trigger. |
| Anchors match but the order is wrong | Check current unit tokens, player identity, visibility and policy. Reapplying stale bindings will not fix reassignment. |

## Where to work

| File | Responsibility |
| --- | --- |
| [RaidFrames/ArenaSorting.lua](../RaidFrames/ArenaSorting.lua) | `Plan` / `Assignment` resolve the roster and rows. `Apply` / `Bind` / `Restore` own anchors. `Queue` / `Reconcile` / `OnLayout` handle timing. `Inspect` / `Sample` report results. |
| [Core.lua](../Core.lua) | Public and internal defaults, initialization and profile refresh. `addon.RefreshArenaSorting()` is the entry point. |
| [RaidFrames/Options.lua](../RaidFrames/Options.lua) · [Profiles/Helpers.lua](../Profiles/Helpers.lua) · [Locales](../Locales/) | Sorting tab, legacy setting cleanup and translations. Keep stable profile values separate from translated labels. |
| [SweepyBoop.toc](../SweepyBoop.toc) · [Internal/ArenaPartyLayoutProbe.lua](../Internal/ArenaPartyLayoutProbe.lua) | Retail load list and archived timing probe. The latter is intentionally not loaded. |

`Update.ps1` / `update.sh` deploy the development build and set `addon.internal`. They replace installed addon files; review destination paths before running them. `Publish.ps1` / `publish.sh` exclude `Internal` and its TOC entries, **not** `RaidFrames/ArenaSorting.lua`. A release package therefore lacks the standalone probe. Use the repository checkout for this investigation.

### Settings and scope

| Bracket | Player position choices | Public default | Internal default |
| --- | --- | --- | --- |
| 2v2 | Top, Bottom, Hidden | Off · Bottom | On · Bottom |
| 3v3, including Solo Shuffle | Top, Middle, Bottom, Hidden | Off · Bottom | On · Middle |

Both brackets independently store `Enabled`, `Position` and `SortBy` under `SweepyBoop.db.profile.raidFrames` with prefixes `arena2v2` and `arena3v3`. **Sort By** uses Blizzard's localized **Role / Group / Alphabetical** order and defaults to Group. In 2v2, one teammate remains after fixing the player row, so the saved sort mode has no visible effect. There is no reverse option.

Not supported: horizontal placement, full raid groups, enemy arena frames, dungeons or replacement unit buttons. Horizontal layouts should be left alone. The UI is available to all Retail profiles; only the development build exposes `/sbplacement` and combat tracing.

## How the implementation works

1. **Discover the roster from the displayed buttons.** `Plan` checks arena context, `CompactPartyFrame` visibility and vertical orientation. Read shown `memberUnitFrames` and their actual `unit` attributes. Accept party or raid tokens; identify the player using `player` or `UnitIsUnit`. Require one player and two or three total members, exactly three when `C_PvP.IsSoloShuffle()` reports Shuffle. Reject missing, duplicate or nonexistent tokens. Do not reinstate an `IsInRaid()` veto or use the total group count as the bracket.
2. **Assign rows without changing identities.** `Assignment` starts with deterministic token order and compares at most two teammates using `CRFSort_Role` or `CRFSort_Alphabetical` when requested. If the comparison is unavailable, fails or returns a secret value, retain token order. Insert the player at the configured row. Example: Middle with Group can yield `party1 → 1, player → 2, party2 → 3`. Do not assume member index equals unit token or visual row.
3. **Position independent destinations.** Create up to three persistent noninteractive slot frames under the party container. Start below the title, size each slot to its assigned member and accumulate preceding heights in display order. Preserve fractional offsets. Require positive dimensions, **not identical dimensions**. Anchor each member's `TOP` to its slot's `TOP`; do not chain members or reparent them.
4. **Preserve dependent anchors.** `PreserveRow` redirects direct border and pet references from native members to their original visual rows, preserving points and offsets. Hidden assigns the player last, hides that button and clamps dependent references to the last visible slot. Check border and pet behavior separately from member order. Blizzard may show a hidden button again; continuous enforcement is not guaranteed.
5. **Reconcile outside lockdown.** Initialization, world entry, roster/role/name updates, match transitions, Edit Mode changes, native layout post-hooks and combat exit can request a refresh. `Queue` coalesces notifications with `RunNextFrame`; no timed retry or periodic reconciliation. Member size, visibility and unit callbacks and party visibility changes signal readiness. Validate before release: transient incomplete input keeps existing visible, enabled non-hidden bindings until the next signal. Hidden is restored rather than risk hiding a reassigned teammate. Unchanged valid plans skip layout writes; changed plans restore owned points and rebind. `Bind` snapshots original points; `Restore` checks for owned targets before restoring, so a newer native layout is not blindly replaced. A previously hidden button is shown again if its current unit exists. An apply error stops the sorter and attempts restoration.

**Invariants:** Blizzard owns unit assignment, click actions, auras, member dimensions and roster events. Never set `unit`, replace `flowSortFunc`, reorder native arrays or install a partial assignment. Hidden is the only deliberate visibility override. Do not branch on secret values. Recheck `InCombatLockdown()` at the write boundary, including deferred work. Ordinary timers and post-hooks confer no secure privileges. During lockdown, observe only; reconcile on `PLAYER_REGEN_ENABLED`. Do not introduce proxy rosters, forced state transitions, event reordering or polling writes.

## Blizzard source map

Baseline: `wow-ui-source` Retail **12.1.7 (71586)**, revision `1b7e7107d`. Paths below are relative to `Interface/AddOns/`. These are source observations for this build, **not** promises that internal mixins, frame fields or line numbers remain stable. Recheck against the target client. This baseline is not the recorded build of the live runs.

| Source | What to verify |
| --- | --- |
| `Blizzard_UnitFrame/Shared/GroupFrameVisibility.lua:1–11` and `CompactPartyFrame.lua:1–37,148–181,201–212` | Arena can use the party container even when raid membership is reported. The frame is created on demand. `RefreshMembers` assigns units before calling cached `updateLayoutFunc`; a unit notification can precede the reset. |
| `Blizzard_UnitFrame/Shared/CompactUnitFrame.lua:240–257,520–536` | Unit attributes and native visibility are managed separately. A native visibility refresh may show an existing unit again. |
| `Blizzard_UnitFrame/Shared/CompactRaidGroup.lua:89–160` and `CompactPartyFrame.lua:66–146` | Native member layout rewrites points, chains buttons and uses endpoint frames for the border. The outer layout then anchors pets and resizes the container. Member layout completion is not outer layout completion. |
| `Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.lua:61–74,206–208,485–547` | Roster, qualifying pet, world and LFG events can reach `TryUpdate → CompactPartyFrame:RefreshMembers`. Both containers can refresh on one roster event. Also defines the native comparators. |
| `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua:1630–1637` and `EditModeSettingDisplayInfo.lua:340–346` | Native comparator selection and localized Sort By strings. Use these labels without changing Blizzard's comparator. |
| `Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua:405–413` and `RestrictedFrames.lua:446–498` | `OnShow`, `OnHide` and `OnAttributeChanged` can be wrapped, but none guarantees a callback after the last write. Restricted `SetPoint` requires a protected relative frame handle when passing a frame handle. Do not assume the current ordinary slots qualify. |

## Diagnostic reference

### Saved placement diagnostics (internal only)

The primary report is `SweepyBoopDB.namespaces.ArenaPlacement.profiles[profileName].runs` in `_retail_/WTF/Account/<account>/SavedVariables/SweepyBoop.lua`. WoW flushes it on reload or logout. Read only this namespace as data, never execute the file. The AceDB child namespace follows profile selection but is outside the `db.profile` export payload. Public builds do not record traces.

Arena visits append to the selected profile, oldest first. No automatic pruning: keep all recorded visits, rounds and transitions. WoW rewrites the SavedVariables file from the in-memory database, not by appending text. Reloading inside an arena starts a new segment without replacing the previous one. Each run has a start time, client version/build, `lastStatus`, `stats` and `rounds`. Profile reset or deletion can still remove history. Monitor file growth before introducing a retention policy.

`/sbclear` (internal only) immediately clears all placement diagnostics for the current profile. Recording continues if enabled. Settings and other profiles are untouched. Reload or log out to flush the change to disk.

`/sbplacement` is optional: one compact header and one line per round. `A` = applications, `L` = immediate losses/passes, `N` = persistent losses/follow-ups, `?` = unreadable layouts. `R2 2:2/2/1 4/4 C2` means expected row 2, prep/entry/exit 2/2/1, four losses in four passes, two combat entries. `L1@14>R2@28` means first mismatch at layout row 1 at +14s, recovery at reapply row 2 at +28s.

Read `runs` newest first to find `schema >= 2`, `mode = "Solo Shuffle"` and the requested `startedLocal` date. Each new run stores arena name, instance ID, observed bracket, client build, Unix seconds (`started`, `lastSeen`, and `completed` / `left` when observed) and readable local timestamps (`startedLocal`, `completedLocal`, `leftLocal`). Completion and leaving the arena are separate observations. Missing end times can indicate a reload or incomplete session. Do not infer Shuffle from the bracket alone. Older records are retained without backfilling missing fields.

Rounds include `started` / `ended` and local equivalents, `observedMidRound`, `playerUnit`, position, sort policy and timestamped `statusChanges` (including preparation failures). Read `rounds[i].trace` for the detailed timeline. Each line shows local date/time, fractional seconds since the observed round start, phase, lockdown state, visible top-to-bottom order (`me` plus unit tokens, not names), anchor status and member-to-slot details when sampled. `want:` marks the intended order. `before` samples a change just before replacing bindings; `ready` means the current plan needed no writes; `reapply` is a verified write after combat has already been observed. Repeated identical layout samples collapse, but combat entries/exits are kept. Older traces marked `truncated` may lack intermediate entries; new traces have no length cap. No polling or automatic chat output.

`entries` counts observed combat entries. `first` and `recovery` record the first observed order mismatch and first return to the same goal, including teammate-only swaps. A recovery at `layout` while locked differs from `exit` followed by `reapply` while free. These are observations, not proof of cause. Missing or restricted samples are not recoveries. Lua 5.1 mocks covered both recovery paths, multiple combat cycles, repeated callbacks and a second arena. Saved schema 2/3 runs have been read successfully in live testing. Schema 4 caller attribution was confirmed live for the `UNIT_PET` path on build 71586.

| Output | Meaning |
| --- | --- |
| `applied` | Verified out-of-combat applications, not rounds. If zero, read the reason first. |
| `lost at locked layout X/Y` | Immediate anchor mismatches / locked member layout passes observed with an active plan. Unreadable passes are reported separately, not evidence of success. |
| `lost next frame X/Y` | Losses still present / completed deferred checks **of immediate losses**. Multiple passes can share a next frame. Plan changes or leaving arena can skip a follow-up. Check the sample's locked/free flag. |
| `m1:player->s3=party` | Member 1 represents `player`, expected slot 3, actually anchored to the party container. `sN` denotes a slot and `mN` a native member. |
| `ok`, `lost`, `changed`, `unknown` | Expected binding; wrong anchor; unit/visibility mismatch without anchor loss; unreadable data. |

`run.stats` retains `first`, `immediate`, `nextFrame` and `exit` samples when available. An intact later binding does not rule out earlier loss. There is no periodic sampler; silent changes between notifications can be missed.

[Internal/ArenaPlacementHistory.lua](../Internal/ArenaPlacementHistory.lua) stores all observed rounds. Only `/sbplacement` limits its display to the latest six rounds of the current or most recent visit. `R` numbers restart at 1 on a new visit and reflect observed match-state transitions, not guaranteed official round numbers. `want` is planned player row; `prep` is the measured row at the last verified binding before first combat, not proof it survived. `enter` is the first combat entry, `layout` the latest locked layout and deferred row, `exit` the latest pre-reconcile combat exit. `first` records the first observed mismatch and seconds since the round was observed. `lost` counts anchor mismatches / passes. Rows are ranked by scaled frame tops (`H` hidden, `?` unreadable, `-` absent). `slots` shows each slot's `IsProtected()` result: `E` explicitly protected, `P` protected, `-` not protected, `?` unknown. This alone does not prove secure eligibility. Mock tests covered a six-round run, a round-2 displacement, unreadable coordinates, late size readiness and repeated identical roster updates without extra writes. Live attribution of a **persistent** Engaged mismatch remains pending.

### Historical timing traces (archived)

The former `/sblayout` probe is no longer loaded. This key explains the historical timing runs below, not the current report.

- The probe post-hooks `CompactRaidGroup_UpdateLayout` for the arena party container. No polling, anchor inspection, secure wrapping or positioning. `locked` counts **visible native calls**, not lost bindings. Hidden/unknown totals cover both combat states. Check combat entries, unlocked calls and hook readiness before interpreting a zero.
- Detail lines retain the first and latest two visible locked calls. `?` is an unavailable caller hint; `members N/M` and `pets N/M` are watched/total buttons, not visible counts. Hooks are installed outside lockdown. Incomplete coverage makes missing signals inconclusive.
- Read left to right around `> layout >` within ±250 ms. `m1` / `p1` identify member/pet buttons; `+`, `-`, `.unit` mark show, hide and unit-attribute notifications. No unit values are read. A standalone `-` means no signal; `...` means truncation. Another `layout` marks a burst.
- `raid:pet` or `party:roster` marks the return of that Blizzard frame's event script. Plain `pet`, `roster`, `lfg` etc. mark the probe's own event delivery, which may be later. Several markers can represent one event. `size` is `OnSizeChanged`; `layout-end` and `refresh-end` mark returns from `updateLayoutFunc` and `RefreshMembers`. These are observations, not proof of causality or secure execution.
- `followed by` counts each signal category at most once per visible locked layout, while still locked, within 250 ms and before the next party layout. It includes passes omitted from detail lines. Detailed windows can overlap; compare aggregate counts to `locked`, not combat entries.

## Validation and remaining work

**Historical Lua 5.1 mock coverage** (not an in-game result or a checked-in test suite): all 21 position/sort combinations in both builds, profile defaults, deferred changes and restoration, combat races, inaccessible values, incomplete rosters, raid aliases, player changes, mixed fractional sizes, zero-size recovery, border/pet dependencies and simulated overwrites. Startup passed with a ready roster in preparation and with lockdown followed by combat exit. Probe mocks covered filtering, late loading, hook reuse, ordering, time windows, missing stack traces, reset/disable, deduplication and one alert for 100 locked calls.

- [x] Confirm a persistent visible mismatch during active gameplay (Mugambala R3, schema 3).
- [ ] Collect a schema 4 `Engaged` mismatch still present on an `Engaged` follow-up. For each burst, compare `caller`, `handlerReturn` and the immediate/follow-up samples. Report missing evidence rather than assuming a cause. Continue coverage in ordinary 2v2 and 3v3.
- [ ] Verify a preparation reload and a full Shuffle rotation with changing teammates, no stale assignments and the configured player row. Confirm a reload that starts locked defers placement until combat ends.
- [ ] Check every visible click target, Hidden and its restoration, role/name ordering, pet and border settings on/off, profile changes, disable/re-enable, arena exit and horizontal no-op. Verify normal party geometry returns without a reload.
- [ ] Check Lua errors and blocked actions. If needed, note prior values, use `/console scriptErrors 1` and `/console taintLog 1`, reload, reproduce, inspect `Logs/taint.log` and restore prior settings. If the display breaks, disable sorting and reload outside combat. Keep diagnostics out of public gameplay.
- [ ] **Only if persistent visible displacement during active gameplay is demonstrated:** validate a genuine secure trigger after the final native write and verify restricted anchor eligibility. Configure any handler, references and complete assignment outside combat; restrict its job to rebinding known members, not computing policy. Compare the same failing case before and after. Without a reliable trigger, document the preparation/post-combat limitation rather than claiming continuous enforcement.

## Test log

All historical live client builds were unrecorded. The first four runs were timing-only, with no custom anchors; their brackets and detailed settings were not recorded. No historical row establishes click or taint safety. Counts below are per reported sample, not a combined rate.

| Date / run | Observed evidence | Interpretation / action |
| --- | --- | --- |
| 2026-12-27 · timing 1 | 5 combat entries; visible locked 2, unlocked 0; hidden/unknown 0/0. First locked call 14.11 s after the last tracked `PLAYER_REGEN_DISABLED`. | Layout can run well after combat starts. The last event is not necessarily the cause. |
| 2026-12-27 · timing 2 | 3 entries; locked 4, unlocked 0; hidden/unknown 0/0. Only #3 and #4 visible: both `TryUpdate`, 5/5 members watched, `raid:pet,pet` after layout, no later member notifications. #4 followed #3 within 250 ms. | Likely pet-related burst. Player-member notifications alone did not cover these passes. |
| 2026-12-27 · timing 3 | 2 entries; locked 0, unlocked 10; hidden/unknown 0/0. Pet-frame, size and layout-end all 0. | No eligible locked sample; repeat rather than concluding the callbacks never fire. |
| 2026-12-27 · timing 4 | 4 entries; locked 4, unlocked 2; hidden/unknown 0/0. Pet-frame 0/4, size 1/4, layout-end 4/4. #3 `TryUpdate`, members and pets each 5/5: p3–p5 unit notifications **before** layout, then `layout-end, refresh-end, raid:roster, layout, layout-end, refresh-end, party:roster, roster`. Final sample detail unavailable. | Neither pet nor size notifications covered all passes. Completion post-hooks do not grant secure execution. |
| 2026-12-28 · Shuffle 1 | `waiting for 2 or 3 players`, applied 0. The old guard combined raid membership and total group count. | Exact failing condition not isolated. Switched to shown friendly buttons, `UnitIsUnit` and a three-member Shuffle requirement. |
| 2026-12-28 · Shuffle 2 | `waiting for uniform member sizes`, applied 0. The old check combined nonpositive and unequal sizes. | Removed equality requirement; use each member's positive dimensions. |
| 2026-12-28 · Shuffle 3 | Player confirmed placement in the last two rounds after the sizing change. No locked pass counts reported. | Placement confirmed for those rounds only. Next: capture binding persistence and live reload timing. |
| 2026-12-28 · Shuffle round 2 | Player appeared at the top instead of the middle in round 2 only. Not reproduced in subsequent play. No trace or confirmed onset relative to lockdown. | Intermittent, unresolved. On recurrence, compare preparation and mid-round `/sbplacement` output before reloading; do not infer an anchor reset from position alone. |
| 2026-12-28 · Shuffle, cumulative `/sbplacement` | Applied 15; lost at locked layout 28/28, lost next frame 28/28, unreadable 0. At `119516.69 layout locked lost`: `m2:raid2->s1=m1 m1:raid1->s2=party m3:raid3->s3=m2`. At `120107.97 exit free ok` the expected order was `raid1 / raid3 / raid2`; status later showed `raid2 / raid1 / raid3` and `now: ok`. | First loss is consistent with slot 2 moving to the top. The exit sample uses a different assignment, not proof of recovery for that loss. No per-round attribution. |
| 2026-12-28 · Shuffle, visual observations | Some rounds began in the configured order and later swapped. In other rounds an incorrect order corrected itself during the same round; initial order in those rounds is unknown. | No paired trace. Distinguish native layout resets from reapplication after a temporary combat drop. Record the full visible order and first recovery, not only player row and last exit. |
| 2026-12-28 · Shuffle after event-driven preparation fix | No visible repro reported. Installed files match `4193f05` (older summary). R1/R2/R6 show prep and entry row 2. R1 exit row 1 at +241.2s, no locked layout recorded. R6 `layout:1>2`, exit 2, lost 4/4. Aggregate applied 16, locked loss 14/14, deferred loss 14/14, unreadable 0. Status: two shown, player raid2, now lost. | Correct preparation in shown rounds; anchor loss persists. Partial roster and older summary do not establish active-play duration or recovery cause. Repeat with full timelines. |
| 2026-12-28 · 12.1.7 (71586) · Ruins of Lordaeron, Solo Shuffle, 09:16:59–09:36:29 local | Middle / Group. All six rounds recorded row 2 at final prep and first combat entry. R3 ended 09:28:03; 09:28:07 exit showed `raid1/raid2/me lost`; 09:28:08 R4 prep `raid1/me/raid3 ok`. R6 +0.272s `next free raid1/raid2/me lost` then `prep free raid1/me/raid2 ok` at the same timestamp. User saw a brief swap after a teammate died; death not logged. | 12 applications, 24/24 immediate and 24/24 deferred anchor losses, 0 unreadable layouts. Only 12 passes attributed to rounds (0/4/2/0/2/4); retained locked layout lines at round boundaries. `Sync` omits post-round/complete samples except exit. Do not count these as 24 visible gameplay failures. Preserve transition samples and distinguish match phases before deciding on combat repair. |
| 2026-12-28 · 12.1.7 (71586) · Maldraxxus Coliseum, Solo Shuffle 10:16:46–10:25:37 local, schema 3 | Middle / Group. R1–R3 all entered combat in row 2; R4 recorded preparation only. Six locked passes in two bursts: two PostRound at 10:22:19 (R2 end, row 1 still at 10:22:23 exit; R3 prep row 2 at 10:22:25), four StartUp at 10:25:17 (R4 +0.271s prep row 2). All six lost anchors immediately and at follow-up; none Engaged. | Player reported an enemy death; no death events recorded. Round-end displacement does not require a friendly death. No observed active-play mismatch; continue testing Engaged paths. |
| 2026-12-28 · 12.1.7 (71586) · Mugambala, Solo Shuffle 10:42:49 local, schema 3, partial save | R3 Middle / Group: prep 10:47:24, entry 10:48:04 and re-entry 10:48:43 correct. At 10:48:57 and 10:49:02, two calls per burst; all four Engaged and locked, `raid2/me/raid3` expected vs `me/raid2/raid3` observed. Native anchors restored. Follow-ups at +119 ms and +58 ms still wrong and locked. Six other passes were StartUp. | Wrong observations span 4.608s; not continuously sampled. R3 ended 10:50:12, no recorded R3 recovery. Trigger unknown. Investigate active-play repair separately from accepted transition flicker. |
| 2026-12-28 · Mac · 12.1.7 (71586) · Nokhudon Proving Grounds, Solo Shuffle 13:08:35 local, schema 4, partial | Middle / Group. R1–R3 prep and all 7 combat entries in row 2; R4 prep only. 14 applications, 14 locked passes in 5 bursts (4 PostRound, 10 StartUp). No Engaged passes. | No active-play mismatch observed. The separate 13:55:44 `Arena` visit had no applications or passes; excluded from Shuffle counts. |
| 2026-12-28 · Mac · 12.1.7 (71586) · The Tiger's Peak, Solo Shuffle 14:20:47–14:37:21 local, schema 4 | Middle / Group. All 6 preps and 11 combat entries in row 2. 29 applications, 32 locked passes in 11 bursts (16 PostRound, 14 StartUp, 2 Engaged). R6 14:37:21, both calls at tick 16406.553: expected `raid2/me/raid3`, saw `me/raid2/raid3`. Both follow-ups at 16406.585 were correct, still Engaged and locked; Complete exit also correct. | `party1` and `raid2` pet tokens. Order recovered in 32 ms despite lost slot bindings, without an intervening addon reapply. No evidence of persistent displacement or visible flicker. |

Across both Mac runs, all 46 passes lost slot bindings on both samples. All had `Blizzard_CompactRaidFrameContainer:68 → :207` and `raid:UNIT_PET`, consistent with the 71586 source. This identifies the layout path, not what caused the pet events or the older Mugambala reset. Startup samples without a current goal are not scored. No visible break reported; click and taint checks untested. Review checkout `3974ebd8` includes `e610ad27`; live addon revision not logged.

For each new run record **date, client build, addon revision, bracket/round, settings, actions actually exercised, counts, first mismatch and surrounding trace, visual/click/taint results, and next decision**. Preserve failures and what fixed them; link a trace when available. Update the opening status and source references as the implementation evolves.
