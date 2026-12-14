import SwiftUI
import WidgetKit

// Home Screen and Lock Screen widgets. They read the snapshot the app writes (Wanderkin/Shared/WidgetSnapshot.swift)
// and never count steps themselves; the app refreshes them when it counts steps (also in background wakes).

@main
struct WanderkinWidgetBundle: WidgetBundle {
    var body: some Widget {
        BuddyWidget()
        StepsLockWidget()
    }
}

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
    let buddy: UIImage?
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snap: .placeholder, buddy: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(entry(preview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        // One entry now, one at midnight (steps reset to 0 for the new day), then ask again in an hour.
        var entries = [entry(at: now)]
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(24 * 3600))
        if midnight.timeIntervalSince(now) < 3600 { entries.append(entry(at: midnight)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }

    private func entry(at date: Date = Date(), preview: Bool = false) -> SnapshotEntry {
        let snap = WidgetSnapshot.load() ?? (preview ? .placeholder : .empty)
        let image = WidgetSnapshot.buddyImageURL.flatMap { UIImage(contentsOfFile: $0.path) }
        return SnapshotEntry(date: date, snap: snap, buddy: image.map(Self.small))
    }

    /// Widgets have a tight memory limit: keep the picture small.
    private static func small(_ img: UIImage) -> UIImage {
        let side: CGFloat = 220
        guard max(img.size.width, img.size.height) > side else { return img }
        let scale = side / max(img.size.width, img.size.height)
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }
}

extension WidgetSnapshot {
    static let empty = WidgetSnapshot(buddyName: nil, buddyDetail: nil, stepsToday: 0, day: dayKey(Date()), dailyGoal: 10_000,
                                      egg: nil, streak: 0, trailReady: false, tripsBack: 0, updatedAt: .distantPast, isNight: false)
}

// MARK: Look (matches the app: Storybook Dusk by day, Night Atlas by night)

struct WidgetPalette {
    let night: Bool
    var bgTop: Color { night ? Color(red: 0.08, green: 0.09, blue: 0.24) : Color(red: 0.95, green: 0.64, blue: 0.49) }
    var bg: Color { night ? Color(red: 0.05, green: 0.06, blue: 0.16) : Color(red: 1.0, green: 0.96, blue: 0.88) }
    var text: Color { night ? Color(red: 0.96, green: 0.93, blue: 0.84) : Color(red: 0.23, green: 0.16, blue: 0.12) }
    var muted: Color { text.opacity(0.65) }
    var accent: Color { night ? Color(red: 0.96, green: 0.80, blue: 0.42) : Color(red: 0.93, green: 0.40, blue: 0.22) }
    var track: Color { text.opacity(0.15) }
}

struct Ring: View {
    let value: Double
    let color: Color
    let track: Color
    var width: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: width)
            Circle().trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: Home Screen widget (small + medium)

struct BuddyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BuddyWidget", provider: SnapshotProvider()) { entry in
            BuddyWidgetView(entry: entry)
        }
        .configurationDisplayName("Walking buddy")
        .description("Your buddy, today's steps and your closest egg.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct BuddyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        let s = entry.snap
        let p = WidgetPalette(night: s.isNight)
        let steps = s.steps(at: entry.date)
        Group {
            if family == .systemMedium {
                HStack(spacing: 12) {
                    buddyPicture(p).frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 8) {
                        stepsBlock(steps, s, p)
                        if let egg = s.egg { eggBlock(egg, p) }
                        badges(s, p)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top) {
                        Text(s.buddyName ?? "Wanderkin").font(.system(.caption, design: .rounded).weight(.heavy))
                            .foregroundStyle(p.text).lineLimit(1)
                        Spacer(minLength: 0)
                        if s.streak > 0 {
                            Label("\(s.streak)", systemImage: "flame.fill").font(.system(.caption2, design: .rounded).weight(.black))
                                .foregroundStyle(p.accent).labelStyle(.titleAndIcon)
                        }
                    }
                    buddyPicture(p).frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack(spacing: 6) {
                        Ring(value: Double(steps) / Double(max(1, s.dailyGoal)), color: p.accent, track: p.track, width: 4)
                            .frame(width: 16, height: 16)
                        Text(steps.formatted()).font(.system(.headline, design: .rounded).weight(.black)).foregroundStyle(p.text)
                            .minimumScaleFactor(0.7).lineLimit(1)
                    }
                }
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [p.bgTop, p.bg], startPoint: .top, endPoint: .center)
        }
        .widgetURL(URL(string: "wanderkin://home"))
    }

    @ViewBuilder private func buddyPicture(_ p: WidgetPalette) -> some View {
        if let img = entry.buddy {
            Image(uiImage: img).resizable().scaledToFit()
                .accessibilityLabel(entry.snap.buddyName ?? "Your walking buddy")
        } else {
            Image(systemName: "oval.portrait.fill").resizable().scaledToFit().padding(14)
                .foregroundStyle(p.accent.opacity(0.6))
                .accessibilityLabel("Your egg")
        }
    }

    private func stepsBlock(_ steps: Int, _ s: WidgetSnapshot, _ p: WidgetPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("TODAY").font(.system(.caption2, design: .rounded).weight(.black)).foregroundStyle(p.muted)
            Text(steps.formatted()).font(.system(.title2, design: .rounded).weight(.black)).foregroundStyle(p.text)
                .minimumScaleFactor(0.7).lineLimit(1)
            Text("of \(s.dailyGoal.formatted()) steps").font(.system(.caption2, design: .rounded).weight(.bold)).foregroundStyle(p.muted)
        }
    }

    private func eggBlock(_ egg: WidgetSnapshot.EggInfo, _ p: WidgetPalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(egg.title).font(.system(.caption, design: .rounded).weight(.heavy)).foregroundStyle(p.text)
            ProgressView(value: min(1, egg.progress)).tint(p.accent)
            Text(egg.stepsLeft == 0 ? "Ready to hatch!" : "\(egg.stepsLeft.formatted()) steps to go")
                .font(.system(.caption2, design: .rounded)).foregroundStyle(p.muted)
        }
    }

    /// The most useful one-liner: a waiting reward, then a trip home, then the streak.
    private static func badge(_ s: WidgetSnapshot) -> (icon: String, text: String)? {
        if s.trailReady { return ("gift.fill", "Trail reward") }
        if s.tripsBack > 0 { return ("house.fill", s.tripsBack == 1 ? "1 trip home" : "\(s.tripsBack) trips home") }
        if s.streak > 0 { return ("flame.fill", "\(s.streak)-day streak") }
        return nil
    }

    @ViewBuilder private func badges(_ s: WidgetSnapshot, _ p: WidgetPalette) -> some View {
        if let b = Self.badge(s) {
            Label(b.text, systemImage: b.icon).font(.system(.caption2, design: .rounded).weight(.heavy))
                .foregroundStyle(p.accent).lineLimit(1)
        }
    }
}

// MARK: Lock Screen widgets

struct StepsLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StepsLockWidget", provider: SnapshotProvider()) { entry in
            StepsLockView(entry: entry)
        }
        .configurationDisplayName("Steps and egg")
        .description("Today's steps, your egg and your streak at a glance.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct StepsLockView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        let s = entry.snap
        let steps = s.steps(at: entry.date)
        Group {
            switch family {
            case .accessoryCircular:
                Gauge(value: Double(min(steps, s.dailyGoal)), in: 0...Double(max(1, s.dailyGoal))) {
                    Image(systemName: "shoeprints.fill")
                } currentValueLabel: {
                    Text(Self.short(steps)).font(.system(.body, design: .rounded).weight(.black))
                }
                .gaugeStyle(.accessoryCircular)
            case .accessoryInline:
                if let egg = s.egg, egg.stepsLeft > 0 {
                    Label("\(steps.formatted()) steps · egg in \(egg.stepsLeft.formatted())", systemImage: "shoeprints.fill")
                } else {
                    Label("\(steps.formatted()) steps today", systemImage: "shoeprints.fill")
                }
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(s.buddyName ?? "Wanderkin").font(.system(.headline, design: .rounded).weight(.heavy))
                        if s.streak > 0 { Spacer(); Label("\(s.streak)", systemImage: "flame.fill").font(.caption.weight(.bold)) }
                    }
                    Text("\(steps.formatted()) steps today").font(.system(.subheadline, design: .rounded))
                    if let egg = s.egg {
                        ProgressView(value: min(1, egg.progress)) {
                            Text(egg.stepsLeft == 0 ? "\(egg.title) ready!" : "\(egg.title): \(egg.stepsLeft.formatted()) to go")
                                .font(.system(.caption2, design: .rounded))
                        }
                    }
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(URL(string: "wanderkin://home"))
    }

    static func short(_ n: Int) -> String {
        n >= 10_000 ? "\(n / 1000)k" : n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
    }
}
