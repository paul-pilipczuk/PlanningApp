# Interface conventions

Use these rules when adding or reviewing Planning interfaces.

- Prefer short, familiar action verbs, usually one word: Restore, Copy, Archive, Remove, Delete, Add, Save, Cancel.
- Action labels have no trailing punctuation or ellipses. Explain outcomes in nearby supporting text or confirmation messages.
- Never insert word breaks or allow a long action title to split a word. Shorten the title or give it more space. Keep Dynamic Type readable; do not fix wrapping by shrinking accessibility text or clipping meaningful labels.
- Action popouts use native menus attached to the invoking control; avoid page-wide anchors that point into empty space.
- Keep permanent deletion destructive and explicitly confirmed. The confirmation names the task and explains that deletion cannot be undone.
- Put Delete plan in the plan editor and reveal Delete on a plan row with the same horizontal swipe used by tasks. Both actions show the same confirmation, which names the plan and explains that its tasks become standalone in their respective tabs. Match stages by name or use the first standalone stage.
- Use sentence case for headings and labels. Preserve system text-size, contrast, motion, and transparency preferences.
- All main pages share a large-to-compact scrolling header, soft content edge, and stable floating navigation. The title blends into its page background. A page that fits on screen does not need artificial scrolling.
- Responsiveness and low resource use are standing design requirements, including on older supported iPhones. Measure interaction costs and follow [performance guidance](PERFORMANCE.md) when adding features or effects.
- Only the completion circle changes task status. Tapping task text opens details on Active and Completed. Keep completion and details as separate, labelled targets of at least 44 points.
- Blank Active content and the header Add button open the same creation sheet. Show Task first and Plan second in the segmented picker, and keep drafts when switching. The empty Active canvas is one accessible creation target with concise text.
- Let users set a plan title, optional description, and workflow stages before saving. Open the plan after Add. In the plan, the pencil opens the same fields for editing. Save workflow changes with the plan draft.
- Title’s keyboard Done action dismisses input without saving. Provide a labelled keyboard-down control above the keyboard for text entry; retain newlines in descriptions. Keep that control available in task, group, and progress-label forms without disabling standard keyboard suggestions.
- Put New group inside the Group selector. Cancel preserves the previous selection; successful creation selects the group only after it is saved.
- Weekly reminders expose both weekday and time, using localized weekday names and the calendar’s first-day ordering.
- Clean sheets dismiss immediately. Confirm before discarding changed task and label drafts, including a swipe dismissal. Editing a group or label name pushes one level within the same sheet. Cancelling preserves the underlying page and its scroll position. Persist before reporting success or navigating away.

Review narrow screens, both appearances, and accessibility text sizes. Keep at least 44-point interactive targets; supporting text can wrap naturally between words.


- Keep the four tabs’ scroll positions when switching. Scrolling to the top reveals navigation again. Use system regular Liquid Glass for floating controls on iOS 26 and a solid surface for Reduce Transparency or Increase Contrast. Keep task content on semantic backgrounds.
- Swipe to scroll on any task. Hold before dragging an Active task. Provide Move up and Move down in its action menu and accessibility actions for available positions.
- At accessibility text sizes, give task text the full row width and put its controls beneath it. Label the multiline Description field directly.
- Follow system appearance by default and retain saved overrides. Distinguish the task-action ellipsis from the Settings gear.
- Keep a successfully saved task when reminder scheduling fails. Identify the affected task and provide recovery actions. Opening a reminder preserves any draft already on screen.

## Optional task progress

- Keep progress off by default. Labels and their order are shared across task groups; the first label starts new tasks.
- Task cards display a bar and their named stage in the task’s workflow. Reserve a full bar for completed tasks. Section headings group tasks by stage. Keep the full status label in accessibility values. Details show the selected label below a native stepped slider so changing its length cannot move the thumb. A single label needs no slider.
- Use labelled sections and an empty drop area. Empty destinations share a standard task card's minimum height, with shared Dynamic Type scaling and natural text growth. Keep populated headings compact and destination sizes steady while dragging. Lightly indent progress subgroups below task-group headings. A subgroup drop applies its group/label; a task-group-heading drop preserves progress. Keep empty groups and General available. Preview the destination and apply group/progress on release so targets stay still; use globally stable task identity and preserve saved order within a label.
- Edit label names/order in a cancellable draft and save reassignment atomically. Explain that removed labels move tasks to the first remaining label. Preserve at least one label and prevent empty/duplicate names.
- Retain labels and assignments while disabled. Keep completion/archive/restore separate and start copies at the starting label.
- On Active, dropping a standalone task on a plan transfers it on release. Offer Move to plan in the task actions as well. Start an unadvanced task at the plan’s first stage and match an advanced task’s stage by name. Ask only when the destination cannot show the reached stage. Let the user use the plan’s settings or keep the stage by adding it and enabling the workflow if needed.
- Success feedback is short, dismissible, and temporary, above stable navigation. It must not change header/list geometry or truncate task titles. Use concise messages without task titles; announce them for VoiceOver and give more reading time. Save errors remain visible and readable until dismissed or resolved.

- Keep subgroup spacing compact with normal Dynamic Type styles. Noninteractive headings can be visually shorter; maintain at least 44-point vertical drop regions, task-card-sized empty targets, and 44-point task controls. Resolve overlapping expanded header regions by proximity rather than dictionary order.

- A cancelled or interrupted drag discards its pending destination and transient order. Keep the task visible and retain the latest saved edits; a late cancelled callback must not open details or complete a task.
