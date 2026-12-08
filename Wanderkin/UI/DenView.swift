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
            HStack {
                Label("\((store.state.wallet ?? 0).formatted()) steps", systemImage: "shoeprints.fill")
                    .font(.nunito(.headline, .bold)).padding(.horizontal, 14).padding(.vertical, 8)
                    .paperCard(radius: 22)
                Spacer()
                if !(store.state.decor ?? []).isEmpty {
                    Button { arranging.toggle(); scene.isArranging = arranging } label: {
                        Label(arranging ? "Done" : "Arrange", systemImage: arranging ? "checkmark" : "hand.draw")
                    }
                    .buttonStyle(OutlineButtonStyle())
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
            }
        }
        .onAppear {
            scene.onDecorMoved = { id, x, depth in store.moveDecor(id, x: x, depth: depth) }
            refreshScene()
        }
        .onChange(of: store.state.kin) { _, _ in refreshScene() }
        .onChange(of: store.state.decor) { _, _ in refreshScene() }
        .onChange(of: store.state.expeditions) { _, _ in refreshScene() }
        .sheet(isPresented: $showShop) { ShopView() }
    }

    private func refreshScene() {
        // The walking buddy always gets a spot; then the newest arrivals.
        // Wanderkin out on a trip aren't home.
        var kin = store.state.kin.reversed().filter { !store.awayKin.contains($0.id) } as [Wanderkin]
        if let buddy = store.state.buddy { kin.removeAll { $0.id == buddy.id }; kin.insert(buddy, at: 0) }
        scene.update(kin: kin, decor: store.state.decor ?? [])
    }
}

struct ShopView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Every step you walk lands in your wallet. Steps can't be bought, only walked.")
                        .font(.nunito(.footnote)).foregroundStyle(theme.muted)
                    if let message { Text(message).foregroundStyle(.red) }
                }
                ForEach(GameStore.decorCatalog.items) { item in
                    HStack {
                        DecorIcon(item: item.id).frame(width: 48, height: 48)
                        Text(item.name)
                        Spacer()
                        Button("\(item.price.formatted())") {
                            message = store.buyDecor(item.id)
                        }
                        .buttonStyle(InkButtonStyle(compact: true))
                        .disabled((store.state.wallet ?? 0) < item.price)
                    }
                }
            }
            .themedPage()
            .navigationTitle("Den shop")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("\((store.state.wallet ?? 0).formatted()) steps to spend").font(.nunito(.headline, .bold))
                }
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
        }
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
