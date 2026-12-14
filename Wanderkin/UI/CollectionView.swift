import SwiftUI

/// The collection book: every species, with silhouettes for the ones you haven't found yet.
struct CollectionView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var showOnly: Filter = .all
    @State private var showSky = false

    enum Filter: String, CaseIterable { case all = "All", found = "Found", missing = "Missing" }

    private var catalog: SpeciesCatalog { CreatureLibrary.catalog }

    var body: some View {
        let found = store.state.discoveredSpecies
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18, pinnedViews: []) {
                    ScreenTitle(title: "Book", subtitle: "Every Wanderkin you've found")
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(found.count)").font(theme.number(40))
                            Text("of \(catalog.totalSpecies) found").font(.nunito(.headline, .black)).foregroundStyle(theme.muted)
                        }
                        ThemedBar(value: Double(found.count) / Double(max(1, catalog.totalSpecies)))
                        Picker("Show", selection: $showOnly) {
                            ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        if store.isOn("kinWeb") {
                            Button { showSky = true } label: {
                                Label("See my sky", systemImage: "sparkles").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(InkButtonStyle())
                        }
                    }
                    .padding().paperCard()

                    ForEach(catalog.book(), id: \.title) { page in
                        let list = page.species.filter { info in
                            switch showOnly {
                            case .all: return true
                            case .found: return found.contains(info.id)
                            case .missing: return !found.contains(info.id)
                            }
                        }
                        if !list.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(page.title).heading(.title3)
                                    Spacer()
                                    Text("\(page.species.filter { found.contains($0.id) }.count)/\(page.species.count)")
                                        .font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 10) {
                                    ForEach(list, id: \.id) { info in BookTile(info: info, found: found.contains(info.id)) }
                                }
                            }
                            .padding().paperCard()
                        }
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 18).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .themedPage()
            .fullScreenCover(isPresented: $showSky) { KinWebView() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct BookTile: View {
    @Environment(\.theme) private var theme
    let info: SpeciesInfo
    let found: Bool

    private var isMythic: Bool { info.rarity == .mythic }

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                if found {
                    CreatureThumbnail(species: info.id)
                } else if isMythic {
                    // A secret: just a wink of light where it will be.
                    ZStack {
                        Twinkle().fill(theme.accent.opacity(0.7)).frame(width: 30, height: 30)
                        Twinkle().fill(theme.accent.opacity(0.45)).frame(width: 13, height: 13).offset(x: 17, y: -13)
                        Twinkle().fill(theme.accent.opacity(0.35)).frame(width: 9, height: 9).offset(x: -16, y: 12)
                    }
                } else if let img = CreatureThumbnail.image(species: info.id, morph: nil) {
                    // Undiscovered: just the shape.
                    Image(uiImage: img).renderingMode(.template).resizable().scaledToFit()
                        .foregroundStyle(theme.text.opacity(0.18))
                } else {
                    Image(systemName: "questionmark").font(.title2).foregroundStyle(theme.muted)
                }
            }
            .frame(height: 56)
            Text(found ? info.name : (isMythic ? "Secret" : "???"))
                .font(.nunito(.caption2, .black)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(6).frame(maxWidth: .infinity)
        .background(found ? info.rarity.color.opacity(0.16) : theme.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if found {
                // Found tiles wear their rarity colour.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(info.rarity.color, lineWidth: 3)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme.line.opacity(theme.isAtlas ? 0 : 1), lineWidth: 1.5).padding(-1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(found ? "\(info.name), \(info.rarity.title)" : (isMythic ? "Secret mythic, not found yet" : "Not found yet"))
    }
}
