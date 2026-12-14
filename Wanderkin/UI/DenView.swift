import SpriteKit
import SwiftUI

/// The den tab: the garden scene, your step wallet, and the decor shop.
/// Living den: tap an animal for its tag, stroke it to pet, hold to pick it up and carry it,
/// fling gently to toss, tap the grass to call someone over, hold the grass to gather everyone.
struct DenView: View {
    @Environment(GameStore.self) private var store
    @State private var scene = DenScene(size: CGSize(width: 390, height: 500))
    @State private var showShop = false
    @State private var arranging = false
    /// The animal whose tag is showing, and where (view coordinates, above its head).
    @State private var tagged: (id: UUID, point: CGPoint)?
    @State private var tagToken = 0
    @State private var cardKin: UUID?
    @State private var toast: String?
    /// Living den phase 2: the treat and toy basket, the treat being held out, and the toy in the meadow.
    @State private var basketOpen = false
    @State private var heldTreat: DenTreat?
    @State private var toyOut: DenToy?

    var body: some View {
        ZStack(alignment: .top) {
            GeometryReader { geo in
                SpriteView(scene: scene).ignoresSafeArea()
                // Flickering lights, sun shafts and a soft vignette over the scene (never takes touches).
                DenAtmosphere(time: DemoMode.timeOfDay(Date()))
                    .frame(width: geo.size.width, height: geo.size.height)
                if let tagged, let kin = store.state.kin.first(where: { $0.id == tagged.id }) {
                    KinTag(kin: kin, wish: store.denWishes.first { $0.kinID == kin.id && !$0.granted },
                           grantWalk: { grantWalkWish($0, kin: kin.id) },
                           openCard: { cardKin = kin.id; self.tagged = nil })
                        .fixedSize()
                        .position(x: min(max(tagged.point.x, 150), geo.size.width - 150), y: max(tagged.point.y - 70, 110))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            // Shares the scene's full-screen coordinates, so the tag lands over the right animal.
            .ignoresSafeArea()
            HStack(spacing: 10) {
                StickerChip(text: "\((store.state.wallet ?? 0).formatted()) steps", systemImage: "shoeprints.fill")
                    .accessibilityLabel("\((store.state.wallet ?? 0).formatted()) steps to spend")
                Spacer()
                if !(store.state.decor ?? []).isEmpty {
                    Button { arranging.toggle(); scene.isArranging = arranging } label: {
                        Image(systemName: arranging ? "checkmark" : "hand.draw.fill")
                    }
                    .buttonStyle(RoundIconButtonStyle())
                    .accessibilityLabel(arranging ? "Done arranging" : "Arrange decor")
                }
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { basketOpen.toggle() } } label: {
                    Image(systemName: "basket.fill")
                }
                .buttonStyle(RoundIconButtonStyle())
                .accessibilityLabel("Treats and toys")
                Button { showShop = true } label: { Label("Shop", systemImage: "bag.fill") }
                    .buttonStyle(InkButtonStyle(compact: true))
            }
            .padding()
        }
        .overlay(alignment: .bottom) {
            if arranging {
                Text("Drag decor left and right, or up and down between rows.")
                    .font(.nunito(.subheadline, .bold)).padding(12).paperCard(radius: 14).padding()
                    .padding(.bottom, 8)
            } else if basketOpen {
                BasketTray(toyOut: toyOut, pickTreat: holdOut, pickToy: bringOut, openShop: { basketOpen = false; showShop = true })
                    .padding().padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let heldTreat {
                HStack(spacing: 10) {
                    Text(DenScene.treatEmoji(heldTreat)).font(.system(size: 24))
                    Text("Tap someone to feed them, or the grass to put it down.").font(.nunito(.footnote, .bold))
                    Button { scene.offerTreat(nil); self.heldTreat = nil } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Put the treat back")
                }
                .padding(12).paperCard(radius: 16).padding().padding(.bottom, 8)
            } else if let toast {
                Label(toast, systemImage: "star.fill")
                    .font(.nunito(.subheadline, .black)).padding(.horizontal, 16).padding(.vertical, 12)
                    .paperCard(radius: 18).padding().padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            store.startDenDay()
            scene.onDecorMoved = { id, x, depth in store.moveDecor(id, x: x, depth: depth) }
            scene.onTouch = { id, how in _ = store.denTouch(id, how) }
            scene.onRest = { id, x, depth in store.setRestSpot(id, x: x, depth: depth) }
            scene.onFavoriteDecor = { id in store.discoverFavoriteDecor(id) }
            scene.onFeed = { id, t in _ = store.feed(id, t) }
            scene.onTreatUsed = { heldTreat = nil }
            scene.onToyAway = { toyOut = nil }
            scene.onFriendship = { a, b in
                store.addFriendship(a, b)
                scene.bestFriends = store.bestFriends
            }
            scene.onWishAction = { id, kind in
                let reward = store.denDid(id, kind)
                if reward > 0 { wishGranted(id, reward: reward) }
            }
            scene.onSelect = { id, point in
                let p = scene.convertPoint(toView: point)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { tagged = (id, p) }
                tagToken += 1
                let token = tagToken
                Task {
                    try? await Task.sleep(for: .seconds(5))
                    if token == tagToken { withAnimation { tagged = nil } }
                }
            }
            refreshScene()
        }
        .onChange(of: store.state.kin) { _, _ in refreshScene() }
        .onChange(of: store.state.decor) { _, _ in refreshScene() }
        .onChange(of: store.state.expeditions) { _, _ in refreshScene() }
        .onChange(of: store.state.eggs) { _, _ in refreshScene() }
        .onChange(of: store.state.buddyID) { _, _ in refreshScene() }
        .onChange(of: store.state.denDay) { _, _ in refreshWishes() }
        .onDisappear {
            scene.offerTreat(nil)
            heldTreat = nil
        }
        .sheet(isPresented: $showShop) { ShopView() }
        .sheet(item: Binding(get: { cardKin.map(IdentifiedID.init) }, set: { cardKin = $0?.id })) { CardView(kinID: $0.id) }
    }

    private func refreshScene() {
        // The walking buddy always gets a spot; then the newest arrivals.
        // Wanderkin out on a trip aren't home.
        var kin = store.state.kin.reversed().filter { !store.awayKin.contains($0.id) } as [Wanderkin]
        if let buddy = store.state.buddy { kin.removeAll { $0.id == buddy.id }; kin.insert(buddy, at: 0) }
        scene.update(kin: kin, decor: store.state.decor ?? [], eggs: store.state.eggs.map(\.kind))
        scene.showsMoon = store.skyEventsOn
        scene.bestFriends = store.bestFriends
        scene.buddyID = store.state.buddyID
        refreshWishes()
    }

    private func holdOut(_ t: DenTreat) {
        withAnimation { basketOpen = false }
        heldTreat = t
        scene.offerTreat(t)
    }

    /// Bring a toy out (the same toy again puts it away).
    private func bringOut(_ toy: DenToy?) {
        withAnimation { basketOpen = false }
        let next = toy == toyOut ? nil : toy
        toyOut = next
        scene.showToy(next)
    }

    private func refreshWishes() {
        scene.showWishes(Set(store.denWishes.filter { !$0.granted }.map(\.kinID)))
    }

    private func grantWalkWish(_ wish: Wish, kin: UUID) {
        let reward = store.grantWish(wish.id)
        if reward > 0 { wishGranted(kin, reward: reward) }
    }

    private func wishGranted(_ kinID: UUID, reward: Int) {
        scene.celebrate(kinID)
        refreshWishes()
        let name = store.state.kin.first { $0.id == kinID }.map { $0.name ?? CreatureLibrary.displayName(for: $0.species) } ?? "Your Wanderkin"
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { toast = "Wish granted for \(name)! +\(reward) steps" }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { toast = nil }
        }
    }
}

private struct IdentifiedID: Identifiable { let id: UUID }

/// The little tag that floats over a tapped animal: name, bond hearts, personality, what it's wishing for.
struct KinTag: View {
    @Environment(GameStore.self) private var store
    let kin: Wanderkin
    let wish: Wish?
    let grantWalk: (Wish) -> Void
    let openCard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(kin.name ?? CreatureLibrary.displayName(for: kin.species)).font(.nunito(.headline, .black)).lineLimit(1)
                if kin.id == store.state.buddyID { BuddyPill() }
                Spacer(minLength: 4)
                Button(action: openCard) { Image(systemName: "rectangle.portrait.fill").font(.system(size: 14, weight: .heavy)) }
                    .accessibilityLabel("Show card")
            }
            HStack(spacing: 2) {
                ForEach(0..<10, id: \.self) { n in
                    Image(systemName: n < kin.hearts ? "heart.fill" : "heart")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(n < kin.hearts ? Color(hex: 0xFF5E8A) : Color.secondary.opacity(0.5))
                }
            }
            .accessibilityLabel("\(kin.hearts) of 10 hearts")
            HStack(spacing: 10) {
                let mood = store.mood(kin.id)
                Label(mood.title, systemImage: Self.moodIcon(mood)).font(.nunito(.caption, .black))
                if let friend = store.bestFriends[kin.id] {
                    Label("Best friends with \(Self.friendName(friend, store: store))", systemImage: "heart.circle.fill")
                        .font(.nunito(.caption, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            if let p = kin.personality {
                Text("\(p.temperament.title) · \(p.quirk.title)").font(.nunito(.footnote, .bold)).foregroundStyle(.secondary)
                if p.knows(.sweetSpot) {
                    Label("Loves \(p.sweetSpot.title)", systemImage: "hand.raised.fill").font(.nunito(.caption, .bold))
                }
            }
            if let wish {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").foregroundStyle(Color(hex: 0xFFB938))
                    Text(Self.text(for: wish.kind, store: store)).font(.nunito(.footnote, .black))
                    if case .walk(let steps) = wish.kind {
                        let start = store.state.denDay?.buddyStepsAtStart?[kin.id] ?? kin.stepsTogether
                        let walked = kin.stepsTogether - start
                        if walked >= steps {
                            Button("Done!") { grantWalk(wish) }.font(.nunito(.caption, .black))
                        } else {
                            Text("\(max(0, walked).formatted())/\(steps.formatted())").font(.nunito(.caption, .bold)).monospacedDigit()
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(width: 240, alignment: .leading)
        .padding(12)
        .paperCard(radius: 18)
    }

    static func moodIcon(_ m: DenMood) -> String {
        switch m {
        case .happy: "face.smiling.fill"
        case .sleepy: "moon.zzz.fill"
        case .peckish: "fork.knife"
        case .bored: "cloud.fill"
        case .excited: "sparkles"
        case .wishing: "star.fill"
        }
    }

    private static func friendName(_ id: UUID, store: GameStore) -> String {
        guard let k = store.state.kin.first(where: { $0.id == id }) else { return "a friend" }
        return k.name ?? CreatureLibrary.displayName(for: k.species)
    }

    static func text(for kind: Wish.Kind, store: GameStore) -> String {
        switch kind {
        case .pet(let spot): "Wants \(spot.title)"
        case .treat(let t): "Craving \(t.title.lowercased())"
        case .nap: "Wants a nap on the cushion"
        case .pond: "Take me to the pond!"
        case .sitWith(let id): "Sit me next to \(friendName(id, store: store))"
        case .play(let toy): "Wants to play with the \(toy.title.lowercased())"
        case .walk(let steps): "Walk \(steps.formatted()) steps with me"
        case .photo: "Take my photo!"
        }
    }
}

/// The basket: treats from the pantry (with counts) and toys from the toy box.
struct BasketTray: View {
    @Environment(GameStore.self) private var store
    let toyOut: DenToy?
    let pickTreat: (DenTreat) -> Void
    let pickToy: (DenToy?) -> Void
    let openShop: () -> Void

    var body: some View {
        let supplies = store.supplies
        let treats = DenTreat.allCases.filter { supplies.count($0) > 0 }
        VStack(alignment: .leading, spacing: 10) {
            Text("Treats").font(.nunito(.caption, .black)).foregroundStyle(.secondary)
            if treats.isEmpty {
                Text("The basket's empty. Treats come from the shop and from trips.").font(.nunito(.footnote, .bold))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(treats, id: \.self) { t in
                            Button { pickTreat(t) } label: {
                                VStack(spacing: 2) {
                                    Text(DenScene.treatEmoji(t)).font(.system(size: 30))
                                    Text("×\(supplies.count(t))").font(.nunito(.caption, .black)).monospacedDigit()
                                }
                                .frame(width: 56, height: 62)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(t.title), \(supplies.count(t)) left")
                        }
                    }
                }
            }
            Text("Toys").font(.nunito(.caption, .black)).foregroundStyle(.secondary)
            if supplies.toys.isEmpty {
                Text("No toys yet. Find them in the shop.").font(.nunito(.footnote, .bold))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(supplies.toys, id: \.self) { toy in
                            Button { pickToy(toy) } label: {
                                VStack(spacing: 2) {
                                    Image(uiImage: UIImage(cgImage: DenScene.toyTexture(toy).cgImage()))
                                        .resizable().scaledToFit().frame(width: 40, height: 40)
                                    Text(toy == toyOut ? "Put away" : toy.title).font(.nunito(.caption2, .black)).lineLimit(1)
                                }
                                .frame(width: 72, height: 62)
                                .background(toy == toyOut ? Color(hex: 0xFFB938).opacity(0.3) : .clear, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Button("Shop for more", action: openShop).font(.nunito(.footnote, .black))
        }
        .frame(maxWidth: 420, alignment: .leading)
        .padding(14)
        .paperCard(radius: 20)
    }
}

struct ShopView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?
    @State private var justBought: String?

    private static let tints: [Color] = [Color(hex: 0xFFC93C), Color(hex: 0x5BD16E), Color(hex: 0xFF7EB6), Color(hex: 0x8F7CFF), Color(hex: 0x3DA5FF)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenTitle(title: "Den shop", subtitle: "Steps can't be bought, only walked.") {
                        StickerChip(text: (store.state.wallet ?? 0).formatted(), systemImage: "shoeprints.fill")
                    }
                    if let message {
                        Text(message).font(.nunito(.footnote, .bold)).foregroundStyle(.red)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                        ForEach(Array(GameStore.decorCatalog.items.enumerated()), id: \.element.id) { i, item in
                            itemCard(item, tint: Self.tints[i % Self.tints.count])
                        }
                    }
                    Text("Treats").font(.nunito(.title3, .black)).padding(.top, 6)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 12) {
                        ForEach(DenTreat.allCases.filter { $0.price != nil }, id: \.self) { t in treatCard(t) }
                    }
                    Text("Toys").font(.nunito(.title3, .black)).padding(.top, 6)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                        ForEach(DenToy.allCases, id: \.self) { toy in toyCard(toy) }
                    }
                }
                .padding()
            }
            .themedPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func treatCard(_ t: DenTreat) -> some View {
        let price = t.price ?? 0
        let affordable = (store.state.wallet ?? 0) >= price
        return VStack(spacing: 6) {
            Text(DenScene.treatEmoji(t)).font(.system(size: 36)).scaleEffect(justBought == t.rawValue ? 1.2 : 1)
            Text(t.title).font(.nunito(.footnote, .black)).lineLimit(1)
            Text("In basket: \(store.supplies.count(t))").font(.nunito(.caption2, .bold)).foregroundStyle(.secondary)
            Button {
                message = store.buyTreat(t)
                if message == nil { bought(t.rawValue) }
            } label: {
                Label(price.formatted(), systemImage: "shoeprints.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(compact: true))
            .disabled(!affordable)
            .opacity(affordable ? 1 : 0.6)
        }
        .padding(10)
        .paperCard(radius: 18)
    }

    private func toyCard(_ toy: DenToy) -> some View {
        let owned = store.supplies.toys.contains(toy)
        let affordable = (store.state.wallet ?? 0) >= toy.price
        return VStack(spacing: 8) {
            Image(uiImage: UIImage(cgImage: DenScene.toyTexture(toy).cgImage()))
                .resizable().scaledToFit().frame(height: 64)
                .scaleEffect(justBought == toy.rawValue ? 1.15 : 1)
            Text(toy.title).font(.nunito(.subheadline, .black)).lineLimit(1)
            if owned {
                StickerChip(text: "Yours", systemImage: "checkmark", fill: Rarity.uncommon.color, foreground: .white)
            } else {
                Button {
                    message = store.buyToy(toy)
                    if message == nil { bought(toy.rawValue) }
                } label: {
                    Label(toy.price.formatted(), systemImage: "shoeprints.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(compact: true))
                .disabled(!affordable)
                .opacity(affordable ? 1 : 0.6)
            }
        }
        .padding(10)
        .paperCard(radius: 22)
    }

    private func bought(_ id: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { justBought = id }
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            withAnimation { if justBought == id { justBought = nil } }
        }
    }

    private func itemCard(_ item: DecorCatalog.Item, tint: Color) -> some View {
        let affordable = (store.state.wallet ?? 0) >= item.price
        let bought = justBought == item.id
        return VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(tint.opacity(theme.isAtlas ? 0.22 : 0.3))
                Circle().fill(.white.opacity(0.35)).frame(width: 90).blur(radius: 10)
                DecorIcon(item: item.id).padding(14)
                    .scaleEffect(bought ? 1.15 : 1)
                if bought {
                    StickerChip(text: "Yours!", systemImage: "checkmark", fill: Rarity.uncommon.color, foreground: .white)
                        .frame(maxHeight: .infinity, alignment: .top).padding(.top, 8)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: 120)
            Text(item.name).font(.nunito(.subheadline, .black)).lineLimit(1).minimumScaleFactor(0.8)
            Button {
                message = store.buyDecor(item.id)
                if message == nil {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { justBought = item.id }
                    Task {
                        try? await Task.sleep(for: .seconds(1.4))
                        withAnimation { if justBought == item.id { justBought = nil } }
                    }
                }
            } label: {
                Label(item.price.formatted(), systemImage: "shoeprints.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(compact: true))
            .disabled(!affordable)
            .opacity(affordable ? 1 : 0.6)
        }
        .padding(10)
        .paperCard(radius: 22)
    }
}

struct DecorIcon: View {
    let item: String
    var body: some View {
        if let url = Bundle.main.url(forResource: "decor_\(item)", withExtension: "png", subdirectory: "Den"),
           let img = UIImage(contentsOfFile: url.path) {
            Image(uiImage: img).resizable().scaledToFit()
        } else {
            Text(["flower_patch": "🌸", "rock": "🪨", "mushroom_ring": "🍄", "bush": "🌿", "food_bowl": "🥣",
                  "bed_cushion": "🛏️", "lantern": "🏮", "bench": "🪑", "small_tree": "🌳", "pond": "💧"][item] ?? "🎁")
                .font(.system(size: 34))
        }
    }
}
