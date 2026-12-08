import SwiftUI
import UniformTypeIdentifiers

/// The trading-card style profile built to be shared (design doc: "Show-off card").
struct CardView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let kinID: UUID

    private var kin: Wanderkin? { store.state.kin.first { $0.id == kinID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let kin {
                    VStack(spacing: 18) {
                        WanderkinCard(kin: kin, balance: store.engine.balance, animated: true)
                        HStack(spacing: 12) {
                            if store.awayKin.contains(kin.id) {
                                Label("Out exploring", systemImage: "map").foregroundStyle(.secondary)
                            } else if store.state.buddyID != kin.id {
                                Button("Walk with \(kin.name ?? "this one")", systemImage: "figure.walk") {
                                    store.setBuddy(kin.id)
                                }
                                .buttonStyle(.borderedProminent).tint(.orange)
                            } else {
                                Label("Walking buddy", systemImage: "figure.walk").foregroundStyle(.orange)
                            }
                            ShareLink(item: CardSnapshot(kin: kin, balance: store.engine.balance),
                                      preview: SharePreview(kin.name ?? "Wanderkin", image: Image(systemName: "pawprint"))) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding()
                }
            }
            .background(Color(red: 250 / 255, green: 246 / 255, blue: 238 / 255).ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

/// The card itself. `animated: false` draws a still picture (used for sharing).
struct WanderkinCard: View {
    let kin: Wanderkin
    let balance: GameBalance
    var animated = true

    private var info: SpeciesInfo? { CreatureLibrary.catalog.info(kin.species) }
    private var speciesName: String { CreatureLibrary.displayName(for: kin.species) }
    private var rarity: Rarity { info?.rarity ?? .common }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                CardBackground(morph: kin.morph, starSeed: kin.starSeed, animated: animated)
                if animated {
                    CreatureView(kin: kin, animation: .idle, widthShare: 0.8, groundShare: 0.28)
                } else {
                    // Drawn synchronously so the share picture isn't blank.
                    if let img = CreatureThumbnail.image(species: kin.species, morph: kin.morph) {
                        Image(uiImage: img).resizable().scaledToFit().padding(20)
                    }
                }
            }
            .frame(height: 260)
            .clipped()

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(kin.name ?? speciesName).font(.title.bold())
                    Spacer()
                    Text(rarity.title.uppercased()).font(.caption.weight(.heavy)).foregroundStyle(rarityColor)
                }
                Text("\(kin.stage(balance).title) \(kin.title(speciesName: speciesName))")
                    .font(.subheadline).foregroundStyle(textSecondary)
                MorphTags(kin: kin)
                Divider().overlay(textSecondary.opacity(0.4))
                if let parents = kin.parentSpecies, parents.count == 2 {
                    stat("Parents", "\(CreatureLibrary.displayName(for: parents[0])) + \(CreatureLibrary.displayName(for: parents[1]))")
                }
                stat("Steps together", kin.stepsTogether.formatted())
                stat("Days together", "\(daysTogether)")
                stat("Hatched", kin.hatchedAt.formatted(date: .long, time: .omitted))
                if let note = info?.note { Text(note).font(.footnote.italic()).foregroundStyle(textSecondary) }
            }
            .padding(18)
            .foregroundStyle(textPrimary)
        }
        .background(panelColor)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(frameColor, lineWidth: 6))
        .shadow(color: glowColor.opacity(0.5), radius: kin.morph == nil ? 6 : 18)
    }

    private var daysTogether: Int {
        max(1, (Calendar.current.dateComponents([.day], from: kin.hatchedAt, to: Date()).day ?? 0) + 1)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(textSecondary)
            Spacer()
            Text(value).bold()
        }
        .font(.subheadline)
    }

    // Rarer = bolder frame; morphs restyle the whole card.
    private var rarityColor: Color {
        switch rarity {
        case .common: return Color(red: 0.55, green: 0.5, blue: 0.42)
        case .uncommon: return Color(red: 0.2, green: 0.6, blue: 0.45)
        case .rare: return Color(red: 0.2, green: 0.45, blue: 0.85)
        case .superRare: return Color(red: 0.85, green: 0.5, blue: 0.1)
        case .mythic: return Color(red: 0.6, green: 0.25, blue: 0.85)
        }
    }
    private var frameColor: Color {
        switch kin.morph {
        case .shadow: return Color(red: 0.35, green: 0.3, blue: 0.5)
        case .cloud: return Color(red: 0.85, green: 0.88, blue: 0.95)
        case .starlit: return Color(red: 0.75, green: 0.7, blue: 1.0)
        case nil: return rarityColor
        }
    }
    private var glowColor: Color { kin.morph == nil ? .black.opacity(0.4) : frameColor }
    private var panelColor: Color {
        switch kin.morph {
        case .shadow, .starlit: return Color(red: 0.12, green: 0.11, blue: 0.18)
        case .cloud: return Color(red: 0.98, green: 0.98, blue: 1.0)
        case nil: return .white
        }
    }
    private var textPrimary: Color { kin.morph == .shadow || kin.morph == .starlit ? .white : .primary }
    private var textSecondary: Color { kin.morph == .shadow || kin.morph == .starlit ? .white.opacity(0.65) : .secondary }
}

/// The picture area behind the animal: plain, dusky (Shadow), pearly (Cloud) or a night sky (Starlit).
struct CardBackground: View {
    let morph: Morph?
    let starSeed: UInt64?
    var animated = true

    var body: some View {
        switch morph {
        case .starlit:
            ZStack {
                LinearGradient(colors: [Color(red: 0.05, green: 0.05, blue: 0.16), Color(red: 0.18, green: 0.12, blue: 0.32)],
                               startPoint: .top, endPoint: .bottom)
                if animated {
                    TimelineView(.animation) { t in sky(time: t.date.timeIntervalSinceReferenceDate) }
                } else {
                    sky(time: 0)
                }
            }
        case .shadow:
            RadialGradient(colors: [Color(red: 0.3, green: 0.26, blue: 0.42), Color(red: 0.1, green: 0.09, blue: 0.16)],
                           center: .center, startRadius: 10, endRadius: 260)
        case .cloud:
            LinearGradient(colors: [.white, Color(red: 0.9, green: 0.93, blue: 1.0), Color(red: 1.0, green: 0.94, blue: 0.97)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        case nil:
            LinearGradient(colors: [Color(red: 1.0, green: 0.96, blue: 0.9), Color(red: 0.96, green: 0.9, blue: 0.82)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private func sky(time: Double) -> some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: (starSeed ?? 7) ^ 0x5eed)
            for _ in 0..<70 {
                let x = Double.random(in: 0...1, using: &rng) * size.width
                let y = Double.random(in: 0...1, using: &rng) * size.height
                let r = Double.random(in: 0.6...2.0, using: &rng)
                let phase = Double.random(in: 0...6.28, using: &rng)
                let a = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * 1.6 + phase))
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(a)))
            }
        }
    }
}

/// A shareable picture of the card.
struct CardSnapshot: Transferable {
    let kin: Wanderkin
    let balance: GameBalance

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { snapshot in
            try await MainActor.run {
                let renderer = ImageRenderer(content:
                    WanderkinCard(kin: snapshot.kin, balance: snapshot.balance, animated: false)
                        .frame(width: 360).padding(20)
                        .background(Color(red: 250 / 255, green: 246 / 255, blue: 238 / 255)))
                renderer.scale = 3
                guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }
        }
    }
}
