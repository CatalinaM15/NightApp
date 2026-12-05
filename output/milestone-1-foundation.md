# Day timeline — milestone 1

## Scope and existing foundation

The current Night/home screen stays intact. `RootView` owns navigation to maintenance and weekly statistics; its header's house image is the future Day/Night entry point. Add scene-local Day/Night selection there in milestone 2, without replacing the journal.

`Routine` already supplies stable UUIDs, icon names, weekday masks, and completion relationships. `DailyStepSchedule` supplies weekday masks for individual daily steps. Neither stores a start time or duration. Reuse `RoutineSchedule` for weekday matching rather than creating another recurrence parser.

`RoutineCompletionStore` keys routine completion by routine UUID and civil day. `RoutineGroupCompletionStore` handles daily steps and their parent completion; linked activities already share completion elsewhere in Daily. Timeline items representing existing activities must reference those IDs and use those stores, rather than introducing a second completion flag. Elapsed-time fill is computed from dates and must never write completion.

`CalendarSyncService` reads EventKit and already accepts `CalendarSelection`; `TomorrowEventsViewModel` refreshes events and authorization. The existing selection UI supports multiple calendars and accounts, with separate daily (`todayCalendarSelection`) and weekly (`weekCalendarSelection`) preferences. Reuse the daily selection for the timeline; leave weekly preferences unchanged. Calendar appointments remain read-only, and only NightApp tasks get drag handlers. Filter all-day events in the future timeline, preserving current Night agenda behavior.

## Permission setup delivered

On the first main-window appearance after this update, request calendar access, Reminders access, and then notifications without a preliminary button. Previously granted calendar access opens the selector without another request; denied/restricted access is not requested again. Reminders is requested only when its authorization is undetermined. Notification authorization is checked before requesting. Granting notification permission does not enable a nightly reminder automatically.

After access, present the existing daily calendar selector. Save selections immediately with the existing daily preference. Settings provides the same selector and links to macOS Calendar and Notification privacy settings. Setup flags prevent repeated first-launch setup, including after denial; unexpected errors remain visible and do not prevent requesting the other permissions. A separate Reminders flag allows users who completed the earlier setup to receive only the newly added Reminders request. The new Day feature has no Inbox; Reminders access supports the existing integration.

## Persistence decision for upcoming milestones

The live store is schema V11, with explicit lightweight migration stages. This milestone does not change schemas or user records.

Add a separate scheduling entity in a new versioned schema when timed tasks ship: stable UUID, title/icon for standalone tasks, optional link to an existing routine or daily step, effective civil date, local start hour/minute, positive duration, and weekday mask. Keep existing routines and their histories intact. Store one-day overrides (including skips) separately by schedule ID and civil day; split a series at the effective date for “this and future” edits. Keep standalone daily completion separate from scheduling overrides. Validate missing/deleted links and prevent duplicate schedules for an existing activity.

Use calendar date arithmetic for occurrences and civil-day keys, rather than adding 86,400 seconds. A moved task keeps its duration. Overlapping items need separate lanes rather than negative gaps; compressed gaps must preserve chronological order. Include tests for migration, daylight-saving transitions, cross-midnight tasks, recurrence splits, per-day completion, deleted links, and empty calendar selection before releasing those milestones.

## Affected areas in later milestones

- Navigation and rendering: RootView, new timeline, existing design-system components.
- Scheduling: RoutineSchedule, new versioned schedule/exception entities and store, task editor and icon picker.
- Completion and undo: existing routine/group stores and CompletionUndoCoordinator; standalone task completion only where no existing activity exists.
- Calendar: existing selection, service and event model; timed-only timeline filtering and permission refresh.
- Verification: schema migration fixtures, date/recurrence tests, timeline geometry and drag tests, and accessibility checks.

## Manual acceptance checks

Use a fresh macOS permission state to verify sequential system prompts, decline either permission without blocking the journal, choose multiple calendars after granting, restart without setup repeating, and recover through Settings. Check previously granted and denied permissions as well. Automated coordinator tests simulate these outcomes without resetting the user's macOS privacy database.
