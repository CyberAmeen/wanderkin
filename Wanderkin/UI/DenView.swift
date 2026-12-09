import SpriteKit
import SwiftUI

/// The den tab: the garden scene, your step wallet, and the decor shop.
struct DenView: View {
    @Environment(GameStore.self) private var store
    @State private var scene = DenScene(size: CGSize(width: 390, height: 500))
    @State private var showShop = false
    @State private var arranging = false

    var body: some View {
        ZStack(alignment: .top) {
            SpriteView(scene: scene).ignoresSafeArea()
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
            }
        }
        .onAppear {
            scene.onDecorMoved = { id, x, depth in store.moveDecor(id, x: x, depth: depth) }
            refreshScene()
        }
        .onChange(of: store.state.kin) { _, _ in refreshScene() }
        .onChange(of: store.state.decor) { _, _ in refreshScene() }
        .onChange(of: store.state.expeditions) { _, _ in refreshScene() }
        .onChange(of: store.state.eggs) { _, _ in refreshScene() }
        .sheet(isPresented: $showShop) { ShopView() }
    }

    private func refreshScene() {
        // The walking buddy always gets a spot; then the newest arrivals.
        // Wanderkin out on a trip aren't home.
        var kin = store.state.kin.reversed().filter { !store.awayKin.contains($0.id) } as [Wanderkin]
        if let buddy = store.state.buddy { kin.removeAll { $0.id == buddy.id }; kin.insert(buddy, at: 0) }
        scene.update(kin: kin, decor: store.state.decor ?? [], eggs: store.state.eggs.map(\.kind))
        scene.showsMoon = store.skyEventsOn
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
                }
                .padding()
            }
            .themedPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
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
