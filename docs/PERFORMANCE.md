# Performance and lightweight design

## Standing requirement

Planning must remain lightweight and responsive as features and task data grow, including on older supported iPhones. Evaluate CPU work, allocations, memory residency, and interaction latency as part of feature design and code review. Preserve the current visual style and accessibility accommodations while reducing redundant work.

Keep per-frame scroll/gesture callbacks small, render lazily, avoid repeating collection transformations in view bodies, and publish only meaningful state changes. Derived caches must remain bounded to current data, invalidate correctly, and be expendable under memory pressure. Correct saving, migration, reminder cancellation, and recovery from failures remain requirements during performance work.

Use repeatable before/after measurements with the same fixture, build configuration, simulator/phone, and action. Separate cold work from repeated reads; record CPU/memory tradeoffs. Use the physical-device workflow below for actual SwiftUI updates and hitches. Simulator layout checks on an iPhone SE do not emulate that phone’s processor speed, and synthetic benchmarks do not establish frame rate or battery life.

Low Power Mode is a comparison condition, not an established cause of reported lag. Record it alongside phone model, OS, thermal state, dataset, and Release build. Check both on and off when assessing interactions on device.

## 0.5.5 task presentation work

The store now lazily retains the current active/completed/archived projections, grouped sections, group names, and groups used by dragging. A task replacement invalidates every task-derived projection; group changes invalidate section/name projections. Failed saves retain the current data, and rollback/reload replace the projections with the restored state. Empty arbitrary group queries are not retained, bounding group cache keys to current active data. A memory warning discards the projections without publishing state, changing task identity, or writing data.

Drag handling captures the task’s group when the drag begins and queries only that group while moving. Candidate order still refreshes after each reorder; raw group membership, thresholds, frame measurements, haptics, and save-on-release behavior stay intact. The list compares a small task-revision token for implicit animation instead of comparing the full task array on each view update.

### Before/after measurement

Both runs used Xcode 26.6 (17F113), Release with `ENABLE_TESTABILITY=YES`, the same iPhone 17 Pro / iOS 26.5 simulator destination and Apple Silicon host, sequential execution, and the identical benchmark code from `f8a4add`. The fixed-shape fixture has 10,000 tasks across 100 named groups and General: 6,000 active, 2,000 completed, 2,000 archived, with fixed archive dates including ties. Fixture creation occurs outside the timed interval. Each result averages five XCTest metric iterations.

| Timed work | Before | After |
| --- | --- | --- |
| 50 reads of all task collections and grouped counts, after one warm-up read | 1.271 s | 0.000266 s (0.27 ms) |
| Five fresh in-memory stores, one complete collection read per store | 0.130 s | 0.128 s |

The repeated-read result isolates removed collection work. Cold work is effectively unchanged within these runs’ variation. These are not frame-rate or battery measurements. First reads still perform filtering/grouping/sorting, and local JSON persistence retains its synchronous atomic-save contract. Physical-device profiling must establish any remaining hitch source before redesigning those paths.

XCTest peak physical footprint was roughly 39 MB for the cold case and 27 MB for the warm case in both runs; the small differences are not evidence of a memory improvement or a leak test. Cached value arrays consume memory while retained. Their contents are bounded to the current dataset, created only when requested, invalidated on relevant mutations, and discarded under memory pressure.

Evidence: `/tmp/planning-055-baseline.xcresult` and `/tmp/planning-055-optimized.xcresult`; logs use the same names with `.log`. Reproduce with the two `SampleTaskDataTests` methods `testRepeatedTaskCollectionReadsPerformance` and `testColdTaskCollectionsPerformance` under Release, code signing disabled, and `ENABLE_TESTABILITY=YES`. No stored absolute timing gate is imposed; compare equivalent runs and retain correctness regressions alongside timing evidence.

## Historical 0.4.0 follow-up

This change follows the navigation UX commit `94b9869` and stays separate so phone behavior can be compared. It targets redundant work found in source inspection. It does not attribute the reported phone lag to a particular cause or claim a measured improvement in device frame rate or battery life.

## Changes

- `FloatingNavigationController` keeps scroll history private and publishes only when collapsed state changes (and, in 0.4.1, when the heading crosses a compact/expanded threshold). Pixel-by-pixel offsets no longer invalidate the root screen and navigation bar.
- Active-row geometry goes into a reference cache used by drag handling, rather than observable view state. Completed rows do not install drag-frame measurement readers.
- Task-array animation comparison occurs once at the lazy stack, instead of once per row.
- Active tasks are partitioned into groups in one pass, preserving group order, task order, General, and empty-group behavior. Drag lookup also avoids building unnecessary intermediate active-task arrays.

The app keeps its current appearance, task gestures, iOS 17 support, persistence format, and save semantics. No packages, timers, background services, or permanent task caches are added. File loading/saving still occurs synchronously; if phone profiling identifies that as a hitch source, moving it off the main actor needs a separate design for ordered writes, failure handling, and lifecycle durability.

This follows Apple's guidance to [reduce unnecessary SwiftUI updates and geometry dependencies](https://developer.apple.com/documentation/Xcode/understanding-and-improving-swiftui-performance). Actual frame-time investigation should use the [SwiftUI Instruments workflow](https://developer.apple.com/videos/play/wwdc2025/306/).

## Repeatable checks

The update-publication test first failed with unconditional publishing, then passed after publication was restricted to visible state changes. It feeds 1,001 increasing offsets and observes only the initial expanded state and one collapse notification; expansion and tab resets also require fresh movement and do not emit duplicate states.

The grouping benchmark constructs 10,000 tasks across 100 named groups, including completed tasks and General, outside the timed interval. Each measurement reads and counts the grouped list five times; XCTest records ten measurements. Both runs use Xcode 26.6, Debug configuration, an iPhone 17 Pro / iOS 26.5 simulator, and sequential testing.

| Implementation | Mean time for five grouped-list reads |
| --- | --- |
| Before single-pass grouping | 0.525 seconds |
| After single-pass grouping | 0.007 seconds |

These are synthetic simulator results for grouping only, with no stored XCTest baseline or absolute timing gate. They are not an end-to-end animation benchmark. Tests also verify task/group ordering through reordering, completion, and reopening.

## Phone comparison

1. Use the same iPhone, data, appearance, and thermal conditions for each build.
2. Test the UX commit `94b9869`, then the separate optimization commit. Compare scrolling through Completed, scrolling the Active margin, dragging active tasks, switching adjacent and nonadjacent tabs, opening details, and completing/reopening tasks.
3. Test once with Low Power Mode off and once with it on, recording the setting instead of assuming it explains a difference.
4. Use Product → Profile with the PlanningApp scheme for a Release build and inspect SwiftUI updates, Time Profiler, and animation hitches. The demo scheme's sample-data launch argument is Debug-only; Release uses saved local plans.
5. Record phone model, iOS version, build configuration, data size, Low Power Mode, and the action that hitches. Check that the last task can scroll above navigation and that Completed collapses while swiping over rows.

The unit/UI suite and a device-SDK Release build are checked for this change; physical-device frame time, VoiceOver, and gesture feel still require local validation.

## Validation record

The 23-test suite (18 unit tests and five UI tests) passed on iPhone 17 Pro / iOS 26.5. The optimized app also built successfully in Release for the iPhone device SDK with signing disabled. The final iPhone 15 Pro / iOS 17.2 run passed all 24 tests (18 unit tests and six UI tests), including an additional drag/reorder regression verifying that geometry caching preserves the current interaction. Result bundles are local under `/tmp/planning-optimized-tests.xcresult` and `/tmp/planning-optimized-ios17-tests.xcresult`.

<a id="v0-6-progress"></a>

## 0.6.0 optional progress

Progress preserves lazy rendering and adds cached stable partitions within each task group. Progress rows and section headers share one identity domain so a task can move between labels without destroying its active drag gesture. Group/label candidates, marker lookups, and marker positions are bounded to current data and discarded with the presentation caches. A section drop compares its destination and marker directly rather than comparing the full task array during drag updates. Configuration saves and final order saves retain the atomic snapshot contract.

The fixed 10,000-task Release fixture and the original two benchmark methods are unchanged. An isolated checkout of `34b6db2` supplied the prior build; both versions used the same iPhone 17 Pro/iOS 26.5 destination, Xcode 26.6, sequential execution, and `ENABLE_TESTABILITY=YES`. Two added methods apply the same workload with progress enabled and alternating assignments across the two labels. Each result averages five iterations.

| Store collection work | Prior build | Progress off | Progress on |
| --- | --- | --- | --- |
| 50 warmed collection/count reads | 0.000268 s | 0.000276 s | 0.000288 s |
| Five fresh stores with complete collection reads | 0.127950 s | 0.129039 s | 0.161980 s |

The enabled feature has extra cold work for label partitions and stable presentation rows. Its final two cases also read the global row projection; the original default-off methods retain their baseline workload. Default-off cold collection work was about 1% higher in this comparison; the warm difference was about 0.008 milliseconds for the entire 50-read loop. Reading the additional global row projection with progress off took 0.134965 seconds for five fresh stores, compared with 0.129039 seconds for the original collection-only workload. These are store measurements, not row-layout, frame-rate, or energy results. Early runs under different simulator load varied more, so the original isolated checkout was rerun under the current conditions; those earlier bundles are retained rather than treated as an optimization result.

Progress adds a task reference field and retained current-data projections, so it does not claim a memory reduction. XCTest memory metrics are recorded in the bundles; different case order and allocator reuse prevent attributing process peak differences solely to caches. Purge/freshness tests establish that cached label lookups, positions, sections, and candidates rebuild correctly without publishing or altering saved data.

Evidence: `/tmp/planning-progress-baseline-controlled.xcresult` and `/tmp/planning-progress-complete-unit.xcresult`. Earlier measurements: `/tmp/planning-060-progress-baseline.xcresult`, `/tmp/planning-060-progress-measured.xcresult`, and `/tmp/planning-progress-final-release-unit.xcresult`. Repeat the physical-phone comparison with progress off/on, the same task data, and Low Power Mode off/on before drawing conclusions about interaction smoothness.


The later cross-task-group extension uses one global row identity domain. It removes the intermediate per-group row arrays and derives global rows from the current progress partitions. Group/progress assignment is deferred until release; hovering only changes the pending destination/preview, and an unchanged destination does not rescan empty groups. Same-label reorder still previews live. The final enabled benchmarks also read the global row cache; an added disabled-mode cold-presentation case measures that new projection separately from the unchanged original collection baseline. Their evidence is recorded in the final 0.6 release validation.

The review follow-up separately caches displayed General lanes, which include saved tasks with missing group references, while retaining raw-group lookups for existing reordering. Group identity resolves through the current group-name lookup rather than scanning groups on each geometry update. The extra General partitions are bounded to current active data and invalidated on task, group, or configuration changes and memory pressure. Cancellation restores the latest saved snapshot once, without a disk write or applying a pending destination. These correctness fixes do not claim a new phone frame-rate or memory improvement; Release collection benchmarks and cache freshness/purge checks remain part of validation.


## 0.6.1 drag-coordinate correction

Row/drop measurements and drag locations now share global coordinates. One cached CGPoint holds the list origin solely for local preview placement; preference updates mutate the existing reference cache without observable publications, array transformations, or writes. The same narrow fixture failed with incorrect named-space geometry and passes with global geometry, including a scrolled larger-text layout. This is correctness/layout evidence, not a new phone frame-rate or energy measurement. Existing bounded task projections, lazy rows, save-on-release and rollback remain unchanged.

<a id="v0-6-2-drag-gap-analysis"></a>

## 0.6.2 drag gap analysis

The audit covered task projections and invalidation, row rendering, scrolling/navigation, drag callbacks/geometry, persistence and reminders. The following decisions preserve the current feature set:

| Gap | Patch decision | Remaining tradeoff |
| --- | --- | --- |
| Continuous preview translation refreshed the owning task list | Retain a small reference in `@State`; only the preview modifier observes its movement publisher | Real reorder/destination/lifecycle changes still refresh the list |
| Each drag callback scanned the source's whole raw group before reading its current label lane | Use the current task supplied by its stable row closure; keep current-order lane queries | Candidate-index scans and projection rebuilds after actual reorders remain |
| Each geometry preference update mapped its dictionary into another array | Retain the current geometry dictionary directly and keep nearest-target selection | Geometry measurement and hit testing still run as required |
| Empty drop destinations were smaller than task cards | Share 72/84-point minimum card metrics and text-size scaling; enlarge only empty destinations | Empty groups consume more vertical space; populated headings stay compact |
| Another row's touch could affect an existing drag | Guard row movement, release and cancellation by the owning task ID | Real system interruptions and simultaneous touches still need phone testing |
| The existing horizontal row-swipe recognizer could accept a vertical gesture before its final direction check | On iOS 18+, use a public native pan bridge that rejects vertical motion before recognition; retain the iOS 17 implementation | Validate horizontal actions, nested Active reordering and ordinary details together; phone gesture feel remains a device check |
| Actual reorders invalidate derived task projections | Retain bounded lazy caches and existing purge/invalidation rules | Incremental invalidation or eager lane indexing needs measured CPU/memory evidence before expanding complexity |
| Full JSON saves run synchronously | Keep atomic saves, failure rollback, migration and reminder semantics | Profile large saved datasets on device; asynchronous persistence requires ordered durable writes and lifecycle recovery |

### Equivalent gesture measurement

Temporary counters measured `TaskListView.body` evaluations between drag lift and release. Both builds used Xcode 26.6, Debug, the same iPhone 17 Pro/iOS 26.5 simulator, standard text size, the unchanged ordinary sample fixture, sequential execution, and `testActiveTaskDragStillReordersWithoutCollapsingNavigation`. The same existing gesture produced **11 movement callbacks in each build**: the baseline evaluated the list body **14 times**, compared with **5** after isolating preview observation. Real reordering remains visible and the test verifies changed relative order and expanded navigation. This is one controlled interaction count, not a statistical timing benchmark, frame-rate result or battery claim.

The continued orphan-pair progress workflow also passed with the preview isolation. Its enlarged destination changes drag distance, so its different callback counts are not presented as an equivalent timing comparison. All temporary counters and logging were removed from app source. Evidence: `/tmp/planning-062-drag-baseline.xcresult`, `/tmp/planning-062-progress-drag-baseline.xcresult`, `/tmp/planning-062-drag-optimized.xcresult`, and `/tmp/planning-062-body-counts.log`.

A final comparison after the directional-swipe correction repeated the unchanged ordinary gesture on the same second iPhone 17 Pro/iOS 26.5 destination in both builds. Baseline: 14 list evaluations/11 movement callbacks; final build: 5 evaluations/10 callbacks. Callback delivery can vary, so these counts are retained explicitly rather than described as identical per-event timing. The final run also verifies taps, stationary long-presses and horizontal actions. Evidence: `/tmp/planning-062-final-counter-baseline.xcresult`, `/tmp/planning-062-final-counter-and-longpress.xcresult` and `/tmp/planning-062-final-body-counts.log`. Counters were removed again before the final Release checks.

The unchanged Release unit suite, including warm/cold collection benchmarks, cache freshness/purge, save failures and reminders, remains a correctness/regression check; no new store speed or memory improvement is claimed. Repeat Release phone profiling with the same dataset and thermal conditions, Low Power Mode off/on, progress off/on, and an older supported phone before attributing remaining lag or claiming end-to-end smoothness. Retain Time Profiler, SwiftUI update and hitch traces before considering the deferred cache/persistence work.

### Scroll-routing diagnosis

The initial broader UI run passed 41 of 43 scenarios, with two intermittent Completed scroll failures. An isolated unchanged 0.6.1 checkout first passed six repetitions, then reproduced the same compact-heading failure in one of ten additional repetitions. The failure predates this patch. Temporary tracing recorded a row-swipe callback with zero horizontal and −200-point vertical translation while native content offset stayed zero; successful gestures produced normal positive offsets. The screenshot/hierarchy confirmed that the list stayed at its top. This was gesture routing, not a missing header update after a successful scroll.

New card accessibility grouping was narrowed to Active so Completed retains its prior structure; that scope reduction alone did not eliminate the failure. An unproven sizing workaround was discarded. The final iOS 18+ recognizer filters direction before it begins, preserves the existing 45-point horizontal action threshold, permits the existing nested gesture cooperation, and publishes no movement state. It uses Apple's public [SwiftUI gesture bridge](https://developer.apple.com/documentation/swiftui/uigesturerecognizerrepresentable) and [recognizer-begin delegate](https://developer.apple.com/documentation/uikit/uigesturerecognizerdelegate/gesturerecognizershouldbegin(_:)); iOS 17 retains its original path. Tests start a fast vertical gesture explicitly inside task text, then verify horizontal reveal/hide, details, completion state and Active reorder rather than avoiding row bodies.

Retained investigation evidence: `/tmp/planning-062-current-ui.xcresult`, `/tmp/planning-062-scroll-baseline.xcresult`, `/tmp/planning-062-scroll-baseline-repeated.xcresult`, `/tmp/planning-062-scroll-isolated.xcresult`, `/tmp/planning-062-narrowed-scroll.xcresult`, `/tmp/planning-062-scroll-trace.xcresult`, `/tmp/planning-062-scroll-geometry.log` and `/tmp/planning-062-scroll-trace-attachments/`. All temporary tracing was removed. Final validation is recorded in the [0.6.2 release notes](RELEASE_0.6.md#v0-6-2); a passing simulator run does not replace real-device interruption, VoiceOver or Low Power Mode profiling.

## 0.7 plan detail

A plan with only completed tasks used to scan its members on each request for active sections. The store now caches that result for each saved plan. Task and workflow changes invalidate the cached sections, and a memory warning releases them. Plan detail also skips scroll-offset measurement because it has no collapsing tab bar.

The same Release build configuration and iPhone 17 Pro simulator running iOS 26.5 were used with 10,000 completed members in one plan.

| Store workload | Before | After |
| --- | ---: | ---: |
| First section read from a fresh store, single observation | 4.34 ms | 4.29 ms |
| 100 reads after warming the cache, mean of five XCTest iterations | 70.38 ms | 0.042 ms |

Run `testRepeatedCompletedPlanSectionReadsPerformance` to repeat the warm measurement. Physical-device scrolling, VoiceOver navigation, and responsiveness with Low Power Mode off and on remain open checks.

## 0.7 task-card progress bar

Task cards cache stage positions for each saved plan and the standalone workflow. Task edits reuse those positions. Workflow changes invalidate the lookup, and a memory warning releases it. The card uses a native progress view and the Active blank-space target uses one viewport measurement per list layout.

A Release simulator probe read 10,000 active members of one plan using the same iPhone 17 Pro and stage assignments in both builds. The earlier flag read only the stage label. The bar reads the label and fill fraction. Times are the median of seven passes.

| Workflow size | Cold flag read | Cold bar read | Warm flag read | Warm bar read |
| --- | ---: | ---: | ---: | ---: |
| 2 stages | 3.99 ms | 6.93 ms | 3.93 ms | 6.73 ms |
| 100 stages | 48.01 ms | 6.90 ms | 47.05 ms | 6.91 ms |

The probe measures store lookups. On an older supported iPhone, compare scrolling the same populated Active and Completed lists with progress enabled, once with Low Power Mode off and once with it on. Check the headers and blank-space creation on a short list, and repeat the scroll check with a larger text size.

## 0.7 dragging tasks into plans

Plan rows report drop frames while standalone tasks can be dragged. The gesture checks those frames before ordinary task targets and publishes a highlight only when the destination changes. The stage lookup and atomic save run on release. Cancelling restores the last saved task order.

An optimized Mac probe compared 640,000 lookups per pass using the same pointer path and four ordinary drop frames. Median time across seven passes rose from approximately 84 to 104 ns per lookup with no plan frames and from 81 to 131 ns with six plan frames. The probe exercises rectangle hit testing independent of SwiftUI layout.

On the iPhone 17 Pro simulator, the same Debug fixture averaged 133.60 ms before and 131.62 ms after for five cold task presentation reads with progress off. The warm loop for 100 completed-plan section reads averaged 0.061 ms before and 0.040 ms after. Verify the transfer gesture on a physical iPhone with Low Power Mode off and on. Use the same Active list for both passes and confirm the plan highlight and drop behavior.

The swipe-to-delete regression starts its vertical gesture on the same plan row in both Debug builds on the iPhone SE simulator. Both runs reached collapsed navigation, with about 2.72 seconds from the scripted press to the first navigation check in each run. That interval includes XCTest gesture playback and idle waits. On a physical iPhone, repeat the vertical scroll and the left and right swipes with Low Power Mode off and on.
