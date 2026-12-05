# Scheduled tasks — milestone 3

## Delivered

- Add Task opens a detached draft with title, date/start time, duration in minutes, and 12 selectable SF Symbol icons. Cancel makes no changes. Task-title buttons reopen the editor; deletion requires confirmation.
- One-off tasks persist as `ScheduledTask` in schema V12. The new lightweight V11 → V12 migration only adds the entity; existing routines, completions, maintenance, and journal records are preserved. Earlier migration tests now target the latest schema.
- Validation runs before insertion or mutation: trimmed nonempty title, 1–1,440-minute duration, valid finite dates, and a supported icon. Store writes use the existing transaction pattern, and errors stay visible in the editor or timeline.
- Tasks and timed appointments share the existing timeline renderer. Stable task IDs distinguish their sources. Only task rows get completion bindings and editing; appointments stay read-only. Tasks render even when calendar permission is denied.
- Completion is a separate timestamp, never written by the clock or fill. Repeat completion is idempotent. Completion changes use the existing Undo coordinator and restore the original completion timestamp. Editing a task retains its identity and completion.
- The SwiftData query is scoped to the displayed day and the preceding 24 elapsed hours, enough to include supported cross-midnight tasks without loading the entire task history. The layout excludes intervals that do not intersect that day.

## Scope

These are standalone, one-off tasks. Existing Night routines and completion histories are unchanged. Recurrence and per-occurrence exceptions belong to milestone 4; drag rescheduling belongs to milestone 5. No Inbox, focus timer, colors, or calendar write access was added.

## Verification

The app and app-hosted test bundle are compiled with `build-for-testing` only. Actual model, store, layout, and migration sources are tested in an isolated command-line Swift package using memory/temporary stores. Task tests cover create/edit/delete, detached drafts, validation, completion idempotency, fill independence, V11 migration, and save/reopen behavior. The existing timeline and historical migration suites run there too.

No app launch, user-store migration, system permission changes, or app-hosted test execution is performed. Visual and hands-on acceptance remain for the user.
