# Day timeline — milestone 2

## Delivered

- The header's house is now an accessible sun/moon button. Sun opens Day; moon returns to the existing Night journal. Selection is restored per window. No automatic mid-session switch or appearance/theme change.
- Day shows timed appointments from the existing daily calendar selection, with a calendar selector, previous/next day controls, date picker, and Today action. This reuses the existing read-only EventKit connection to give the timeline real data before NightApp scheduling ships.
- Capsules fill downward with elapsed time on a minute schedule. Progress is derived from absolute dates, never incremented or stored. A line marks the current position inside the active capsule; the text shows current time and remaining duration. Upcoming/elapsed labels also communicate status without relying on color.
- Empty intervals retain their real duration but have bounded display height. Leading/trailing free time is distinguished from breaks between activities. The current gap shows free time remaining.
- Day opens at the current interval. Wake, foreground, calendar changes, time-zone changes, day rollover, and selected-calendar changes refresh the view. Minute updates do not continually pull the scroll position away from the user.
- All-day appointments are excluded only from Day, leaving the existing Night agendas intact. Appointments are read-only and have no completion checkbox or drag operation. The activity row accepts a separate completion binding for scheduled NightApp tasks in milestone 3.
- Cross-midnight intervals are clipped to the displayed day and labeled as continuations. Overlapping appointments remain in start-time order with an explicit overlap label; gaps use the latest occupied end time so overlaps do not create false free time.

## Deliberately deferred

Milestone 3 supplies persistent timed NightApp tasks, their editor/icons, and real completion bindings. Recurrence and drag rescheduling remain in milestones 4–5. This milestone adds no stored scheduling entities or schema migration. Calendar integration is reused now; milestone 6 still covers broader integration acceptance checks.

## Verification

Compile the app and test bundle using `build-for-testing` only. Run `DayTimelineTests` against the actual Foundation-only timeline sources in an isolated temporary Swift package, without an app host or EventKit access. Coverage includes progress boundaries/minutes, gap compression, overlap unions, touching/invalid intervals, midnight clipping, current-segment selection, 23/25-hour DST days, and all-day filtering.

The app must not be opened or launched by the agent. Manual visual, VoiceOver, scrolling, and sleep/wake checks are reserved for the user. No macOS permissions are changed by the isolated logic tests.
