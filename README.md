# HomeBase

![HomeBase app icon](NightLoop/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png)

A compact macOS app for daily routines, calendars, reminders, home maintenance, and personal projects. Built with SwiftUI and SwiftData, with a warm journal-style interface.

## Features

### Day Timeline

Use the sun/moon button to switch between the Day timeline and the existing Night journal. Add a task with a title, start date/time, duration, and icon; click its title to edit or delete it. Tasks save locally and can be completed independently of the bubble's elapsed-time fill, with Undo for completion changes.

The timeline updates each minute, compresses empty time, and shows timed appointments from your selected calendars as read-only. All-day events stay out of Day. Tasks work without calendar access.

Choose one or several calendars from the timeline filter or Settings → Calendar. Selecting none hides appointments without hiding tasks. Day reports unavailable selections and refreshes when calendar data changes, the app becomes active, the Mac wakes, or the time zone changes. Revoking calendar access clears cached appointments; no calendar events are written or rescheduled by HomeBase.

Tasks can repeat every day, on weekdays, or on selected days. Each occurrence has its own completion state. Editing a recurring task offers “Just this occurrence” or “This and future occurrences”; deleting offers the same scopes to skip one occurrence or stop future ones. Earlier schedules and completion history are kept.

Drag a NightApp task onto a time in the Day timeline to reschedule it. The proposed time range appears while hovering, snaps to five-minute intervals, and preserves duration and completion. Recurring moves offer the same occurrence/future scope choices. Calendar appointments remain fixed. Use Undo to reverse a move; it refuses to overwrite a subsequent schedule edit. For series date changes or an overnight occurrence moved across its origin day, use the task editor (or choose Just this occurrence).

### Daily

An expandable checklist organized into **Morning, Afternoon, and Night**.

- Schedule steps for every day or selected weekdays.
- Add optional weekday variations beneath a step’s title.
- Use Edit Daily → Schedule & details to manage a habit’s days, weekday notes, and reference items together. Notes stay beneath the habit’s name in Daily. For reference items, paste one item per line, reorder items, and choose their weekdays. Click a habit’s name to open its reference list; these items have no checkboxes and do not change completion statistics.
- Keep Exercise linked to the selected activity in Today’s Cards, with one shared completion state. Move the fixed Exercise step between groups or reorder it.
- See Body Care and Hobby selections plus today’s weekly chores alongside your routine.
- Complete linked chores from Daily or the House Chores page; both use the same history.
- Personal Maintenance has its own page for monthly, quarterly, semiannual, and yearly tasks, with batch input, editing, and completion controls. It does not add weekly tasks to Daily.
- Drag chores within a weekday on the House Chores page to set their order; Daily uses the same order. Use the pencil beside a chore to edit it without deleting its history.

### Today and Week

Daily and weekly agendas share a **60/40 split card** with scrollable event lists.

- Connect Calendar once for both columns.
- Choose calendars independently for Today and Week, or include all calendars automatically.
- Preview tomorrow by clicking the Today title. Daily and Inbox remain independent of that preview.
- See calendar colors, all-day events, and multi-day events. Canceled events and declined invitations are excluded.

### Today’s Cards and statistics

Choose Body Care, Exercise, and Hobby activities, assign weekday defaults, and track completion. Three Experiment slots support grouped checklists and archived experiment summaries. Weekly statistics summarize activity and routine completion. Daily statistics include seven daily percentage bars; future days are excluded from the weekly total. Daily progress measures the percentage of scheduled routine habits completed through today, so partially completed days count. These percentages use the current habit schedule.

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

- **Calendar:** EventKit access is required to read events. HomeBase does not edit calendar events.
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
