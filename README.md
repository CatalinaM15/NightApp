# HomeBase

![HomeBase app icon](NightLoop/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png)

A compact macOS app for daily routines, calendars, reminders, home maintenance, and personal projects. Built with SwiftUI and SwiftData, with a warm journal-style interface.

## Features

### Day Timeline

Use the sun/moon button to switch between the Day timeline and the existing Night journal. Add a task with a title, start date/time, duration, and icon; click its title to edit or delete it. Tasks save locally and can be completed independently of the bubble's elapsed-time fill, by clicking the completion circle again to reopen them.

Use **Complete Earlier** above the timeline to mark unfinished timed tasks and selected calendar appointments that have already ended on the displayed day as done together. The count shows how many items will change; Undo reopens only those items. Running, future, all-day, and already completed items are left as they are.

The timeline updates each minute, compresses empty time, and shows timed appointments from your selected calendars at their fixed calendar times. Click an appointment’s completion circle to complete or reopen it in HomeBase. Completion is saved locally per occurrence; Checking it off does not change the calendar event or free its scheduled time. All-day events stay out of Day. Tasks work without calendar access.

Choose one or several calendars from the timeline filter. Its selection is saved separately from Today/Tomorrow and Week; Settings → Calendar changes the Today/Tomorrow selection. Selecting none hides appointments without hiding tasks. Day reports unavailable selections and refreshes when calendar data changes, the app becomes active, the Mac wakes, or the time zone changes. Revoking calendar access clears cached appointments; calendar editing is locked by default.

Tasks can repeat every day, on weekdays, or on selected days. Each occurrence has its own completion state. Editing a recurring task offers “Just this occurrence” or “This and future occurrences”; deleting offers the same scopes to skip one occurrence or stop future ones. Earlier schedules and completion history are kept.

Drag a NightApp task onto a time in the Day timeline to reschedule it. The proposed time range appears while hovering, snaps to five-minute intervals, and preserves duration and completion. Recurring moves offer the same occurrence/future scope choices. To move calendar appointments, open Choose Calendars, turn off Lock all calendar editing, then unlock the individual writable calendars. Drag an unlocked event to move it with its duration preserved, or click its title to change start and end dates. Saving changes the actual calendar event, affecting only the selected occurrence of a repeating event. Read-only calendars stay locked, and stale events must be refreshed before editing. Calendar markers use consistent colors from HomeBase’s palette; provider colors stay unchanged. Use Undo to reverse a move; it refuses to overwrite a subsequent schedule edit. For series date changes or an overnight occurrence moved across its origin day, use the task editor (or choose Just this occurrence).

### Daily

- The first row is the fixed minimum day: Medicine and Skincare (left half morning, right half night), Prep, Exercise, and Water (eight glasses; right-click to remove one). Habits that leave their trial move to the second row and count. Chores stay on the House Chores page. Timeline tasks named "despertar" or "dormir" (or "wake up" / "sleep") mark the start and end of the day and never count as pending. Exercise checks itself when "Ejercicio" is completed in the Reminders list "Hábitos diarios" (KMomentum writes it).

An expandable checklist organized into **Morning, Afternoon, and Night**.

- Schedule steps for every day or selected weekdays.
- Add optional weekday variations beneath a step’s title.
- Use Edit Daily → Schedule & details to manage a habit’s days, weekday notes, and reference items together. Notes stay beneath the habit’s name in Daily. For reference items, paste one item per line, reorder items, and choose their weekdays. Click a habit’s name to open its reference list; these items have no checkboxes and do not change completion statistics.
- Keep Exercise linked to the selected activity in Today’s Cards, with one shared completion state. Move the fixed Exercise step between groups or reorder it.
- See Body Care and Hobby selections plus today’s weekly chores alongside your routine.
- Complete chores on the House Chores page.
- Personal Maintenance has its own page for monthly, quarterly, semiannual, and yearly tasks, with batch input, editing, and completion controls. It does not add weekly tasks to Daily.
- Drag chores within a weekday on the House Chores page to set their order. Use the pencil beside a chore to edit it without deleting its history.

### All-day tasks

In the timeline's Add Task editor, enable **All day**. The task appears as a bubble above the hourly timeline. Multiple bubbles sit side by side and scroll horizontally when they exceed the window width. Click a bubble to edit its title, icon, or date, or delete it. Turn off **All day** in the editor to choose a start time, duration, and optional repeat schedule. You can also drag a bubble onto the timeline: the drop position snaps to five minutes and creates a 30-minute task with an overlap preview. Drag a timed task into the all-day row, or enable All day in its editor, to convert it back. Repeating tasks convert only the selected occurrence. Task conversions have no Undo. Empty days expose hourly drop targets while dragging. Conversion saves the timed task and removes the original bubble in one transaction. All-day tasks themselves have no completion state, duration, timed notifications, or repeat schedule. They do not consume free windows. They also appear in Day Timeline widgets. Existing timed tasks and care history are preserved by the V13 → V14 migration.

### Shortcuts

Build and run the updated HomeBase once to register its actions with Shortcuts. **Add Task**, **Find Tasks**, **Set Task Completion**, **Move Tasks**, **Find Free Windows**, **Get Day Summary**, **Prepare My Day**, **Close My Day**, **I’m Running Late**, **Complete Today’s Card**, and **Open HomeBase Page** are available. Data actions support background execution; Open HomeBase Page explicitly opens the interface.

- Find Tasks returns typed task results with date, duration, all-day and completion properties. One-off task identifiers survive rescheduling; repeating tasks identify an exact occurrence.
- Add Task supports timed or all-day plans. Set Task Completion applies only to timed tasks. Complete Today’s Card completes or reopens the selected Body Care, Exercise, or Hobby activity.
- Move Tasks preserves the selected tasks' relative times and durations and changes only the chosen occurrences of recurring tasks. A conflict or missing task stops the entire move before saving. All-day tasks move by date.
- Find Free Windows combines incomplete timed tasks and selected calendars, ignoring all-day events and plans. It returns start, end, and duration properties. Today's windows omit elapsed time. Calendar-aware actions fail clearly when Calendar access is unavailable; explicitly turn off calendar inclusion for task-only planning.
- Prepare My Day returns a briefing of existing tasks and available windows between 8 a.m. and 10 p.m.; it does not automatically rearrange tasks.
- Close My Day uses a Completed Tasks multi-select checklist for the chosen day, including events from the timeline’s selected calendars when Include Selected Calendars is enabled. Calendar Done status is stored in HomeBase. It marks selected items complete together, then confirms deletion of remaining local tasks and editable calendar occurrences; locked or read-only calendar events are kept. Leave Completed Tasks set to Ask Each Time to choose them when running the shortcut; an empty selection completes none. Deleting a repeating task removes only the reviewed occurrence. Completed and currently running timed items are protected; local all-day tasks remain excluded, while calendar all-day events can be reviewed. Optional carryover moves unfinished one-off tasks to the next or specified later day at their existing times. Repeating tasks, running activities, and all-day tasks are excluded from carryover. Conflicts stop the whole carryover. No daily automation is enabled automatically.
- I’m Running Late shifts unfinished timed tasks starting at or after the chosen time today by 1–1,440 minutes. From Time uses a time-only picker; leaving it empty uses now. It leaves completed and all-day tasks unchanged and stops if the proposed schedule conflicts.
- Writes refresh HomeBase's widget snapshots and notification schedules. Configure morning/evening automation triggers in Shortcuts. Day templates, one-day pauses, appointment lifecycle, duration tracking, and seven-day retention remain separate planned work.

### Today and Week

Daily and weekly agendas share a **60/40 split card** with scrollable event lists.

- Connect Calendar once for both columns.
- Choose calendars independently for Today and Week, or include all calendars automatically.
- Preview tomorrow by clicking the Today title. Daily and Inbox remain independent of that preview.
- See calendar colors, all-day events, and multi-day events. Canceled events and declined invitations are excluded.

### Today’s Cards and statistics

Choose Body Care, Exercise, and Hobby activities, assign weekday defaults, and track completion. Click an activity card to complete or reopen it; press and hold for half a second to change the activity. Right-click and the accessible Change activity action also open the picker. Three Experiment slots support grouped checklists and archived experiment summaries. Weekly statistics summarize activity and routine completion. Daily statistics include seven daily percentage bars; future days are excluded from the weekly total. Daily progress measures the percentage of scheduled routine habits completed through today, so partially completed days count. These percentages use the current habit schedule.

### Reminders Inbox

Choose an existing Apple Reminders list to view, add, edit, move, and complete reminders. The compact list shows up to three rows before scrolling. Previous local notes remain available for copying into Inbox.

### House Chores and Doctor Visits

Open these pages using the house and stethoscope buttons beside Statistics.

- **Chores:** a weekday schedule, followed by Monthly, Every 3 Months, Every 6 Months, and Yearly sections.
- **Doctor visits:** the same longer frequency sections, without weekly scheduling.
- Record completions or visits, enter past dates, review history, and correct recorded dates.
- See how long it has been since the latest completion or visit.

### Projects and window settings

Manage projects with ordered weekly steps, completion tracking, and Quick Add import. Settings include keeping the window on top, showing it across desktop Spaces, and an optional nightly notification. Window size and position are remembered.

### Right Now desktop widget

The embedded HomeBaseWidgets extension provides a small **Right Now** widget. It shows the current timeline activity, overlapping activity count, or a countdown until the next activity. It uses unfinished scheduled tasks and timed events from the timeline's selected calendars; all-day events do not block free time. Clicking an active activity opens the relevant timeline day; clicking free time opens Add Task, starting now.

HomeBase exports a seven-day snapshot to an App Group without moving the SwiftData database. Snapshots refresh on saves, calendar changes, activation, wake, time-zone changes, and every five minutes while running. Widget timelines contain activity start/end boundaries. Expired or incompatible snapshots ask you to open HomeBase rather than claiming time is free. Calendar changes while HomeBase is closed appear on its next refresh.

For signed builds, select the same Apple Developer team for **NightLoop** and **HomeBaseWidgets**. Both use `$(TeamIdentifierPrefix)com.nightloop.HomeBase`. Build and run HomeBase once, then add **Right Now** from the desktop widget gallery. Sharing errors appear under **Settings → Desktop Widgets**.

### Day Timeline desktop widget

The medium and large **Day Timeline** widgets share Right Now's snapshot and calendar selection. They show three or six activities around the current time, with an icon rail, start times, short titles, and a burgundy **Now** marker. Earlier activities use quieter ink; clicking opens the timeline day. Completed tasks and all-day calendar events are excluded. Expired data asks you to open HomeBase.

### Coming Due and Today’s Cards widgets

**Coming Due** (small/medium) lists recorded, nonweekly maintenance due within five days or overdue, sorted by due date. Due-soon titles are bold burgundy; overdue chores and personal tasks have dotted completion bubbles, while overdue doctors use bold burgundy text only. Completing a chore or personal item opens HomeBase and records completion through MaintenanceStore; doctor links open the relevant maintenance page.

**Today’s Cards** (medium only) matches the app’s six cream tiles, dashed empty slots, and burgundy completion fills. Its six cards appear in one row. Activity tiles open HomeBase to complete or uncheck the selected activity through TodayCardsStore. Experiments show progress and open HomeBase for their checklist. Yesterday’s snapshots cannot complete today’s cards. New days without refreshed card data ask you to open HomeBase.

The extension registers all four widget configurations in HomeBaseWidgetBundle. Build version 5 offers Coming Due in small/medium and Today’s Cards in medium only. Build and run the updated app before checking the HomeBase widget gallery; an older installed copy will not gain new configurations merely from source edits.

### Planning notification behavior

Settings has separate switches for timeline task starts, an overdue-task check, and a Saturday care summary. Calendar events keep their calendar app alerts.

- Unfinished timeline tasks notify at their start, including recurring tasks and individual rescheduling changes.
- Four or more unfinished tasks whose end times have passed trigger a review alert, at most once per local calendar day. HomeBase checks on opening, waking, data saves, and once per minute while running.
- Saturdays at 9 a.m. local time, one care summary lists overdue items and items due within seven days across chores, personal maintenance, and doctors. Weekly chores and entries without recorded history are excluded; empty summaries are skipped.
- Clicking a timeline alert opens the relevant day. A care summary opens the maintenance category of its first listed item.

Alerts are scheduled locally, with the next 48 task starts within 28 days and the next four Saturday summaries queued ahead. Reopen HomeBase to replenish the queue after a long absence. Notification permission and macOS Focus settings control delivery.

## Batch entry

In **Add Chore** or **Add Doctor**, enable **Batch add**. Use day or frequency headings, then one entry per line. The preview shows each assignment before the batch is saved.

```text
Monday:
Laundry
Change bedding

Tuesday:
Clean bathroom

Monthly:
Clean oven

Every 3 Months:
Clean windows

Every 6 Months:
Clean curtains

Yearly:
Review home maintenance
```

Doctor batches start with all four supported frequency headings ready to fill in:

```text
Monthly:
Monthly review

Every 3 Months:
Quarterly review

Every 6 Months:
Dentist

Yearly:
Vision
```

Blank lines are ignored. Headings apply until the next heading; entries before any heading use the form’s default frequency and day. Weekly headings are supported only for chores. An optional last-completion or last-visit date applies to every entry in that batch.

## Project Quick Add

Put the project name first, followed by consecutive week headings and step lines:

```text
Organize the kitchen
Week 1
- Step: Sort the pantry
- Step: List missing supplies
Week 2
- Step: Organize storage containers
```

Projects support up to four consecutive weeks and twelve steps. Quick Add accepts up to 10,000 characters and previews validation issues before importing.

## Requirements

- macOS 14 Sonoma or later.
- Xcode 16 or later for the project format and Swift Testing.
- Apple’s SwiftUI, SwiftData, EventKit, and UserNotifications frameworks. No external package dependencies are required.

The project, scheme, module, and bundle identifier retain the **NightLoop** name for compatibility with existing data. The built application is **HomeBase.app**.

## Build and run

1. Open `NightLoop.xcodeproj` in Xcode.
2. Select the **NightLoop** scheme and **My Mac** destination.
3. Configure your signing team if Xcode requests it.
4. Build and run with **Product → Run**.

To build a release from the repository root:

```bash
xcodebuild \
  -project NightLoop.xcodeproj \
  -scheme NightLoop \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath /tmp/HomeBase-build \
  build
```

The application is generated at:

```text
/tmp/HomeBase-build/Build/Products/Release/HomeBase.app
```

Copy the built app into Applications to install it locally. Quit any development copy before opening the installed app.

## Permissions and storage

- **Calendar:** Full EventKit access is required to read events and save time changes to explicitly unlocked calendars. Calendar-provider synchronization makes those changes available on other devices connected to that account.
- **Reminders:** separate permission enables reading and writing the chosen list. Changes sync through the list’s existing account.
- **Notifications:** optional permission is requested when enabling the nightly reminder.

Routines, projects, maintenance entries, and their histories are stored locally with SwiftData. HomeBase does not use CloudKit for this local store or require its own backend account. Calendar and Reminders account synchronization remains managed by macOS and the account provider.

The sandboxed data store uses the existing bundle identifier, `com.nightloop.NightLoop`, and is located at:

```text
~/Library/Containers/com.nightloop.NightLoop/Data/Library/Application Support/NightLoopLocal.store
```

Schema migrations preserve data as the model evolves. Back up the app’s local data before replacing an installation or changing its persistence configuration.

## Tests

The `NightLoopTests` target uses Swift Testing for parsing, routine and project workflows, dates, calendar event handling, Inbox behavior, completion history, statistics, and schema migrations.

Run tests through **Product → Test** in Xcode, or from the repository root:

```bash
xcodebuild \
  -project NightLoop.xcodeproj \
  -scheme NightLoop \
  -destination 'platform=macOS' \
  test
```

The Xcode test target is app-hosted, so this command can launch HomeBase.

## Source layout

```text
Config/                 App metadata and sandbox entitlements
NightLoop/
  Components/           Shared visual styles and surfaces
  Models/               SwiftData models and versioned schemas
  Services/             Persistence, parsing, calendars, reminders, and statistics
  Views/                Dashboard, routines, maintenance, projects, and settings
NightLoopTests/         Automated tests
NightLoop.xcodeproj/    Xcode project and shared scheme
```
