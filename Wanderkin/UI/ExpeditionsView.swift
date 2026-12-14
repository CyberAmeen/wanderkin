import SwiftUI

/// The Trips tab: send Wanderkin exploring, watch them travel as you walk, and open what they bring home.
struct ExpeditionsView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var showSend = false
    @State private var opened: OpenedTrip?

    /// Trips that are back come first, then the closest to home.
    private var trips: [Expedition] {
        (store.state.expeditions ?? []).sorted { ($0.isBack ? 0 : 1, $0.stepsLeft) < ($1.isBack ? 0 : 1, $1.stepsLeft) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenTitle(title: "Trips", subtitle: "Every step you walk, they travel one step too.")
                    if trips.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "map").font(.system(size: 34, weight: .bold)).foregroundStyle(theme.accent)
                            Text("Nobody is out right now").heading(.title3)
                            Text("Longer trips bring home bigger finds.").font(.nunito(.subheadline, .bold)).foregroundStyle(theme.muted)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 26).paperCard()
                    }
                    ForEach(trips) { trip in
                        TripRow(trip: trip, kin: store.state.kin.first { $0.id == trip.kinID }) {
                            let kin = store.state.kin.first { $0.id == trip.kinID }
                            if let find = store.collectExpedition(trip.id), let kin {
                                opened = OpenedTrip(kin: kin, find: find)
                                Feedback.play(.tripHome)
                            }
                        }
                        .padding(14).paperCard()
                    }
                    Button { showSend = true } label: {
                        Label("Send someone exploring", systemImage: "map.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle())
                    .disabled(trips.count >= store.expeditionRules.maxTrips)
                    Text("Up to \(store.expeditionRules.maxTrips) trips at a time. Your walking buddy stays with you.")
                        .font(.nunito(.footnote, .bold)).foregroundStyle(theme.muted)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, 18).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .themedPage()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSend) { SendTripView() }
            .sheet(item: $opened) { TripFindView(opened: $0) }
        }
    }
}

struct OpenedTrip: Identifiable {
    let id = UUID()
    let kin: Wanderkin
    let find: ExpeditionFind
}

private struct TripRow: View {
    @Environment(\.theme) private var theme
    let trip: Expedition
    let kin: Wanderkin?
    let collect: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let kin { CreatureThumbnail(species: kin.species, morph: kin.morph, coat: kin.coat).frame(width: 64, height: 56) }
            VStack(alignment: .leading, spacing: 4) {
                Text(kin?.name ?? kin.map { CreatureLibrary.displayName(for: $0.species) } ?? "Wanderkin")
                    .heading(.title3)
                Text(trip.length.title).font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
                ThemedBar(value: trip.progress)
                if trip.isBack {
                    Text("Back home with something for you!").font(.nunito(.caption, .black)).foregroundStyle(theme.accent)
                } else {
                    Text("\(trip.stepsLeft.formatted()) steps to go").font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
                }
                if trip.findBoost > 1.05 {
                    Label("Walking party: \(String(format: "%.1f", trip.findBoost))x find chance", systemImage: "person.3.fill")
                        .font(.nunito(.caption2, .bold)).foregroundStyle(theme.accent)
                }
            }
            if trip.isBack {
                Button("Open", action: collect).buttonStyle(InkButtonStyle(compact: true))
            }
        }
    }
}

private struct SendTripView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: UUID?
    @State private var length: TripLength = .short
    @State private var message: String?

    private var candidates: [Wanderkin] {
        store.state.kin.filter { $0.id != store.state.buddyID && !store.awayKin.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Who goes?") {
                    if candidates.isEmpty {
                        Text("Everyone else is busy. Your walking buddy always stays with you.")
                            .foregroundStyle(theme.muted)
                    }
                    ForEach(candidates) { kin in
                        Button {
                            picked = kin.id
                        } label: {
                            HStack {
                                CreatureThumbnail(species: kin.species, morph: kin.morph, coat: kin.coat).frame(width: 56, height: 48)
                                Text(kin.name ?? CreatureLibrary.displayName(for: kin.species)).foregroundStyle(.primary)
                                Spacer()
                                if picked == kin.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
                Section("How far?") {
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
            .navigationTitle("Send exploring")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Go") {
                        guard let picked else { return }
                        message = store.sendOnExpedition(picked, length: length)
                        if message == nil { dismiss() }
                    }
                    .disabled(picked == nil)
                }
            }
        }
    }
}

private struct TripFindView: View {
    let opened: OpenedTrip
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            CreatureView(kin: opened.kin).frame(height: 240)
            Text("\(opened.kin.name ?? CreatureLibrary.displayName(for: opened.kin.species)) is home!")
                .heading(.title2).multilineTextAlignment(.center)
            Label("+\(opened.find.bonusSteps.formatted()) steps to spend", systemImage: "shoeprints.fill")
                .font(.nunito(.headline, .bold))
            if let decor = opened.find.decor {
                VStack {
                    DecorIcon(item: decor.item).frame(width: 96, height: 96)
                    Text("Found a \(GameStore.decorCatalog.item(decor.item)?.name ?? "treasure")! It's in your den.")
                }
            }
            Button("Nice!") { dismiss() }.buttonStyle(InkButtonStyle())
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themedPage()
        .presentationDetents([.medium, .large])
    }
}
