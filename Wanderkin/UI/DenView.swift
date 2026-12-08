import SpriteKit
import SwiftUI

/// The den tab: the garden scene, your step wallet, and the decor shop.
struct DenView: View {
    @Environment(GameStore.self) private var store
    @State private var scene = DenScene(size: CGSize(width: 390, height: 500))
    @State private var showShop = false

    var body: some View {
        ZStack(alignment: .top) {
            SpriteView(scene: scene).ignoresSafeArea()
            HStack {
                Label("\((store.state.wallet ?? 0).formatted()) steps", systemImage: "shoeprints.fill")
                    .font(.headline).padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                Spacer()
                Button { showShop = true } label: {
                    Label("Shop", systemImage: "bag.fill").font(.headline)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Color.orange, in: Capsule()).foregroundStyle(.white)
                }
            }
            .padding()
        }
        .onAppear(perform: refreshScene)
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
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Every step you walk lands in your wallet. Steps can't be bought, only walked.")
                        .font(.footnote).foregroundStyle(.secondary)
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
                        .buttonStyle(.borderedProminent).tint(.orange)
                        .disabled((store.state.wallet ?? 0) < item.price)
                    }
                }
            }
            .navigationTitle("Den shop")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("\((store.state.wallet ?? 0).formatted()) steps to spend").font(.headline)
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
