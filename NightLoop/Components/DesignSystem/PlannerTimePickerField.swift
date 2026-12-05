import SwiftUI

struct PlannerTimePickerField: View {
    @Binding var date: Date
    @Binding var isValid: Bool
    @State private var text = ""
    @State private var isPresented = false
    @State private var exactMinutes = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Start time").font(.caption.weight(.medium)).foregroundStyle(JournalPalette.paperSecondaryInk)
            HStack(spacing: 8) {
                Button(action: open) { Image(systemName: "clock") }.accessibilityLabel("Choose start time")
                TextField("Start time, HH:mm", text: $text)
                    .textFieldStyle(.plain).monospacedDigit().focused($isFocused).focusEffectDisabled()
                    .onSubmit { commit() }
                    .onKeyPress(.upArrow) { step(1); return .handled }
                    .onKeyPress(.downArrow) { step(-1); return .handled }
                Button(action: open) { Image(systemName: "chevron.down").font(.caption2) }
                    .accessibilityLabel("Show time picker")
            }
            .buttonStyle(.plain)
            .padding(12)
            .foregroundStyle(JournalPalette.paperInk)
            .background(JournalPalette.plannerCream, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(isFocused || isPresented ? JournalPalette.plannerAccent : JournalPalette.plannerBorder, lineWidth: isFocused || isPresented ? 2 : 1) }
            .popover(isPresented: $isPresented) {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        PlannerTimeColumn(title: "Hours", values: Array(0..<24), selected: Calendar.autoupdatingCurrent.component(.hour, from: date)) { select(hour: $0) }
                        Rectangle().fill(JournalPalette.plannerBorder).frame(width: 1)
                        PlannerTimeColumn(title: "Minutes", values: minuteValues, selected: Calendar.autoupdatingCurrent.component(.minute, from: date)) { select(minute: $0) }
                    }
                    Toggle("Exact minutes", isOn: $exactMinutes).font(.caption).toggleStyle(.checkbox)
                    HStack {
                        Spacer()
                        Button("Done") { isPresented = false }.buttonStyle(PlannerPillButtonStyle(prominent: true))
                    }
                }
                .padding(12)
                .frame(width: 220, height: 240)
                .foregroundStyle(JournalPalette.paperInk)
                .background(JournalPalette.timePickerCream)
                .tint(JournalPalette.plannerAccent)
            }
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(JournalPalette.plannerAccent) }
        }
        .onAppear { text = ScheduledTaskTimeInput.timeText(date) }
        .onChange(of: text) { _, value in
            guard isFocused else { return }
            do {
                let parsed = try ScheduledTaskTimeInput.parse(date: ScheduledTaskTimeInput.dateText(date), time: value)
                let clock = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: parsed)
                date = try ScheduledTaskTimeInput.setting(hour: clock.hour ?? 0, minute: clock.minute ?? 0, on: date)
                isValid = true
                errorMessage = nil
            } catch {
                isValid = false
                errorMessage = "Enter a valid time as HH:mm."
            }
        }
        .onChange(of: date) { _, value in text = ScheduledTaskTimeInput.timeText(value); errorMessage = nil }
        .onChange(of: isFocused) { _, focused in if !focused { commit() } }
    }

    private var minuteValues: [Int] {
        let minute = Calendar.autoupdatingCurrent.component(.minute, from: date)
        return exactMinutes ? Array(0..<60) : Array(Set(stride(from: 0, to: 60, by: 5)).union([minute])).sorted()
    }

    private func open() {
        commit()
        isFocused = false
        isPresented = true
    }

    private func commit() {
        do {
            let parsed = try ScheduledTaskTimeInput.parse(date: ScheduledTaskTimeInput.dateText(date), time: text)
            let clock = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: parsed)
            date = try ScheduledTaskTimeInput.setting(hour: clock.hour ?? 0, minute: clock.minute ?? 0, on: date)
            text = ScheduledTaskTimeInput.timeText(date)
            isValid = true
            errorMessage = nil
        } catch {
            errorMessage = "Enter a valid time as HH:mm."
            text = ScheduledTaskTimeInput.timeText(date)
            isValid = true
        }
    }

    private func step(_ minutes: Int) {
        commit()
        do { date = try ScheduledTaskTimeInput.stepping(minutes, on: date) }
        catch { errorMessage = "That time is unavailable on this date." }
    }

    private func select(hour: Int? = nil, minute: Int? = nil) {
        let calendar = Calendar.autoupdatingCurrent
        do {
            date = try ScheduledTaskTimeInput.setting(hour: hour ?? calendar.component(.hour, from: date), minute: minute ?? calendar.component(.minute, from: date), on: date)
            errorMessage = nil
        } catch { errorMessage = "That time is unavailable on this date." }
    }
}
