import SwiftUI

/// The Journal (Dec 13 2026): Buddy Diary, Wanderer Passport, Field Notes and Kin Families, plus the
/// Berry Rain mini-game. One Home card opens it all.
enum JournalSection: String, CaseIterable, Identifiable {
    case diary, passport, notes, families
    var id: String { rawValue }
    var title: String {
        switch self {
        case .diary: return "Diary"
        case .passport: return "Passport"
        case .notes: return "Field Notes"
        case .families: return "Families"
        }
    }
    var symbol: String {
        switch self {
        case .diary: return "book.closed.fill"
        case .passport: return "seal.fill"
        case .notes: return "magnifyingglass"
        case .families: return "square.grid.3x3.fill"
        }
    }
}

// MARK: Home card

struct JournalCard: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var open: JournalSection?
    @State private var playing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Journal").heading(.title3)
                if let title = store.wornTitle {
                    StickerChip(text: title, systemImage: "seal.fill").scaleEffect(0.85)
                }
                Spacer()
                if store.journalWaiting > 0 {
                    Text("\(store.journalWaiting) new")
                        .font(.nunito(.caption, .black)).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(theme.accent, in: Capsule()).foregroundStyle(theme.onAccent)
                }
            }
            Button { open = .diary } label: { diaryPreview }.buttonStyle(.plain)
            HStack(spacing: 8) {
                ForEach([JournalSection.passport, .notes, .families]) { s in
                    Button { open = s } label: {
                        Label(s.title, systemImage: s.symbol).font(.nunito(.caption, .bold))
                            .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
            }
            if !store.state.kin.isEmpty {
                Button { playing = true } label: {
                    Label(berryLabel, systemImage: "basket.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle())
            }
        }
        .padding().paperCard()
        .sheet(item: $open) { s in JournalView(section: s) }
        .fullScreenCover(isPresented: $playing) { BerryRainView() }
    }

    private var berryLabel: String {
        let left = store.berryRoundsLeft
        return left > 0 ? "Berry Rain · \(left) treat round\(left == 1 ? "" : "s") left" : "Berry Rain · just for fun"
    }

    @ViewBuilder private var diaryPreview: some View {
        HStack(alignment: .top, spacing: 12) {
            if let buddy = store.state.buddy {
                CreatureThumbnail(species: buddy.species, morph: buddy.morph, coat: buddy.coat).frame(width: 56, height: 56)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let page = store.todaysDiaryPage {
                    Text("\(page.author)'s diary, today").font(.nunito(.caption, .black)).foregroundStyle(theme.muted)
                    Text(page.lines.first ?? "").font(.nunito(.subheadline)).lineLimit(3)
                        .multilineTextAlignment(.leading)
                } else {
                    Text("Your buddy's diary").font(.nunito(.caption, .black)).foregroundStyle(theme.muted)
                    Text("Go for a walk and your buddy will write about it here.").font(.nunito(.subheadline))
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(theme.muted)
        }
        .padding(10)
        .background(theme.tile, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
    }
}

// MARK: The Journal sheet

struct JournalView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State var section: JournalSection

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(JournalSection.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.vertical, 8)
                ScrollView {
                    Group {
                        switch section {
                        case .diary: DiaryList()
                        case .passport: PassportView()
                        case .notes: FieldNotesList()
                        case .families: FamiliesList()
                        }
                    }
                    .frame(maxWidth: 640)
                    .padding()
                    .frame(maxWidth: .infinity)
                }
            }
            .themedPage()
            .navigationTitle("Journal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

// MARK: Diary

struct DiaryList: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store

    var body: some View {
        let pages = store.diaryPages
        LazyVStack(spacing: 16) {
            if pages.isEmpty {
                Text("No pages yet. Walk with your buddy and check back tonight.")
                    .font(.nunito(.subheadline)).foregroundStyle(theme.muted).padding(.top, 40)
            }
            ForEach(pages, id: \.dayKey) { page in
                VStack(alignment: .trailing, spacing: 8) {
                    DiaryPageView(page: page)
                    DiaryShareButton(page: page)
                }
            }
        }
    }
}

/// Shares a still picture of a page (rendered once the button scrolls into view).
struct DiaryShareButton: View {
    let page: DiaryPage
    @State private var image: Image?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: image, preview: SharePreview("\(page.author)'s diary", image: image)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(OutlineButtonStyle())
            } else {
                Color.clear.frame(height: 30)
            }
        }
        .task(id: page) { image = DiaryPageView.snapshot(page) }
    }
}

/// One diary page, drawn like a page torn from a notebook (always in the storybook look, so shares match).
struct DiaryPageView: View {
    let page: DiaryPage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(dateTitle).font(.custom(Theme.frauncesBlack, size: 20, relativeTo: .title3))
                Spacer()
                Label(page.steps.formatted(), systemImage: "shoeprints.fill")
                    .font(.nunito(.caption, .black)).foregroundStyle(Theme.Palette.sunset)
            }
            Rectangle().fill(Theme.Palette.ink.opacity(0.15)).frame(height: 1)
            ForEach(Array(page.lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.nunito(.body)).fixedSize(horizontal: false, vertical: true)
            }
            Text("\(page.signoff)\n\(page.author)")
                .font(.nunito(.subheadline, .extraBold)).italic()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 4)
        }
        .foregroundStyle(Theme.Palette.ink)
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xFFF8E8))
            // Ruled lines, like a notebook.
            VStack(spacing: 26) { ForEach(0..<14, id: \.self) { _ in Rectangle().fill(Color(hex: 0xB9D3E8, opacity: 0.35)).frame(height: 1) } }
                .padding(.top, 52).frame(maxHeight: .infinity, alignment: .top).clipped()
        }
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.Palette.ink, lineWidth: 2))
        .rotationEffect(.degrees(rotation))
    }

    private var rotation: Double { Double(page.dayKey.utf8.reduce(0) { $0 + Int($1) } % 3 - 1) * 0.6 }

    private var dateTitle: String {
        let p = page.dayKey.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return page.dayKey }
        return d.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    /// A still picture of the page for sharing.
    @MainActor static func snapshot(_ page: DiaryPage) -> Image {
        let renderer = ImageRenderer(content: DiaryPageView(page: page).frame(width: 360).padding(12).background(Color(hex: 0xF6EEDD)))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "book.closed")
    }
}

// MARK: Passport

struct PassportView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var justClaimed: Int?

    var body: some View {
        let earned = Passport.stamps.filter { store.hasStamp($0.id) }
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(earned.count) of \(Passport.stamps.count) stamps").heading(.title3)
                Text("Every stamp is a title you can wear on your cards. Tap an earned stamp to wear it.")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
                if store.stampRewardsWaiting > 0 {
                    Button {
                        withAnimation(.spring) { justClaimed = store.claimStampRewards() }
                    } label: {
                        Label("Collect +\(store.stampRewardsWaiting.formatted()) steps", systemImage: "gift.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle())
                } else if let justClaimed {
                    Text("+\(justClaimed.formatted()) steps added to your den wallet!").font(.nunito(.subheadline, .bold))
                }
            }
            .padding().paperCard()

            ForEach(PassportStamp.Page.allCases) { page in
                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel(text: page.title)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(Passport.stamps.filter { $0.page == page }) { stamp in stampTile(stamp) }
                    }
                }
            }
        }
        .onDisappear { store.markStampsSeen() }
        .onAppear { store.refreshStamps() }
    }

    private func stampTile(_ stamp: PassportStamp) -> some View {
        let have = store.hasStamp(stamp.id)
        let worn = store.state.passport?.title == stamp.id
        let isNew = store.unseenStamps.contains(stamp.id)
        return Button {
            if have { store.wearTitle(worn ? nil : stamp.id) }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().strokeBorder(have ? theme.accent : theme.line.opacity(0.25),
                                          style: StrokeStyle(lineWidth: 2.5, dash: have ? [] : [4, 3]))
                    Image(systemName: stamp.symbol).font(.system(size: 22, weight: .bold))
                        .foregroundStyle(have ? theme.accent : theme.muted.opacity(0.5))
                }
                .frame(width: 54, height: 54)
                .rotationEffect(.degrees(have ? -8 : 0))
                Text(stamp.title).font(.nunito(.caption, .black)).multilineTextAlignment(.center).lineLimit(2)
                Text(have ? (worn ? "Wearing" : "Earned") : stamp.detail)
                    .font(.nunito(.caption2)).foregroundStyle(worn ? theme.accent : theme.muted)
                    .multilineTextAlignment(.center).lineLimit(3)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .top)
            .background(worn ? theme.highlight : theme.tile, in: RoundedRectangle(cornerRadius: 14))
            .overlay(alignment: .topTrailing) {
                if isNew {
                    Text("NEW").font(.nunito(.caption2, .black)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(theme.accent, in: Capsule()).foregroundStyle(theme.onAccent).padding(6)
                }
            }
            .opacity(have ? 1 : 0.75)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(stamp.title). \(have ? "Earned" : stamp.detail)")
    }
}

// MARK: Field Notes

struct FieldNotesList: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store

    var body: some View {
        let species = store.state.discoveredSpecies.sorted { a, b in
            let ra = CreatureLibrary.catalog.info(a)?.rarity ?? .common, rb = CreatureLibrary.catalog.info(b)?.rarity ?? .common
            return ra == rb ? CreatureLibrary.displayName(for: a) < CreatureLibrary.displayName(for: b) : ra < rb
        }
        let progress = species.map { store.fieldNotes($0) }
        let studied = progress.filter(\.claimed).count
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(studied) studied").heading(.title3)
                Text("Every kind of Wanderkin has four notes: spot one, walk with one, raise one to Grown, and bring one home from a Journey. Fill all four to study it.")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
            .padding().paperCard()
            ForEach(progress.filter(\.canClaim) + progress.filter { !$0.canClaim }, id: \.species) { p in row(p) }
        }
    }

    private func row(_ p: FieldNotesProgress) -> some View {
        HStack(spacing: 12) {
            CreatureThumbnail(species: p.species).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(CreatureLibrary.displayName(for: p.species)).font(.nunito(.headline, .black))
                    if p.claimed { Image(systemName: "star.fill").foregroundStyle(Theme.Palette.gold).accessibilityLabel("Studied") }
                }
                HStack(spacing: 6) {
                    ForEach(FieldNote.allCases) { note in
                        Label(note.title, systemImage: p.done.contains(note) ? "checkmark.circle.fill" : "circle")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(p.done.contains(note) ? theme.good : theme.muted.opacity(0.6))
                            .accessibilityLabel("\(note.title): \(p.done.contains(note) ? "done" : note.detail(p.rarity, rules: .init()))")
                    }
                    Text(nextHint(p)).font(.nunito(.caption2)).foregroundStyle(theme.muted).lineLimit(2)
                }
                if !p.done.contains(.strides) {
                    ThemedBar(value: Double(p.strideSteps) / Double(max(1, p.strideGoal)), height: 8)
                }
            }
            Spacer(minLength: 0)
            if p.canClaim {
                Button("Study") { store.claimFieldNotes(p.species) }.buttonStyle(InkButtonStyle(compact: true))
            }
        }
        .padding(12).paperCard(radius: 16)
    }

    private func nextHint(_ p: FieldNotesProgress) -> String {
        if p.claimed { return "Studied" }
        if p.canClaim { return "Ready to study!" }
        guard let next = FieldNote.allCases.first(where: { !p.done.contains($0) }) else { return "" }
        return next.detail(p.rarity, rules: .init())
    }
}

/// The four notes for one species, for the show-off card screen.
struct FieldNotesStrip: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    let species: String

    var body: some View {
        let p = store.fieldNotes(species)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(text: "Field notes")
                Spacer()
                if p.claimed { Label("Studied", systemImage: "star.fill").font(.nunito(.caption, .black)).foregroundStyle(Theme.Palette.gold) }
                else if p.canClaim { Button("Study") { store.claimFieldNotes(species) }.buttonStyle(InkButtonStyle(compact: true)) }
            }
            ForEach(FieldNote.allCases) { note in
                HStack(spacing: 8) {
                    Image(systemName: p.done.contains(note) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(p.done.contains(note) ? theme.good : theme.muted)
                    Text(note.title).font(.nunito(.subheadline, .bold))
                    Text(note.detail(p.rarity, rules: .init())).font(.nunito(.caption)).foregroundStyle(theme.muted)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding().paperCard()
    }
}

// MARK: Kin Families

struct FamiliesList: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @State private var openSet: String?

    var body: some View {
        let all = store.setProgress
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(all.filter(\.isComplete).count) of \(all.count) complete").heading(.title3)
                Text("Collect a whole family for bronze, silver and gold rewards. Trading one away never loses progress.")
                    .font(.nunito(.caption)).foregroundStyle(theme.muted)
            }
            .padding().paperCard()
            ForEach(all, id: \.set.id) { p in setRow(p) }
        }
    }

    private func setRow(_ p: SetProgress) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { openSet = openSet == p.set.id ? nil : p.set.id }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(p.set.title).font(.nunito(.headline, .black))
                        Spacer()
                        ForEach(tiers(p), id: \.self) { t in
                            Image(systemName: "medal.fill").foregroundStyle(tierColor(t).opacity(p.reached.contains(t) ? 1 : 0.2))
                                .accessibilityLabel("\(t.title) \(p.reached.contains(t) ? "reached" : "not yet")")
                        }
                        Text("\(p.found.count)/\(p.set.members.count)").font(.nunito(.caption, .black)).foregroundStyle(theme.muted)
                    }
                    Text(p.set.blurb).font(.nunito(.caption)).foregroundStyle(theme.muted)
                    ThemedBar(value: Double(p.found.count) / Double(max(1, p.set.members.count)), height: 10)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !p.unclaimed.isEmpty {
                Button { store.claimSet(p.set) } label: {
                    Label("Collect \(p.unclaimed.map(\.title).joined(separator: " + ")) reward", systemImage: "gift.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(compact: true))
            }
            if openSet == p.set.id {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                    ForEach(p.set.members, id: \.self) { id in
                        let found = p.found.contains(id)
                        VStack(spacing: 2) {
                            if found {
                                CreatureThumbnail(species: id).frame(height: 48)
                            } else {
                                Image(systemName: "questionmark").font(.title3.weight(.black)).foregroundStyle(theme.muted)
                                    .frame(height: 48)
                            }
                            Text(found ? CreatureLibrary.displayName(for: id) : "???").font(.nunito(.caption2, .bold)).lineLimit(1)
                        }
                        .padding(4).frame(maxWidth: .infinity)
                        .background(theme.tile, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(12).paperCard(radius: 16)
    }

    private func tiers(_ p: SetProgress) -> [SetTier] {
        if case .family = p.set.kind { return SetTier.allCases }
        return [.gold]
    }

    private func tierColor(_ t: SetTier) -> Color {
        switch t {
        case .bronze: return Color(hex: 0xB87333)
        case .silver: return Color(hex: 0xA8B0BC)
        case .gold: return Theme.Palette.gold
        }
    }
}
