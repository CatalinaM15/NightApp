# HomeBase design polish — 5 December 2026

User-approved scope: apply the design audit; keep secondary-page headers cohesive but distinct. Simplify redundant completion controls. User explicitly allowed opening HomeBase for visual checks this time.

## Milestone 1 — Complete
- Opaque sand surfaces, restrained texture, 18pt section corners, quieter borders and shadows.
- Maintenance pages keep their own titles and icons; compact Home/Add controls and coordinated margins.
- One completion circle per chore/personal task; title opens details, editing, and history. Removed repeated pencils and “Done Today”.
- Doctor visits retain a dated Record Visit action. History and undo are preserved.
- Build passed.

## Milestone 2 — Complete
- Today/Week use full-width sections with natural content height and one parent scroll view.
- Calendar metadata is compact; calendar selection remains independent for Today and Week.
- Cards use an adaptive grid, cream surfaces, quieter setup states, native keyboard buttons, and right-click change-activity menus.
- Disconnected Reminders connection is a compact inline action.
- Exact-zero progress bars for Daily/Projects; 00:00–04:59 belongs to Night, and period badges refresh each minute.
- Test build passed.

## Milestone 3 — Complete
- Overlapping tasks share one monotonic time interval and offset capsules with individual progress.
- Titles, completion controls, editing, recurrence scope, and drag targets stay independent.
- Removed the thick connector neck. Retained plain bold current-time labels and unwrapped Add task here actions.
- Added overlap grouping/bounds tests; updated period-boundary tests.
- Test build passed. Isolated regression run: 78 tests in 12 suites passed, including completion history, recurrence, drag, calendar integration, and migrations.

## Visual verification — Complete for the requested layouts
- Installed the signed Release at /Applications/HomeBase.app using the existing developer identity and designated requirement.
- Closed the old development copies, including an Xcode debug session, before opening the installation.
- Verified the real populated routines, project progress/history, overnight task, overlap group, and chore completion rows were present.
- Visually reviewed the dashboard, card grid/Reminders connection row, all maintenance headers, populated House Chores and Doctor Visits rows, Weekly Review, Day empty state, and populated Day timeline.
- Opened the existing visit history without changing records; editing and history controls remain available.
- Fixed two issues discovered in this pass: initial week scrolling, and overlap icons being partly covered by another capsule. Verified both after installation.
- Verified Next Week moves to 12 December with matching strip/header and Today returns to 5 December.
- Left the installed app open on today's timeline. Did not change the user's completions or visit records.
- Calendar and Reminders currently show disconnected. Live sync and permission-grant flows were not exercised.
- Existing app/database/preferences backup: /Users/cata/Library/Application Support/HomeBase/Backups/design-polish-20261205-090542
- Final checks: signed universal Release build passed, signature verified, 78 isolated regression tests in 12 suites passed, git diff --check passed.

## Validation commands and logs
- xcodebuild -project NightLoop.xcodeproj -scheme NightLoop -destination 'platform=macOS' -derivedDataPath /tmp/nightapp-polish-build build-for-testing CODE_SIGNING_ALLOWED=NO
- /tmp/nightapp-polish-m1.log, /tmp/nightapp-polish-m2.log, /tmp/nightapp-polish-m3.log
- swift test --package-path /tmp/nightapp-task-check
- /tmp/nightapp-polish-tests.log
- Final release logs: /tmp/nightapp-polish-final-check.log and /tmp/nightapp-polish-tests-final.log.

## Requested follow-up — overlapping icons
User prefers icons to be partly hidden by the next overlapping capsule. Restored icons inside each capsule and removed the separate foreground icon layer. Kept the grouped layout, compact heights, independent controls, and week-strip fix.
