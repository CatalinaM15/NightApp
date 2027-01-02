import EventKit
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var widgetContext
    @State private var widgetActionError: String?
    @EnvironmentObject private var notificationDelegate: PlanningNotificationDelegate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings
    @AppStorage("floatsAboveOtherWindows") private var floatsAboveOtherWindows = true
    @AppStorage("joinsAllSpaces") private var joinsAllSpaces = false
    @AppStorage("nightlyReminderEnabled") private var reminderEnabled = true
    @AppStorage("nightlyReminderHour") private var reminderHour = 20
    @Query private var closedDays: [ClosedDay]
    @State private var dailyReviewDate: Date?
    @AppStorage("nightlyReminderMinute") private var reminderMinute = 0
    @StateObject private var dayCoordinator = JournalDayCoordinator()
    @StateObject private var undoCoordinator = CompletionUndoCoordinator()
    @StateObject private var permissionSetup = FirstLaunchPermissionSetup()
    @StateObject private var setupCalendars = CalendarSettingsViewModel()
    @AppStorage("todayCalendarSelection") private var storedCalendarSelection = ""
    @State private var planningTomorrow = false
    @State private var calendarConnectionRevision = 0
    @State private var showsExperimentHistory = false
    @State private var showsWeeklyStats = false
    @State private var maintenancePage: MaintenanceKind?
    @SceneStorage("showsDayTimeline") private var showsDayTimeline = false
    @State private var timelineDate: Date?
    @State private var timelineTaskToAdd: Date?

    private var planningDate: Date {
        planningTomorrow
            ? Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: dayCoordinator.visibleDate) ?? dayCoordinator.visibleDate
            : dayCoordinator.visibleDate
    }

    var body: some View {
        VStack(spacing: 0) {
            if maintenancePage == nil && !showsWeeklyStats {
                header.padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 16)
            }
            ZStack {
                if let kind = maintenancePage {
                    MaintenancePage(kind: kind, date: dayCoordinator.visibleDate, undoCoordinator: undoCoordinator) {
                        maintenancePage = nil
                    }
                    .transition(reviewTransition)
                } else if showsWeeklyStats {
                    WeeklyStatsReviewView(date: dayCoordinator.visibleDate) {
                        showsWeeklyStats = false
                    } openMaintenance: { kind in
                        showsWeeklyStats = false
                        maintenancePage = kind
                    }
                    .transition(reviewTransition)
                } else if showsDayTimeline {
                    DayTimelineView(date: dayCoordinator.visibleDate,
                        refreshRevision: dayCoordinator.calendarRefreshRevision + calendarConnectionRevision,
                        undoCoordinator: undoCoordinator, selectedDate: $timelineDate, taskToAdd: $timelineTaskToAdd)
                    .transition(reviewTransition)
                } else {
                    journal
                        .transition(reviewTransition)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: showsWeeklyStats)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: maintenancePage)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: showsDayTimeline)
        .frame(minWidth: 380, minHeight: 520)
        .foregroundStyle(JournalPalette.ink)
        .background { LeatherJournalBackground() }
        .background(WindowConfigurator(
            floatsAboveOtherWindows: floatsAboveOtherWindows,
            joinsAllSpaces: joinsAllSpaces
        ))
        .overlay(alignment: .bottom) {
            if let message = undoCoordinator.message {
                UndoToast(message: message, undo: undoCoordinator.undo)
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: undoCoordinator.message)
        .tint(JournalPalette.raised)
        .background { PlanningNotificationSyncView() }
        .background { RightNowWidgetSyncView() }
        .onOpenURL { url in
            if url.scheme == "homebase", let host = url.host, host == "cards" || host == "daily" || MaintenanceKind.visible(host) != nil {
                showsWeeklyStats = false
                showsExperimentHistory = false
                showsDayTimeline = false
                planningTomorrow = false
                maintenancePage = MaintenanceKind.visible(host)
                do { try WidgetCompletionHandler.apply(url, in: widgetContext) }
                catch { widgetActionError = error.localizedDescription }
                return
            }
            guard let date = HomeBaseWidgetLink.timelineDate(from: url) else { return }
            maintenancePage = nil
            showsWeeklyStats = false
            showsExperimentHistory = false
            let addTask = HomeBaseWidgetLink.shouldAddTask(from: url)
            let targetDate = addTask ? max(date, .now) : date
            timelineDate = targetDate
            timelineTaskToAdd = addTask ? targetDate : nil
            showsDayTimeline = true
        }
        .task(id: notificationDelegate.navigationRevision) {
            guard let destination = notificationDelegate.destination else { return }
            showsWeeklyStats = false
            showsExperimentHistory = false
            if destination == "timeline" {
                maintenancePage = nil
                timelineDate = notificationDelegate.timelineDate
                showsDayTimeline = true
            } else if let kind = MaintenanceKind.visible(destination) {
                maintenancePage = kind
            }
        }
        .alert("Could Not Update Completion", isPresented: Binding(get: { widgetActionError != nil }, set: { if !$0 { widgetActionError = nil } })) {
            Button("OK", role: .cancel) { }
        } message: { Text(widgetActionError ?? "Please try again.") }
        .sheet(isPresented: $showsExperimentHistory) {
            ExperimentHistoryView()
        }
        .onChange(of: CivilDay(date: dayCoordinator.visibleDate).key) { dailyReviewDate = nil } // reviewing never outlives the day
        .task(id: reminderSyncID) {
            let manager = CalendarPermissionManager(eventStore: EKEventStore())
            let reminders = ReminderInboxService()
            await permissionSetup.run(
                calendarState: manager.state,
                requestCalendar: { try await manager.requestFullAccess() },
                remindersNeedRequest: reminders.authorizationStatus == .notDetermined,
                requestReminders: { try await reminders.requestAccess() },
                requestNotifications: { try await NightlyReminderScheduler.shared.requestPermissionIfNeeded() }
            )
            setupCalendars.refresh()
            calendarConnectionRevision += 1
            await NightlyReminderScheduler.shared.synchronize(
                isEnabled: reminderEnabled,
                time: NightlyReminderTime(hour: reminderHour, minute: reminderMinute),
                closedDays: Set(closedDays.map(\.dayKey))
            )
        }
        .sheet(isPresented: $permissionSetup.showsCalendars) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Choose calendars for daily planning").font(.headline)
                CalendarSelectionView(calendars: setupCalendars.calendars, selection: Binding(
                    get: { CalendarSelection(storedValue: storedCalendarSelection) },
                    set: { storedCalendarSelection = $0.storedValue }
                ))
                Button("Done") { permissionSetup.showsCalendars = false }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .alert("Permission Setup", isPresented: Binding(
            get: { permissionSetup.errorMessage != nil && !permissionSetup.showsCalendars },
            set: { if !$0 { permissionSetup.errorMessage = nil } }
        )) {
            Button("Settings") { openSettings() }
            Button("Continue", role: .cancel) {}
        } message: {
            Text(permissionSetup.errorMessage ?? "You can manage access in Settings.")
        }
        .toolbar {
            ToolbarItem {
                Toggle(isOn: $floatsAboveOtherWindows) {
                    Label("Keep on Top", systemImage: floatsAboveOtherWindows ? "pin.fill" : "pin")
                }
                .toggleStyle(.button)
                .tint(JournalPalette.plannerAccent)
                .help("Keep HomeBase above other windows")
                .accessibilityIdentifier("keep-on-top-toggle")
            }
            ToolbarItem {
                Button {
                    openSettings()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Open HomeBase settings")
            }
        }
    }

    private var journal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                WeeklyGlanceStrip(referenceDate: planningDate)
                DailyCareView(date: dailyReviewDate ?? dayCoordinator.visibleDate, undoCoordinator: undoCoordinator,
                              isReviewing: dailyReviewDate != nil) { dailyReviewDate = $0 }
                calendarCard
                JournalSection(title: planningTomorrow ? "Tomorrow's Cards" : "Today's Cards", systemImage: "sparkles") {
                    RoutineListView(
                        date: dayCoordinator.visibleDate,
                        planningTomorrow: $planningTomorrow,
                        undoCoordinator: undoCoordinator
                    )
                } accessory: {
                    HStack(spacing: 8) {
                        Button {
                            showsExperimentHistory = true
                        } label: {
                            Label("Experiment History", systemImage: "archivebox")
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(JournalIconButtonStyle())
                        .help("Experiment history")
                    }
                }
                ReminderInboxView(undoCoordinator: undoCoordinator)
                JournalSection(title: "Projects", systemImage: "checklist") {
                    ProjectPickerView(undoCoordinator: undoCoordinator)
                }
            }
            .padding(20)
        }
    }

    private var calendarCard: some View {
        GeometryReader { geometry in
            let availableWidth = max(geometry.size.width - 25, 0)
            HStack(alignment: .top, spacing: 12) {
                TomorrowEventsSection(
                    date: planningDate,
                    refreshRevision: dayCoordinator.calendarRefreshRevision + calendarConnectionRevision,
                    titleAction: { planningTomorrow.toggle() },
                    didConnect: { calendarConnectionRevision += 1 }
                )
                .frame(width: availableWidth * 0.6)
                Divider()
                TomorrowEventsSection(
                    date: dayCoordinator.visibleDate,
                    refreshRevision: dayCoordinator.calendarRefreshRevision + calendarConnectionRevision,
                    entireWeek: true
                )
                .font(.caption)
                .frame(width: availableWidth * 0.4)
            }
        }
        .frame(height: 220)
        .padding(16)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                maintenancePage = nil
                showsWeeklyStats = false
                showsDayTimeline.toggle()
            } label: {
                Label(showsDayTimeline ? "Switch to Night" : "Switch to Day", systemImage: "moon.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(JournalPalette.headerGold)
                    .frame(width: 42, height: 42)
                    .background(JournalPalette.raised.opacity(0.72), in: Circle())
                    .shadow(color: JournalPalette.headerGold.opacity(0.12), radius: 6)
            }
            .buttonStyle(.plain)
            .help(showsDayTimeline ? "Switch to Night" : "Switch to Day")
            .accessibilityIdentifier("day-night-switch")
            VStack(alignment: .leading, spacing: 2) {
                Text("YOUR DAILY HOME BASE")
                    .font(JournalTypography.eyebrow)
                    .tracking(1.4)
                    .foregroundStyle(JournalPalette.headerGold)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        homeTitle
                        pageButtons
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) {
                        homeTitle
                        pageButtons
                    }
                }
                Text((showsDayTimeline ? timelineDate ?? dayCoordinator.visibleDate : dayCoordinator.visibleDate)
                    .formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                    .font(.caption)
                    .foregroundStyle(JournalPalette.timePickerCream.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var homeTitle: some View {
        Text("HomeBase")
            .font(.system(.title2, design: .rounded, weight: .semibold))
            .foregroundStyle(JournalPalette.timePickerCream)
    }

    private var pageButtons: some View {
        HStack(spacing: 8) {
            Button {
                maintenancePage = nil
                showsWeeklyStats.toggle()
            } label: {
                Label("Weekly Stats", systemImage: "chart.bar.xaxis")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(PlannerViewSwitcherStyle(isActive: showsWeeklyStats))
            .accessibilityAddTraits(showsWeeklyStats ? .isSelected : [])
            .help("Weekly stats")
            ForEach(MaintenanceKind.visible) { kind in
                Button {
                    showsWeeklyStats = false
                    maintenancePage = maintenancePage == kind ? nil : kind
                } label: {
                    Label(kind.title, systemImage: kind.iconName)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(PlannerViewSwitcherStyle(isActive: maintenancePage == kind))
                .accessibilityAddTraits(maintenancePage == kind ? .isSelected : [])
                .help(kind.title)
            }
        }
    }

    private var reviewTransition: AnyTransition { .opacity }

    // Closing a day or a new day reschedules, so a closed evening never rings.
    private var reminderSyncID: String {
        "\(reminderEnabled)-\(reminderHour)-\(reminderMinute)-\(CivilDay(date: dayCoordinator.visibleDate).key)-\(closedDays.map(\.dayKey).sorted().joined())"
    }
}

struct UndoToast: View {
    let message: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text(message)
                .lineLimit(1)
            Button("Undo", action: undo)
                .keyboardShortcut("z", modifiers: .command)
                .buttonStyle(.plain)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .foregroundStyle(JournalPalette.raised)
        .background(JournalPalette.cardOpaque, in: Capsule())
        .overlay { Capsule().stroke(JournalPalette.raised, lineWidth: 1) }
        .shadow(color: .black.opacity(0.24), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
    }
}

struct JournalSection<Content: View, Accessory: View>: View {
    let title: String
    let systemImage: String
    let titleAction: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    init(
        title: String,
        systemImage: String,
        titleAction: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.systemImage = systemImage
        self.titleAction = titleAction
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                if let titleAction {
                    Button(action: titleAction) {
                        Label(title, systemImage: systemImage)
                            .font(JournalTypography.sectionTitle)
                            .foregroundStyle(JournalPalette.paperInk)
                    }
                    .buttonStyle(.plain)
                    .help("Show \(title == "Today" ? "tomorrow" : "today")")
                    .accessibilityHint("Switches the daily calendar and rotating cards; Daily and Inbox stay on today")
                } else {
                    Label(title, systemImage: systemImage)
                        .font(JournalTypography.sectionTitle)
                        .foregroundStyle(JournalPalette.paperInk)
                }
                Spacer()
                accessory
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
    }
}

extension JournalSection where Accessory == EmptyView {
    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.titleAction = nil
        self.content = content()
        self.accessory = EmptyView()
    }
}
