import SwiftUI

// The Kinlands Journey screens (Dec 13 2026 grand ideas): the Home card, the map, region and Ancient
// title cards, the caravan, postcards and the Rumour Book. Ancients are emoji placeholders until the
// big hand-inked paintings exist.

enum KinlandsSection: String, CaseIterable, Identifiable {
    case map, caravan, postcards, rumours
    var id: String { rawValue }
    var title: String {
        switch self {
        case .map: return "Map"
        case .caravan: return "Caravan"
        case .postcards: return "Postcards"
        case .rumours: return "Rumours"
        }
    }
}

private func kmText(_ km: Double) -> String {
    km < 10 ? String(format: "%.1f km", km) : "\(Int(km).formatted()) km"
}

// MARK: Home card

struct KinlandsCard: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var open: KinlandsSection?
    @State private var collected: JourneyFinds?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Kinlands Journey").heading(.title3)
                Spacer()
                if store.isBlessed {
                    StickerChip(text: "Blessed", systemImage: "sparkles").scaleEffect(0.85)
                }
            }
            if store.journey == nil {
                Text("Eight lands and 1,500 km of them, walked into being one step at a time. Landmarks, treats, rumours of legends, and Ancients so big that hills grow on them.")
                    .font(.nunito(.subheadline))
                Button { store.setOutOnJourney() } label: {
                    Label("Set out from Hearthmeadow", systemImage: "map.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle())
            } else {
                progress
                HStack(spacing: 8) {
                    if store.journeyFindsWaiting > 0 {
                        Button {
                            withAnimation(.spring) { collected = store.collectJourneyFinds() }
                        } label: {
                            Label("Collect +\(store.journeyFindsWaiting.formatted())", systemImage: "gift.fill")
                                .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(InkButtonStyle())
                    }
                    Button { open = .map } label: {
                        Label("Open map", systemImage: "map").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
                if let collected, collected.steps > 0 {
                    Text(findsLine(collected)).font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
                }
            }
        }
        .padding().paperCard()
        .sheet(item: $open) { s in KinlandsView(section: s) }
        .fullScreenCover(item: Binding(get: { store.nextTitleCard.map(TitleCardID.init) }, set: { _ in })) { card in
            KinlandsTitleCard(id: card.id) { store.markTitleCardSeen(card.id) }
        }
    }

    @ViewBuilder private var progress: some View {
        let region = store.currentRegion
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(region.name).font(.nunito(.headline, .black))
                Spacer()
                Text(kmText(store.journeyKm) + " walked").font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
            }
            ProgressView(value: store.regionProgress).tint(theme.accent)
            if let next = store.nextLandmark, let steps = store.stepsToNextLandmark {
                Text("Next: \(next.name), \(steps.formatted()) steps away").font(.nunito(.caption)).foregroundStyle(theme.muted)
            } else {
                Text("You've crossed the whole Kinlands. Every Ancient knows your name.").font(.nunito(.caption))
            }
        }
    }

    private func findsLine(_ f: JourneyFinds) -> String {
        var parts = ["+\(f.steps.formatted()) steps"]
        let treats = f.treats.values.reduce(0, +)
        if treats > 0 { parts.append("\(treats) treat\(treats == 1 ? "" : "s") for the pantry") }
        return parts.joined(separator: " · ")
    }
}

private struct TitleCardID: Identifiable { let id: String }

// MARK: The journey screen

struct KinlandsView: View {
    @Environment(\.dismiss) private var dismiss
    @State var section: KinlandsSection

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(KinlandsSection.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.vertical, 8)
                ScrollView {
                    Group {
                        switch section {
                        case .map: KinlandsMap()
                        case .caravan: CaravanList()
                        case .postcards: PostcardAlbum()
                        case .rumours: RumourBook()
                        }
                    }
                    .frame(maxWidth: 640)
                    .padding()
                    .frame(maxWidth: .infinity)
                }
            }
            .themedPage()
            .navigationTitle("The Kinlands")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

// MARK: Map

struct KinlandsMap: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var sendTo: Landmark?

    var body: some View {
        let km = store.journeyKm
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(kmText(km)) of \(Int(Kinlands.totalKm).formatted()) km").heading(.title3)
                if let c = Kinlands.comparison(forKm: km) {
                    Text("You've walked \(c).").font(.nunito(.subheadline))
                } else {
                    Text("Every step you walk moves you across the map.").font(.nunito(.subheadline))
                }
                if store.isBlessed, let until = store.journey?.blessingUntil {
                    Label("Ancient's blessing: morph odds ×1.5 until \(until.formatted(date: .abbreviated, time: .omitted))",
                          systemImage: "sparkles")
                        .font(.nunito(.caption, .bold)).foregroundStyle(theme.accent)
                }
                if store.journey == nil {
                    Button { store.setOutOnJourney() } label: {
                        Label("Set out from Hearthmeadow", systemImage: "map.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle())
                }
            }
            .padding().paperCard()

            ForEach(Kinlands.regions) { region in regionBand(region, km: km) }
        }
        .sheet(item: $sendTo) { l in SendToLandmarkView(landmark: l) }
    }

    @ViewBuilder private func regionBand(_ r: KinlandsRegion, km: Double) -> some View {
        let start = Kinlands.startKm(of: r.id)
        let entered = km >= start && store.journey != nil
        let met = store.journey?.ancientsMet.contains(r.ancient.id) ?? false
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(entered ? r.name : "Unknown land").heading(.headline)
                Spacer()
                Text("km \(Int(start)) to \(Int(start + r.lengthKm))").font(.nunito(.caption2, .bold)).foregroundStyle(theme.muted)
            }
            if entered {
                Text(r.blurb).font(.nunito(.caption)).foregroundStyle(theme.muted)
                HStack(spacing: 6) {
                    Text("At home here:").font(.nunito(.caption2, .bold)).foregroundStyle(theme.muted)
                    ForEach(r.homeAnimals, id: \.self) { a in
                        CreatureThumbnail(species: a).frame(width: 30, height: 26)
                    }
                }
                let marks = Kinlands.landmarks.filter { $0.regionID == r.id }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(marks) { l in landmarkRow(l, km: km) }
                }
            } else {
                Text("Keep walking to find out what's here.").font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
            ancientRow(r.ancient, met: met, near: entered && km >= start + r.lengthKm - Kinlands.ancientWalkKm)
        }
        .padding().paperCard()
    }

    @ViewBuilder private func landmarkRow(_ l: Landmark, km: Double) -> some View {
        let reached = l.atKm <= km
        let isNext = store.nextLandmark?.id == l.id
        if reached || isNext {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: reached ? "mappin.circle.fill" : "location.circle.fill")
                    .foregroundStyle(reached ? theme.accent : theme.muted)
                    .font(.system(size: 18, weight: .bold))
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(l.name).font(.nunito(.subheadline, .bold))
                        Spacer()
                        Text(kmText(l.atKm)).font(.nunito(.caption2)).foregroundStyle(theme.muted)
                    }
                    if reached {
                        Text(l.lore).font(.nunito(.caption)).foregroundStyle(theme.muted)
                        if let r = Legends.rumourAt(landmark: l.id) {
                            Label("You overheard a rumour here", systemImage: "ear").font(.nunito(.caption2, .bold))
                                .foregroundStyle(theme.accent)
                                .accessibilityHint(Legends.rumour(r)?.text ?? "")
                        }
                        Button("Send someone here") { sendTo = l }
                            .font(.nunito(.caption, .bold))
                    } else if let steps = store.stepsToNextLandmark {
                        Text("You are here. \(steps.formatted()) steps to go.").font(.nunito(.caption, .bold))
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func ancientRow(_ a: Ancient, met: Bool, near: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(met || near ? a.emoji : "❔").font(.system(size: 40))
                .frame(width: 56, height: 56)
                .background(theme.accent.opacity(met ? 0.2 : 0.06), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                SectionLabel(text: "Ancient")
                if met {
                    Text(a.name).font(.nunito(.headline, .black))
                    Text("You walked beside \(a.looks).").font(.nunito(.caption))
                } else if near {
                    Text("Something enormous walks beside you.").font(.nunito(.subheadline, .bold))
                    Text("Keep going. It's waiting for you at the end of this land.").font(.nunito(.caption)).foregroundStyle(theme.muted)
                } else {
                    Text("A giant guards the last \(Int(Kinlands.ancientWalkKm)) km of this land.").font(.nunito(.caption))
                        .foregroundStyle(theme.muted)
                }
            }
        }
    }
}

// MARK: Title cards

/// Full-screen Night Atlas moment for a new region or an Ancient.
struct KinlandsTitleCard: View {
    let id: String
    let done: () -> Void
    @State private var shown = false

    private var region: KinlandsRegion? { Kinlands.region(id) }
    private var ancientRegion: KinlandsRegion? { Kinlands.regions.first { $0.ancient.id == id } }

    var body: some View {
        let gold = Theme.Palette.goldLight
        ZStack {
            LinearGradient(colors: [Theme.Palette.indigoDeep, Theme.Palette.indigo], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                if let r = ancientRegion {
                    Text(r.ancient.emoji).font(.system(size: 120)).scaleEffect(shown ? 1 : 0.4)
                    Text("AN ANCIENT").font(.nunito(.caption, .black)).tracking(3).foregroundStyle(Theme.Palette.gold)
                    Text(r.ancient.name).font(.nunito(.largeTitle, .black)).foregroundStyle(gold)
                    Text("For the last \(Int(Kinlands.ancientWalkKm)) km of \(r.name), you walked beside \(r.ancient.looks).")
                        .font(.nunito(.body)).multilineTextAlignment(.center)
                    if let line = Legends.rumour("\(r.ancient.legend).3")?.text {
                        Text(line).font(.nunito(.subheadline, .bold)).italic().multilineTextAlignment(.center)
                            .padding().background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    }
                    Label("Its blessing: Shadow, Cloud and Starlit odds ×1.5 for \(Kinlands.blessingDays) days",
                          systemImage: "sparkles")
                        .font(.nunito(.caption, .bold)).foregroundStyle(Theme.Palette.gold)
                } else if let r = region {
                    Text("YOU HAVE REACHED").font(.nunito(.caption, .black)).tracking(3).foregroundStyle(Theme.Palette.gold)
                    Text(r.name).font(.nunito(.largeTitle, .black)).foregroundStyle(gold).scaleEffect(shown ? 1 : 0.7)
                    Text(r.blurb).font(.nunito(.body)).multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        ForEach(r.homeAnimals, id: \.self) { a in CreatureThumbnail(species: a).frame(width: 64, height: 56) }
                    }
                    Text("+\(KinlandsBalance().arrivalReward.formatted()) steps waiting on your Journey card")
                        .font(.nunito(.caption, .bold)).foregroundStyle(Theme.Palette.gold)
                }
                Spacer()
                Button { done() } label: { Text("Walk on").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
            }
            .foregroundStyle(Theme.Palette.starlight)
            .padding(28)
            .opacity(shown ? 1 : 0)
        }
        .environment(\.theme, .atlas)
        .onAppear {
            Feedback.play(ancientRegion != nil ? .elder : .rarityReveal)
            withAnimation(.spring(duration: 0.9)) { shown = true }
        }
    }
}

// MARK: Caravan

struct CaravanList: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your caravan").heading(.title3)
                Text("Up to \(KinlandsBalance().maxCaravan) Wanderkin follow your buddy across the Kinlands. Each one remembers every km, every land and every Ancient it saw, and that story stays on its card for good.")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
                if let message { Text(message).font(.nunito(.caption, .bold)).foregroundStyle(.red) }
            }
            .padding().paperCard()
            if store.journey == nil {
                Text("Set out on the journey from the Map first.").font(.nunito(.subheadline))
            }
            ForEach(store.state.kin) { kin in row(kin) }
        }
    }

    private func row(_ kin: Wanderkin) -> some View {
        let isBuddy = kin.id == store.state.buddyID
        let on = isBuddy || store.isInCaravan(kin.id)
        return HStack(spacing: 12) {
            CreatureThumbnail(species: kin.species, morph: kin.morph, coat: kin.coat).frame(width: 56, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(kin.name ?? CreatureLibrary.displayName(for: kin.species)).font(.nunito(.subheadline, .bold))
                Text(travelLine(kin, isBuddy: isBuddy)).font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
            Spacer()
            if isBuddy {
                StickerChip(text: "Leads", systemImage: "figure.walk").scaleEffect(0.8)
            } else {
                Toggle("In caravan", isOn: Binding(get: { on }, set: { message = store.setInCaravan(kin.id, $0) }))
                    .labelsHidden()
                    .disabled(store.journey == nil || store.awayKin.contains(kin.id))
            }
        }
        .padding(.vertical, 4)
    }

    private func travelLine(_ kin: Wanderkin, isBuddy: Bool) -> String {
        guard let t = kin.travels, t.km > 0 else { return isBuddy ? "Your walking buddy" : "Hasn't travelled yet" }
        var parts = ["\(kmText(t.km)) travelled", "\(t.regions.count) land\(t.regions.count == 1 ? "" : "s")"]
        if !t.ancients.isEmpty { parts.append("met \(t.ancients.count) Ancient\(t.ancients.count == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }
}

// MARK: Postcards

struct PostcardAlbum: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.postcards.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No postcards yet").heading(.title3)
                    Text("On the Map, tap \"Send someone here\" under any landmark you've reached. When they're back from the trip, they bring a postcard.")
                        .font(.nunito(.caption)).foregroundStyle(theme.muted)
                }
                .padding().paperCard()
            }
            ForEach(store.postcards) { card in postcard(card) }
        }
    }

    private func postcard(_ card: Postcard) -> some View {
        let landmark = Kinlands.landmarks.first { $0.id == card.landmark }
        let region = landmark.flatMap { Kinlands.region($0.regionID) }
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                CreatureThumbnail(species: card.species).frame(width: 72, height: 62)
                Text(region?.name ?? "").font(.nunito(.caption2, .black)).foregroundStyle(theme.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 84)
            VStack(alignment: .leading, spacing: 6) {
                Text(landmark?.name ?? "Somewhere far").font(.nunito(.headline, .black))
                Text(store.postcardText(card)).font(.nunito(.subheadline))
                Text(card.sentAt.formatted(date: .abbreviated, time: .omitted)).font(.nunito(.caption2)).foregroundStyle(theme.muted)
            }
        }
        .padding()
        .paperCard()
        .overlay(alignment: .topTrailing) {
            Image(systemName: "seal.fill").font(.system(size: 26)).foregroundStyle(theme.accent.opacity(0.7))
                .rotationEffect(.degrees(-12)).padding(10)
        }
    }
}

// MARK: Rumour Book

struct RumourBook: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Rumour Book").heading(.title3)
                Text("The Kinlands whisper about the eight legends. Overhear two rumours while crossing a land, and its Ancient tells you the rest.")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
            .padding().paperCard()
            ForEach(Kinlands.regions) { r in legend(r) }
        }
    }

    private func legend(_ r: KinlandsRegion) -> some View {
        let heard = Legends.heard(r.ancient.legend, in: store.state)
        let parts = Legends.rumours.filter { $0.legend == r.ancient.legend }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(heard > 0 ? CreatureLibrary.displayName(for: r.ancient.legend) : "An unknown legend").font(.nunito(.headline, .black))
                Spacer()
                Text("\(heard) of 3").font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
            }
            ForEach(parts) { p in
                if store.heardRumour(p.id) {
                    Text(p.text).font(.nunito(.subheadline))
                } else {
                    Text(p.part == 3 ? "Only \(r.ancient.name) knows the end of this one. Find it in \(r.name)." : "Somewhere in \(r.name), someone is whispering…")
                        .font(.nunito(.caption)).italic().foregroundStyle(theme.muted)
                }
            }
        }
        .padding().paperCard()
    }
}

// MARK: Send to a landmark

struct SendToLandmarkView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let landmark: Landmark
    @State private var picked: UUID?
    @State private var length: TripLength = .short
    @State private var message: String?

    private var candidates: [Wanderkin] {
        store.state.kin.filter { $0.id != store.state.buddyID && !store.awayKin.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("They'll explore \(landmark.name) and send home a postcard. Trips work like any other: walking brings them back.")
                        .font(.nunito(.caption)).foregroundStyle(theme.muted)
                }
                Section("Who goes?") {
                    if candidates.isEmpty {
                        Text("Everyone else is busy. Your walking buddy always stays with you.").foregroundStyle(theme.muted)
                    }
                    ForEach(candidates) { kin in
                        Button { picked = kin.id } label: {
                            HStack {
                                CreatureThumbnail(species: kin.species, morph: kin.morph, coat: kin.coat).frame(width: 56, height: 48)
                                Text(kin.name ?? CreatureLibrary.displayName(for: kin.species)).foregroundStyle(.primary)
                                Spacer()
                                if picked == kin.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
                Section("How long?") {
                    Picker("Trip", selection: $length) {
                        ForEach(TripLength.allCases) { l in
                            Text("\(l.title) · \(store.expeditionRules.steps(l).formatted()) steps").tag(l)
                        }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                if let message { Text(message).foregroundStyle(.red) }
            }
            .themedPage()
            .navigationTitle(landmark.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Go") {
                        guard let picked else { return }
                        message = store.sendToLandmark(picked, length: length, landmark: landmark.id)
                        if message == nil { dismiss() }
                    }
                    .disabled(picked == nil)
                }
            }
        }
    }
}

// MARK: On the show-off card

/// "Travelled 312 km · 3 lands · met Old Shell": the journey a Wanderkin made with you.
struct KinTravelsStrip: View {
    @Environment(\.theme) private var theme
    let travels: KinTravels

    var body: some View {
        let names = travels.ancients.compactMap { id in Kinlands.regions.first { $0.ancient.id == id }?.ancient }
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: "Kinlands travels")
            Text("\(kmText(travels.km)) travelled · \(travels.regions.count) land\(travels.regions.count == 1 ? "" : "s")")
                .font(.nunito(.subheadline, .bold))
            if !names.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) {
                    ForEach(names) { a in
                        Text("\(a.emoji) \(a.name)").font(.nunito(.caption, .bold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(theme.accent.opacity(0.18), in: Capsule())
                    }
                } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
    }
}
