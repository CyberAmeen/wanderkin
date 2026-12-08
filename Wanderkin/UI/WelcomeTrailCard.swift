import SwiftUI

/// Home-screen checklist for the Welcome Trail (first-day rewards). Hidden once every rung is reached.
/// Each rung's celebration shows as the event banner (RootView) the moment it's reached.
struct WelcomeTrailCard: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store

    var body: some View {
        let progress = store.engine.welcomeProgress(store.state)
        let walked = store.state.totalSteps
        let next = progress.first { !$0.done }?.rung
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Welcome Trail").font(.nunito(.headline, .bold))
                Spacer()
                Text("\(progress.filter(\.done).count)/\(progress.count)")
                    .font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
            }
            if let next {
                ThemedBar(value: min(1, Double(walked) / Double(max(1, next.steps))))
                Text("\(max(0, next.steps - walked).formatted()) steps to: \(next.title)")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
            ForEach(progress, id: \.rung.id) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.done ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(theme.muted))
                    Text(item.rung.steps.formatted()).font(.nunito(.subheadline, .bold)).frame(minWidth: 56, alignment: .leading)
                    Text(item.rung.title).font(.nunito(.subheadline))
                        .foregroundStyle(item.done ? theme.muted : theme.text)
                        .strikethrough(item.done, color: theme.muted)
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
        .animation(.spring, value: walked)
    }
}
