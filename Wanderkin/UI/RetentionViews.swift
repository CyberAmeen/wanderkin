import SwiftUI

/// Home card for the Daily Trail: walk 2,000 steps, claim a reward that grows over a 7-day cycle.
struct DailyTrailCard: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var justClaimed: Int?

    var body: some View {
        let status = store.dailyTrailStatus
        let streak = store.dailyTrailStreak
        let rules = store.engine.balance.dailyTrail
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily Trail").heading(.title3)
                Spacer()
                if streak > 0 {
                    Label("\(streak)-day streak", systemImage: "flame.fill")
                        .font(.nunito(.caption, .black)).foregroundStyle(Theme.Palette.gold)
                        .accessibilityLabel("\(streak) day streak")
                }
            }
            weekDots(streak: streak, status: status, count: rules.rewards.count)
            switch status {
            case let .walking(left, reward, atRisk):
                ThemedBar(value: Double(rules.goal - left) / Double(max(1, rules.goal)), height: 12)
                Text(atRisk ? "\(left.formatted()) more steps keeps your streak going. Reward: +\(reward.formatted())"
                            : "Walk \(left.formatted()) more steps today for +\(reward.formatted()) steps to spend.")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
            case let .ready(reward):
                Button {
                    withAnimation(.spring) { justClaimed = store.claimDailyTrail() }
                } label: {
                    Label("Claim +\(reward.formatted()) steps", systemImage: "gift.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle())
            case let .claimed(tomorrow):
                Text(justClaimed.map { "+\($0.formatted()) steps added to your den wallet! " } ?? "Done for today. ")
                    + Text("Tomorrow: +\(tomorrow.formatted()).")
                Text(restLine).font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
        }
        .font(.nunito(.subheadline))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
        .accessibilityElement(children: .contain)
    }

    private var restLine: String {
        let rests = store.state.dailyTrail?.rests ?? 0
        return rests > 0 ? "You have a Rest Day: miss one day and your streak waits for you."
                         : "Every 7th day earns a Rest Day, so one missed day won't break your streak."
    }

    /// Seven dots for this week of the cycle: filled for days done, a ring for today.
    private func weekDots(streak: Int, status: DailyTrailStatus, count: Int) -> some View {
        let claimedToday: Bool = { if case .claimed = status { return true } else { return false } }()
        let doneInCycle = streak == 0 ? 0 : ((streak - 1) % count) + 1
        let done = claimedToday ? doneInCycle : (doneInCycle == count ? 0 : doneInCycle)
        return HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                ZStack {
                    Circle().fill(i < done ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(theme.line.opacity(0.18)))
                    if i == count - 1 { Image(systemName: "star.fill").font(.system(size: 10, weight: .black)).foregroundStyle(.white) }
                }
                .frame(width: 22, height: 22)
                .overlay { if i == done && !claimedToday { Circle().stroke(Theme.Palette.gold, lineWidth: 2.5) } }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A one-time Home prompt offering reminders, shown after the first hatch until answered.
struct RemindersPrompt: View {
    @Environment(\.theme) private var theme
    @AppStorage("remindersPromptAnswered") private var answered = false
    @Environment(GameStore.self) private var store

    var body: some View {
        if !answered {
            VStack(alignment: .leading, spacing: 10) {
                Text("Want a heads-up?").heading(.title3)
                Text("We can tell you when an egg is about to hatch, when a trip comes home, and give one evening nudge to walk. Never at night.")
                    .font(.nunito(.subheadline)).foregroundStyle(theme.muted)
                HStack {
                    Button("Turn on reminders") {
                        Task {
                            _ = await Reminders.shared.enable()
                            await Reminders.shared.reschedule(store: store)
                            answered = true
                        }
                    }
                    .buttonStyle(InkButtonStyle(compact: true))
                    Spacer()
                    Button("Not now") { answered = true }.font(.nunito(.subheadline, .bold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding().paperCard()
        }
    }
}

/// Reminder settings (from Home's More menu).
struct RemindersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) private var store
    @State private var settings = Reminders.shared.settings
    @State private var denied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Reminders", isOn: Binding(get: { settings.enabled }, set: { on in
                        Task {
                            if on { _ = await Reminders.shared.enable() } else { Reminders.shared.disable() }
                            settings = Reminders.shared.settings
                            denied = on && !settings.enabled
                            await Reminders.shared.reschedule(store: store)
                        }
                    }))
                    if denied {
                        Text("Notifications are off for Wanderkin. Turn them on in Settings > Notifications > Wanderkin.")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                } footer: { Text("Nothing is ever sent during quiet hours. Reminders are made on your iPhone; nothing goes to a server.") }
                if settings.enabled {
                    Section("What to remind me about") {
                        Toggle("An egg is about to hatch (or hatched)", isOn: $settings.eggs)
                        Toggle("A trip came home", isOn: $settings.trips)
                        Toggle("Evening walk nudge", isOn: $settings.dailyNudge)
                        if settings.dailyNudge {
                            Picker("Nudge time", selection: $settings.nudgeHour) {
                                ForEach(9..<21, id: \.self) { h in Text(hourLabel(h)).tag(h) }
                            }
                        }
                    }
                    Section("Quiet hours") {
                        Picker("From", selection: $settings.quietStart) {
                            ForEach(18..<24, id: \.self) { h in Text(hourLabel(h)).tag(h) }
                        }
                        Picker("Until", selection: $settings.quietEnd) {
                            ForEach(5..<11, id: \.self) { h in Text(hourLabel(h)).tag(h) }
                        }
                    }
                }
            }
            .navigationTitle("Reminders")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: settings) { _, new in
                Reminders.shared.settings = new
                Task { await Reminders.shared.reschedule(store: store) }
            }
            .task { denied = await Reminders.shared.permissionDenied() && settings.enabled }
        }
    }

    private func hourLabel(_ h: Int) -> String {
        let d = Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date()) ?? Date()
        return d.formatted(date: .omitted, time: .shortened)
    }
}
