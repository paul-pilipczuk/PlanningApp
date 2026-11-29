# Planning 0.6 — Task experience

The 0.6 series improves task usability and introduces optional task progress. This document records the implemented behavior, release checkpoints, and validation. Arbitrary nested subgroups and subgroup-derived numeric progress remain future scope.

## Versions

- [0.6.3 — Adaptive controls and task usability](#v0-6-3)
- [0.6.2 — Easier drops and lighter dragging](#v0-6-2)
- [0.6.1 — iOS 17 drag geometry](#v0-6-1)
- [0.6.0 — Task usability and optional progress](#v0-6-0)

<a id="v0-6-0"></a>

## 0.6.0 — Task usability and optional progress

November 17, 2026 · Version 0.6.0, build 14 · [PR #9](https://github.com/paul-pilipczuk/PlanningApp/pull/9)

The initial usability checkpoint describes build 10, the progress checkpoint describes build 11, the keyboard/header follow-up describes build 12, the adversarial-review follow-up describes build 13, and the final pushed-head correction describes build 14. Earlier local-only checkpoints retain their original context; the owner subsequently authorized push, review, and squash merge.

### Initial usability checkpoint — build 10

#### Behavior

Real-user testing found that tapping task text could accidentally complete a plan. Active and Completed now have separate targets: the circle changes status, while task text opens details. The completion target is at least 44 points and has an explicit accessibility label. Active's existing drag interaction and trailing controls remain available.

Empty Active content is one full-area Add task button for touch and assistive technologies. It shows “No plans yet” and a short tap instruction, without an illustration or an additional Add button. The Active heading and its circular Add button also start creation. Floating navigation remains usable. Completing the final active task restores the large heading and expanded navigation.

Title's Done key dismisses the keyboard without saving. A labelled keyboard-down control is available while editing the title or multiline description. Descriptions retain Return for newlines; scrolling can dismiss the keyboard interactively.

The Group selector includes **New group**, opening a small form with Cancel and Create. Empty or duplicate names cannot be created. A successful save selects the new group; cancellation retains the previous selection. Group saves remain immediate, so cancelling the task afterwards does not remove a created group. A failed group save leaves the form open with feedback.

Weekly notifications now expose **Day** and **Time** together. Weekdays use localized names and the calendar's first-day ordering. Switching to Daily hides Day without clearing the stored weekly choice. The task editor and standalone notification form share the same controls. Existing reminder scheduling, completion cancellation, and repeat behavior remain intact.

#### Continuity and scope

There is no task schema migration, subgroup model, progress calculation, or new dependency in this batch. Preserve local saves, rollback, copied-task identity, cancellation/scroll retention, cached collections, lazy rows, and revision-based task animations from 0.5.5.

This work stays on `0.6.0-task-usability` as focused local commits. The owner requested **no PR yet**; a larger 0.6.0 PR will follow later work.

#### Validation

Checked November 14, 2026 with Xcode 26.6 (17F113), the iOS 26.5 SDK, and an iOS 17 deployment target. Unit and UI runs used separate simulator destinations.

| Check | Result | Local evidence |
| --- | --- | --- |
| Full unit suite, iOS 26.5 | 42 passed | `/tmp/planning-060-unit.xcresult` |
| Full unit suite, iOS 17.2 | 42 passed | `/tmp/planning-060-ios17-unit.xcresult` |
| Existing UI regressions, iOS 26.5 | 18 passed | `NavigationUITests` in `/tmp/planning-060-ui.xcresult` |
| Final usability scenarios, iOS 26.5 | Six passed | `/tmp/planning-060-usability-final.xcresult` |
| Narrow iPhone SE, iOS 17.2 | Six usability scenarios plus drag passed | `/tmp/planning-060-ios17-ui-final.xcresult` |
| Release iPhone device-SDK build, signing disabled | Passed | `/tmp/planning-060-release.log` |

All 24 UI scenarios at this checkpoint passed across the existing-regression and final-usability runs. The first UI runs exposed test-query issues: a new group appeared below the lazy list's visible content on SE, and tapping the outer switch label did not activate the native switch. The corrected tests use a memory-only empty Active fixture and tap the switch thumb. Initial failure bundles are retained; the final usability runs supersede those queries.

Visual review covered the light New group form and keyboard-down control, dark weekly controls on current iOS and narrow iOS 17, Active/Completed at large accessibility text sizes, and settled empty Active layouts on both devices. Empty captures initially caught the tab-title crossfade; capture now precedes that transition. The final empty-page checks passed again in `/tmp/planning-060-empty-final.xcresult` and `/tmp/planning-060-ios17-empty-final.xcresult`.

Code review checked separate completion/detail hit areas, group selection on Cancel/save failure, existing copy/archive/delete routes, reminder bindings, and the empty-page transition. Store projections, persistence, and notification scheduling logic are unchanged. Drag/scroll callbacks retain cached reads and threshold-only publication, without new per-frame collection transformations. Existing cache correctness, purge, revision, and collection benchmarks remain in the passing unit suite; no new phone-performance claim is made.

#### Phone test checklist

1. Tap several Active task titles/descriptions, then Cancel details. Verify no task completes. Complete only through the circle; repeat the split in Completed.
2. Keep the existing drag, swipe, Copy, Archive, and confirmed Delete flows working. Cancel an editor/copy from a scrolled page and check its position is retained.
3. With no Active tasks, tap near the top, center, and bottom of the empty content and the Active heading. Cancel each draft. Verify the top Add and all four tabs remain usable. Complete the last task and repeat.
4. Edit a title and tap Done; use the keyboard-down control for a multiline description. Neither action should save the draft.
5. Choose New group in the selector, cancel it, then create a unique group. Verify selection, duplicate-name feedback, and saved grouping after relaunch.
6. On a real saved task, configure Weekly with a weekday and time, save/reopen, and check delivery with permission enabled. Change to Daily and back. Complete the task and verify reminder cancellation.
7. Check light/dark, large accessibility text, VoiceOver's separate completion/details targets and empty-page action, Reduce Motion, and Reduce Transparency. Compare interaction smoothness on a supported older iPhone with Low Power Mode off and on.

Simulator checks do not establish notification delivery, VoiceOver focus quality, or physical-phone frame rate and battery behavior.


<a id="v0-6-0-task-progress"></a>

### Task progress checkpoint — build 11

November 15–16, 2026 · Still local-only; no push or PR

#### What to try

**Task progress** starts off. Enable it in Settings to expand **To do** and **In progress**. **Edit labels** opens a draft editor with native Edit controls for reordering/removal and ordinary label rows for renaming. Add custom labels and remove either or both defaults, keeping at least one nonempty, uniquely named label. Save applies the complete configuration; Cancel discards draft edits. The first label starts new tasks.

Each task group, including General, uses the saved progress-label order. Progress subgroups and cards are lightly indented beneath clearer group headings. Compact nonempty headings and 44-point empty drop areas fit more tasks without shrinking text or controls. Heading hit regions remain at least 44 points high, with deterministic selection where expanded regions touch. Tasks retain manual order within a label. Empty task groups remain available as drop targets; an empty progress subgroup has a labelled drop area. Cards show only a thin bar; subgroup headings provide visible labels, and accessibility values retain the full label.

Task details offer a stepped slider for the configured labels. The selected label sits below the slider so long names and larger text cannot push the thumb away during a drag. One-label configurations show the label without an unusable zero-range slider. The bar expresses ordinal label position without estimating a percentage of work or time: To do is empty, In progress is halfway with the two defaults, and only actual completion fills the bar. The completion circle remains separate.

Drag within a subgroup to reorder. Drag onto another progress subgroup, including one in another task group, to apply that label and group. Drop onto a task-group heading to change group while retaining progress. General and empty groups can receive tasks. Destination highlighting and the lifted card preview the choice; group/progress assignments apply on release so source sections do not collapse and move targets under the finger. Tasks keep the same identity across all groups. A failed final save restores group, progress, and order together.

Turning progress off hides the controls while retaining labels/assignments and ordinary stored manual order. Re-enabling resumes progress ordering. Completion, archive, restore, and reopening retain the original task's marker; Copy creates an independent task at the starting label. Progress metadata does not cancel or reschedule a pending reminder. Completed remains in place; routing completion directly to Archive is a future discussion.

Successful archive/restore/delete actions now show a short opaque status message above navigation, such as **Moved to Archived**. It clears after three seconds, or six with VoiceOver, and can be tapped to dismiss. It contains no long task title, does not truncate, and does not shift the page header or navigation. Actual save errors remain visible and wrap fully.

#### Data and performance

Snapshot schema 4 stores the enable flag, ordered label UUIDs/names, and task marker references together. Older supported snapshots and legacy task arrays load with progress disabled. Renaming preserves stable references. Removing a used label reassigns its tasks to the first remaining label only when the candidate snapshot saves successfully, including completed/archived records. Unknown legacy references resolve to the starting label; corrupt configurations and unsupported newer files stay protected from overwrite.

Task/group/progress moves save atomically. Draft settings, failed writes, archive state, reminder fields, and task IDs retain their existing protection. Global presentation rows keep stable task identities across group transfers, and caches are bounded to current data, invalidated on relevant mutations, and purgeable. No per-row timer, network dependency, or continuous disk save is added. See [the measured tradeoffs](PERFORMANCE.md#v0-6-progress) for cold and repeated-read evidence; these are not phone frame-rate or battery results.

#### Validation

Validation uses Xcode 26.6 (17F113), iOS 26.5 SDK, and the iOS 17 deployment baseline. The full current-iOS UI run passed before the final spacing-only polish; focused checks repeat the affected drag, layout, accessibility, and navigation paths afterwards.

| Check | Result | Local evidence |
| --- | --- | --- |
| Full unit suite, iOS 26.5, Release | 67 passed | `/tmp/planning-progress-complete-unit.xcresult` |
| Full unit suite, iOS 17.2 | 67 passed | `/tmp/planning-progress-handoff-ios17-unit.xcresult` |
| Full UI suite, iOS 26.5 | 32 passed | `/tmp/planning-progress-final-all-ui.xcresult` |
| Compact-layout focused UI, iOS 26.5 | 10 passed | `/tmp/planning-progress-compact-current.xcresult` |
| Compact-layout focused UI, narrow iOS 17.2 | 10 passed | `/tmp/planning-progress-compact-ios17.xcresult` |
| Final device-SDK Release build, signing disabled | Passed | `/tmp/planning-progress-handoff-release.log` |
| Same-fixture Release benchmarks | Recorded cold/warm and enabled/disabled costs | [Performance evidence](PERFORMANCE.md#v0-6-progress) |

The UI coverage includes all earlier task/keyboard/group/reminder, copy/archive/delete, scroll/header, preference, and navigation cases, plus default-off progress, custom-label drafts, native editing, one-label configuration, disable/re-enable, detail sliders, cross-subgroup/group drops, and light accessibility layouts. Unit coverage additionally verifies legacy migration, corrupt/future snapshot protection, stable identities/order, cache purge, failed-save rollback, reminder continuity, and group/progress persistence.

Review caught and fixed eager transfer layout shifts, a growing label moving the slider thumb, and a coalesced first scroll event missing navigation collapse. Native UI query corrections and test scroll preparation are retained in earlier failure bundles. In the narrow cross-group test, the preparatory scroll now stops before starting the task drag instead of carrying the source beneath the compact header. No diagnostic views, logging, or accessibility overrides remain in the app.

Visual review confirmed the compact nested layout and unlabeled bars on iPhone SE, the light large-text slider with its full label below the thumb, and the short status message above stable navigation. All 34 public local documentation links/anchors resolve.

Focused commits separately cover the model, Settings, feedback, task controls, reliable scroll baseline, bounded drag/cache work, slim bars, group transfers, and layout polish. Internal planning remains local-only. Actual phone smoothness, notification delivery, haptics, and VoiceOver focus/actions remain in the checklist below.

#### Phone checklist

1. Upgrade your normal saved data: progress should be off, tasks/groups unchanged, and the initial 0.6 usability fixes retained.
2. Enable progress, rename/add/remove/reorder labels, cancel a draft first, then Save. Check that old assignments survive renaming and that the first saved label starts new tasks.
3. Move a task with the detail slider, then drag it within a subgroup, across progress subgroups, to another task-group heading, and into another group's progress subgroup. Check the bar, details, group, and saved position after relaunch. Use the detail Group selector for destinations outside the visible drag area.
4. Check empty subgroup/group targets and General. Confirm that the drop target stays still until release and that task text still opens details without completing it.
5. Disable and re-enable progress; verify retained labels/markers. Complete, reopen, archive/restore, and Copy tasks; only the circle changes completion and copies start at the starting label.
6. Use a long custom label at larger text sizes. Check that the slider stays under your finger, text wraps between words, and slim task cards have no repeated label. Try VoiceOver's progress actions and the Group selector as alternatives to dragging.
7. Archive/restore/delete a disposable task and verify the status message clears. Verify both appearances, Reduce Motion/Transparency, haptic preference, real reminder delivery, and Low Power Mode off/on on the same phone/data.

Keep all work local until owner testing. This batch does not remove Completed or define subgroup-derived numeric completion.


<a id="v0-6-0-keyboard-polish"></a>

### Keyboard and header follow-up — build 12

November 16, 2026 · Local-only; no push or PR

Opening progress-label forms produced **Invalid frame dimension (negative or non-finite)**. A captured and symbolicated runtime backtrace identified SwiftUI's `InputAccessoryBar` sizing. The keyboard-down control now sits in a shared form footer above the keyboard, avoiding that accessory path while preserving its 44-point target, accessibility label, standard keyboard suggestions, and dismissal without saving. Task and New group forms use the same control. Label names retain multiline layout and existing empty/duplicate validation, Save, and Cancel behavior.

The floating navigation's selection geometry also handles transient zero, negative, and non-finite width proposals. Ordinary tab dimensions and selection offsets remain unchanged. The compact Settings title uses its page background, removing the distinct gray material strip while retaining the large-to-compact transition and soft scroll edge.

The owner's iPhone also logged **The variant selector cell index number could not be found** while typing with the standard keyboard. The exact message is present in Apple's `TextInputUI` framework on the connected iPhone Air/iOS 26.6.1. It has not been reproduced in simulator logging; this is a separate device diagnostic, not a confirmed fix. Keep keyboard suggestions enabled and retest on the phone. No console filtering or private keyboard API is added.


#### Follow-up validation

| Check | Result | Local evidence |
| --- | --- | --- |
| Full unit suite, iOS 26.5 | 69 passed, including two new navigation geometry regressions | `/tmp/planning-label-frame-unit.xcresult` |
| Navigation unit suite, iOS 17.2 | 16 passed | `/tmp/planning-label-frame-ios17-unit.xcresult` |
| Label, group, and task keyboard scenarios, iOS 26.5 | Three passed | `/tmp/planning-keyboard-footer.xcresult` |
| Header/tab, label validation/dismissal, and large-text scenarios, iOS 26.5 | Four passed | `/tmp/planning-label-fixes-current.xcresult` |
| Same affected keyboard/header/label scenarios, narrow iOS 17.2 | Six passed | `/tmp/planning-label-fixes-ios17.xcresult` |
| Device-SDK Release build, signing disabled | Passed | `/tmp/planning-label-fixes-release.log` |
| Identical label-editor flow with live runtime logging | Four frame faults before; zero after the footer change | `/tmp/planning-label-warning-comparison.json` |

The new label test covers empty/duplicate validation, preserving text after keyboard dismissal, and cancelling without changing the parent draft. Visual inspection covered compact Settings headers in light/dark at accessibility text size, the keyboard footer on narrow iOS 17, and the light New group form on current iOS. Review confirmed no task-store, persistence, notification, drag-cache, or progress-order changes. The geometry tests fail with the previous unguarded calculation and preserve normal tab dimensions after the fix.

Phone retest: open Add label and type with the standard keyboard, dismiss/reopen input, save a custom label, and cancel another draft. Recheck task/group input and scroll Settings in both appearances. The simulator evidence resolves the reproduced frame warning; the separate variant-selector message still needs confirmation on the owner's iOS 26.6.1 device.


<a id="v0-6-0-adversarial-review"></a>

### Adversarial-review follow-up — build 13

November 17, 2026 · [PR #9](https://github.com/paul-pilipczuk/PlanningApp/pull/9)

The full release diff was reviewed for data loss, migration/corruption protection, reminder lifecycle, stale state, drag targets and cancellation, accessibility, and resource use. Three agent passes examined persistence/reminders, dragging/navigation, and editors/accessibility; the implementation author reviewed the resulting fixes. These are implementation reviews, not independent human approval.

The review identified and fixed:

- **Unrelated edits rescheduled reminders.** Saving only progress, group, or description could recreate a one-shot reminder. The store now reconciles only when the reminder schedule or notification title changes. Metadata edits also leave an already queued reminder operation valid. Completion/archive/delete still use their existing cancellation paths.
- **Unknown progress references blocked editing.** Supported saved tasks displayed the starting label but submitted an unknown stored UUID, so Save silently failed. Enabled details now save the displayed fallback; disabled details preserve hidden metadata by leaving it untouched. Opening a fallback task does not count as a user edit.
- **General row drops rejected orphan references.** Saved tasks whose groups are missing display in General, but their raw UUID could make a visible row target invalid. Displayed membership now drives explicit drop validation, positioning, and cached destination lookups. Existing same-raw-group reordering and unrelated saved references remain intact.
- **Interrupted drags lacked cleanup.** Gesture cancellation, an inactive scene, or disappearing content now clears the lifted preview and restores transient order to the latest saved state without applying a pending transfer or writing a preview. Late inactive/cancelled callbacks cannot become task taps. SwiftUI's success-only end callback and automatic gesture-state reset are described in [Apple's gesture lifecycle guidance](https://developer.apple.com/documentation/swiftui/adding-interactivity-with-gestures).

New regressions cover reminder idempotency and pending work, orphan-target insertion and General append order, displayed-cache freshness after moves/configuration/reload/purge, rollback without writes, retaining intervening saved edits, fallback editing with progress on/off, and actual keyboard dismissal without saving a draft. The corruption matrix also checked duplicate task/group/marker identities, unsupported versions, missing schema-4 configuration, empty labels, and folded duplicate label names; failed loads remain protected from writes.

All 19 original local checkpoints were reworded to Conventional Commits with identical code trees and preserved authorship. README/agent guidance and benchmark references were updated to match. Further review fixes use focused Conventional Commits; the versioned PR is squash-merged with a conventional subject and its source branch removed.


#### Build 13 review validation

Xcode 26.6 (17F113), iOS 26.5 SDK, iOS 17 deployment baseline; November 17, 2026.

| Check | Result | Local evidence |
| --- | --- | --- |
| Full current-iOS unit suite, Release with testability enabled | 76 passed | `/tmp/planning-060-reviewed-release-unit.xcresult` |
| Full iOS 17.2 unit suite | 76 passed | `/tmp/planning-060-reviewed-ios17-unit.xcresult` |
| Full current-iOS UI suite | 38 passed | `/tmp/planning-060-reviewed-full-ui.xcresult` |
| Final keyboard-only gesture checks, current iOS | Two passed | `/tmp/planning-060-keyboard-final-current.xcresult` |
| Narrow iOS 17.2 affected UI | Eight initial passes; sole gesture-harness failure superseded by two passing keyboard follow-ups | `/tmp/planning-060-reviewed-narrow-ui.xcresult`, `/tmp/planning-060-narrow-keyboard-final.xcresult` |
| Device-SDK Release build, signing disabled | Passed | `/tmp/planning-060-reviewed-device-release.log` |
| Unchanged pre-fix checkout with new regressions | Reminder rescheduling and both General insertion/order regressions fail as expected; pending-work safeguard passes | `/tmp/planning-060-review-baseline-red.xcresult` |
| Public local documentation links/anchors | 34 resolved | README, changelog, testing methodology, and minor-series documents |

The narrow runs together cover all nine targeted scenarios. The first interactive-keyboard queries started inside the obscured area of the form's accessibility frame; a later long gesture also dismissed the native group sheet on iOS 17. The final gesture starts above the keyboard footer and ends within the keyboard, keeping strict checks for keyboard/footer dismissal, preserved draft text, and no save. Both corrected keyboard cases passed on both platforms. App source did not change for these query corrections.

Release collection benchmarks, persistence rollback, corruption protection, cache freshness/purge, and neighboring archive/copy/completion/reminder flows remain in the passing suites. No physical-phone frame-rate, energy, or full accessibility audit is claimed. The PR records the final pushed-head review before its matching-head squash merge.

#### Remaining phone checks

- Start a drag, interrupt it with an app/scene change, return, and verify the task is visible with saved order and no accidental destination or details sheet. Store rollback and successful-drop regressions are automated; actual system-interruption feel still needs phone validation.
- Verify VoiceOver focus/actions, haptics, real reminder permission/delivery, and low-power interaction smoothness on the same phone/data.
- Retest the separate per-character TextInputUI variant-selector diagnostic on the owner's standard keyboard. It is documented, not claimed fixed by simulator tests.


<a id="v0-6-0-pushed-review"></a>

### Pushed-head correction — build 14

November 17, 2026

The requested post-push subagent review checked exact PR head `60169182083ccc970da2c16607dfee3e4253d014`. Both the store and drag reviewers found an additional uncovered P2 path, recorded in [the PR review](https://github.com/paul-pilipczuk/PlanningApp/pull/9#pullrequestreview-5948976616): two tasks sharing a missing raw group reference and a progress label could lose the held drag's source after a same-lane downward reorder. The earlier passing suites did not exercise continuing that drag into another label.

Same-lane end reordering now finds the last task in the source's current displayed label and retains the source's raw group and stored progress fields. It neither normalizes an orphan reference during the held gesture nor jumps an already-last task into a later label. The shared drag path uses this operation; explicit group/label transfers still apply together on release. Disabled-mode raw-group ordering is unchanged.

Two new store regressions fail against the previous implementation. A new UI case also fails before the fix: it slowly drags the first orphan task past its same-group peer and continues to In progress before releasing. The correction passes the store regressions and the continued-drag case on current iOS. A remaining narrow iOS 17 simulator continuation failure is tracked below rather than claimed fixed. The memory-only Debug fixture adds `-orphaned-pair` for this path.

Build 13's full 38-scenario UI evidence is retained above. Build 14 repeats the complete unit suites and affected default/progress/orphan drag and slider scenarios on both platform generations; it does not claim a new full 39-scenario UI run or physical interruption testing.


#### Build 14 validation and known follow-up

| Check | Result | Local evidence |
| --- | --- | --- |
| Full current-iOS unit suite, Release | 78 passed | `/tmp/planning-060-final-release-unit.xcresult` |
| Full iOS 17.2 unit suite | 78 passed | `/tmp/planning-060-final-ios17-unit.xcresult` |
| Current-iOS affected drag/slider scenarios | Six passed | `/tmp/planning-060-final-drag-ui.xcresult` |
| Final continued-drag case, current iOS | Passed | `/tmp/planning-060-pair-release-current.xcresult` |
| Narrow iOS 17.2 affected scenarios | Five ordinary passes; scoped expected failure retained, with details-slider fallback passing | `/tmp/planning-060-final-narrow-drag-ui.xcresult`, `/tmp/planning-060-pair-fallback-verified.xcresult` |
| Final device-SDK Release build, signing disabled | Passed | `/tmp/planning-060-final-device-release.log` |
| New store and continued-drag regressions before the fix | Fail as expected | `/tmp/planning-060-orphan-lane-red.xcresult`, `/tmp/planning-060-orphan-pair-ui-red.xcresult` |

**Known follow-up: narrow iOS 17 simulator orphan-pair continuation.** On the tested iPhone SE/iOS 17.2 layout, continuing a held drag between tasks with missing saved group references still does not apply the next progress label. The tasks remain intact. This is a narrow legacy-reference interaction, not a general task-editing or persistence failure. The owner reported successful phone testing and readiness to use follow-up patches; this remaining edge is retained for a 0.6.x patch rather than represented as resolved.

The regression uses a strict `XCTExpectFailure` around only the failed progress-application assertion, limited to iOS 17 at the tested 375×667 layout. Earlier geometry and task checks remain ordinary assertions. An unexpected pass requires removing the known-failure exception, following [XCTest's expected-failure mechanism](https://developer.apple.com/documentation/xctest/expected-failures). The details-slider alternative is verified in the same test: both tasks remain present, opening details shows the unchanged label, and moving the slider then saving applies In progress successfully. The original failing bundles and recording are retained; no console filtering or speculative state workaround remains in app code.


<a id="v0-6-1"></a>

## 0.6.1 — iOS 17 drag geometry

November 18, 2026 · Version 0.6.1, build 15

Fix the narrow iOS 17 drag regression documented in 0.6.0. A held task could disappear from its visible location and fail to reach another progress subgroup even though its record and raw group lookup remained valid. Runtime tracing measured the cached named-space source frame at y812 on a 667-point display while the actual visible row began around y302. The lifted preview was rendered offscreen and the same incorrect frames prevented reorder/drop thresholds from matching the touch.

Rows, group/progress drop regions, and drag events now use the same global coordinate space. A single cached list origin converts only the lifted preview back into local placement. Origin updates follow compact-header layout without publishing per-pixel state. The change retains lazy rendering, existing gestures/appearance, group and progress semantics, stable task identities, atomic saves/rollback, and reminder behavior. No persistence format, package, timer, or full-list transform is added.

The orphan-pair test now requires a successful continued drag and label change on every tested OS. The scoped expected-failure exception and fallback-only branch are removed. An additional large-text/scrolled test verifies the compact-header origin; larger text ensures the fixture can scroll on tall phones too. The historical 0.6.0 failure record above is retained.

Temporary tracing was removed after diagnosis. Physical-device gesture feel and Low Power Mode comparisons remain distinct from simulator layout/correctness checks. This fix does not claim new frame-rate, battery, or memory improvements.


### Validation

| Check | Result | Local evidence |
| --- | --- | --- |
| Original narrow iOS 17 regression, exception removed | Passed | `/tmp/planning-061-global-geometry.xcresult` |
| Narrow iOS 17 affected UI matrix | Seven passed | `/tmp/planning-061-ios17.xcresult` |
| Current-iOS affected UI matrix | Six ordinary passes; fitting-fixture scroll assertion superseded by passing large-text follow-up | `/tmp/planning-061-current.xcresult` |
| Final large-text scrolled-header regression, both OS versions | Passed on each | `/tmp/planning-061-scrolled-ios17.xcresult`, `/tmp/planning-061-scrolled-current.xcresult` |
| Full unit suite, current iOS | 78 passed | `/tmp/planning-061-unit.xcresult` |
| iPhone device-SDK Release build, signing disabled | Passed | `/tmp/planning-061-release.log` |

Together the runs cover all seven targeted scenarios on each OS: default reordering, group/progress/orphan-target transfers, direct orphan-pair continuation, scrolled continuation, and shared compact headers in both appearances. The final scrolled fixture uses larger text because the small fixture fits a tall phone and correctly does not collapse navigation. No assertions were relaxed. An agent reviewed coordinate consistency and cache publication/per-frame costs; no static blocker was found. The expected-failure exception is absent from the final regression.


<a id="v0-6-2"></a>

## 0.6.2 — Easier drops and lighter dragging

November 18, 2026 · Version 0.6.2, build 16

Empty Active groups and progress subgroups now share a standard task card's minimum height: 72 points without progress, 84 with progress, with shared Dynamic Type scaling and natural text expansion. The whole destination accepts a drop, including near its lower edge. Populated headings remain compact, and destinations do not resize when a drag starts.

Continuous preview translation is observed only by the lifted preview instead of the entire task list. Gesture updates reuse their current row's task instead of repeatedly searching the whole raw group, and geometry updates retain their existing dictionary without allocating another drop-zone array. Only the owning task's callbacks can move, end or cancel a drag. Lifecycle cancellation, global coordinates, live same-label order, pending transfers on release, stable IDs, haptics and save/rollback behavior remain intact. Persistence, reminders, data format and dependencies are unchanged.

The broader review also reproduced an existing intermittent Completed scroll failure on unchanged 0.6.1. Its horizontal row-swipe recognizer could accept vertical movement before the final direction check. On iOS 18 and later, a small public native gesture bridge now rejects vertical movement before recognition while preserving horizontal reveal/hide thresholds and nested task gestures. iOS 17 retains its existing gesture path. New accessibility grouping is limited to Active; Completed keeps its original structure. Regression coverage explicitly begins inside task text and checks fast vertical scrolling, horizontal actions on both pages, taps and stationary long-press details, and unchanged completion.

The [performance gap analysis](PERFORMANCE.md#v0-6-2-drag-gap-analysis) records implemented work and deferred cache/persistence investigations. A controlled ordinary drag produced 11 movement callbacks in both builds; list-body evaluations fell from 14 to 5. Temporary instrumentation was removed. This measures reduced view work, not phone frame rate, energy or memory improvement.

### Validation

| Check | Result | Local evidence |
| --- | --- | --- |
| New task-height/lower-edge drop cases, current iOS | Three passed, including larger accessibility text | `/tmp/planning-062-new-targets-current.xcresult` |
| Final current-iOS Release unit suite | 78 passed, including existing benchmarks, cache freshness/purge, rollback and reminders | `/tmp/planning-062-final-release-unit.xcresult` |
| Equivalent ordinary drag and continued progress workflow with temporary counters | Passed; counters removed before release verification | `/tmp/planning-062-drag-baseline.xcresult`, `/tmp/planning-062-progress-drag-baseline.xcresult`, `/tmp/planning-062-drag-optimized.xcresult` |
| Final uninstrumented iPhone device-SDK Release build, signing disabled | Passed | `/tmp/planning-062-final-clean-release.log` |
| Final current-iOS navigation, progress and usability suites | All 44 scenarios passed across isolated suites: 20 + 16 + 8 | `/tmp/planning-062-final-navigation.xcresult`, `/tmp/planning-062-final-progress.xcresult`, `/tmp/planning-062-final-usability.xcresult` |
| Final narrow iOS 17 matrix | Six passed: standard reorder, lower-edge targets, larger text and scrolled orphan/group transfers; the separate interaction follow-up below covers the seventh unique scenario | `/tmp/planning-062-final-ios17-ui.xcresult` |
| Stationary long-press, iOS 17 | Passed on both task pages alongside row-start scroll and horizontal actions | `/tmp/planning-062-longpress-ios17.xcresult` |
| Directional routing's neighboring current-iOS scenarios | Five passed | `/tmp/planning-062-directional-current.xcresult` |
| Final current-iOS drag/row interaction follow-up | Both passed, including stationary long-press details on both task pages | `/tmp/planning-062-final-counter-and-longpress.xcresult` |
| Final matching-destination counter comparison | Baseline 14 list evaluations/11 callbacks; final 5 evaluations/10 callbacks | `/tmp/planning-062-final-counter-baseline.xcresult`, `/tmp/planning-062-final-body-counts.log` |

All 44 current-iOS scenarios pass after the correction; the original scroll assertions remain strict. The long-press follow-up extends the same interaction case on both OS generations. Larger-text screenshots have been inspected. Callback delivery differed slightly in the final counter replay, so the record distinguishes view evaluations from event counts and makes no timing claim. Physical-device Release profiling with matched data and Low Power Mode off/on, diagonal/control-origin and simultaneous touches, system interruption feel, VoiceOver and haptics remain device checks; simulator layout/body counts cannot establish those results.

### Retained investigation evidence

The initial current-iOS run passed 41/43 cases; two ordinary Completed scrolling checks failed intermittently. The original six-case baseline passed, but an extended ten-case run of unchanged 0.6.1 reproduced the same failure once. Narrowing accessibility grouping did not eliminate it. Tracing recorded a vertical row-swipe callback while native offset stayed at zero; successful gestures correctly moved content and compacted headings. Temporary tracing and an unproven sizing workaround were removed. Original assertions and row-body scrolling remain in the final tests.

Artifacts: `/tmp/planning-062-current-ui.xcresult`, `/tmp/planning-062-scroll-isolated.xcresult`, `/tmp/planning-062-scroll-baseline.xcresult`, `/tmp/planning-062-scroll-baseline-repeated.xcresult`, `/tmp/planning-062-narrowed-scroll.xcresult`, `/tmp/planning-062-scroll-trace.xcresult`, `/tmp/planning-062-scroll-geometry.log` and `/tmp/planning-062-scroll-trace-attachments/`. A subsequent serial verification was interrupted to split final navigation, progress and usability classes across isolated simulators; that interrupted bundle is not counted as a passing suite.

Earlier passing unit/build evidence remains at `/tmp/planning-062-release-unit.xcresult` and `/tmp/planning-062-release.log`; the table uses the final uninstrumented source checks. Pushed-head subagent reviews covered rendering/gesture behavior, data/rollback/reminder invariants and test/evidence quality. They found no blocking source issue, requested the now-passing stationary long-press coverage, and corrected stale empty-target wording. The PR records the final reviewed head before its matching-head squash merge.


<a id="v0-6-3"></a>

## 0.6.3 — Adaptive controls and task usability

November 28–29, 2026 · Version 0.6.3, build 17 · [PR #12](https://github.com/paul-pilipczuk/PlanningApp/pull/12)

The [0.6.2 interface review](UI_DESIGN_REVIEW.md) records the starting behavior. This patch applies its recommendations and uses the iPhone’s global Liquid Glass treatment on navigation, Add, keyboard dismissal and the floating status message. Task cards retain their content background. Regular glass is available on iOS 26. Reduce Transparency and Increase Contrast request solid surfaces, and earlier systems use a thick system material over a semantic background. [Apple’s Liquid Glass settings](https://support.apple.com/guide/iphone/iphd6804774e/ios) · [Apple’s SwiftUI material guidance](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)

### Behavior

- New installations follow the system appearance. Each of the four tabs retains its list position, and scrolling to the top expands navigation.
- A quick swipe scrolls Active. A hold followed by movement reorders or transfers a task. Both the ellipsis menu and assistive technologies can move a task one position within its group and stage.
- Dirty task, copy and label drafts offer Keep Editing and Discard Changes. New group and label-name editors open within their parent sheets. The Description field exposes its own accessibility label.
- Large-text task titles use the full row width. Task cards display a named stage, and the revealed Active Delete action has a 44-point minimum label height.
- Denied permission and other scheduling errors keep the saved task and expose recovery actions after relaunch. Retry uses the saved reminder. When enabling a reminder in a draft with permission denied, Open Settings and then save the draft. Notification taps open the referenced task after any open editor closes.
- An original checklist icon identifies Planning on the Home Screen and in notifications.

### Validation

| Check | Result |
| --- | --- |
| iPhone 17 Pro, iOS 26.5 | 81 unit tests passed. All 46 UI scenarios passed across the full run and focused reruns. |
| iPhone SE (3rd generation), iOS 17.2 | 81 unit tests passed. All 26 selected UI scenarios passed across the initial run and focused reruns. |
| Release build, iPhone device SDK | Built with signing disabled. |

The initial runs included simulator event timeouts. On the SE, a scrolled task test needed to bring its target into view. A separate large-text failure reproduced at the lower edge of an empty stage. The system large-content viewer and the task recognizer both observe long presses. Allowing simultaneous long presses restored that drop while the quick swipe, deliberate reorder, horizontal actions and tab restoration continued to pass on both runtimes. The one-position move also preserves legacy group and stage references in General.

On the SE, the empty Description field exposed its label. In the long Completed fixture, the contrast audit still flagged light tab captions and row text underneath the floating bar. With just three completed tasks, the row warnings disappeared while the three unselected Light captions still triggered warnings. Sampling the 5th and 95th percentile relative luminances inside each caption gave ratios of 12.6–17.9:1 in Light and 9.8–15.3:1 in Dark. These measurements describe these captures only.

The matched Debug scroll check used the same iPhone 17 Pro simulator, bundled sample list, swipe and navigation expansion over three measured launches per build. Mean elapsed time went from 3.164 s on 0.6.2 to 3.588 s on 0.6.3. Mean app CPU time rose from 3.462 s to 3.852 s. Patch elapsed samples ranged from 2.602 s to 4.082 s. The workflow includes UI automation and system animations. The separate cold-collection and repeated-read benchmarks also passed on both runtimes.

### Reminder recovery follow-up

A scheduling result updates the last committed snapshot, preserving any in-flight drag preview. Completion, deletion and disabling a reminder clear its failure in the same atomic save as the task change. Existing snapshots with no recovery information still load.

The follow-up passed all 84 unit tests and both reminder UI regressions on the iPhone SE (iOS 17.2) and iPhone 17 Pro (iOS 26.5) simulators. The routing test backgrounds a dirty draft, injects a sample reminder, keeps editing, then discards the draft and verifies the destination tab and task title. The unsigned iPhone Release build passed.

The broader iOS 26.5 UI run exposed a timing problem in the brief archive-feedback check. It read the message successfully, then queried its frame after the three-second display interval. The revised test compares the message, header and navigation frames from one accessibility snapshot. It passed three consecutive runs on iOS 26.5 and one on the SE.

A matched Debug fixture on the iPhone SE simulator (iOS 17.2) counted snapshot writes for one task. Both revisions wrote once to add it. The previous build made no further writes and lost the failure on cold reopen. The fix wrote once when scheduling failed and once when retry succeeded. A retry with the same failure and 50 repeated issue reads added zero writes. These counts measure persistence behavior.

### Phone checks

On a smaller supported iPhone, compare scrolling, long-press dragging and tab restoration with Low Power Mode off and on. Check the floating controls over long lists in both Clear and Tinted on a supported OS, then with Reduce Transparency and Increase Contrast. With VoiceOver, read an empty description and reorder a task using its actions. Deny notification permission, enable it in Settings, retry, and open a delivered reminder from the Lock Screen while a draft is open.
